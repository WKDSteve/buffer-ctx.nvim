-- Live check: `:OpenInBrowser` with the real open.nvim (task buffer-ctx.nvim/manual-checklist-run; section 8 of
-- ALL/manual-test-checklists/buffer-ctx.md). Runs beside a sibling checkout of open.nvim; the CI checks one out at a
-- pinned commit (it has no ci-verified branch). What could start a program records its argv instead. An unnamed
-- buffer gives a warning and starts nothing; a saved .html file goes to open.nvim's browser handler, which starts one
-- program for that file, and open.nvim's target picker (switched on here) does not pop up. Whether the browser then
-- really comes up is the operating system's part and stays for a person (bctx-reveal).
return {
  id = "bctx.reveal-open",
  feature = "bctx.reveal",
  title = "buffer-ctx.nvim: :OpenInBrowser with the real open.nvim: unnamed warns, an .html starts its browser, no picker",
  task = "buffer-ctx.nvim/manual-checklist-run",
  requires = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua").add_deps("open.nvim")]],
      reason = "open.nvim is not beside this repository",
    },
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua")
      _G.started = {}
      local function record(cmd)
        _G.started[#_G.started + 1] = type(cmd) == "table" and table.concat(cmd, " ") or tostring(cmd)
        return 1
      end
      vim.ui.open = record
      vim.fn.jobstart = record
      vim.system = function(cmd)
        record(cmd)
        return { wait = function() return { code = 0 } end, pid = 1, kill = function() end }
      end
      _G.selects = 0
      vim.ui.select = function(_, _, on_choice)
        _G.selects = _G.selects + 1
        on_choice(nil)
      end
      require("open").setup({ picker = { enabled = true } })
      local picker = require("open.picker")
      local select = picker.select
      picker.select = function(...)
        _G.selects = _G.selects + 1
        return select(...)
      end
      require("buffer_ctx").setup({})
      vim.cmd("enew!")]],
      note = "programs record, every vim.ui.select is counted, open.nvim's target picker is on",
    },
    { expect = [[type(require("open").open) == "function"]], note = "the real open.nvim" },
    { keys = ":OpenInBrowser<CR>" },
    { expect = [[#_G.notes > 0]], note = "an unnamed buffer: a warning" },
    { expect = [[not table.concat(_G.notes, "\n"):find("stack traceback", 1, true)]] },
    { expect = [[_G.eq(#_G.started, 0)]], note = "no program" },

    {
      lua = [[_G.sandbox()
      _G.open("page.html", "<!doctype html><title>x</title>")
      vim.cmd("write")
      _G.forget()]],
      note = "a saved .html file",
    },
    { keys = ":OpenInBrowser<CR>" },
    { wait = [[#_G.started == 1]], note = "one program starts" },
    { expect = [[_G.has(_G.started[1], "page.html")]], note = "for this file" },
    {
      expect = [[vim.fn.has("win32") == 0 or _G.has(_G.started[1]:lower(), "url.dll,fileprotocolhandler file://")]],
      note = "on Windows as a file:// URL through rundll32, which picks the default browser",
    },
    { expect = [[_G.eq(_G.selects, 0)]], note = "no target picker" },
    {
      expect = [[not table.concat(_G.notes, "\n"):find("stack traceback", 1, true)]],
      note = "no error",
    },
  },
}
