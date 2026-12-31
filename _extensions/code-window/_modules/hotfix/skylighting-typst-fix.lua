--- @module "skylighting-typst-fix"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
--- @brief Typst skylighting styling override and inline code background.
--- This module redefines the Skylighting function to draw code annotation
--- markers, and adds inline code background support for Typst output.
--- Quarto patches the block styling of its own Skylighting function since
--- 1.9.27 (https://github.com/quarto-dev/quarto-cli/issues/14126), but the
--- redefinition replaces that function, so it carries the block styling
--- (width, inset, radius, stroke) and honours its fill parameter itself.

local _inline_code_background = true

--- Read the settings of the hot-fix from the extension configuration.
--- Called by main.lua before each handler invocation.
--- @param cfg CodeWindowConfig The configuration of the extension
local function configure(cfg)
  _inline_code_background = cfg.inline_code_background
end

--- Build a Skylighting override that draws annotation markers.
--- It replaces Quarto's patched function, so it sets the block width, inset,
--- radius and stroke itself, and honours its fill parameter.
--- @param style_fill string Typst expression for the background of the style
--- @param frameless string Typst condition for a block with no frame of its own
--- @param annotation_setup string Typst code that runs after annot-data is read
--- @return string Typst #let Skylighting(...) definition
local function build_skylighting_override(style_fill, frameless, annotation_setup)
  return string.format([==[
// skylighting-typst-fix override
#let Skylighting(
  fill: none,
  number: false,
  start: 1,
  sourcelines,
) = {
  let has-gutter = start + sourcelines.len() > 999

  context {
    let theme-fill = (_cw-theme-defaults + _cw-theme.get()).fill
    let bgcolor = if theme-fill != auto { theme-fill } else if fill != none { fill } else { %s }
    let _page-bg = _cw-page-bg()
    let _fg = _cw-fg(_page-bg)
    let _border-colour = color.mix((_fg, 15%%), (_page-bg, 85%%))
    let in-window = _cw-in-window.get()
    let annot-data = _cw-annotations.get()%s
    let blocks = []
    let lnum = start - 1
    let seen-annotes = (:)
    // The numbers sit on the code surface, which can be light on a dark page.
    let number-colour = if type(bgcolor) == color { _cw-fg(bgcolor) } else { _fg }

    for ln in sourcelines {
      lnum = lnum + 1
      // The number shares the code cell of an annotated line: a box before
      // the grid of that line would take a row of its own.
      let code = if number {
        box(
          width: if has-gutter { 30pt } else { 24pt },
          text(fill: number-colour, [ #lnum ]),
        ) + ln
      } else {
        ln
      }

      let annot-num = if annot-data != none {
        annot-data.annotations.at(str(lnum), default: none)
      }
      if annot-num != none {
        let first = str(annot-num) not in seen-annotes
        seen-annotes.insert(str(annot-num), true)
        blocks = blocks + _cw-annotated-line(code, annot-data, annot-num, first: first)
      } else {
        blocks = blocks + code
      }
      blocks = blocks + EndLine()
    }

    block(
      fill: bgcolor,
      width: 100%%,
      inset: _cw-body-inset.get(),
      radius: if in-window { 0pt } else { 2pt },
      stroke: if %s { none } else { 0.5pt + _border-colour },
      blocks,
    )
  }
}
]==], style_fill, annotation_setup, frameless)
end

--- Comment above the line rule. Pandoc below looks for it, to add the rule once.
local RAW_LINE_HEADER = '// idiomatic-mode annotation support for raw blocks\n'

--- Show rule for annotation support in idiomatic mode, without its "#".
--- When Skylighting is not available (idiomatic/native Typst highlighting),
--- this rule reads _cw-annotations state and adds circled annotation markers
--- to annotated lines, mirroring what the Skylighting override does.
local RAW_LINE_RULE = [==[
show raw.line: it => {
  context {
    let annot-data = _cw-annotations.get()
    if annot-data == none {
      it
    } else {
      let annot-num = annot-data.annotations.at(str(it.number), default: none)
      if annot-num == none {
        it
      } else {
        let first-line = calc.min(
          ..annot-data.annotations.pairs()
            .filter(p => p.at(1) == annot-num)
            .map(p => int(p.at(0)))
        )
        _cw-annotated-line(it, annot-data, annot-num, first: it.number == first-line)
      }
    }
  }
}
]==]

--- Shape of the box that holds inline code, after its fill.
local _inline_box_style = 'inset: (x: 3pt, y: 0pt), outset: (y: 3pt), '
    .. 'radius: 2pt, stroke: none)['

--- Typst box for inline code that Skylighting highlights, when a filter cannot
--- read the style. The box takes the background of the style, because the text
--- takes its colours from the style too. Without a background, or with the
--- colour of the page, the box takes a colour mixed from the page.
--- Reason: Quarto 2 gives the github style a white background, Quarto 1 none.
local INLINE_CODE_BOX = [==[
#let _cw-inline-code(body) = context {
  let bg = _cw-page-bg()
  let style-fill = _cw-style-fill()
  let fill = if style-fill not in (none, rgb(bg)) { style-fill } else { color.mix((_cw-fg(bg), 10%), (bg, 90%)) }
  box(fill: fill, ]==] .. _inline_box_style .. '#body]\n}\n'

--- Build the Typst code that draws the annotation markers and, when a filter
--- cannot read the highlight method, the box of inline code.
--- The writer highlights with Skylighting when the highlight method is a style,
--- and leaves the code to Typst when it is a name such as "idiomatic". When a
--- filter cannot read the method, the code covers both cases:
--- - The override reads the background from the Skylighting function that it
---   replaces, and has none when that function returns no plain block. The
---   body of a Typst function is not evaluated until the call, so a document
---   without that function still compiles.
--- - The line rule applies in raw blocks only. Skylighting writes each token as
---   inline raw text, and each one is a raw line with the number 1.
--- @return string Typst definitions
local function build_annotation_support()
  local hm = PANDOC_WRITER_OPTIONS and PANDOC_WRITER_OPTIONS.highlight_method
  if hm == nil then
    return '#let _cw-style-fill() = Skylighting(()).at("fill", default: none)\n'
      .. INLINE_CODE_BOX
      .. build_skylighting_override('_cw-style-fill()', 'in-window',
        '\n    if annot-data != none { annot-data.bg-colour = _cw-style-fill() }')
      .. RAW_LINE_HEADER .. '#show raw.where(block: true): code => {\n' .. RAW_LINE_RULE .. 'code\n}\n'
  end

  if type(hm) == 'string' then
    return RAW_LINE_HEADER .. '#' .. RAW_LINE_RULE
  end
  local bg = hm['background-color']
  if type(bg) == 'string' then
    return build_skylighting_override(string.format('rgb("%s")', bg), 'in-window', '')
  end
  -- A style without a background has a null value here, and not nil. Quarto
  -- draws no frame around such a block, so the override draws none either.
  return build_skylighting_override('none', 'in-window or bgcolor == none', '')
end

--- Check whether the metadata leaves the highlighting to Typst or turns it off.
--- Skylighting writes no function in such a document.
--- @param meta pandoc.Meta
--- @return boolean
local function has_native_highlighting(meta)
  local method = meta['syntax-highlighting'] or meta['highlight-style']
  local name = method and pandoc.utils.stringify(method)
  return name == 'idiomatic' or name == 'none'
end

--- Process inline Code for Typst format.
--- Puts the Code element in a box that carries the theme background colour.
--- The element itself stays in the document, so Pandoc highlights it and
--- writes the token definitions for it.
--- @param el pandoc.Code Inline code element
--- @param is_native boolean Whether the metadata asks for native highlighting
--- @return pandoc.Inlines The boxed code
local function process_typst_inline(el, is_native)
  local hm = PANDOC_WRITER_OPTIONS and PANDOC_WRITER_OPTIONS.highlight_method
  local bg = hm and hm['background-color']
  local opening, closing

  if hm == nil and not is_native then
    opening = '#_cw-inline-code['
    closing = ']'
  elseif type(bg) == 'string' then
    opening = string.format('#box(fill: rgb("%s"), ', bg) .. _inline_box_style
    closing = ']'
  else
    opening = '#context { let _bg = _cw-page-bg(); let _f = _cw-fg(_bg); '
      .. 'box(fill: color.mix((_f, 10%), (_bg, 90%)), ' .. _inline_box_style
    closing = '] }'
  end

  return pandoc.Inlines({
    pandoc.RawInline('typst', opening),
    el,
    pandoc.RawInline('typst', closing),
  })
end

--- Inject Skylighting override at the start of the document.
--- Always injected when code-window is enabled to support annotation markers.
function Pandoc(doc)
  if not quarto.doc.is_format('typst') then
    return doc
  end

  -- Guard: skip if override or annotation rule already injected.
  for _, blk in ipairs(doc.blocks) do
    if blk.t == 'RawBlock' and blk.format == 'typst'
        and (blk.text:find('// skylighting-typst-fix override', 1, true)
          or blk.text:find('// idiomatic-mode annotation support', 1, true)) then
      return doc
    end
  end

  local rule = build_annotation_support()

  -- Insert after the code-window function definitions so the override/rule can
  -- reference _cw-annotations and the _cw-annotated-line helper.
  local insert_pos = 1
  for idx, blk in ipairs(doc.blocks) do
    if blk.t == 'RawBlock' and blk.format == 'typst'
        and blk.text:find('_cw%-annotations') then
      insert_pos = idx + 1
      break
    end
  end
  table.insert(doc.blocks, insert_pos, pandoc.RawBlock('typst', rule))
  return doc
end

--- Walk the document tree and box inline Code with background styling.
--- The extension contributes the pass once, so it sees each Code element
--- once and boxes it once, theorem titles included. Metadata such as the
--- document title is left alone: the template writes it before the
--- definitions the box relies on.
local function process_inline_code(doc)
  if not quarto.doc.is_format('typst') or not _inline_code_background then
    return doc
  end
  local is_native = has_native_highlighting(doc.meta)
  doc.blocks = doc.blocks:walk({
    Code = function(el) return process_typst_inline(el, is_native) end,
  })
  return doc
end

return {
  configure = configure,
  filters = {
    { Pandoc = Pandoc },
    { Pandoc = process_inline_code },
  },
}
