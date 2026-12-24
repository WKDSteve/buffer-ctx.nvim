---@module 'buffer_ctx.format.text_width'
--- Reflow (word-wrap) text in a buffer or a line range.
---
--- Exports:
---   M.reflow_buffer(bufnr, width)                    – reflow entire buffer
---   M.reflow_range(bufnr, start_line, end_line, width) – reflow a line range

local M = {}

---@internal
---@param words string[]
---@param width integer
---@param first_prefix string|nil
---@param cont_prefix string|nil
---@return string[]
local function wrap_words(words, width, first_prefix, cont_prefix)
  local out = {}
  local prefix = first_prefix or ""
  local cur = nil ---@type string|nil -- the line being filled, nil before its first word
  for _, w in ipairs(words) do
    if cur and vim.fn.strdisplaywidth(cur .. " " .. w) <= width then
      cur = cur .. " " .. w
    else
      if cur then
        out[#out + 1] = cur
        prefix = cont_prefix or ""
      end
      cur = prefix .. w -- a word that is too long stands alone, behind its prefix
    end
  end
  if cur then
    out[#out + 1] = cur
  end
  return out
end

---@internal
---@param par_lines string[]
---@return string[]
local function paragraph_to_words(par_lines)
  local words = {}
  for _, ln in ipairs(par_lines) do
    for w in ln:gmatch("%S+") do
      table.insert(words, w)
    end
  end
  return words
end

---@internal
---@param first_line string|nil
---@return string first_prefix, string cont_prefix
local function detect_prefixes(first_line)
  if not first_line then
    return "", ""
  end
  local indent = first_line:match("^(%s*)") or ""
  local bullet = first_line:match("^%s*([%-%*%+]%s)") or first_line:match("^%s*(%d+[%.)]%s)")
  if bullet then
    local leader = indent .. bullet
    return leader, string.rep(" ", #leader)
  end
  return indent, indent
end

---@internal
---@param line string
---@return boolean
local function is_bullet(line)
  return line:match("^%s*[%-%*%+]%s") ~= nil
end

---@internal
---@param lines string[]
---@param width integer
---@return string[]
local function reflow_lines_region(lines, width)
  local out = {}
  local paragraph = {}
  local para_first

  local function flush()
    if #paragraph == 0 then
      return
    end
    local fp, cp = detect_prefixes(para_first)
    local stripped = {}
    for idx, l in ipairs(paragraph) do
      if idx == 1 and fp ~= "" then
        -- The first line's leading marker (indent + bullet, if any) is
        -- already carried as `fp` and re-added by wrap_words, so it must be
        -- cut off here rather than just the whitespace, or it gets emitted
        -- twice: once as `fp`, once as an ordinary token.
        table.insert(stripped, l:sub(#fp + 1))
      else
        table.insert(stripped, (l:gsub("^%s*", "", 1)))
      end
    end
    local words = paragraph_to_words(stripped)
    if #words == 0 then
      table.insert(out, "")
    else
      vim.list_extend(out, wrap_words(words, width, fp, cp))
    end
    paragraph = {}
    para_first = nil
  end

  local i = 1
  while i <= #lines do
    local ln = lines[i]
    if ln:match("^%s*$") then
      if #paragraph > 0 then
        flush()
      end
      local j = i
      while j <= #lines and lines[j]:match("^%s*$") do
        table.insert(out, "")
        j = j + 1
      end
      i = j
    else
      -- As in Markdown, a number starts a list within a paragraph only with 1: `in` / `1984. He` is prose.
      local number = ln:match("^%s*(%d+)[%.%)]%s")
      local in_list = para_first and (is_bullet(para_first) or para_first:match("^%s*%d+[%.%)]%s"))
      if #paragraph > 0 and (is_bullet(ln) or (number and (in_list or number == "1"))) then
        flush() -- the next list item
      end
      if #paragraph == 0 then
        para_first = ln
      end
      table.insert(paragraph, ln)
      i = i + 1
    end
  end
  if #paragraph > 0 then
    flush()
  end
  return out
end

---Reflow the whole buffer to `width`.
---@param bufnr integer|nil
---@param width integer
---@return boolean ok, string|nil err
function M.reflow_buffer(bufnr, width)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return false, "invalid buffer"
  end
  width = tonumber(width) or 0
  if width <= 0 then
    return false, "width must be a positive integer"
  end
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local new_lines = reflow_lines_region(lines, width)
  if not vim.deep_equal(lines, new_lines) then
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, new_lines)
  end
  return true, nil
end

---Reflow only the range [start_line, end_line] (1-based, inclusive).
---@param bufnr      integer|nil
---@param start_line integer
---@param end_line   integer
---@param width      integer
---@return boolean ok, string|nil err
function M.reflow_range(bufnr, start_line, end_line, width)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return false, "invalid buffer"
  end
  start_line = tonumber(start_line) or 1
  end_line = tonumber(end_line) or start_line
  width = tonumber(width) or 0
  if width <= 0 then
    return false, "width must be a positive integer"
  end
  if start_line < 1 or end_line < start_line then
    return false, "invalid range"
  end
  local region = vim.api.nvim_buf_get_lines(bufnr, start_line - 1, end_line, false)
  local new_region = reflow_lines_region(region, width)
  if not vim.deep_equal(region, new_region) then
    vim.api.nvim_buf_set_lines(bufnr, start_line - 1, end_line, false, new_region)
  end
  return true, nil
end

return M
