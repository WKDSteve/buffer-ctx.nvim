-- TESTS/guard_cancel_spec.lua — without any ui kit the guard clause is asked
-- with the real vim.fn.input: ESC at either prompt aborts :Insert and :Copy (no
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

  -- The keys wait in the typeahead for the real input() prompts. Two spare
  -- ENTERs follow them: without them a prompt too many would read the end of
  -- stdin, which ends a headless Neovim with exit code 0.
  local function run(verb, keys)
    H.scratch(nil)
    copied, notes = {}, {}
    vim.api.nvim_feedkeys(vim.keycode(keys .. "<CR><CR>"), "t", false)
    vim.cmd(verb .. " boilerplate guard-clause")
    local spare = 0
    while vim.fn.getchar(0) ~= 0 do
      spare = spare + 1
    end
    H.eq(spare, 2, verb .. " " .. keys .. ": no prompt after the last key")
    return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  end

  local ok, err = pcall(function()
    for _, verb in ipairs({ "Insert", "Copy" }) do
      for _, keys in ipairs({ "<Esc>", "<CR><Esc>" }) do
        local what = verb .. " guard-clause, " .. keys
        H.eq(run(verb, keys), "", what .. ": nothing inserted")
        H.eq(#copied, 0, what .. ": nothing copied")
        H.eq(notes[1], nil, what .. ": no message")
      end
    end

    H.match(run("Insert", "<CR><CR>"), "if condition then", "ENTER keeps both defaults")
    run("Copy", "<C-u><CR><C-u>y<CR>")
    H.match(copied[1], "^if not condition then", "an emptied condition is still an answer")
  end)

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
