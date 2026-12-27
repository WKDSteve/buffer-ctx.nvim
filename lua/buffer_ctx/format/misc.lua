---@module 'buffer_ctx.format.misc'
--- Lightweight buffer-level formatting operations. Each operates on the
--- whole buffer by default, or only the given command range when one is
--- supplied (":10,20Format sort" sorts lines 10-20, not the whole buffer).
---
--- Registers: trim, sort, unique, case, indent, clear, cite.

local api = vim.api

local notify = require("buffer_ctx.util.notify")

local M = {}

---Write lines back only when they differ: an equal write still marks the buffer as changed, adds an undo step and
---takes the marks and signs of every line with it.
---@param bufnr integer
---@param s integer
---@param e integer
---@param old string[]
---@param new string[]
local function write_changed(bufnr, s, e, old, new)
  if not vim.deep_equal(old, new) then
    api.nvim_buf_set_lines(bufnr, s - 1, e, false, new)
  end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Implementations
-- ─────────────────────────────────────────────────────────────────────────────

---@internal
---@param bufnr integer
---@param s integer  1-based, inclusive
---@param e integer  1-based, inclusive
---@return integer modified
local function trim_whitespace(bufnr, s, e)
  local lines = api.nvim_buf_get_lines(bufnr, s - 1, e, false)
  local new_lines, modified = {}, 0
  for _, line in ipairs(lines) do
    local trimmed = line:gsub("%s+$", "")
    new_lines[#new_lines + 1] = trimmed
    if trimmed ~= line then
      modified = modified + 1
    end
  end
  write_changed(bufnr, s, e, lines, new_lines)
  return modified
end

---@internal
---@param lines string[]
---@param reverse boolean
---@param ignore_case boolean
---@param numeric boolean
---@return string[]
local function sort_lines(lines, reverse, ignore_case, numeric)
  ---@type { line: string, key: string, num: number|nil, at: integer }[]
  local rows = {}
  for i, line in ipairs(lines) do
    local key = ignore_case and vim.fn.tolower(line) or line
    rows[i] = {
      line = line,
      key = key,
      num = numeric and tonumber(line:match("^%s*([+-]?%d+%.?%d*)")) or nil,
      at = i,
    }
  end
  -- One order for all pairs, or `table.sort` gives up ("invalid order function"): lines with a number come first, and
  -- lines that count as equal keep the order they had.
  table.sort(rows, function(a, b)
    if (a.num == nil) ~= (b.num == nil) then
      return (a.num ~= nil) ~= reverse
    end
    local va, vb = a.num or a.key, b.num or b.key
    if va == vb then
      return a.at < b.at
    end
    if reverse then
      return va > vb
    end
    return va < vb
  end)
  local sorted = {}
  for i, row in ipairs(rows) do
    sorted[i] = row.line
  end
  return sorted
end

---@internal
---@param lines string[]
---@param ignore_case boolean
---@return string[] uniq, integer removed
local function unique_lines(lines, ignore_case)
  local seen, uniq, removed = {}, {}, 0
  for _, line in ipairs(lines) do
    local key = ignore_case and vim.fn.tolower(line) or line
    if not seen[key] then
      seen[key] = true
      uniq[#uniq + 1] = line
    else
      removed = removed + 1
    end
  end
  return uniq, removed
end

local CITE_PATTERN = "%[cite:%s*%d[%d,%s]*%]"

---Remove the `[cite: N]` markers AI answers carry (also the list form `[cite: 1, 2]`). Only the
---markers go: the whitespace around them is left alone, so `:%s/\[cite: \d\+\]//g` and this
---give the same text for single numbers.
---@param lines string[]
---@return string[] stripped, integer removed  New lines and the number of markers removed
function M.strip_cites(lines)
  local out, removed = {}, 0
  for i, line in ipairs(lines) do
    local stripped, n = line:gsub(CITE_PATTERN, "")
    out[i] = stripped
    removed = removed + n
  end
  return out, removed
end

---Remove the markers from lines `s..e` of `bufnr` in place. Only the matched spans are edited
---(`nvim_buf_set_text`), never whole lines: replacing lines would drop every extmark in the range
---(the `:Mark` signs, diagnostics, ...) even on lines that hold no marker.
---@param bufnr integer
---@param s integer  1-based, inclusive
---@param e integer  1-based, inclusive
---@return integer removed
function M.strip_cites_in_buffer(bufnr, s, e)
  s = math.max(s, 1)
  e = math.min(e, api.nvim_buf_line_count(bufnr))
  if s > e then
    return 0
  end
  local removed = 0
  -- One fetch for the whole range; a plain find skips the lines without a marker cheaply.
  local lines = api.nvim_buf_get_lines(bufnr, s - 1, e, false)
  for i, line in ipairs(lines) do
    if line:find("[cite:", 1, true) then
      local row = s - 2 + i
      local spans, init = {}, 1
      while true do
        local from, to = line:find(CITE_PATTERN, init)
        if not from then
          break
        end
        spans[#spans + 1] = { from - 1, to } -- 0-based start, exclusive end (byte columns)
        init = to + 1
      end
      -- Last span first, so the columns of the earlier ones stay valid.
      for j = #spans, 1, -1 do
        api.nvim_buf_set_text(bufnr, row, spans[j][1], row, spans[j][2], {})
      end
      removed = removed + #spans
    end
  end
  return removed
end

---@internal
---@param text string
---@param mode string
---@return string
local function change_case(text, mode)
  -- the Vim functions, not `string.upper`: those know ASCII letters only and leave "ü" as it is
  local upper, lower = vim.fn.toupper, vim.fn.tolower
  if mode == "upper" then
    return upper(text)
  elseif mode == "lower" then
    return lower(text)
  elseif mode == "sentence" then
    local first = true -- the first character of the line
    local start = true -- the next letter begins a sentence
    local ended = false -- the last character was one that ends a sentence
    return (
      lower(text):gsub("[%z\1-\127\194-\244][\128-\191]*", function(c)
        local was_start = start
        if c:match("^%s") then
          start = ended or (start and not first)
          ended = false
        else
          start = false
          ended = c:match("^[.!?]") ~= nil
        end
        first = false
        return was_start and upper(c) or c
      end)
    )
  elseif mode == "title" then
    local in_word = false
    return (
      text:gsub("[%z\1-\127\194-\244][\128-\191]*", function(c)
        -- a quotation mark, a dash or an arrow of several bytes ends a word, it is no letter
        local letter = #c > 1 and vim.fn.charclass(c) >= 2 or c:match("^%a") ~= nil
        local out = letter and (in_word and lower(c) or upper(c)) or c
        -- the typographic apostrophe, as in "don’t", stays inside a word like the plain one
        in_word = letter or (in_word and (c == "’" or c:match("^[%w_']") ~= nil))
        return out
      end)
    )
  end
  return text
end

---@internal
---@param lines string[]
---@param use_spaces boolean
---@param width integer
---@return string[]
local function fix_indentation(lines, use_spaces, width)
  local fixed = {}
  for _, line in ipairs(lines) do
    if line:match("^%s*$") then
      fixed[#fixed + 1] = ""
    else
      local indent_str = line:match("^%s*") or ""
      local content = line:sub(#indent_str + 1)
      local level = 0
      for ch in indent_str:gmatch(".") do
        if ch == "\t" then
          level = level + 1
        elseif ch == " " then
          level = level + (1 / width)
        end
      end
      level = math.floor(level + 0.5)
      local new_indent = use_spaces and string.rep(" ", level * width) or string.rep("\t", level)
      fixed[#fixed + 1] = new_indent .. content
    end
  end
  return fixed
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Subcommand registration
-- ─────────────────────────────────────────────────────────────────────────────

---A command range must not be silently discarded in favor of the whole
---buffer -- an explicit `:10,20Format sort` selects lines 10-20, not
---everything. Mirrors blank_lines.lua's M.squeeze_buffer range resolution.
---@internal
---@param bufnr integer
---@param ctx { line1: integer, line2: integer }|nil
---@return integer s, integer e  1-based, inclusive
local function resolve_range(bufnr, ctx)
  local s = (ctx and ctx.line1) or 1
  local e = (ctx and ctx.line2) or api.nvim_buf_line_count(bufnr)
  if s > e then
    s, e = e, s
  end
  return s, e
end

---A mistyped option must not silently rewrite the lines without it.
---@internal
---@param name string
---@param args string[]
---@param valid string[]
---@param numbers? boolean  a number is an argument too
---@return boolean refused  true when a message was given
local function refuse_unknown(name, args, valid, numbers)
  local unknown = {}
  for _, arg in ipairs(args) do
    if not (vim.tbl_contains(valid, arg) or (numbers and tonumber(arg))) then
      unknown[#unknown + 1] = arg
    end
  end
  if #unknown == 0 then
    return false
  end
  notify.error(
    string.format(
      "[%s] unknown argument(s): %s (valid: %s)",
      name,
      table.concat(unknown, ", "),
      table.concat(valid, ", ") .. (numbers and ", <width>" or "")
    )
  )
  return true
end

---@param register_fn fun(name: string, def: table): nil
function M.register_subcommands(register_fn)
  register_fn("clear", {
    handler = function(_, ctx)
      local buf = api.nvim_get_current_buf()
      local s, e = resolve_range(buf, ctx)
      api.nvim_buf_set_lines(buf, s - 1, e, false, {})
      if ctx then
        notify.info(string.format("Cleared lines %d-%d", s, e))
      else
        notify.info("Buffer cleared")
      end
    end,
    complete = function()
      return {}
    end,
    nargs = "0",
    range = true,
    desc = "Clear buffer content",
  })

  register_fn("trim", {
    handler = function(_, ctx)
      local buf = api.nvim_get_current_buf()
      local s, e = resolve_range(buf, ctx)
      local count = trim_whitespace(buf, s, e)
      notify.info(string.format("Trimmed trailing whitespace on %d line(s)", count))
    end,
    complete = function()
      return {}
    end,
    nargs = "0",
    range = true,
    desc = "Remove trailing whitespace from buffer",
  })

  register_fn("cite", {
    handler = function(_, ctx)
      local buf = api.nvim_get_current_buf()
      local s, e = resolve_range(buf, ctx)
      local removed = M.strip_cites_in_buffer(buf, s, e)
      notify.info(string.format("Removed %d [cite: N] marker(s)", removed))
    end,
    complete = function()
      return {}
    end,
    nargs = "0",
    range = true,
    desc = "Remove [cite: N] markers (AI answers)",
  })

  register_fn("sort", {
    handler = function(args, ctx)
      local valid = { "-r", "--reverse", "-i", "--ignore-case", "-n", "--numeric" }
      if refuse_unknown("sort", args, valid) then
        return
      end
      local reverse = vim.tbl_contains(args, "-r") or vim.tbl_contains(args, "--reverse")
      local ignore_case = vim.tbl_contains(args, "-i") or vim.tbl_contains(args, "--ignore-case")
      local numeric = vim.tbl_contains(args, "-n") or vim.tbl_contains(args, "--numeric")
      local buf = api.nvim_get_current_buf()
      local s, e = resolve_range(buf, ctx)
      local lines = api.nvim_buf_get_lines(buf, s - 1, e, false)
      write_changed(buf, s, e, lines, sort_lines(lines, reverse, ignore_case, numeric))
      if ctx then
        notify.info(string.format("Sorted lines %d-%d", s, e))
      else
        notify.info("Buffer sorted")
      end
    end,
    complete = function(arg_lead)
      local opts = { "-r", "--reverse", "-i", "--ignore-case", "-n", "--numeric" }
      local out = {}
      for _, opt in ipairs(opts) do
        if vim.startswith(opt, arg_lead) then
          out[#out + 1] = opt
        end
      end
      return out
    end,
    nargs = "*",
    range = true,
    arg_desc = "Option: -r reverse, -i ignore case, -n by leading number",
    desc = "Sort buffer lines: sort [-r] [-i] [-n]",
  })

  register_fn("unique", {
    handler = function(args, ctx)
      if refuse_unknown("unique", args, { "-i", "--ignore-case" }) then
        return
      end
      local ignore_case = vim.tbl_contains(args, "-i") or vim.tbl_contains(args, "--ignore-case")
      local buf = api.nvim_get_current_buf()
      local s, e = resolve_range(buf, ctx)
      local lines = api.nvim_buf_get_lines(buf, s - 1, e, false)
      local uniq, removed = unique_lines(lines, ignore_case)
      write_changed(buf, s, e, lines, uniq)
      notify.info(string.format("Removed %d duplicate line(s)", removed))
    end,
    complete = function(arg_lead)
      if vim.startswith("--ignore-case", arg_lead) then
        return { "--ignore-case" }
      end
      if vim.startswith("-i", arg_lead) then
        return { "-i" }
      end
      return {}
    end,
    nargs = "*",
    range = true,
    arg_desc = "Option -i (--ignore-case): compare lines without case",
    desc = "Remove duplicate buffer lines: unique [-i]",
  })

  register_fn("case", {
    handler = function(args, ctx)
      if #args == 0 then
        notify.error("[case] Usage: case <upper|lower|title|sentence>")
        return
      end
      local mode = args[1]
      local valid_modes = { "upper", "lower", "title", "sentence" }
      if not vim.tbl_contains(valid_modes, mode) then
        notify.error("[case] Invalid mode: " .. mode)
        return
      end
      local buf = api.nvim_get_current_buf()
      local s, e = resolve_range(buf, ctx)
      local lines = api.nvim_buf_get_lines(buf, s - 1, e, false)
      local new_lines = {}
      for _, line in ipairs(lines) do
        new_lines[#new_lines + 1] = change_case(line, mode)
      end
      write_changed(buf, s, e, lines, new_lines)
      notify.info(string.format("Changed to %s case", mode))
    end,
    complete = function()
      return { "upper", "lower", "title", "sentence" }
    end,
    nargs = "1",
    range = true,
    arg_desc = "Case mode: upper, lower, title or sentence",
    desc = "Change case: case <upper|lower|title|sentence>",
  })

  register_fn("indent", {
    handler = function(args, ctx)
      if refuse_unknown("indent", args, { "--spaces", "--tabs" }, true) then
        return
      end
      local use_spaces = vim.bo.expandtab
      local width = vim.bo.shiftwidth > 0 and vim.bo.shiftwidth or vim.bo.tabstop
      if vim.tbl_contains(args, "--spaces") then
        use_spaces = true
      end
      if vim.tbl_contains(args, "--tabs") then
        use_spaces = false
      end
      for _, arg in ipairs(args) do
        local w = tonumber(arg)
        if w then
          if w < 1 or w ~= math.floor(w) then
            notify.error("[indent] Width must be a positive integer")
            return
          end
          width = w
        end
      end
      local buf = api.nvim_get_current_buf()
      local s, e = resolve_range(buf, ctx)
      local lines = api.nvim_buf_get_lines(buf, s - 1, e, false)
      write_changed(buf, s, e, lines, fix_indentation(lines, use_spaces, width))
      notify.info(
        string.format("Fixed indentation (%s, width=%d)", use_spaces and "spaces" or "tabs", width)
      )
    end,
    complete = function(arg_lead)
      local opts = { "--spaces", "--tabs", "2", "4", "8" }
      local out = {}
      for _, opt in ipairs(opts) do
        if vim.startswith(opt, arg_lead) then
          out[#out + 1] = opt
        end
      end
      return out
    end,
    nargs = "*",
    range = true,
    arg_desc = "--spaces, --tabs or an indent width (default: buffer settings)",
    desc = "Fix indentation: indent [--spaces|--tabs] [width]",
  })
end

return M
