-- TESTS/format_sort_order_spec.lua -- `:Format sort -n` with signs, fractions and lines without a number.

return function(H)
  require("buffer_ctx.format").setup({ command = "FormatSort" })
  ---@param cmd string
  ---@param lines string[]
  ---@return string
  local function sorted(cmd, lines)
    local buf = H.scratch(nil)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.cmd("FormatSort sort " .. cmd)
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), " ")
  end
  H.eq(sorted("-n", { "2.5", "2.25", "-5", "-50", "10" }), "-50 -5 2.25 2.5 10", "by value")
  H.eq(sorted("-n", { "9", "!", " 10", "#" }), "9  10 ! #", "lines without a number come behind")
  H.eq(sorted("-n", { "1 b", "1 a", "0" }), "0 1 b 1 a", "the same number keeps the order")
  H.eq(sorted("-r -n", { "1", "x", "3" }), "x 3 1", "reversed")
  H.eq(sorted("-i", { "b", "Ö", "ö", "A" }), "A b Ö ö", "without case, umlauts too")
end
