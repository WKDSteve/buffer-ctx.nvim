---@diagnostic disable: duplicate-set-field, need-check-nil
-- TESTS/reveal_windows_spec.lua -- on Windows and WSL the path of the buffer
-- goes to a program as one argument, never through one that reads it as command text (cmd.exe, wslview). Nothing is
-- started: the platform, `vim.system` and `jobstart` are replaced.

---Run `fn` as on `os_name` ("windows"|"wsl"|"linux") and return the argv of what it started.
---@param os_name string
---@param fn fun()
---@return string[][]
local function started(os_name, fn)
  local seen = {}
  local real = {
    has = vim.fn.has,
    executable = vim.fn.executable,
    jobstart = vim.fn.jobstart,
    system = vim.system,
  }
  local names, saved = { "is_windows", "is_wsl", "is_macos" }, {}
  for _, name in ipairs(names) do
    saved[name] = package.loaded["lib.nvim.cross.platform." .. name]
    package.loaded["lib.nvim.cross.platform." .. name] = function()
      return name == "is_" .. os_name
    end
  end
  local flags =
    { win32 = os_name == "windows", wsl = os_name == "wsl", mac = false, macunix = false }
  vim.fn.has = function(feature)
    if flags[feature] ~= nil then
      return flags[feature] and 1 or 0
    end
    return real.has(feature)
  end
  vim.fn.executable = function()
    return 1
  end
  vim.fn.jobstart = function(argv)
    -- the program without its folder
    seen[#seen + 1] = vim.list_extend({ argv[1]:match("[^/\\]*$") }, argv, 2)
    return 1
  end
  vim.system = function(argv)
    seen[#seen + 1] = argv
    return { pid = 1 }
  end
  local ok, err = pcall(fn)
  vim.fn.has, vim.fn.executable, vim.fn.jobstart, vim.system =
    real.has, real.executable, real.jobstart, real.system
  for _, name in ipairs(names) do
    package.loaded["lib.nvim.cross.platform." .. name] = saved[name]
  end
  if not ok then
    error(err, 0)
  end
  return seen
end

return function(H)
  local real, preload = package.loaded["open"], package.preload["open"]
  package.loaded["open"] = nil
  package.preload["open"] = function()
    error("module 'open' not found")
  end
  local page = vim.fn.tempname() .. "/a&b/page.html"
  vim.fn.mkdir(vim.fs.dirname(page), "p")
  vim.fn.writefile({ "x" }, page)
  H.scratch(page)
  local path = vim.api.nvim_buf_get_name(0)
  for _, os_name in ipairs({ "windows", "linux" }) do
    local ok, err
    local seen = started(os_name, function()
      ok, err = require("buffer_ctx.ops.reveal").browser()
    end)
    H.eq(ok, true, os_name .. ": opened " .. tostring(err))
    H.eq(#seen, 1, os_name .. ": one program")
    if os_name == "windows" then
      H.ok(
        seen[1][1] == "explorer.exe" or seen[1][1] == "rundll32.exe",
        "windows: the program for files"
      )
      H.eq(seen[1][#seen[1]], (path:gsub("/", "\\")), "windows: the path as one argument")
    else
      H.eq(seen[1][1], "xdg-open", "linux: as before")
    end
  end
  package.loaded["open"], package.preload["open"] = real, preload
end
