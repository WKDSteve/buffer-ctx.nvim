---@module 'buffer_ctx.commands'
--- :Insert / :Copy dispatch — resolves a subcommand to an ops/* handler
--- and routes the result into a sink (cursor insert or clipboard copy). Both
--- commands are built via lib.nvim.bindings.usercmd.composer, sharing one route
--- factory (build_routes(sink)) since they dispatch through the exact same
--- DISPATCH table and differ only in where the result goes.
---
--- "mdlink" is a cross-plugin shim (soft dependency on markdown.nvim,
--- see ops/markdown_link.lua) that fits this table like every other entry: a
--- pure text producer, wired under both :Insert and :Copy. "imagepaste" is a
--- *different* kind of cross-plugin shim (soft dependency on images.nvim,
--- see ops/imagepaste.lua) that does NOT go through DISPATCH/sink_text at
--- all -- images.nvim's own paste pipeline always inserts its result at the
--- cursor itself, so it is wired as a route on the :Insert verb only (see
--- build_routes's own docs and M.register below).
---
--- Four single-word compat commands are registered directly (untouched by
--- composer, same pattern as :Mark's :MarkLineToggle/:MarkLinesYank):
---   :CopyFilepathAbsolute   →  :Copy filepath absolute
---   :CopyFilepathRelative   →  :Copy filepath relative
---   :CopyFilepathRepos      →  :Copy filepath repos
---   :CopyFilepathEnv        →  :Copy filepath env
---@see buffer_ctx.format
---@see buffer_ctx.mark
---@see buffer_ctx.ops.markdown_link
---@see buffer_ctx.ops.imagepaste
---@see buffer_ctx.util.cursor
---@see buffer_ctx.util.clip

local composer = require("lib.nvim.bindings.usercmd.composer")
local usercmd = require("lib.nvim.bindings.usercmd")

local M = {}

local notify = require("buffer_ctx.util.notify")
local cursor = require("buffer_ctx.util.cursor")
local clip = require("buffer_ctx.util.clip")
local filepath = require("buffer_ctx.ops.filepath")
local module_op = require("buffer_ctx.ops.module")
local timestamp = require("buffer_ctx.ops.timestamp")
local uuid_op = require("buffer_ctx.ops.uuid")
local annotation = require("buffer_ctx.ops.annotation")
local location = require("buffer_ctx.ops.location")
local env_op = require("buffer_ctx.ops.env")
local boiler = require("buffer_ctx.ops.boilerplate")
local snippet = require("buffer_ctx.ops.snippet")
local git_op = require("buffer_ctx.ops.git")
local bufinfo = require("buffer_ctx.ops.bufinfo")
local markdown_link_op = require("buffer_ctx.ops.markdown_link")
local imagepaste_op = require("buffer_ctx.ops.imagepaste")

---@internal
---Soft dependency, matching util/notify.lua's convention: ui.nvim's ui.kit
---backs the snippet/boilerplate pickers when installed, falls back to plain
---vim.ui.select otherwise -- docs/installation.md documents ui.nvim as
---optional, so the picker prompts must actually degrade rather than error.
---Re-checked on every call (not cached at module load) so tests can swap
---`package.loaded["ui.kit"]` in and out around a single dispatch call.
---@return boolean ok_kit, table|nil kit
local function resolve_kit()
  return pcall(require, "ui.kit")
end

-- The requests still waiting for git, by target (see `later`): a newer one
-- stops the older, whose answer would come late and overwrite the newer.
---@type table<string, { handle?: { stop: fun() }, place?: BufferCtx.Place }>
local inflight = {}

---@internal
--- Drop the pending request of `key`: kill its git, never answer it.
---@param key string
local function cancel(key)
  local prev = inflight[key]
  inflight[key] = nil
  if prev and prev.handle then
    pcall(prev.handle.stop)
  end
  if prev and prev.place then
    prev.place.release()
  end
end

---@internal
--- Say how a copy went; it answers on a later tick (the OS clipboard tool,
--- when one is needed, runs in the background).
---@param ok boolean
---@param err string|nil
---@param preview string
local function report_copy(ok, err, preview)
  if ok then
    notify.info("copied: " .. preview)
  else
    notify.warn(err or "copy failed")
  end
end

---@internal
--- Route a result to the chosen sink
---@param text string
---@param sink BufferCtx.Sink
---@param opts? { link?: boolean, pending?: boolean }  `link`: the text is a Markdown link, put the cursor into it when inserting; `pending`: the answer of a `later` request
local function sink_text(text, sink, opts)
  if sink == "clip" then
    if not (opts and opts.pending) then
      -- A copy asked for now wins over one still waiting for git.
      cancel("clip")
    end
    clip.copy(text, report_copy)
  else
    cursor.insert_text(text, opts)
  end
end

---@internal
---@param lines string[]
---@param sink BufferCtx.Sink
---@param place? BufferCtx.Place  where an insert was asked for, when a prompt was open since
local function sink_lines(lines, sink, place)
  if sink == "clip" then
    cancel("clip")
    clip.copy(table.concat(lines, "\n"), report_copy)
  elseif place then
    cursor.insert_lines_at(place, lines)
  else
    cursor.insert_lines(lines)
  end
end

---@internal
---Generate a boilerplate template and route it to the sink. An interactive one
---asks in a form first.
---@param key string
---@param name string|nil
---@param sink BufferCtx.Sink
---@param place BufferCtx.Place|nil  where to insert it (nil for the clipboard)
local function sink_template(key, name, sink, place)
  local function run()
    boiler.get_async(key, name, function(lines, err, cancelled)
      if lines then
        sink_lines(lines, sink, place)
        return
      end
      if place then
        place.release()
      end
      if not cancelled then
        notify.error(err or "boilerplate failed")
      end
    end)
  end
  -- a template reads the name of the current buffer; a form has to open outside of the call
  if
    place
    and not boiler.is_interactive(key)
    and vim.api.nvim_get_current_buf() ~= place.buf
    and vim.api.nvim_buf_is_loaded(place.buf)
  then
    vim.api.nvim_buf_call(place.buf, run)
  else
    run()
  end
end

---@internal
---Read a config sub-table without hard-failing when config isn't set up yet
---@param key string
---@return table
local function cfg(key)
  local ok, config = pcall(require, "buffer_ctx.config")
  if not ok then
    return {}
  end
  local active = config.get() or {}
  local section = active[key]
  return type(section) == "table" and section or {}
end

---@internal
--- Run a command whose result comes later (git in the background) and route
--- the answer to the sink once it is there. `start(on_done)` starts the
--- request and returns its handle; `on_done(result, err)` is called on the
--- main loop. An insert goes where the cursor was when asked, if that buffer
--- is still the current one, or not at all.
---
--- One pending request per target: every `:Copy` shares the clipboard (a
--- newer copy, also a synchronous one, drops the older pending one, so the
--- clipboard ends with what was asked last); an insert is pending per command
--- and mode (`:Insert git short` and `:Insert git hash` both land, a repeated
--- `:Insert location remote` replaces the older).
---@param label string  names the command (key of an insert, and in messages)
---@param sink BufferCtx.Sink
---@param start fun(on_done: fun(result: string|nil, err: string)): { stop: fun() }
local function later(label, sink, start)
  local key = sink == "clip" and "clip" or label
  cancel(key)
  local place = sink ~= "clip" and cursor.here() or nil
  local token = { place = place }
  inflight[key] = token
  local buf = vim.api.nvim_get_current_buf()
  -- Copies elsewhere (a keymap, :Mark yank) do not pass `cancel`: compare the count instead.
  local copies_at_start = clip.copies()
  local ok, handle = pcall(start, function(result, err)
    if inflight[key] ~= token then
      return
    end
    inflight[key] = nil
    if sink == "clip" and clip.copies() ~= copies_at_start then
      return -- a newer copy came meanwhile: the clipboard keeps it
    end
    -- Whatever throws from here on would vanish in the callback: say it.
    local ok_sink, sink_err = pcall(function()
      if not result then
        notify.error(err)
        if place then
          place.release()
        end
      elseif sink ~= "clip" and vim.api.nvim_get_current_buf() ~= buf then
        notify.warn(label .. ": the buffer changed before git answered, nothing inserted")
        if place then
          place.release()
        end
      elseif place then
        cursor.insert_text_at(place, result)
      else
        sink_text(result, sink, { pending = true })
      end
    end)
    if not ok_sink then
      notify.error(label .. ": " .. tostring(sink_err))
    end
  end)
  if not ok then
    if inflight[key] == token then
      inflight[key] = nil
    end
    if place then
      place.release()
    end
    notify.error(label .. ": " .. tostring(handle))
  elseif inflight[key] == token then
    token.handle = handle
  end
end

---How many commands still wait for git (tests and sheets wait for 0).
---@return integer
function M.pending()
  local n = 0
  for _ in pairs(inflight) do
    n = n + 1
  end
  return n
end

---@internal
--- Refuse words a handler has no use for instead of dropping them.
---@param fargs string[]
---@param max integer
---@return boolean refused
local function refuse_surplus(fargs, max)
  if #fargs <= max then
    return false
  end
  notify.error("unexpected argument(s): " .. table.concat(fargs, ", ", max + 1))
  return true
end

-- How many words an annotation type takes. `join` is the word from which on the rest of the line
-- is one free text (a type such as "string | nil" holds blanks).
---@type table<string, { max?: integer, join?: integer }>
local ANNOTATION_WORDS = {
  module = { max = 0 },
  ["function"] = { max = 0 },
  diagnostic = { max = 1 },
  class = { join = 1 },
  ["return"] = { join = 1 },
  field = { join = 2 },
  param = { join = 2 },
  alias = { join = 2 },
}

-- Dispatch table: subcmd → function(fargs, sink, ctx)
-- ctx carries the command range ({ line1, line2 }) when one was given.
local DISPATCH = {
  filepath = function(fargs, sink)
    -- "nvim_module" is an alias for the module subcommand, so that
    -- `:Copy filepath nvim_module` and `:Copy module` agree.
    if fargs[1] and fargs[1]:lower() == "nvim_module" then
      if refuse_surplus(fargs, 1) then
        return
      end
      local result, err = module_op.get_statement(module_op.parse_args({}))
      if not result then
        notify.error(err or "module failed")
        return
      end
      sink_text(result, sink)
      return
    end
    local opts, parse_err = filepath.parse_args(fargs)
    if parse_err then
      notify.error("[filepath] " .. parse_err)
      return
    end
    local result, err = filepath.get_path(opts)
    if not result then
      notify.error(err or "filepath failed")
      return
    end
    sink_text(result, sink)
  end,

  mdlink = function(fargs, sink)
    -- Same mode/format tokens as "filepath" (mirrors "filepath nvim_module"'s
    -- reuse of module_op above): the path string this wraps is exactly what
    -- `:Insert filepath ...`/`:Copy filepath ...` would produce, so every
    -- existing mode (abs/cwd/nvim/repos + lua/win/unix/system) is available
    -- here for free rather than re-implemented.
    local opts, parse_err = filepath.parse_args(fargs)
    if parse_err then
      notify.error("[mdlink] " .. parse_err)
      return
    end
    local path, err = filepath.get_path(opts)
    if not path then
      notify.error(err or "mdlink failed")
      return
    end
    sink_text(markdown_link_op.build(path), sink, { link = true })
  end,

  filename = function(fargs, sink)
    local no_ext = fargs[1] ~= nil and fargs[1]:lower() == "noext"
    local unknown = vim.list_slice(fargs, no_ext and 2 or 1)
    if #unknown > 0 then
      notify.error("unknown argument(s): " .. table.concat(unknown, ", ") .. " (valid: noext)")
      return
    end
    local result, err = filepath.get_filename(no_ext)
    if not result then
      notify.error(err or "filename failed")
      return
    end
    sink_text(result, sink)
  end,

  module = function(fargs, sink)
    local style, parse_err = module_op.parse_args(fargs)
    if parse_err then
      notify.error(parse_err)
      return
    end
    local result, err = module_op.get_statement(style)
    if not result then
      notify.error(err or "module failed")
      return
    end
    sink_text(result, sink)
  end,

  timestamp = function(fargs, sink)
    local fmt, utc, parse_err = timestamp.parse_args(fargs)
    if parse_err then
      notify.error(parse_err)
      return
    end
    -- Sticky config UTC; an explicit --utc can only turn it on, never off.
    local result = timestamp.format_timestamp(fmt, utc or cfg("timestamp").utc == true)
    sink_text(result, sink)
  end,

  date = function(fargs, sink)
    local fmt, utc, parse_err = timestamp.parse_date_args(fargs)
    if parse_err then
      notify.error(parse_err)
      return
    end
    -- Sticky config UTC; an explicit --utc can only turn it on, never off.
    local result = timestamp.format_timestamp(fmt, utc or cfg("timestamp").utc == true)
    sink_text(result, sink)
  end,

  git = function(fargs, sink)
    local mode = git_op.parse_args(fargs)
    later("git " .. mode, sink, function(on_done)
      return git_op.get_async(mode, function(result, err)
        on_done(result, err or "git failed")
      end)
    end)
  end,

  linecount = function(_, sink)
    local result, err = bufinfo.get_linecount()
    if not result then
      notify.error(err or "linecount failed")
      return
    end
    sink_text(result, sink)
  end,

  bufnr = function(_, sink)
    local result, err = bufinfo.get_bufnr()
    if not result then
      notify.error(err or "bufnr failed")
      return
    end
    sink_text(result, sink)
  end,

  snippet = function(fargs, sink)
    -- A display key may hold spaces ("For Loop"), and the arguments arrive split on them.
    local name = table.concat(fargs, " ")
    if name == "" then
      local keys = snippet.list_keys()
      if #keys == 0 then
        notify.error("no snippets configured (snippets = { paths = {…} })")
        return
      end
      local place = sink ~= "clip" and cursor.here() or nil
      local function on_choice(choice)
        local lines, err
        if choice then
          lines, err = snippet.get(choice)
        end
        if lines then
          sink_lines(lines, sink, place)
          return
        end
        if place then
          place.release()
        end
        if choice then
          notify.error(err or "snippet failed")
        end
      end
      local ok_kit, kit = resolve_kit()
      if ok_kit and kit then
        kit.select({
          items = keys,
          title = "Snippet:",
          on_select = on_choice,
          on_cancel = function()
            on_choice(nil)
          end,
        })
      else
        vim.ui.select(keys, { prompt = "Snippet:" }, on_choice)
      end
      return
    end
    local lines, err = snippet.get(name)
    if not lines then
      notify.error(err or "snippet failed")
      return
    end
    sink_lines(lines, sink)
  end,

  uuid = function(fargs, sink)
    local fmt, parse_err = uuid_op.parse_args(fargs)
    if parse_err then
      notify.error(parse_err)
      return
    end
    sink_text(uuid_op.get(fmt), sink)
  end,

  annotation = function(fargs, sink)
    local ann_type = table.remove(fargs, 1) or "module"
    local words = ANNOTATION_WORDS[ann_type:lower()] or {}
    if words.max and refuse_surplus(fargs, words.max) then
      return
    end
    if words.join and #fargs > words.join then
      fargs[words.join] = table.concat(fargs, " ", words.join)
      for i = #fargs, words.join + 1, -1 do
        fargs[i] = nil
      end
    end
    local result, err, cancelled = annotation.get(ann_type, fargs)
    if cancelled then
      return
    end
    if not result then
      notify.error(err or "annotation failed")
      return
    end
    if type(result) == "table" then
      sink_lines(result, sink)
    else
      sink_text(result, sink)
    end
  end,

  location = function(fargs, sink, ctx)
    local mode, want_range, parse_err, want_remote = location.parse_args(fargs)
    if parse_err then
      notify.error(parse_err)
      return
    end
    local result, err
    if want_remote then
      local line1, line2 = ctx and ctx.line1, ctx and ctx.line2
      if not want_range then
        -- Like the plain path:line form: without `range`, a command range or a
        -- stale visual selection must not turn the link into a span.
        line1 = vim.api.nvim_win_get_cursor(0)[1]
        line2 = line1
      end
      later("location remote", sink, function(on_done)
        return location.get_remote_async(line1, line2, function(url, e, warn)
          if url and warn then
            notify.warn(warn)
          end
          on_done(url, e or "location failed")
        end)
      end)
      return
    elseif want_range then
      result, err = location.get_range(mode, ctx and ctx.line1, ctx and ctx.line2)
    else
      result, err = location.get(mode)
    end
    if not result then
      notify.error(err or "location failed")
      return
    end
    sink_text(result, sink)
  end,

  env = function(fargs, sink)
    local var = fargs[1]
    local result, err = env_op.get(var)
    if not result then
      notify.error(err or "env failed")
      return
    end
    sink_text(result, sink)
  end,

  boilerplate = function(fargs, sink)
    if refuse_surplus(fargs, 2) then
      return
    end
    local key = fargs[1]
    local name = fargs[2]
    if not key or key == "" then
      -- No template given: pick interactively rather than erroring out, so the
      -- feature is usable without relying on tab completion.
      local keys = boiler.list_keys()
      local descs = boiler.describe()
      local display = {}
      for i, item in ipairs(keys) do
        display[i] = string.format("%-22s %s", item, descs[item] or "")
      end
      local place = sink ~= "clip" and cursor.here() or nil
      local function on_choice(_, idx)
        local choice = idx and keys[idx]
        if choice then
          sink_template(choice, nil, sink, place)
        elseif place then
          place.release()
        end
      end
      local ok_kit, kit = resolve_kit()
      if ok_kit and kit then
        kit.select({
          items = display,
          title = "Boilerplate template:",
          on_select = on_choice,
          on_cancel = function()
            on_choice(nil, nil)
          end,
        })
      else
        vim.ui.select(display, { prompt = "Boilerplate template:" }, on_choice)
      end
      return
    end
    sink_template(key, name, sink, sink ~= "clip" and cursor.here() or nil)
  end,
}

local SUBCMDS = {
  "filepath",
  "mdlink",
  "filename",
  "module",
  "timestamp",
  "date",
  "uuid",
  "annotation",
  "boilerplate",
  "snippet",
  "location",
  "env",
  "git",
  "linecount",
  "bufnr",
}

local ANNOTATION_TYPES = {
  "module",
  "class",
  "field",
  "param",
  "return",
  "function",
  "alias",
  "overload",
  "diagnostic",
  "deprecated",
}

local TIMESTAMP_FORMATS = vim.list_extend(vim.deepcopy(timestamp.FORMAT_NAMES), { "--utc" })

-- Shared by "filepath" and "mdlink": the latter wraps whatever
-- "filepath" would produce in a Markdown link, so both accept the exact same
-- mode/format tokens (see the "mdlink" DISPATCH entry above).
local FILEPATH_ARGS = {
  "relative",
  "absolute",
  "cwd",
  "abs",
  "nvim",
  "repos",
  "env",
  "lua",
  "unix",
  "win",
  "system",
  "0",
  "1",
  "2",
  "3",
}

local SUBCMD_ARGS = {
  filepath = FILEPATH_ARGS,
  mdlink = FILEPATH_ARGS,
  filename = { "noext" },
  module = { "require", "lua_ls", "js", "c", "generic" },
  git = { "hash", "short", "branch", "tag" },
  timestamp = TIMESTAMP_FORMATS,
  date = TIMESTAMP_FORMATS,
  uuid = uuid_op.FORMATS,
  annotation = ANNOTATION_TYPES,
  location = vim.list_extend(vim.deepcopy(location.MODES), { "range", "remote" }),
  boilerplate = nil, -- populated lazily from boiler.list_keys()
  snippet = nil, -- populated lazily from snippet.list_keys()
  env = nil, -- populated lazily from env_op.list_names()
}

-- Text of the first argument for lib.nvim's option float (the cheatsheet on the command line).
-- A subcommand with a long value list explains the argument as a whole (`desc`), one with a short
-- closed list explains its values (`enum_desc`), the three config-driven ones take the text of
-- their type (`register_type` below).
---@type table<string, string>
local SUBCMD_ARG_DESC = {
  filepath = "Path root (relative|absolute|nvim|repos|env), format or depth",
  mdlink = "Link target: path root, format or depth, as for filepath",
  timestamp = "Format such as iso, unix, human or 12h (default iso); --utc for UTC",
  date = "Format such as short, long or weekday (default iso-date); --utc",
}

---@type table<string, table<string, string>>
local SUBCMD_ENUM_DESC = {
  filename = { noext = "File name without its extension" },
  module = {
    require = 'require("module.name") call (default)',
    lua_ls = "---@module annotation line",
    js = 'import "module/name" line',
    c = '#include "module/name.h" line',
    generic = "Bare dotted module name",
  },
  git = {
    hash = "Full commit SHA of HEAD",
    short = "Abbreviated SHA of HEAD (default)",
    branch = "Current branch name",
    tag = "Nearest tag via git describe (falls back to the SHA)",
  },
  uuid = {
    standard = "Lowercase with hyphens (default)",
    compact = "Lowercase without hyphens",
    upper = "Uppercase with hyphens",
    braced = "Standard form in curly braces",
  },
  annotation = {
    module = "Module annotation of this buffer (default)",
    class = "Class declaration; name as next argument or prompted",
    field = "Field declaration: name and type",
    param = "Parameter annotation: name and type",
    ["return"] = "Return type annotation",
    ["function"] = "Prompted description, parameters and return",
    alias = "Type alias: name and type",
    overload = "Overload signature, wrapped in fun() when needed",
    diagnostic = "Disable-next-line comment for a diagnostic code",
    deprecated = "Deprecation notice with a reason",
  },
  location = {
    cwd = "Path relative to the cwd (default)",
    abs = "Absolute path",
    lua = "Lua module path, else the cwd-relative path",
    range = "Line range as path:L1-L2 (range or last selection)",
  },
}

-- Their handlers ignore every argument, so no slot is declared.
---@type table<string, true>
local TAKES_NO_ARG = { linecount = true, bufnr = true }

-- Their handlers read the first word at most, so any further one is refused. The others read
-- `ctx.rest` and refuse on their own what they have no use for.
---@type table<string, true>
local ONE_WORD = { linecount = true, bufnr = true, env = true, git = true }

---Call a subcommand directly from Lua
---@param subcmd string
---@param fargs string[]
---@param sink BufferCtx.Sink
---@param ctx? { line1: integer, line2: integer }
function M._dispatch(subcmd, fargs, sink, ctx)
  local handler = DISPATCH[subcmd]
  if not handler then
    notify.error("unknown subcommand: " .. subcmd)
    return
  end
  handler(fargs, sink, ctx)
end

---@internal
local prefix = require("lib.nvim.bindings.usercmd.prefix")

-- Dynamically-populated first-token completion for the three subcommands
-- whose valid values come from user config rather than a fixed list.
composer.register_type("BUFFER_CTX_BOILERPLATE", {
  desc = "Template name such as lua-module (a menu opens when omitted)",
  validate = function(raw)
    return true, raw, nil
  end,
  complete = function(arg_lead)
    return prefix(boiler.list_keys(), arg_lead)
  end,
})
composer.register_type("BUFFER_CTX_SNIPPET", {
  desc = "Snippet key or prefix from snippets.paths (menu when omitted)",
  validate = function(raw)
    return true, raw, nil
  end,
  complete = function(arg_lead)
    return prefix(snippet.list_keys(), arg_lead)
  end,
})
composer.register_type("BUFFER_CTX_ENV", {
  desc = "Environment variable to read, with or without the leading $",
  validate = function(raw)
    return true, raw, nil
  end,
  complete = function(arg_lead)
    return prefix(env_op.list_names(), arg_lead)
  end,
})

local CUSTOM_ARG_TYPE = {
  boilerplate = "BUFFER_CTX_BOILERPLATE",
  snippet = "BUFFER_CTX_SNIPPET",
  env = "BUFFER_CTX_ENV",
}

---@internal
---Build the 15 `:Insert`/`:Copy` routes sharing DISPATCH, differing only in sink.
--- Each route declares a single optional first-arg (matching the existing
--- completion, which only ever completed the first token after the
--- subcommand) and forwards the reconstructed full token list into the
--- unchanged M._dispatch, so every handler's own fargs parsing is untouched.
---@param sink BufferCtx.Sink
---@return table[]
local function build_routes(sink)
  local routes = {}
  for _, name in ipairs(SUBCMDS) do
    local values = SUBCMD_ARGS[name]
    routes[#routes + 1] = {
      path = { name },
      strict = ONE_WORD[name],
      args = not TAKES_NO_ARG[name] and {
        {
          name = "a1",
          type = CUSTOM_ARG_TYPE[name] or "STRING",
          optional = true,
          values = values,
          desc = SUBCMD_ARG_DESC[name],
          enum_desc = SUBCMD_ENUM_DESC[name],
        },
      } or {},
      range = true,
      desc = ("%s → :%s"):format(name, sink == "clip" and "Copy" or "Insert"),
      run = function(ctx)
        local fargs = {}
        if ctx.args.a1 ~= nil then
          fargs[1] = ctx.args.a1
        end
        for _, t in ipairs(ctx.rest) do
          fargs[#fargs + 1] = t
        end
        -- ctx.range.range is 0 when the user gave no range; only then are
        -- line1/line2 meaningless (both default to the cursor line).
        local range_ctx = (ctx.range.range and ctx.range.range > 0)
            and { line1 = ctx.range.line1, line2 = ctx.range.line2 }
          or nil
        M._dispatch(name, fargs, sink, range_ctx)
      end,
    }
  end
  return routes
end

---@internal
---`:Insert imagepaste [name] [path=relative|absolute|repos|<prefix>]` --
---images.nvim's own `paste` argument grammar (`bindings/usrcmds.lua`'s
---"paste" route), mirrored here so the shim accepts exactly what
---`:Image paste` itself would. Not part of SUBCMDS/build_routes: unlike
---every route built there, this one does not call M._dispatch or
---sink_text/sink_lines -- see ops/imagepaste.lua's module docs for why
---there is no `:Copy imagepaste` counterpart.
---@return Lib.UserCmd.Composer.Route
local function build_imagepaste_route()
  return {
    path = { "imagepaste" },
    args = {
      {
        name = "name",
        type = "STRING",
        optional = true,
        -- a file name may hold blanks: `my shot` must not become `my`
        greedy = true,
        desc = "File name for the pasted image (default: images.nvim's own naming)",
      },
    },
    kv = {
      {
        key = "path",
        type = "STRING",
        values = { "relative", "absolute", "repos" },
        desc = "Link path style: relative, absolute, repos, env or a custom prefix",
        enum_desc = {
          relative = "Relative to the document",
          absolute = "Full path with forward slashes",
          repos = "Relative to $REPOS_DIR",
        },
      },
    },
    desc = "images.nvim: paste the clipboard image, insert its Markdown link at the cursor (requires images.nvim)",
    run = function(ctx)
      local ok, err = imagepaste_op.paste(ctx.args.name, (ctx.kv or {}).path)
      if not ok then
        notify.error(err or "imagepaste failed")
      end
    end,
  }
end

---Register the `:Insert` and `:Copy` user commands via lib.nvim's composer.
function M.register()
  local insert_routes = build_routes("cursor")
  insert_routes[#insert_routes + 1] = build_imagepaste_route()

  composer.verb("Insert", {
    desc = "Insert context text at cursor",
    routes = insert_routes,
  })
  composer.verb("Copy", {
    desc = "Copy context text to clipboard",
    routes = build_routes("clip"),
  })

  -- Compat commands (single-word aliases for the most-used :Copy filepath invocations)
  usercmd.create("CopyFilepathAbsolute", function()
    M._dispatch("filepath", { "absolute" }, "clip")
  end, { desc = "[buffer-ctx compat] Copy absolute filepath to clipboard" })

  usercmd.create("CopyFilepathRelative", function()
    M._dispatch("filepath", { "relative" }, "clip")
  end, { desc = "[buffer-ctx compat] Copy cwd-relative filepath to clipboard" })

  usercmd.create("CopyFilepathRepos", function()
    M._dispatch("filepath", { "repos" }, "clip")
  end, { desc = "[buffer-ctx compat] Copy $REPOS_DIR-relative filepath to clipboard" })

  usercmd.create("CopyFilepathEnv", function()
    M._dispatch("filepath", { "env" }, "clip")
  end, { desc = "[buffer-ctx compat] Copy filepath, $REPOS_DIR/$NVIM_CONFIG_DIR folded in" })
end

return M
