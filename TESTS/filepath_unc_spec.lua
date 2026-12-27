-- TESTS/filepath_unc_spec.lua -- a file on a network share keeps both leading slashes in `:Copy filepath`.
-- Nothing looks at the share: the buffer name and its `:p` form are stand-ins.

return function(H)
  local filepath = require("buffer_ctx.ops.filepath")
  local name = "//server/share/dir/file.txt"
  local get_name, modify = vim.api.nvim_buf_get_name, vim.fn.fnamemodify
  vim.api.nvim_buf_get_name = function()
    return name
  end
  vim.fn.fnamemodify = function(path, mods)
    if path == name and (mods == ":p" or mods == ":.") then
      return name
    end
    return modify(path, mods)
  end

  local function get(args)
    return (filepath.get_path((filepath.parse_args(args))))
  end
  local ok, err = pcall(function()
    H.eq(get({ "abs" }), "//server/share/dir/file.txt", "abs")
    H.eq(get({}), "//server/share/dir/file.txt", "outside the cwd")
    H.eq(get({ "abs", "win" }), [[\\server\share\dir\file.txt]], "abs win")
    H.eq(get({ "abs", "1" }), "dir/file.txt", "a depth has no prefix")
    name = "/srv/file.txt"
    H.eq(get({ "abs" }), "/srv/file.txt", "one leading slash stays one")
  end)

  vim.api.nvim_buf_get_name, vim.fn.fnamemodify = get_name, modify
  if not ok then
    error(err, 0)
  end
end
