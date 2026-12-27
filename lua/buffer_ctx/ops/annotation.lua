---@module 'buffer_ctx.ops.annotation'
--- Generates single LuaCATS annotation lines (`@module`, `@class`, `@param`, …)
--- for `:Insert annotation` / `:Copy annotation`.

local M = {}
local api = vim.api
local fn = vim.fn
local pu = require("buffer_ctx.util.path")

---@internal
---Ask for one value. Enter on an empty prompt answers "", ESC and CTRL-C answer
---nil: `cancelreturn` tells the two apart. The pcall covers the `Vim:Interrupt`
---error that CTRL-C can raise instead.
---@param prompt string
---@return string|nil
local function ask(prompt)
  local ok, result = pcall(fn.input, { prompt = prompt, cancelreturn = vim.NIL })
  if not ok or result == vim.NIL then
    return nil
  end
  return result
end

---Get a single-line annotation string
---Returns nil for "function" (interactive, returns lines[])
---@param ann_type BufferCtx.AnnotationType
---@param args string[]  remaining args after annotation type
---@return string|string[]|nil result, string|nil err, boolean|nil cancelled  `cancelled` when a prompt was left with ESC or CTRL-C
function M.get(ann_type, args)
  local t = (ann_type or "module"):lower()

  if t == "module" then
    local name = api.nvim_buf_get_name(0)
    if not name or name == "" then
      return nil, "unnamed buffer"
    end
    local mod = pu.get_module_path(fn.fnamemodify(name, ":p"))
    if not mod then
      return nil, "not inside a /lua/ directory"
    end
    return string.format("---@module '%s'", mod), nil
  elseif t == "class" then
    local class_name = args[1] or ask("Class name: ")
    if not class_name then
      return nil, nil, true
    end
    if class_name == "" then
      return nil, "class name required"
    end
    return string.format("---@class %s", class_name), nil
  elseif t == "field" then
    local fname = args[1] or ask("Field name: ")
    if not fname then
      return nil, nil, true
    end
    local ftype = args[2] or ask("Field type: ")
    if not ftype then
      return nil, nil, true
    end
    if fname == "" then
      return nil, "field name required"
    end
    ftype = (ftype ~= "") and ftype or "any"
    return string.format("---@field %s %s", fname, ftype), nil
  elseif t == "param" then
    local pname = args[1] or ask("Param name: ")
    if not pname then
      return nil, nil, true
    end
    local ptype = args[2] or ask("Param type: ")
    if not ptype then
      return nil, nil, true
    end
    if pname == "" then
      return nil, "param name required"
    end
    ptype = (ptype ~= "") and ptype or "any"
    return string.format("---@param %s %s", pname, ptype), nil
  elseif t == "return" then
    local rtype = args[1] or ask("Return type: ")
    if not rtype then
      return nil, nil, true
    end
    rtype = (rtype ~= "") and rtype or "any"
    return string.format("---@return %s", rtype), nil
  elseif t == "alias" then
    local aname = args[1] or ask("Alias name: ")
    if not aname then
      return nil, nil, true
    end
    local atype = args[2] or ask("Alias type: ")
    if not atype then
      return nil, nil, true
    end
    if aname == "" then
      return nil, "alias name required"
    end
    atype = (atype ~= "") and atype or "string"
    return string.format("---@alias %s %s", aname, atype), nil
  elseif t == "overload" then
    -- Args arrive pre-split on whitespace, so rejoin them: a signature like
    -- "fun(a: string, b: number): boolean" is several fargs, not one.
    local sig = (#args > 0) and table.concat(args, " ") or ask("Overload signature: ")
    if not sig then
      return nil, nil, true
    end
    if sig == "" then
      return nil, "overload signature required"
    end
    if not sig:match("^fun%s*%(") then
      sig = "fun(" .. sig .. ")"
    end
    return string.format("---@overload %s", sig), nil
  elseif t == "diagnostic" then
    local code = args[1] or ask("Diagnostic code: ")
    if not code then
      return nil, nil, true
    end
    if code == "" then
      return nil, "diagnostic code required"
    end
    return string.format("---@diagnostic disable-next-line: %s", code), nil
  elseif t == "deprecated" then
    local reason = (#args > 0) and table.concat(args, " ") or ask("Deprecation reason: ")
    if not reason then
      return nil, nil, true
    end
    if reason == "" then
      return nil, "deprecation reason required"
    end
    return string.format("---@deprecated %s", reason), nil
  elseif t == "function" then
    return M._interactive_function()
  end

  return nil, "unknown annotation type: " .. t
end

---@internal
---Interactive multi-line @param/@return dialog
---@return string[]|nil lines, string|nil err, boolean|nil cancelled
function M._interactive_function()
  local desc = ask("Function description: ")
  if not desc then
    return nil, nil, true
  end

  local params = {}
  while true do
    local pname = ask("Param name (empty to stop): ")
    if not pname then
      return nil, nil, true
    end
    if pname == "" then
      break
    end
    local ptype = ask("  " .. pname .. " type: ")
    if not ptype then
      return nil, nil, true
    end
    params[#params + 1] = { name = pname, type = ptype ~= "" and ptype or "any" }
  end

  local ret_type = ask("Return type (empty to skip): ")
  if not ret_type then
    return nil, nil, true
  end

  local lines = {}
  if desc ~= "" then
    lines[#lines + 1] = "---" .. desc
  end
  for _, p in ipairs(params) do
    lines[#lines + 1] = string.format("---@param %s %s", p.name, p.type)
  end
  if ret_type ~= "" then
    lines[#lines + 1] = "---@return " .. ret_type
  end

  if #lines == 0 then
    return nil, "no annotation generated"
  end
  return lines, nil
end

return M
