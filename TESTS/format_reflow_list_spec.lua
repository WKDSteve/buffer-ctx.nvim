-- TESTS/format_reflow_list_spec.lua -- `:Format textwidth` keeps list items apart, a long first word beside its bullet,
-- and counts screen columns, not bytes.

return function(H)
  local text_width = require("buffer_ctx.format.text_width")
  ---@param width integer
  ---@param lines string[]
  ---@return string
  local function reflow(width, lines)
    local buf = H.scratch(nil)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    H.ok(text_width.reflow_buffer(buf, width), "reflow")
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "|")
  end
  H.eq(
    reflow(40, { "- one", "- two", "  more", "", "1. a", "2) b" }),
    "- one|- two more||1. a|2) b",
    "items"
  )
  H.eq(
    reflow(40, { "born in", "1984. He left" }),
    "born in 1984. He left",
    "a year is no list item"
  )
  H.eq(
    reflow(40, { "1. a", "2. b", "items:", "1. c" }),
    "1. a|2. b items:|1. c",
    "numbers in a list"
  )
  H.eq(
    reflow(12, { "- https://example.com/long more words" }),
    "- https://example.com/long|  more words",
    "long word"
  )
  H.eq(
    reflow(15, { "äöü äöü äöü äöü" }),
    "äöü äöü äöü äöü",
    "15 columns fit in 15"
  )
end
