-- Live check: marks the way Neovim 0.9 gets them, drawn over the text instead of in the sign column, on a newer Neovim
-- that says it is one: `has("nvim-0.10")` answers 0 here, the code behind it is the plugin's own. The mark moves on to
-- the next line when its line is deleted. The control: the same keys with the answer of this Neovim put a sign beside
-- the text, and it goes with its line.
return {
  id = "bctx.mark-overlay",
  feature = "bctx.mark",
  title = "buffer-ctx.nvim: without the extmarks of 0.10 a mark is drawn over the text and slides on when its line goes",
  task = "buffer-ctx.nvim/manual-checklist-run",
  sizes = { { rows = 12, cols = 60 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua")
      require("testing.sheet.words").setup({ only = { "on_screen" } })
      _G.has_real = vim.fn.has
      vim.fn.has = function(feature)
        return feature == "nvim-0.10" and 0 or _G.has_real(feature)
      end
      require("buffer_ctx").setup({})
      _G.fresh("first", "second", "third")]],
      note = "an editor that says it has no 0.10",
    },
    { input = "j<S-m>" },
    { wait = [[on_screen("●econd")]], note = "the mark lies over the first letter of the line" },
    { input = "dd" },
    { wait = [[on_screen("●hird")]], note = "its line deleted, it is on the next one" },
    { input = ":Mark clear<CR>" },
    {
      wait = [[on_screen("third") and not on_screen("●")]],
      note = "and :Mark clear takes it away",
    },

    {
      lua = [[vim.fn.has = _G.has_real; _G.fresh("first", "second", "third")]],
      note = "the control",
    },
    { input = "j<S-m>" },
    { wait = [[on_screen("● second")]], note = "beside the text" },
    { input = "dd" },
    { wait = [[on_screen("third") and not on_screen("●")]], note = "it goes with its line" },
  },
}
