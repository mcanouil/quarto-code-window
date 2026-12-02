# Code Window Extension for Quarto

`code-window` is an extension for Quarto that frames code blocks as application windows: a title bar with the filename, traffic lights or title-bar buttons, and optional folding.

## Installation

```bash
quarto add mcanouil/quarto-code-window@1.11.0
```

This will install the extension under the `_extensions` subdirectory.
If you're using version control, you will want to check in this directory.

## Turning the filter off

Set `enabled: false` under `extensions: code-window:` to turn the filter off.
Put it in `_quarto.yml` to turn it off for a project, or in the front matter of one page to turn it off for that page.
The page then renders as it would without the extension.

```yaml
extensions:
  code-window:
    enabled: false
```

## Documentation

The full documentation lives at <https://m.canouil.dev/quarto-code-window/>: every option and per-block attribute, the three window styles, the folding, and the Typst hot-fixes.

[`example.qmd`](example.qmd) is a short, standalone starting point you can copy.

## Licence

[MIT](https://github.com/mcanouil/quarto-code-window?tab=MIT-1-ov-file#readme).
