---@module 'buffer_ctx.util.notify'
--- The notifier of this plugin: lib.nvim's, with the prefix "[buffer-ctx] ", shown as a popup.

return require("lib.nvim.notify").create("[buffer-ctx]", { popup = true, source = "buffer-ctx" })
