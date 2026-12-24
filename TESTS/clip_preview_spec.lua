-- TESTS/clip_preview_spec.lua -- the preview of a long copied text does not end within an umlaut.

return function(H)
  local clip = require("buffer_ctx.util.clip")
  local lib = package.loaded["lib.nvim.cross.copy_to_clipboard"]
  package.loaded["lib.nvim.cross.copy_to_clipboard"] = function()
    return true
  end
  package.loaded["buffer_ctx.util.clip"] = nil
  local _, _, preview = require("buffer_ctx.util.clip").copy(("ä"):rep(61))
  package.loaded["lib.nvim.cross.copy_to_clipboard"] = lib
  package.loaded["buffer_ctx.util.clip"] = clip
  H.eq(preview, ("ä"):rep(57) .. "...", "whole characters")
end
