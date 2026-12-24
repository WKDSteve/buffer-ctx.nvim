-- TESTS/format_case_umlaut_spec.lua -- case changes and `unique -i` treat umlauts as letters.

return function(H)
  require("buffer_ctx.format").setup({ command = "FormatCase" })
  ---@param cmd string
  ---@param lines string[]
  ---@return string
  local function run(cmd, lines)
    local buf = H.scratch(nil)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.cmd("FormatCase " .. cmd)
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "/")
  end
  local text = "grün ÜBER don't. ähnlich 3.5 x"
  H.eq(run("case upper", { text }), "GRÜN ÜBER DON'T. ÄHNLICH 3.5 X", "upper")
  H.eq(run("case lower", { text }), "grün über don't. ähnlich 3.5 x", "lower")
  H.eq(run("case title", { text }), "Grün Über Don't. Ähnlich 3.5 X", "title")
  H.eq(
    run("case title", { "„wort“ a→b x–y o'neil a1b" }),
    "„Wort“ A→B X–Y O'neil A1b",
    "title: marks"
  )
  H.eq(
    run("case title", { "don’t ‘it’ x" }),
    "Don’t ‘It’ X",
    "title: typographic apostrophe"
  )
  H.eq(run("case sentence", { text }), "Grün über don't. Ähnlich 3.5 x", "sentence")
  H.eq(
    run("case sentence", { "a!  b? c", " d" }),
    "A!  B? C/ d",
    "sentence: several, and an indented line"
  )
  H.eq(run("unique -i", { "Ähre", "ähre", "b" }), "Ähre/b", "unique")
end
