---@module 'buffer_ctx.ops.module'
--- Derives the current buffer's Lua module path and formats it as a
--- `require(...)`/`@module`/import statement.
---@see buffer_ctx.util.path.get_module_path for the path→module derivation
---@see buffer_ctx.ops.filepath for the raw-path counterpart

local M = {}
local api = vim.api
local fn = vim.fn
local pu = require("buffer_ctx.util.path")

---Get the Lua module path of the current buffer
---@return string|nil result, string|nil err
function M.get_module_path()
  local name = api.nvim_buf_get_name(0)
  if not name or name == "" then
    return nil, "unnamed buffer"
  end
  local abs = fn.fnamemodify(name, ":p")
  local mod = pu.get_module_path(abs)
  if not mod then
    return nil, "not inside a /lua/ directory"
  end
  return mod, nil
end

---Format the module path as a Lua statement or annotation
---@param style BufferCtx.ModuleStyle
---@return string|nil result, string|nil err
function M.get_statement(style)
  local mod, err = M.get_module_path()
  if not mod then
    return nil, err
  end

  style = style or "require"
  local lo = style:lower()

  if lo == "lua_ls" or lo == "luals" then
    return string.format("---@module '%s'", mod), nil
  elseif lo == "js" then
    return string.format('import "%s"', (mod:gsub("%.", "/"))), nil
  elseif lo == "c" then
    return string.format('#include "%s.h"', (mod:gsub("%.", "/"))), nil
  elseif lo == "generic" then
    return mod, nil
  else
    return string.format('require("%s")', mod), nil
  end
end

-- What `get_statement` knows, "luals" being the second spelling of "lua_ls".
local STYLES = { "require", "lua_ls", "js", "c", "generic" }

---Parse fargs for module subcommand
---@param args string[]
---@return BufferCtx.ModuleStyle style, string|nil err  err set for anything but one known style
function M.parse_args(args)
  local style = "require"
  local unknown = {}
  for i, arg in ipairs(args or {}) do
    local lo = arg:lower()
    if i == 1 and (lo == "luals" or vim.tbl_contains(STYLES, lo)) then
      style = lo
    else
      unknown[#unknown + 1] = arg
    end
  end
  if #unknown > 0 then
    return "require",
      string.format(
        "unknown argument(s): %s (valid: %s)",
        table.concat(unknown, ", "),
        table.concat(STYLES, ", ")
      )
  end
  return style, nil
end

return M
