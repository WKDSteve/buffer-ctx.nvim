-- TESTS/path_names_spec.lua -- names and folders that are ordinary on Linux, against the real git: `[1].txt` beside
-- `1.txt`, a file and a root reached through a link (dotfiles), a file called `$HOME.md`.

return function(H)
  if vim.fn.has("win32") == 1 or vim.fn.executable("git") == 0 then
    return
  end
  local location = require("buffer_ctx.ops.location")
  local filepath = require("buffer_ctx.ops.filepath")

  local base = vim.fn.tempname()
  vim.fn.mkdir(base .. "/repo/sub", "p")
  base = assert(vim.uv.fs_realpath(base))
  local repo = base .. "/repo"

  local function git(...)
    local argv = { "git", "-C", repo, "-c", "user.name=t", "-c", "user.email=t@example.com" }
    vim.list_extend(argv, { "-c", "commit.gpgsign=false", ... })
    local res = vim.system(argv):wait()
    assert(res.code == 0, res.stderr)
  end
  for _, name in ipairs({ "1.txt", "[1].txt" }) do
    vim.fn.writefile({ "one" }, repo .. "/sub/" .. name)
  end
  git("init", "-q", "-b", "main")
  git("add", ".")
  git("commit", "-qm", "one")
  git("remote", "add", "origin", "https://github.com/owner/repo.git")

  local function edit(path)
    -- one inode is one buffer: without this the linked file keeps its first name
    vim.cmd("silent! %bwipeout!")
    vim.cmd("edit! " .. vim.fn.fnameescape(path))
  end

  edit(repo .. "/sub/[1].txt")
  H.match(
    tostring(location.get_remote(1, 1)),
    vim.pesc("/sub/%5B1%5D.txt#L1"),
    "location remote links [1].txt, not 1.txt"
  )

  assert(vim.uv.fs_symlink(repo .. "/sub/1.txt", base .. "/linked.txt"))
  edit(base .. "/linked.txt")
  H.match(
    tostring(location.get_remote(1, 1)),
    vim.pesc("/sub/1.txt#L1"),
    "location remote of a linked file"
  )
  H.eq(require("buffer_ctx.ops.git").get("branch"), "main", "git branch of a linked file")

  local saved = vim.env.REPOS_DIR
  assert(vim.uv.fs_symlink(repo, base .. "/repos"))
  vim.env.REPOS_DIR = base .. "/repos"
  edit(repo .. "/sub/1.txt")
  local got = filepath.get_path({ mode = "repos" })
  vim.env.REPOS_DIR = saved
  H.eq(got, "sub/1.txt", "a $REPOS_DIR that is a link")

  local file = base .. "/$HOME.md"
  vim.fn.writefile({ "|a|b|", "|-|-|", "|1|2|" }, file)
  local ok, err = require("buffer_ctx.format.table_fmt").format_tables_in_scope({ scope = file })
  H.ok(ok, "table scope=<path> takes the literal name: " .. tostring(err))
  H.ok(vim.fn.readfile(file)[1] ~= "|a|b|", "and formats that file")

  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(base, "rf")
end
