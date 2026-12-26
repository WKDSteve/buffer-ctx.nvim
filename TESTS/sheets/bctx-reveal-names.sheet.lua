-- Live check: `:RevealInFm` and `:OpenInBrowser` (without open.nvim) with typed keys up to the program they start, for
-- files whose names a shell, a URL or a pattern would read differently, for a page with changes that are not saved and
-- for one that is not on disk yet. The programs are recording stand-ins (`fakes`). The control: the file that was not
-- there starts nothing and the screen says why; written, it starts its program.
return {
  id = "bctx.reveal-names",
  feature = "bctx.reveal",
  title = "buffer-ctx.nvim: :RevealInFm and :OpenInBrowser hand odd file names over whole, and say that a file is not saved",
  task = "buffer-ctx.nvim/manual-checklist-run",
  sizes = { { rows = 24, cols = 120 } },
  fakes = {
    -- a stand-in of a bare name catches `<name>.exe` too; `pwsh` is taken first where it is installed
    "powershell",
    "pwsh",
    "explorer",
    "rundll32",
    "open",
    "xdg-open",
    "nautilus",
  },
  setup = { module = "testing.sheet.words" },
  steps = {
    {
      lua = [[vim.g.mapleader = " "
      if vim.fn.has("win32") == 1 or vim.fn.has("wsl") == 1 then
        -- lib.nvim starts rundll32.exe by its full path
        local fixture = vim.fn.readfile("TESTS/sheets/fixtures/windows_stand_in_argv.lua")
        assert(load(table.concat(fixture, "\n"), "=windows stand-in argv"))({ "powershell", "pwsh", "explorer", "rundll32" })
      end
      require("buffer_ctx").setup({})
      _G.folder = vim.fs.normalize(vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h"))) .. "/my pages"
      vim.fn.mkdir(_G.folder, "p")
      vim.fn.chdir(_G.folder)
      _G.names = { "-über uns.html", "100% [1] #2.md", "Grüße & mehr.png" }
      for _, name in ipairs(_G.names) do
        vim.fn.writefile({ "x" }, name)
      end
      _G.go = function(name)
        vim.cmd("edit! " .. vim.fn.fnameescape("./" .. name))
      end
      -- the last argument of every program started so far, as a path with forward slashes; lib.nvim gives PowerShell
      -- the text of a script in one argument, the path is the quoted `-Path` at its end
      _G.handed = function()
        local out = {}
        for _, c in ipairs(require("testing.fake_programs").read(vim.env.TESTING_FAKES)) do
          for i, a in ipairs(c.argv) do
            if c.argv[i - 1] == "-Command" then
              a = (a:match("\n} %-Path '([^\n]*)'[^'\n]*$") or ""):gsub("''", "'")
            end
            local at = vim.fs.normalize(a):find("/my pages/", 1, true)
            if at then
              out[#out + 1] = vim.fs.normalize(a):sub(at + #"/my pages/")
            end
          end
        end
        return out
      end
      _G.go(_G.names[1])]],
      note = "three files in a folder with a blank; every program is a stand-in",
    },
    { expect = [[not pcall(require, "open")]], note = "no open.nvim" },

    { input = " of" },
    {
      wait = [[vim.deep_equal(handed(), { names[1] })]],
      note = "<leader>of: the file manager gets the file",
    },
    { input = " ob" },
    {
      wait = [[vim.deep_equal(handed(), { names[1], names[1] })]],
      note = "<leader>ob: so does the opener",
    },
    { lua = [[_G.go(_G.names[2])]] },
    { input = ":RevealInFm<CR>" },
    { wait = [[handed()[3] == names[2] ]], note = "a percent sign, brackets and a hash" },
    { input = ":OpenInBrowser<CR>" },
    { wait = [[handed()[4] == names[2] ]] },
    { lua = [[_G.go(_G.names[3])]] },
    { input = ":RevealInFm<CR>:OpenInBrowser<CR>" },
    {
      wait = [[handed()[5] == names[3] and handed()[6] == names[3] ]],
      note = "an ampersand and umlauts",
    },

    { input = "ochanged<Esc>:RevealInFm<CR>" },
    {
      wait = [[#handed() == 7]],
      note = "changes that are not saved: the file is there, so it is shown",
    },
    {
      expect = [[vim.bo.modified and eq(vim.fn.readfile(names[3]), { "x" })]],
      note = "and nothing was saved",
    },

    { input = ":edit! new\\ page.html<CR>ihello<Esc>" },
    { wait = [[text() == "hello"]], note = "a page that was never written" },
    { lua = [[vim.cmd("messages clear | mode")]] },
    { input = ":RevealInFm<CR>" },
    { wait = [[on_screen("file is not saved: ")]], note = "the control: the screen says why" },
    { lua = [[vim.cmd("messages clear | mode")]] },
    { input = " ob" },
    { wait = [[on_screen("file is not saved: ")]], note = "<leader>ob the same" },
    { expect = [[eq(#handed(), 7)]], note = "and no program was started" },
    { input = ":write<CR> ob" },
    { wait = [[handed()[8] == "new page.html"]], note = "written, it opens" },
  },
}
