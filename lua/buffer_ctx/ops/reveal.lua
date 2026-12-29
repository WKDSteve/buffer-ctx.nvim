---@module 'buffer_ctx.ops.reveal'
--- Reveal the current buffer in the system file manager, or hand it to the
--- OS-registered application for it ("open in browser").
---
--- Both actions are side effects on an external process, not text producers
--- -- unlike every other `ops/*` module, neither has a `:Insert`/`:Copy`
--- sink to return a value to. `buffer_ctx.reveal` is the thin usercmd/keymap
--- wrapper around the two functions here (mirroring how `buffer_ctx.mark`
--- wraps `ops`-shaped logic of its own).
---@see buffer_ctx.reveal for the :RevealInFm / :OpenInBrowser wiring

local M = {}
local api = vim.api
local fn = vim.fn

---@internal
---Absolute path of the current buffer. Without a file on disk there is nothing to show: the opener of the system
---runs detached, so its own error is seen by nobody (Windows shows an unrelated folder instead).
---@param allow_url? boolean a name with a scheme (`https://...`) is passed on as it is
---@return string|nil abs, string|nil err
local function current_path(allow_url)
  local name = api.nvim_buf_get_name(0)
  if not name or name == "" then
    return nil, "unnamed buffer"
  end
  if allow_url and name:match("^%a[%w+.-]+://") then
    return name, nil
  end
  local abs = fn.fnamemodify(name, ":p")
  if not vim.uv.fs_stat(abs) then
    return nil, "file is not saved: " .. fn.fnamemodify(abs, ":~:.")
  end
  return abs, nil
end

---@internal
---`path` in a form `vim.ui.open` leaves alone. It takes `$NAME` in a path for a variable, so the real file `$HOME.html`
---would open as another one; a `file://` address keeps its name. Every other path and any URL stays as it is.
---@param path string absolute path or URL
---@return string
local function real_name(path)
  if
    path:sub(1, 1) == "/"
    and vim.fs.normalize(path, { expand_env = true })
      ~= vim.fs.normalize(path, { expand_env = false })
  then
    -- Neovim 0.13 deprecated the old name
    local from_fname = type(vim.uri) == "table" and vim.uri.from_fname or vim.uri_from_fname
    -- "//x" is "/x" here, but the host x in an address
    return from_fname((path:gsub("^/+", "/")))
  end
  return path
end

---Reveal the current buffer in the system file manager.
---
---Delegates to lib.nvim's `cross.reveal_in_fm`, the exact dispatcher
---filetree.nvim's `<leader>fm` and open.nvim's `:Open filemanager` handler
---already share (see that module's own header for the per-platform
---mechanics, including the Windows foreground-window raise). Unlike the
---rest of buffer-ctx.nvim's soft lib.nvim dependency (util/notify.lua,
---util/map.lua, util/path.lua), there is no local fallback here: lib.nvim's
---module doc names avoiding a second, drifting copy of that platform
---dispatch as the very reason it exists, and the composer-based command
---layer already makes lib.nvim a hard dependency for this plugin.
---@return boolean ok
---@return string|nil err
function M.fm()
  local path, path_err = current_path()
  if not path then
    return false, path_err
  end

  local ok_lib, reveal_in_fm = pcall(require, "lib.nvim.cross.reveal_in_fm")
  if not ok_lib or type(reveal_in_fm) ~= "function" then
    return false, "lib.nvim not found (required for reveal-in-file-manager)"
  end

  return reveal_in_fm(path)
end

---Open the current buffer with the OS-registered application for it -- a
---browser for an http(s) URL or an `.html` file, whatever program the OS
---associates with anything else.
---
---Prefers open.nvim's own `browser` handler when installed (soft
---dependency, matching commands.lua's `resolve_kit()` convention for
---`ui.kit`): `require("open").open("browser", "%")` hands open.nvim the
---explicit target AND scope, so it dispatches straight to its browser
---handler for the current buffer instead of running its own no-target
---context heuristic (tree node / <cfile> / <cWORD> / …) -- buffer-ctx.nvim
---always means "this buffer", nothing fuzzier. An explicit target also
---means open.nvim's opt-in target picker never intercepts the call (it only
---triggers when no target is given), so open.nvim's own (ok, err) return is
---always a definite result here, never the documented "nil, deferred to the
---picker" case.
---
---Falls back to `vim.ui.open` (built into Neovim 0.10+) when open.nvim is
---absent -- it hands the path to the OS's default handler for it, a browser
---for an URL or an `.html` file among them. On Windows and WSL
---`lib.nvim.cross.open_default` does it.
---@return boolean ok
---@return string|nil err
function M.browser()
  local ok_open, open_mod = pcall(require, "open")
  if ok_open and type(open_mod) == "table" and type(open_mod.open) == "function" then
    -- pcall guards the call itself (ERR-01), same as the vim.ui.open
    -- fallback below: open.nvim's own dispatch deliberately re-raises a
    -- misbehaving handler's error rather than swallowing it (its
    -- context.with_cache does `if not ok then error(err, 0) end`), so a
    -- buggy or misconfigured browser handler must not take this command
    -- down with it.
    local call_ok, ok_or_err, browser_err = pcall(open_mod.open, "browser", "%")
    if not call_ok then
      return false, tostring(ok_or_err)
    end
    return ok_or_err, browser_err
  end

  local path, path_err = current_path(true)
  if not path then
    return false, path_err
  end

  -- On Windows and WSL the default command of `vim.ui.open` reads the path as command text.
  if vim.fn.has("win32") == 1 or vim.fn.has("wsl") == 1 then
    return require("lib.nvim.cross.open_default")(path)
  end

  if type(vim.ui.open) ~= "function" then
    return false, "vim.ui.open unavailable (Neovim 0.10+ required without open.nvim)"
  end

  -- vim.ui.open(path) returns (SystemObj|nil, err|nil): a job handle on
  -- success, nil + a message on failure. pcall guards the call itself
  -- (ERR-01) -- an opener misconfiguration or a `vim.ui.opener` override can
  -- throw rather than return an error string.
  local ok, sys_obj_or_err, open_err = pcall(vim.ui.open, real_name(path))
  if not ok then
    return false, tostring(sys_obj_or_err)
  end
  if not sys_obj_or_err then
    return false, open_err or "vim.ui.open failed to launch"
  end
  return true, nil
end

return M
