-- TESTS/sheets/_programs.lua -- stand-ins for clipboard programs that do what the sheet's `fakes` cannot: keep what
-- comes in on standard input, and answer with a picture. Not a sheet; loaded with `dofile` after _helpers.lua. `sh`
-- scripts, so not on Windows. They are the only thing on the PATH besides a few links to harmless tools: a program
-- that has no stand-in here is not found, and the clipboard of the machine is out of reach.

local uv = vim.uv
local dir = vim.fs.normalize(uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")))
  .. "/programs"
vim.fn.mkdir(dir .. "/bin", "p")

for _, name in ipairs({ "sh", "cat", "git", "uname", "env" }) do
  local path = vim.fn.exepath(name)
  if path ~= "" then
    uv.fs_symlink(path, dir .. "/bin/" .. name)
  end
end

---Put the program `name` on the PATH: it writes its arguments to `<name>.args`, a line each, then runs `script`.
---@param name string
---@param script string `$D` is the folder of the stand-ins' files.
function _G.program(name, script)
  local path = dir .. "/bin/" .. name
  vim.fn.writefile({
    "#!/bin/sh",
    "D='" .. dir .. "'",
    [[for a in "$@"; do printf '%s\n' "$a"; done > "$D/]] .. name .. [[.args"]],
    script,
  }, path)
  vim.fn.setfperm(path, "rwx------")
end

---The bytes of a file of the stand-ins, nil when it was not written.
---@param name string
---@return string|nil
function _G.kept(name)
  local fd = io.open(dir .. "/" .. name, "rb")
  local text = fd and fd:read("*a")
  if fd then
    fd:close()
  end
  return text
end

---@param name string
---@param bytes string
function _G.keep(name, bytes)
  local fd = assert(io.open(dir .. "/" .. name, "wb"))
  fd:write(bytes)
  fd:close()
end

-- No display and no tmux: Neovim finds no clipboard tool of its own, and none could reach a real clipboard.
for _, name in ipairs({ "DISPLAY", "WAYLAND_DISPLAY", "TMUX", "SSH_TTY" }) do
  vim.env[name] = nil
end
vim.env.PATH = dir .. "/bin"
