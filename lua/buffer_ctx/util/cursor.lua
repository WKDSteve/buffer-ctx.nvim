---@module 'buffer_ctx.util.cursor'
--- Cursor-relative buffer insertion: inline text or whole lines.
---@see buffer_ctx.util.clip for the clipboard sink counterpart

local M = {}
local api = vim.api

---Insert text at cursor position (inline within the current line).
---With `opts.link` the text is a Markdown link and the cursor goes where the
---link still needs typing (its empty title, else its path) in insert mode --
---`lib.nvim.markdown.link_cursor`, tuned by its `setup()` -- instead of behind
---the text. Without lib.nvim's helper (or without a link in the text) the cursor
---ends up behind the text as before.
---@param text string
---@param opts? { link?: boolean }
function M.insert_text(text, opts)
  if type(text) ~= "string" or text == "" then
    return
  end
  local win = api.nvim_get_current_win()
  if not api.nvim_win_is_valid(win) then
    return
  end
  local cursor = api.nvim_win_get_cursor(win)
  local row, col = cursor[1], cursor[2]
  local line = api.nvim_get_current_line()
  col = math.min(col, #line)
  local parts = vim.split(text, "\n", { plain = true })
  api.nvim_buf_set_text(0, row - 1, col, row - 1, col, parts)
  if #parts > 1 then
    api.nvim_win_set_cursor(win, { row + #parts - 1, #parts[#parts] })
    return
  end
  if opts and opts.link then
    local ok, link_cursor = pcall(require, "lib.nvim.markdown.link_cursor")
    if ok and link_cursor.place(win, row - 1, col, text) then
      return
    end
  end
  api.nvim_win_set_cursor(win, { row, col + #text })
end

---Insert lines before the current cursor row
---@param lines string[]
function M.insert_lines(lines)
  if not lines or #lines == 0 then
    return
  end
  local win = api.nvim_get_current_win()
  if not api.nvim_win_is_valid(win) then
    return
  end
  local row = api.nvim_win_get_cursor(win)[1] - 1
  local bufnr = api.nvim_get_current_buf()
  if not api.nvim_buf_is_valid(bufnr) then
    return
  end
  lines = vim.split(table.concat(lines, "\n"), "\n", { plain = true }) -- an entry may hold several lines
  api.nvim_buf_set_lines(bufnr, row, row, false, lines)
  api.nvim_win_set_cursor(win, { row + #lines + 1, 0 })
end

return M
