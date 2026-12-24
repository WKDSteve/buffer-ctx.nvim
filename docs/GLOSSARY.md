# Glossary

The words this repository uses, explained as far as they matter here. It is not
a manual: each entry says what the term means in buffer-ctx.nvim and where to
read more. How to use the commands is in [commands.md](commands.md).

- [Terms of this plugin](#terms-of-this-plugin)
- [Formats and standards](#formats-and-standards)
- [Neovim](#neovim)
- [Tools and libraries](#tools-and-libraries)

## Terms of this plugin

| Term | Meaning here | More |
| --- | --- | --- |
| **`:Insert` / `:Copy`** | The same subcommands with two destinations: `:Insert` writes the text at the cursor, `:Copy` puts it on the system clipboard. | [commands.md](commands.md#commands) |
| **Mode, format, depth** | The arguments of `filepath`: what the path is relative to (`cwd`, `abs`, `nvim`, `repos`, `env`), how it is written (`unix`, `lua`, `win`, `system`) and how many trailing segments are kept. | [commands.md](commands.md#filepath-mode-format-depth) |
| **Module path** | The part of the buffer's path below `/lua/`, written as `require(...)`, a `---@module` line and so on. | [commands.md](commands.md#module-style) |
| **Location** | Path plus line, or line range, of the cursor. | [commands.md](commands.md#location-mode-range) |
| **Remote permalink** | `location remote`: a link to the line on GitHub, GitLab or Codeberg that names the commit, so it does not move with the branch. | [commands.md](commands.md#location-mode-range) |
| **Boilerplate** | A built-in multi-line code template such as `lua-module` or `html-table`. | [commands.md](commands.md#boilerplate-template-name) |
| **Snippet** | An entry from your own VSCode-format files (`snippets.paths`). Placeholders are flattened to plain text, without tabstops. | [commands.md](commands.md#snippet-name) |
| **Mark** | A sign on a line, to collect lines and yank them together. Marks end with the buffer. | [MARK.md](FEATURES/MARK.md) |
| **Category** | A named kind of mark with its own sign (`mark.categories`); `yank` and `clear` can be limited to one. | [MARK.md](FEATURES/MARK.md#categories) |
| **Cross-plugin shim** | A subcommand that hands over to a sister plugin if it is installed: `mdlink` to markdown.nvim, `imagepaste` to images.nvim. | [CROSS_PLUGIN.md](FEATURES/CROSS_PLUGIN.md) |

## Formats and standards

| Term | Meaning here | More |
| --- | --- | --- |
| **LuaCATS annotation** | The `---@class`, `---@param` and similar comment lines that `:Insert annotation` writes. | [LuaCATS](https://luals.github.io/wiki/annotations/) |
| **VSCode snippet format** | The JSON shape the `snippet` subcommand reads: `prefix`, `body`, `description` under a name. | [VS Code](https://code.visualstudio.com/docs/editing/userdefinedsnippets) |

## Neovim

| Term | Meaning here | More |
| --- | --- | --- |
| **Extmark** | A position Neovim moves along with the text. Marks hang on extmarks, so they stay with their line when lines are inserted or deleted above. | [MARK.md](FEATURES/MARK.md#why-marks-are-anchored-by-extmark-id-not-line-number) |
| **Charwise, blockwise, linewise** | The three kinds of Visual selection; `:Format column` refuses a linewise one. | [`:help visual-mode`](https://neovim.io/doc/user/visual/#visual-mode) |
| **Health check** | `:checkhealth buffer_ctx`: dependencies and the state of format, mark and reveal. | [health.md](health.md) |

## Tools and libraries

| Term | Meaning here | More |
| --- | --- | --- |
| **lib.nvim** | Shared base of the plugins of this family: command layer, notifications, file writes, progress. | [lib.nvim](https://github.com/WKDSteve/lib.nvim) |
| **ui.nvim** | Its `ui.kit` draws the snippet and template pickers, the input forms and prompts, and the question before formatting a folder's tables. | [ui.nvim](https://github.com/WKDSteve/ui.nvim) |
| **testing.nvim** | Test runner of this family; runs the specs headless. | [testing.nvim](https://github.com/WKDSteve/testing.nvim) |
