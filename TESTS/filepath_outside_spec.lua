-- TESTS/filepath_outside_spec.lua -- a file outside the working directory is copied with its whole path, first slash
-- included.

return function(H)
  if vim.fn.has("win32") == 1 then
    return
  end
  local filepath = require("buffer_ctx.ops.filepath")
  H.scratch("/srv/data/x.conf")
  H.eq(filepath.get_path({ mode = "cwd", format = "unix" }), "/srv/data/x.conf", "cwd")
  H.eq(filepath.get_path({ mode = "nvim", format = "unix" }), "/srv/data/x.conf", "nvim")
  H.eq(
    filepath.get_path({ mode = "cwd", format = "unix", depth = 1 }),
    "data/x.conf",
    "a depth cuts it"
  )
end
