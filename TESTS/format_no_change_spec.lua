-- TESTS/format_no_change_spec.lua -- a :Format command with nothing to do leaves the buffer unmodified and its marked
-- lines marked.

return function(H)
  require("buffer_ctx.format").setup({ command = "FormatNoChange" })
  local mark = require("buffer_ctx.mark")
  for _, cmd in ipairs({
    "trim",
    "sort",
    "unique",
    "case lower",
    "indent 2 --spaces",
    "textwidth 80",
  }) do
    local buf = H.scratch(nil)
    vim.bo[buf].buftype = ""
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a", "", "b" })
    if cmd == "sort" then
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "", "a", "b" })
    end
    mark.toggle(2, buf)
    vim.bo[buf].modified = false
    vim.cmd("FormatNoChange " .. cmd)
    H.eq(vim.bo[buf].modified, false, cmd .. ": not modified")
    H.eq(#vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, {}), 1, cmd .. ": the mark is there")
    vim.api.nvim_buf_delete(buf, { force = true })
  end
end
