-- Live sheet: the hand check "the Codeberg permalink opens in the browser (no 404)" of
-- buffer-ctx.nvim/abnahme-runde-buffer-ctx-nvim-im-echten-editor. A real checkout of a public Codeberg repository at a
-- pinned commit gets `:Copy location remote`; the copied link is then requested with curl and has to answer 200,
-- while the same link with a path that does not exist answers 404 (so a 200 means something).
-- Pinned: Codeberg/Community at 7d55578694c587995e8ac43b7e7e236ecda4e00a, file README.md (a commit never changes).
-- Runs only with `testing sheets run --live`; in the suite, without --live and under CI it is a reported skip
-- (testing.nvim docs/SHEETS.md, "Live sheets"). No live.env: only the network is needed.
-- Left to the human (the abnahme keeps these): that the browser shows the file at the line.
return {
  id = "bctx.permalink-codeberg-live",
  title = "buffer-ctx.nvim: the :Copy location remote link of a real Codeberg checkout opens (200, not 404)",
  task = "buffer-ctx.nvim/abnahme-runde-buffer-ctx-nvim-im-echten-editor",
  judge = { "Open the copied link in the browser: it shows README.md at the pinned commit" },
  engine = "rpc",
  sizes = { { rows = 24, cols = 80 } },
  live = {
    hosts = { "codeberg.org" },
    programs = { "git", "curl" },
    cost = "one shallow git fetch and two HEAD requests to codeberg.org, no key",
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua")
      require("buffer_ctx").setup({})
      _G.sandbox()
      _G.sha = "7d55578694c587995e8ac43b7e7e236ecda4e00a"
      _G.git = function(...)
        local out = vim.fn.system(vim.list_extend({ "git" }, { ... }))
        assert(vim.v.shell_error == 0, out)
        return vim.trim(out)
      end
      _G.git("init", "-q", "-b", "main")
      _G.git("remote", "add", "origin", "https://codeberg.org/Codeberg/Community.git")
      _G.git("fetch", "-q", "--depth", "1", "origin", _G.sha)
      _G.git("checkout", "-q", "-B", "main", "FETCH_HEAD")
      _G.status = function(url)
        local res = vim.system({ "curl", "-s", "-o", vim.fn.has("win32") == 1 and "NUL" or "/dev/null", "-w", "%{http_code}", "-I", "-L", "--max-time", "20", url }):wait()
        return vim.trim(res.stdout or "")
      end
      vim.cmd("edit! " .. vim.fn.fnameescape(_G.root .. "/README.md"))
      vim.api.nvim_win_set_cursor(0, { 1, 0 })]],
      note = "a real checkout of Codeberg/Community at the pinned commit, README.md open on line 1",
    },
    { expect = [[_G.git("rev-parse", "HEAD") == _G.sha]], note = "HEAD is the pinned commit" },
    { keys = ":Copy location remote<CR>" },
    {
      wait = [[_G.clip() == "https://codeberg.org/Codeberg/Community/src/commit/" .. _G.sha .. "/README.md#L1"]],
      note = "the link has the Codeberg form src/commit/<sha>/<path>#L<n>",
    },
    {
      expect = [[_G.status((_G.clip():gsub("#.*$", ""))) == "200"]],
      note = "requested for real, the link answers 200",
    },
    {
      expect = [[_G.status("https://codeberg.org/Codeberg/Community/src/commit/" .. _G.sha .. "/no-such-file.md") == "404"]],
      note = "control: a path that does not exist answers 404",
    },
  },
}
