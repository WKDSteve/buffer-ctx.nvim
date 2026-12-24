-- TESTS/format_indent_width_spec.lua -- `:Format indent 0` is refused; it took away every indentation.

return function(H)
  require("buffer_ctx.format").setup({ command = "FormatIndent" })
  local buf = H.scratch(nil)
  for _, arg in ipairs({ "0 --spaces", "0 --tabs", "1.5 --spaces" }) do
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a", "    b" })
    pcall(vim.cmd, "FormatIndent indent " .. arg) -- an error notification raises when headless
    H.eq(vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1], "    b", arg)
  end
end
