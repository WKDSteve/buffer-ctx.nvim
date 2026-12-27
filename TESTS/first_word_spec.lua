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

  local ok, err = pcall(function()
    -- Controls: one word, and an escaped space, arrive whole.
    H.eq(run("Insert imagepaste shot"), "shot", "control: one word")
    H.eq(run("Insert imagepaste my\\ shot"), "my shot", "control: escaped space")

    -- Two words: the whole name, or nothing at all.
    local got = run("Insert imagepaste my shot")
    H.ok(got == "" or got == "my shot", "cut to the first word: images.paste got " .. got)
  end)

  package.loaded["images"] = real_images
  H.ok(ok, tostring(err))
end
