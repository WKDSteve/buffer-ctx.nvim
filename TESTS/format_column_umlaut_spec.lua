-- TESTS/format_column_umlaut_spec.lua -- `:Format column` counts screen columns: umlauts and arrows are one character.

return function(H)
  local align = require("buffer_ctx.format.column_align")
  ---@param lines string[]
  ---@param col integer # byte column of the cursor
  ---@param keys string
  ---@return string
  local function run(lines, col, keys)
    local buf = H.scratch(nil)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, { 1, col })
    vim.cmd("normal! " .. keys .. "\27")
    pcall(align.align_to_column, 8, " ")
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "|")
  end
  H.eq(run({ "ab → c" }, 3, "v"), "ab     → c", "one arrow is one character")
  H.eq(run({ "üb = c" }, 4, "v"), "üb     = c", "behind an umlaut")
  H.eq(run({ "ab = c" }, 3, "vl"), "ab = c", "two characters are refused")
  H.eq(run({ "aaaa = 1", "üüüü = 2" }, 5, "\22j"), "aaaa   = 1|üüüü   = 2", "block")
end
