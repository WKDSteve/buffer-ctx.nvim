-- Live check: `:Copy filepath` where Neovim has no clipboard tool (over SSH, in a container), up to the paste outside:
-- what lib.nvim hands to `wl-copy` arrives there byte for byte. The clipboard is a file that stand-ins write
-- (_programs.lua); no real clipboard program is on the PATH. bctx-clipboard-fallback checks which program is asked, on
-- every system. The file name has all that a shell or a pattern would read as its own. The control: every program
-- fails, the answer on the screen says that nothing reached the clipboard, and the path is in the unnamed register.
-- Each :Copy is typed with a second <CR>: Neovim itself says twice that it has no provider, and waits for a key.
-- Without `feature`: `sh` stand-ins and the Linux tools, so elsewhere it is a skip.
return {
  id = "bctx.clipboard-tool",
  title = "buffer-ctx.nvim: :Copy filepath without a clipboard tool of Neovim: what a paste outside gives, and a failure",
  task = "buffer-ctx.nvim/manual-checklist-run",
  sizes = { { rows = 24, cols = 120 } },
  requires = {
    {
      lua = [[vim.fn.has("linux") == 1 and vim.fn.has("wsl") == 0]],
      reason = "wl-copy, xclip and xsel are the programs of Linux",
    },
  },
  setup = { module = "testing.sheet.words" },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_programs.lua")
      _G.program("wl-copy", 'cat > "$D/clipboard"')
      _G.program("xclip", "exit 1")
      _G.program("xsel", "exit 1")
      -- Neovim looks for a tool of its own again, as in a session without one
      vim.g.clipboard = nil
      vim.g.loaded_clipboard_provider = nil
      vim.cmd.runtime("autoload/provider/clipboard.vim")
      require("buffer_ctx").setup({})
      _G.name = "-über uns 100% $HOME [1].md"
      local folder = vim.fn.tempname() .. "/my notes"
      vim.fn.mkdir(folder, "p")
      vim.fn.chdir(folder)
      vim.fn.writefile({ "x" }, _G.name)
      vim.cmd("edit " .. vim.fn.fnameescape("./" .. _G.name))]],
      note = "a file with a minus, blanks, an umlaut, a percent sign, a variable and brackets in its name",
    },
    {
      expect = [[eq({ vim.fn.exepath("xclip"):find("/programs/", 1, true) ~= nil, vim.fn.has("clipboard") }, { true, 0 })]],
      note = "the programs are the stand-ins, and Neovim has no clipboard of its own",
    },
    { input = ":Copy filepath<CR><CR>" },
    {
      wait = [[_G.kept("clipboard") == _G.name]],
      note = "pasted outside, it is the name, unchanged",
    },
    {
      wait = [[on_screen("copied: -über uns 100% $HOME [1].md")]],
      note = "and the screen says so",
    },

    { input = ":Copy filepath absolute<CR><CR>" },
    {
      wait = [[_G.kept("clipboard") == vim.api.nvim_buf_get_name(0)]],
      note = "the whole path, the folder with the blank included",
    },

    {
      lua = [[_G.keep("clipboard", "from before")
      _G.program("wl-copy", "exit 1")
      vim.cmd("messages clear | mode")]],
      note = "the control: now every program fails",
    },
    { input = ":Copy filepath<CR><CR>" },
    {
      wait = [[on_screen("no clipboard provider")]],
      note = "the screen says that it did not work",
    },
    {
      expect = [[eq(_G.kept("clipboard"), "from before")]],
      note = "the clipboard has its old text",
    },
    { input = '<Esc>o<C-r><C-o>"<Esc>' },
    { wait = [[line() == _G.name]], note = "the unnamed register has the path all the same" },
  },
  manual = {
    "Once in a real SSH session: :Copy filepath, then paste in a program of the other machine",
  },
}
