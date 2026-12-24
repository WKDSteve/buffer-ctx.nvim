-- TESTS/insert_multiline_spec.lua -- text with line breaks (an environment variable, a snippet entry) is inserted as lines.

return function(H)
  local cursor = require("buffer_ctx.util.cursor")
  local buf = H.scratch(nil)
  local function text()
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "|")
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "[]" })
  vim.api.nvim_win_set_cursor(0, { 1, 1 })
  H.ok(pcall(cursor.insert_text, "a\nbc"), "insert_text")
  H.eq(text(), "[a|bc]", "insert_text splits")
  H.eq(table.concat(vim.api.nvim_win_get_cursor(0), ","), "2,2", "the cursor is behind the text")

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "end" })
  H.ok(pcall(cursor.insert_lines, { "a", "b\nc" }), "insert_lines")
  H.eq(text(), "a|b|c|end", "insert_lines splits")
  H.eq(vim.api.nvim_win_get_cursor(0)[1], 4, "the cursor stays on its line")
end
