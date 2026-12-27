-- TESTS/annotation_cancel_spec.lua — ESC / CTRL-C at any annotation prompt
-- aborts the whole command (no insert, no copy, no message), for :Insert and
-- :Copy alike; ENTER on an empty prompt stays an empty answer.

return function(H)
  local clip = require("buffer_ctx.util.clip")
  local notify = require("buffer_ctx.util.notify")
  require("buffer_ctx.commands").register()

  local original_input = vim.fn.input
  local original_copy = clip.copy
  local original_notify = {}
  local copied, notes = {}, {}
  clip.copy = function(text)
    copied[#copied + 1] = text
  end
  for _, level in ipairs({ "info", "warn", "error" }) do
    original_notify[level] = notify[level]
    notify[level] = function(msg)
      notes[#notes + 1] = msg
    end
  end

  -- Like the real input(): ESC yields `cancelreturn` ("" without one), CTRL-C
  -- may raise instead, ENTER yields the typed text.
  local ESC, CTRL_C = {}, {}
  local answers, asked = {}, 0
  vim.fn.input = function(opts)
    asked = asked + 1
    local answer = table.remove(answers, 1) or ""
    if answer == CTRL_C then
      error("Vim:Interrupt")
    end
    if answer == ESC then
      return type(opts) == "table" and opts.cancelreturn or ""
    end
    return answer
  end

  local function run(verb, ann_type, queue)
    H.scratch(nil)
    answers, asked, copied, notes = queue, 0, {}, {}
    vim.cmd(verb .. " annotation " .. ann_type)
    return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  end

  -- One row per prompt: the answers given before the one that is left.
  local cases = {
    { "class", {} },
    { "field", {} },
    { "field", { "name" } },
    { "param", {} },
    { "param", { "name" } },
    { "return", {} },
    { "alias", {} },
    { "alias", { "Name" } },
    { "overload", {} },
    { "diagnostic", {} },
    { "deprecated", {} },
    { "field name", {} },
    { "param name", {} },
    { "alias Name", {} },
    { "function", {} },
    { "function", { "desc" } },
    { "function", { "desc", "a" } },
    { "function", { "desc", "a", "number" } },
    { "function", { "desc", "a", "number", "" } },
  }
  local ok, err = pcall(function()
    for _, verb in ipairs({ "Insert", "Copy" }) do
      for _, case in ipairs(cases) do
        for label, key in pairs({ esc = ESC, ["ctrl-c"] = CTRL_C }) do
          local queue = vim.list_extend({}, case[2])
          queue[#queue + 1] = key
          local what = ("%s %s, %s at prompt %d"):format(verb, case[1], label, #queue)
          local prompts = #queue
          local text = run(verb, case[1], queue)
          H.eq(asked, prompts, what .. ": no further prompt")
          H.eq(text, "", what .. ": nothing inserted")
          H.eq(#copied, 0, what .. ": nothing copied")
          H.eq(notes[1], nil, what .. ": no message")
        end
      end
    end

    -- ENTER on an empty prompt is still an answer.
    H.eq(run("Insert", "return", { "" }), "---@return any", "empty return type")
    H.eq(run("Insert", "param", { "n", "" }), "---@param n any", "empty param type")
    run("Copy", "function", { "desc", "", "" })
    H.eq(copied[1], "---desc", "empty param name and return type end the dialog")
    run("Copy", "class", { "" })
    H.eq(notes[1], "class name required", "empty required answer still reports")
  end)

  vim.fn.input = original_input
  clip.copy = original_copy
  for level, fn in pairs(original_notify) do
    notify[level] = fn
  end
  if not ok then
    error(err, 0)
  end
end
