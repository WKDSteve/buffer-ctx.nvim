# Format

The `:Format` command tree — buffer and visual-selection formatting
operations. Independent of `:Insert`/`:Copy`: nothing here reads context
about the buffer's identity, only its text. Registered as its own
top-level command via `lib.nvim.bindings.usercmd.composer`, and can be disabled
entirely with `opts.format = false`.

## Column alignment

Aligns a char- or blockwise visual selection to a target column, padding
with a chosen fill character (space by default). A charwise selection must be
exactly one character; a blockwise one moves the character at the block's
left column on every selected line. Deliberately refuses a
linewise selection: column alignment is about columns, and a linewise
selection's marks run from column 0 to `MAXCOL`, which carries no usable
geometry to align against.

- **Module:** `format/column_align.lua`
- **Usercmds:** `:Format column <N> [fill]` (visual: charwise/blockwise only)

## Markdown table formatting

Formats the Markdown table(s) at the cursor, in the buffer, under the cwd or in
a file (`scope=`): column widths, header and cell alignment
(`header=`/`cell=` for left/center/right), and `skip=` for columns (by number
or header name) that stay left-aligned. A command range is ignored.

- **Module:** `format/table_fmt.lua`
- **Usercmds:** `:Format table [ALIGN] [header=] [cell=] [skip=] [scope=]`

## Text width reflow

Sets `textwidth` to a given number (or `max`, the current window width)
and reflows the buffer (or a given range) to it in one step, instead of setting the option
and running the reflow separately.

- **Module:** `format/text_width.lua`
- **Usercmds:** `:Format textwidth <N|max>`

## Line filtering

Keeps or removes lines containing one or more plain substrings, with a
`--remove`/`-r` flag to invert from "keep matching" to "drop matching".
Reports the before/after line count so a filter's effect is visible
immediately.

- **Module:** `format/filter_lines.lua`
- **Usercmds:** `:Format filter [--remove] <pattern> ...`

## Line enumeration

Numbers the tokens in a visual selection using a chosen style (decimal,
alpha, ALPHA, roman, ROMAN), separator, start value, and inline-vs-own-line
placement.

- **Module:** `format/enum_lines.lua`
- **Usercmds:** `:Format enum [STYLE] [sep=] [start=] [inline=true|false]`
  (visual)

## Blank-line squeeze

Collapses runs of consecutive blank lines down to at most one, either
across the whole buffer or within a given range (`:'<,'>Format squeeze`
or `:L1,L2Format squeeze`).

- **Module:** `format/blank_lines.lua`
- **Usercmds:** `:Format squeeze` (range-aware)

## Line utilities

Seven small, argument-light operations (whole buffer or a range) grouped together
because each does exactly one thing to every line in the buffer: `trim`
(strip trailing whitespace), `sort` (with `-r` reverse, `-i`
case-insensitive, `-n` numeric-aware flags), `unique` (drop duplicate
lines, `-i` for case-insensitive comparison), `case` (`upper`/`lower`/
`title`/`sentence`), `indent` (normalize to spaces or tabs at a given
width), `clear` (empty the buffer), and `cite` (remove `[cite: N]` markers).

- **Module:** `format/misc.lua`
- **Usercmds:** `:Format trim`, `:Format sort [-r] [-i] [-n]`,
  `:Format unique [-i]`, `:Format case <mode>`,
  `:Format indent [--spaces|--tabs] [N]`, `:Format clear`, `:Format cite`

`case`'s `sentence` mode is implemented locally rather than delegating to
lib.nvim's case transform, since lib.nvim's own `sentence` mode only
capitalizes the very first letter of the text — this module's version
handles several sentence boundaries (`[.!?]` followed by whitespace) within a
line, and capitalizes the start of every line.
