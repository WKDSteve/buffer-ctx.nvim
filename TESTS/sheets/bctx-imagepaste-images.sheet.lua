-- Live check: `:Insert imagepaste` with the real images.nvim: the picture is written beside the note and its link
-- stands at the cursor. The clipboard programs of Linux and macOS are stand-ins that answer with a small PNG
-- (_programs.lua), so the clipboard of the machine is neither read nor filled. Names with a minus, blanks, an umlaut and
-- a percent sign, the three forms of the path, the question for a name with an answer and with Esc, and a note that
-- was never saved. The control: a clipboard without a picture writes no file and no link.
-- Without `feature`: on Windows images.nvim asks a PowerShell worker, which no `sh` stand-in can be.
return {
  id = "bctx.imagepaste-images",
  title = "buffer-ctx.nvim: :Insert imagepaste with the real images.nvim: file and link, names, path forms, Esc, no image",
  task = "buffer-ctx.nvim/manual-checklist-run",
  sizes = { { rows = 24, cols = 300 } },
  requires = {
    { lua = [[vim.fn.has("win32") == 0]], reason = "the stand-ins are sh scripts" },
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua").add_deps("images.nvim")]],
      reason = "images.nvim is not beside this repository",
    },
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua")
      -- the messages are looked for on the screen, the helpers only record them
      vim.notify = function(msg)
        vim.api.nvim_echo({ { msg } }, true, {})
      end
      require("testing.sheet.words").setup({ only = { "on_screen", "noted", "floats" }, override = true })
      dofile(vim.fn.getcwd() .. "/TESTS/sheets/_programs.lua")
      -- the smallest PNG: one pixel, with zero bytes and a CR LF in it
      _G.png = vim.base64.decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")
      _G.keep("picture", _G.png)
      _G.program("wl-paste", 'cat "$D/picture"')
      _G.program("xclip", "exit 1")
      _G.program("pngpaste", 'cat "$D/picture" > "$1"')
      _G.asked_program = vim.fn.has("mac") == 1 and "pngpaste" or "wl-paste"
      require("images").setup({ paste = { link_cursor = { startinsert = false } } })
      require("buffer_ctx").setup({})
      _G.sandbox()
      vim.env.REPOS_DIR = _G.root
      _G.open("my notes/über uns.md", "# note", "")
      vim.api.nvim_win_set_cursor(0, { 2, 0 })
      _G.shot = function(name)
        local fd = io.open(_G.root .. "/my notes/assets/" .. name, "rb")
        local bytes = fd and fd:read("*a")
        if fd then
          fd:close()
        end
        return bytes == _G.png
      end
      _G.linked = function(path)
        return _G.text():find("![](" .. path .. ")", 1, true) ~= nil
      end
      _G.files = function()
        return #vim.fn.globpath(_G.root, "**/*.png", false, true)
      end]],
      note = "a saved note in a folder with a blank; a picture is in the clipboard",
    },
    {
      expect = [[vim.fn.exepath(_G.asked_program):find("/programs/", 1, true) ~= nil]],
      note = "the clipboard program is the stand-in",
    },

    { input = ":Insert imagepaste shot-01<CR>" },
    {
      wait = [[_G.text() == "# note\n![](assets/shot-01.png)"]],
      note = "the link at the cursor, with the name given, without a question",
    },
    {
      expect = [[_G.shot("shot-01.png") and on_screen("![](assets/shot-01.png)")]],
      note = "the file, byte for byte",
    },

    { input = "<Esc>ggdGi# note<CR><Esc>" },
    { wait = [[_G.text() == "# note\n"]] },
    { input = ":Insert imagepaste<CR>" },
    {
      wait = [[_G.text():match("^# note\n!%[%]%(assets/über%%20uns%-%d+%.png%)$") ~= nil]],
      note = "without a name: the one images.nvim makes from the note's",
    },
    { expect = [[_G.eq(_G.files(), 2)]], note = "a second file" },

    { input = "<Esc>Go<Esc>:Insert imagepaste -Bild\\ 100%\\ größer path=absolute<CR>" },
    {
      wait = [[_G.linked(_G.root .. "/my%20notes/assets/-Bild%20100%25%20größer.png")]],
      note = "path=absolute, a name with a minus, blanks, a percent sign and umlauts",
    },
    { expect = [[_G.shot("-Bild 100% größer.png")]], note = "it is on disk under that name" },
    { input = "<Esc>Go<Esc>:Insert imagepaste two path=repos<CR>" },
    {
      wait = [[_G.linked("my%20notes/assets/two.png")]],
      note = "path=repos: from $REPOS_DIR on",
    },
    { input = "<Esc>Go<Esc>:Insert imagepaste three path=relative<CR>" },
    { wait = [[_G.linked("assets/three.png")]], note = "path=relative" },

    {
      lua = [[require("images.config").get().paste.ask_filename = true
      _G.before, _G.count = _G.text(), _G.files()]],
      note = "images.nvim set to ask for the name",
    },
    { input = "<Esc>:Insert imagepaste<CR>" },
    { wait = [[on_screen("File name")]], note = "the question is on the screen" },
    { input = "<Esc><Esc>" },
    { wait = [[floats() == 0 and noted("cancelled")]], note = "Esc: cancelled" },
    {
      expect = [[_G.eq(_G.text(), _G.before) and _G.eq(_G.files(), _G.count)]],
      note = "no link and no file",
    },
    { input = "<Esc>Go<Esc>:Insert imagepaste<CR>" },
    { wait = [[on_screen("File name")]] },
    { input = "<C-u>typed<CR>" },
    { wait = [[_G.linked("assets/typed.png")]], note = "the typed name" },

    {
      lua = [[require("images.config").get().paste.ask_filename = false
      _G.program("wl-paste", "echo 'No selection' >&2; exit 1")
      _G.program("pngpaste", "echo 'No selection' >&2; exit 1")
      _G.before, _G.count = _G.text(), _G.files()
      vim.cmd("messages clear | mode")]],
      note = "the control: no picture in the clipboard",
    },
    { input = "<Esc>:Insert imagepaste none<CR>" },
    { wait = [[on_screen("could not read the clipboard")]], note = "images.nvim says so" },
    { expect = [[not noted("[buffer-ctx")]], note = "and buffer-ctx.nvim adds nothing" },
    {
      expect = [[_G.eq(_G.text(), _G.before) and _G.eq(_G.files(), _G.count)]],
      note = "no link and no file",
    },

    { lua = [[_G.program("wl-paste", 'cat "$D/picture"'); vim.cmd("messages clear | mode")]] },
    { input = "<CR><Esc>:enew!<CR>:Insert imagepaste lost<CR>" },
    {
      wait = [[on_screen("save it first")]],
      note = "a buffer without a file: the image has no folder to go to",
    },
    {
      expect = [[_G.eq(_G.text(), "") and _G.eq(_G.files(), _G.count)]],
      note = "no link and no file",
    },
  },
  manual = {
    "Once with a real screenshot in the clipboard (Windows above all: its PowerShell worker has no stand-in here): the same",
  },
}
