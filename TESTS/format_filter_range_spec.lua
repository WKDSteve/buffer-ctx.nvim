-- TESTS/format_filter_range_spec.lua -- `:1,2Format filter` is refused; it deleted lines outside the range.

return function(H)
  require("buffer_ctx.format").setup({ command = "FormatFilter" })
  local buf = H.scratch(nil)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a", "b", "c" })
  pcall(vim.cmd, "1,2FormatFilter filter a") -- an error notification raises when headless
  H.eq(vim.api.nvim_buf_line_count(buf), 3, "with a range nothing is deleted")
  vim.cmd("FormatFilter filter a")
  H.eq(vim.api.nvim_buf_line_count(buf), 1, "without one it filters")
end
