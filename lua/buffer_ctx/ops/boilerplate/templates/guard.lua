---@module 'buffer_ctx.ops.boilerplate.templates.guard'
--- Guard-clause boilerplate template, plain and interactive variants.

local M = {}

---@param condition? string
---@param is_negated? boolean
---@return string[]
function M.guard(condition, is_negated)
  if not condition or condition == "" then
    condition = "condition"
  end
  local check = is_negated and ("not " .. condition) or condition
  return {
    string.format("if %s then", check),
    '  notify.error("TODO: Error message")',
    "  return nil",
    "end",
  }
end

---@internal
---Ask for one value without a kit. ENTER answers the text ("" when emptied), ESC and CTRL-C answer nil:
---`cancelreturn` tells the two apart. The pcall covers the `Vim:Interrupt` error that CTRL-C can raise instead.
---@param prompt string
---@param default string
---@return string|nil
local function ask(prompt, default)
  local ok, result =
    pcall(vim.fn.input, { prompt = prompt, default = default, cancelreturn = vim.NIL })
  if not ok or result == vim.NIL then
    return nil
  end
  return result
end

---Interactive guard clause generation. Asynchronous: the two fields are asked in a `kit.form` and `cb(lines)` is called
---when the form is answered -- `cb(nil)` when it is dismissed (<Esc>). The editor keeps running while the form is
---open; the earlier `kit.sync` blocked in `vim.wait`, during which Neovim does not run typed keys, so the form never saw
---them and the call returned after the timeout.
---
---The kit is `ui.kit` (ui.nvim's presets) or the copy in lib.nvim (one code base). Without any kit the two fields are
---collected with `vim.fn.input`; ESC or CTRL-C at either prompt cancels as well (`cb(nil)`).
---@param cb fun(lines: string[]|nil)
function M.guard_interactive(cb)
  local done = false
  local inner = cb
  cb = function(lines)
    if done then
      return
    end
    done = true
    inner(lines)
  end
  local kit
  for _, name in ipairs({ "ui.kit", "lib.nvim.ui.kit" }) do
    local ok_kit, mod = pcall(require, name)
    if ok_kit and type(mod) == "table" and type(mod.form) == "function" then
      kit = mod
      break
    end
  end
  if kit then
    local opened = kit.form({
      fields = {
        {
          name = "condition",
          label = "Condition to check (empty for 'condition'): ",
          default = "condition",
          required = true, -- <Esc> dismisses the whole form: on a field that is not required it only takes the default
        },
        {
          name = "negation",
          label = "Use 'not' prefix? (y/n): ",
          default = "n",
          required = true,
        },
      },
      on_submit = function(values)
        cb(M.guard(values.condition, tostring(values.negation):lower() == "y"))
      end,
      on_cancel = function()
        cb(nil)
      end,
    })
    if opened == nil then
      cb(nil) -- the form could not open: a cancel (the callbacks were not called)
    end
    return
  end
  -- Cancel the whole form at either prompt, like kit.form does: after the first one the second is not asked.
  local condition = ask("Condition to check (empty for 'condition'): ", "condition")
  if not condition then
    cb(nil)
    return
  end
  local negation = ask("Use 'not' prefix? (y/n): ", "n")
  if not negation then
    cb(nil)
    return
  end
  cb(M.guard(condition, negation:lower() == "y"))
end

return M
