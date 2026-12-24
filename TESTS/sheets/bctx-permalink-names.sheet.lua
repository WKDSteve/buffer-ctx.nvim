-- Live check: `:Copy location remote` for a tracked file with a minus, blanks, an umlaut, a percent sign and a hash in
-- its name, against the Codeberg form of the link: every part is encoded, so the browser asks for this file and not
-- for the part before the `#`. A real git, no network: the page itself is bctx-permalink-codeberg-live. The control: a
-- file git does not know gives a message on the screen and leaves the clipboard alone.
return {
  id = "bctx.permalink-names",
  feature = "bctx.permalink",
  title = "buffer-ctx.nvim: :Copy location remote encodes the file name in the link, an untracked file has none",
  task = "buffer-ctx.nvim/manual-checklist-run",
  sizes = { { rows = 24, cols = 120 } },
  steps = {
    {
      lua = [[local notify = vim.notify
      dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua")
      vim.notify = notify -- the messages are looked for on the screen
      require("testing.sheet.words").setup({ only = { "on_screen" } })
      require("buffer_ctx").setup({})
      _G.sandbox()
      _G.git = function(...)
        local out = vim.fn.system(vim.list_extend({
          "git", "-c", "user.name=sheet", "-c", "user.email=sheet@example.test", "-c", "commit.gpgsign=false",
        }, { ... }))
        assert(vim.v.shell_error == 0, out)
        return vim.trim(out)
      end
      _G.git("init", "-q", "-b", "main")
      _G.git("remote", "add", "origin", "https://codeberg.org/owner/repo.git")
      _G.open("my docs/-über 100% #1.md", "one", "two")
      _G.git("add", ".")
      _G.git("commit", "-q", "-m", "first")
      _G.sha = _G.git("rev-parse", "HEAD")]],
      note = "a committed file with an odd name, origin on Codeberg",
    },
    { input = "j:Copy location remote<CR>" },
    {
      wait = [[_G.clip() == "https://codeberg.org/owner/repo/src/commit/" .. _G.sha
        .. "/my%20docs/-%C3%BCber%20100%25%20%231.md#L2"]],
      note = "blank, umlaut, percent sign and hash are encoded, the minus stays",
    },
    {
      lua = [[_G.open("my docs/new.md", "x"); vim.cmd("messages clear | mode")]],
      note = "the control: not in git",
    },
    { input = ":Copy location remote<CR>" },
    { wait = [[on_screen("not tracked")]], note = "the screen says so" },
    {
      expect = [[_G.has(_G.clip(), "%231.md#L2")]],
      note = "the clipboard has the link from before",
    },
  },
}
