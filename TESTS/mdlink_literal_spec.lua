-- TESTS/mdlink_literal_spec.lua -- `%NAME%` and `~` in the name of a file are part of the name. markdown.nvim's
-- `for_paths` expands them (it is made for typed paths), so `:Copy mdlink` put the value of a variable into the link.

return function(H)
  local expand_path = require("lib.nvim.cross.fs.expand_path")
  local md = require("buffer_ctx.ops.markdown_link")
  local key = "markdown.commands.markdown_links"
  local original = package.loaded[key]
  -- as markdown.nvim does it: every path is expanded before it is wrapped
  package.loaded[key] = {
    for_paths = function(paths)
      local path = expand_path(paths[1])
      return ("[%s](%s)"):format(vim.fn.fnamemodify(path, ":t"), path)
    end,
  }
  vim.env.BCTX_MDLINK_VALUE = "not-for-the-link"

  local ok, err = pcall(function()
    H.eq(
      md.build("notes/%BCTX_MDLINK_VALUE%.md"),
      "[%BCTX_MDLINK_VALUE%.md](notes/%BCTX_MDLINK_VALUE%.md)",
      "a %NAME% in the file name stays"
    )
    H.eq(md.build("~/x.md"), "[x.md](~/x.md)", "a folder called ~ stays")
    H.eq(md.build("notes/x.md"), "[x.md](notes/x.md)", "a plain path still goes to markdown.nvim")
  end)

  vim.env.BCTX_MDLINK_VALUE = nil
  package.loaded[key] = original
  if not ok then
    error(err, 0)
  end
end
