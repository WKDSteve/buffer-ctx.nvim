-- TESTS/guard_cancel_spec.lua — without any ui kit the guard clause is asked
-- with vim.fn.input: ESC at either prompt aborts :Insert and :Copy (no
-- insert, no copy, no message); ENTER keeps the offered default.

return function(H)
  local clip = require("buffer_ctx.util.clip")
  local notify = require("buffer_ctx.util.notify")
  require("buffer_ctx.commands").register()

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

  -- A module without `form` is not a kit: this forces the input() fallback.
  local kits = { "ui.kit", "lib.nvim.ui.kit" }
  local original_loaded = {}
  for _, name in ipairs(kits) do
    original_loaded[name] = package.loaded[name]
    package.loaded[name] = {}
  end

  -- Stands in for the prompt: `ESC` answers what Neovim answers then (`cancelreturn`), `ENTER` the default, a string
  -- that text. A prompt too many is an error.
  local ESC, ENTER = {}, {}
  local original_input = vim.fn.input
  local function run(verb, answers)
    H.scratch(nil)
    copied, notes = {}, {}
    local asked = 0
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.fn.input = function(opts)
      asked = asked + 1
      local answer = assert(answers[asked], "a prompt nobody expected: " .. vim.inspect(opts))
      if answer == ESC then
        return opts.cancelreturn
      end
      return answer == ENTER and opts.default or answer
    end
    vim.cmd(verb .. " boilerplate guard-clause")
    H.eq(asked, #answers, verb .. ": every prompt was asked")
    return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  end

  local ok, err = pcall(function()
    for _, verb in ipairs({ "Insert", "Copy" }) do
      for _, answers in ipairs({ { ESC }, { ENTER, ESC } }) do
        local what = ("%s guard-clause, ESC at prompt %d"):format(verb, #answers)
        H.eq(run(verb, answers), "", what .. ": nothing inserted")
        H.eq(#copied, 0, what .. ": nothing copied")
        H.eq(notes[1], nil, what .. ": no message")
      end
    end

    H.match(run("Insert", { ENTER, ENTER }), "if condition then", "ENTER keeps both defaults")
    run("Copy", { "", "y" })
    H.match(copied[1], "^if not condition then", "an emptied condition is still an answer")
  end)

  vim.fn.input = original_input
  for _, name in ipairs(kits) do
    package.loaded[name] = original_loaded[name]
  end
  clip.copy = original_copy
  for level, fn in pairs(original_notify) do
    notify[level] = fn
  end
  if not ok then
    error(err, 0)
  end
end
