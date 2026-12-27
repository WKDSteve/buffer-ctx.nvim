---@module 'buffer_ctx.util.cursor'
--- Cursor-relative buffer insertion: inline text or whole lines.
---@see buffer_ctx.util.clip for the clipboard sink counterpart

local hold = require("lib.nvim.buffer.hold")
local notify = require("buffer_ctx.util.notify")

local M = {}
local api = vim.api

---@class BufferCtx.Place
---@field win integer
---@field buf integer
---@field release fun(): integer[]|nil

---The cursor as it is now, for an insert that waits for an answer (`insert_lines_at`).
---@return BufferCtx.Place
function M.here()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local cursor = api.nvim_win_get_cursor(win)
  return { win = win, buf = buf, release = hold(buf, { cursor[1] - 1, cursor[2] }) }
end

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

---Insert text inline at `place`, whatever the cursor did since. The cursor goes behind
---the text only if it is still at that place. When the place is gone or the buffer is
---not modifiable, nothing is inserted: the text goes to the unnamed register and a
---message says so.
---@param place BufferCtx.Place
---@param text string
---@return boolean inserted
function M.insert_text_at(place, text)
  local at = place.release()
  if type(text) ~= "string" or text == "" then
    return false
  end
  local parts = vim.split(text, "\n", { plain = true })
  local shown = api.nvim_win_is_valid(place.win) and api.nvim_win_get_buf(place.win) == place.buf
  local cursor = shown and api.nvim_win_get_cursor(place.win)
  local follow = at and cursor and cursor[1] == at[1] + 1 and cursor[2] == at[2]
  if not at or not pcall(api.nvim_buf_set_text, place.buf, at[1], at[2], at[1], at[2], parts) then
    vim.fn.setreg('"', text)
    notify.warn(
      (at and "the buffer is not modifiable" or "the place it was asked for is gone")
        .. ", nothing inserted: the text is in the unnamed register"
    )
    return false
  end
  if follow then
    local col = #parts > 1 and #parts[#parts] or at[2] + #text
    api.nvim_win_set_cursor(place.win, { at[1] + #parts, col })
  end
  return true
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

---Insert lines before the row of `place`, whatever window is current by now; the
---focus stays. When the place is gone or the buffer is not modifiable, nothing is
---inserted: the lines go to the unnamed register and a message says so.
---@param place BufferCtx.Place
---@param lines string[]
---@return boolean inserted
function M.insert_lines_at(place, lines)
  local at = place.release()
  if not lines or #lines == 0 then
    return false
  end
  lines = vim.split(table.concat(lines, "\n"), "\n", { plain = true })
  if not at or not pcall(api.nvim_buf_set_lines, place.buf, at[1], at[1], false, lines) then
    vim.fn.setreg('"', lines, "l")
    notify.warn(
      (at and "the buffer is not modifiable" or "the place it was asked for is gone")
        .. ", nothing inserted: the text is in the unnamed register"
    )
    return false
  end
  if api.nvim_win_is_valid(place.win) and api.nvim_win_get_buf(place.win) == place.buf then
    api.nvim_win_set_cursor(place.win, { at[1] + #lines + 1, 0 })
  end
  return true
end

return M
