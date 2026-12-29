---@diagnostic disable: duplicate-set-field
-- TESTS/reveal_names_spec.lua -- :OpenInBrowser without open.nvim opens the file of the buffer under its real name:
-- `$NAME` in it is no variable, a dash in front is no option, and the value of a variable never gets into a URL.
-- The real `vim.ui.open` runs; the platform, `vim.system` and `jobstart` are replaced, so nothing is started.

local uv = vim.uv or vim.loop

return function(H)
  if vim.fn.has("win32") == 1 then
    print(
      "n/a  the paths of macOS and Linux; on Windows lib.nvim's cross.open_default opens the file"
    )
    return
  end

  local os_name ---@type "mac"|"linux"
  local seen = {} ---@type string[][]
  local function record(argv)
    seen[#seen + 1] = argv
    return { pid = 1 }
  end

  local real = {
    has = vim.fn.has,
    executable = vim.fn.executable,
    jobstart = vim.fn.jobstart,
    system = vim.system,
    open = package.loaded["open"],
    preload = package.preload["open"],
    cwd = assert(uv.cwd()),
  }
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir .. "/$BCTX_NAMES", "p")
  dir = vim.fs.normalize(assert(uv.fs_realpath(dir)))

  ---What the opener gets for the buffer called `name`.
  ---@param name string
  ---@return string
  local function opened(name)
    seen = {}
    H.scratch(name)
    local ok, err = require("buffer_ctx.ops.reveal").browser()
    vim.cmd("bwipeout!")
    H.eq(ok, true, os_name .. ": " .. name .. ": opened: " .. tostring(err))
    H.eq(#seen, 1, os_name .. ": " .. name .. ": one program")
    H.eq(#seen[1], 2, os_name .. ": " .. name .. ": one argument")
    H.eq(seen[1][1], os_name == "mac" and "open" or "xdg-open", os_name .. ": the program")
    return seen[1][2]
  end

  local passed, why = pcall(function()
    vim.env.BCTX_NAMES = "value"
    package.loaded["open"] = nil
    package.preload["open"] = function()
      error("module 'open' not found")
    end
    vim.fn.has = function(feature)
      if feature == "win32" or feature == "wsl" then
        return 0
      elseif feature == "mac" or feature == "macunix" then
        return os_name == "mac" and 1 or 0
      end
      return real.has(feature)
    end
    vim.fn.executable = function()
      return 1
    end
    vim.fn.jobstart, vim.system = record, record
    uv.chdir(dir)

    local names = { "$BCTX_NAMES.html", "$BCTX_NAMES/a #%41.html" }
    for _, name in
      ipairs(vim.list_extend({ "value.html", "-name.html", "$BCTX_UNSET.html" }, names))
    do
      vim.fn.writefile({ "x" }, dir .. "/" .. name)
    end

    for _, system in ipairs({ "mac", "linux" }) do
      os_name = system
      for _, name in ipairs(names) do
        local got = opened(dir .. "/" .. name)
        H.match(got, "^file:///", os_name .. ": an address, which nothing expands")
        H.eq(
          require("lib.nvim.uri").to_fname(got),
          dir .. "/" .. name,
          os_name .. ": the file itself"
        )
      end
      H.eq(
        opened("/" .. dir .. "/" .. names[1]),
        opened(dir .. "/" .. names[1]),
        os_name .. ": two slashes in front name no host"
      )
      for _, name in ipairs({ "value.html", "-name.html", "$BCTX_UNSET.html" }) do
        H.eq(opened(name), dir .. "/" .. name, os_name .. ": the absolute path as it is")
      end
      local url = "https://example.test/$BCTX_NAMES?q=${BCTX_NAMES}"
      H.eq(opened(url), url, os_name .. ": a URL as it is")
    end
  end)

  uv.chdir(real.cwd)
  vim.fn.has, vim.fn.executable, vim.fn.jobstart, vim.system =
    real.has, real.executable, real.jobstart, real.system
  package.loaded["open"], package.preload["open"] = real.open, real.preload
  vim.env.BCTX_NAMES = nil
  vim.fn.delete(dir, "rf")
  if not passed then
    error(why, 0)
  end
end
