-- TESTS/first_word_spec.lua -- a file name typed with a space must not be cut to its first word.
--
-- `:Insert imagepaste my shot` must either hand "my shot" to images.nvim or be refused; it must never hand over
-- "my" (and so replace an existing my.png). Driven through the real `:Insert` command; `images` is a recorder, so
-- the clipboard is not read and nothing is written.

---@param H table harness from TESTS/harness.lua
return function(H)
  local calls = {} ---@type string[]
  local real_images = package.loaded["images"]
  package.loaded["images"] = {
    paste = function(name)
      calls[#calls + 1] = tostring(name)
    end,
  }
  require("buffer_ctx.commands").register()

  ---@param cmd string
  ---@return string
  local function run(cmd)
    calls = {}
    -- A refusal may surface as an error of the command; the recorded calls are the verdict.
    pcall(vim.cmd, cmd)
    return table.concat(calls, " ; ")
  end

  -- Surplus words: refused, and nothing is read or put anywhere.
  local env = require("buffer_ctx.ops.env")
  local annotation = require("buffer_ctx.ops.annotation")
  local real_get, real_annotation = env.get, annotation.get
  env.get = function(var)
    calls[#calls + 1] = "env|" .. tostring(var)
    return nil, "double"
  end
  annotation.get = function(kind, args)
    calls[#calls + 1] = kind .. "|" .. table.concat(args, "|")
    return nil, "double", true
  end

  local ok, err = pcall(function()
    H.eq(run("Insert env PATH"), "env|PATH", "control: one word")
    for _, cmd in ipairs({
      "Insert env PATH HOME",
      "Copy env PATH HOME",
      "Insert annotation module now",
    }) do
      H.eq(run(cmd), "", "surplus: nothing runs for " .. cmd)
    end
    H.eq(
      run("Insert annotation field n string | nil"),
      "field|n|string | nil",
      "a type with blanks"
    )
    H.eq(
      run("Insert annotation return string | nil"),
      "return|string | nil",
      "a return type with blanks"
    )

    -- `:Format` and `:Mark` refuse surplus words too.
    require("buffer_ctx.format").setup()
    local mark = require("buffer_ctx.mark")
    mark.setup()
    local real_clear = mark.clear
    mark.clear = function()
      calls[#calls + 1] = "mark.clear"
      return 0
    end
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a   " })
    vim.cmd("Format trim now")
    H.eq(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1], "a   ", "surplus: trim changes nothing")
    vim.cmd("Format trim")
    H.eq(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1], "a", "control: trim")
    H.eq(run("Mark clear"), "mark.clear", "control: mark clear")
    H.eq(run("Mark clear todo now"), "", "surplus: nothing is cleared")
    mark.clear = real_clear

    -- Controls: one word, and an escaped space, arrive whole.
    H.eq(run("Insert imagepaste shot"), "shot", "control: one word")
    H.eq(run("Insert imagepaste my\\ shot"), "my shot", "control: escaped space")

    -- Two words: the whole name, or nothing at all.
    local got = run("Insert imagepaste my shot")
    H.ok(got == "" or got == "my shot", "cut to the first word: images.paste got " .. got)
  end)

  package.loaded["images"] = real_images
  env.get, annotation.get = real_get, real_annotation
  H.ok(ok, tostring(err))
end
