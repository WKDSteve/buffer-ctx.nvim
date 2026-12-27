-- TESTS/format_unknown_flag_spec.lua -- a mistyped option of sort, unique or indent is reported and the buffer stays
-- as it is; it used to be ignored and the lines were rewritten without it.

return function(H)
  require("buffer_ctx.format").setup({})
  local notify = require("buffer_ctx.util.notify")
  local original, errors = notify.error, {}
  notify.error = function(message)
    errors[#errors + 1] = message
  end

  local lines = { "  b", "a", "A", "a" }
  local ok, err = pcall(function()
    for _, command in ipairs({
      "Format sort -u",
      "Format sort -r --numerc",
      "Format unique --ignorecase",
      "Format indent --space 2",
    }) do
      H.scratch(nil)
      vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
      errors = {}
      vim.cmd(command)
      H.eq(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "|"), "  b|a|A|a", command)
      H.match(errors[1] or "", "unknown argument", command .. ": says so")
    end
  end)

  notify.error = original
  if not ok then
    error(err, 0)
  end
end
