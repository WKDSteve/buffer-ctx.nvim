-- TESTS/unknown_style_spec.lua -- `:Copy module` and `:Copy filename` report a mistyped argument and copy nothing;
-- they used to copy the default form.

return function(H)
  local commands = require("buffer_ctx.commands")
  local notify = require("buffer_ctx.util.notify")
  local original, errors = notify.error, {}
  notify.error = function(message)
    errors[#errors + 1] = message
  end

  H.scratch(vim.fn.getcwd() .. "/lua/stylespec/thing.lua")
  local ok, err = pcall(function()
    for _, call in ipairs({
      { "module", { "requre" } },
      { "module", { "js", "c" } },
      { "filename", { "noxt" } },
      { "filename", { "noext", "x" } },
    }) do
      local what = call[1] .. " " .. table.concat(call[2], " ")
      vim.fn.setreg('"', "before")
      errors = {}
      commands._dispatch(call[1], call[2], "clip")
      H.eq(vim.fn.getreg('"'), "before", what .. ": nothing copied")
      H.match(errors[1] or "", "unknown argument", what .. ": says so")
    end
    commands._dispatch("module", { "LUALS" }, "clip")
    H.eq(vim.fn.getreg('"'), "---@module 'stylespec.thing'", "a known style still works")
    commands._dispatch("filename", { "NOEXT" }, "clip")
    H.eq(vim.fn.getreg('"'), "thing", "noext still works")
  end)

  notify.error = original
  if not ok then
    error(err, 0)
  end
end
