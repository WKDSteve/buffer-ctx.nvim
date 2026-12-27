-- TESTS/literal_walk_spec.lua — the scope=cwd table formatter: a folder called `$NAME` while that
-- variable is set is walked itself, not the folder the variable leads to. With a lib.nvim that has no
-- `fs.literal.dir` the walk still works.

return function(H)
  local eq = H.eq

  local function put(path, lines)
    vim.fn.mkdir(vim.fs.dirname(path, { expand_env = false }), "p")
    vim.fn.writefile(lines, path)
  end

  local table_fmt = require("buffer_ctx.format.table_fmt")
  local UNFORMATTED = { "| a | b |", "|-|-|", "| longer cell | c |" }
  local seeded = {}

  local function seed(folder, side)
    local path = folder .. "/" .. side .. ".md"
    put(path, UNFORMATTED)
    seeded[#seeded + 1] = { path = path, side = side }
  end

  local function walk(folder)
    assert(vim.uv.chdir(folder))
    for _, file in ipairs(seeded) do
      put(file.path, UNFORMATTED)
    end
    table_fmt.format_tables_in_scope({ scope = "cwd", confirm = false })
    local changed = {}
    for _, file in ipairs(seeded) do
      if not vim.deep_equal(vim.fn.readfile(file.path), UNFORMATTED) then
        changed[#changed + 1] = file.side
      end
    end
    table.sort(changed)
    return table.concat(changed, ",")
  end

  local expected = "literal"
  local plain_expected = "plain"

  local base = vim.fs.normalize(vim.fn.tempname(), { expand_env = false })
  local literal_dir, decoy, plain = base .. "/$LITWALK_SPEC", base .. "/decoy", base .. "/plain"
  local env, cwd = vim.env.LITWALK_SPEC, vim.uv.cwd()
  local MODULE = "lib.nvim.fs.literal"
  local loaded, preload = package.loaded[MODULE], package.preload[MODULE]
  vim.env.LITWALK_SPEC = "decoy"

  local ok, err = pcall(function()
    seed(literal_dir, "literal")
    seed(decoy, "decoy")
    seed(plain, "plain")
    eq(walk(literal_dir), expected, "a folder named $NAME is walked literally")

    -- a lib.nvim from before `dir`
    local older = vim.tbl_extend("force", {}, require(MODULE))
    older.dir = nil
    package.loaded[MODULE] = older
    eq(walk(plain), plain_expected, "an older lib.nvim: vim.fs.dir")

    -- no such module at all
    package.loaded[MODULE] = nil
    package.preload[MODULE] = function()
      error("module '" .. MODULE .. "' not found")
    end
    eq(walk(plain), plain_expected, "no lib.nvim.fs.literal: vim.fs.dir")
  end)

  package.loaded[MODULE], package.preload[MODULE] = loaded, preload
  vim.env.LITWALK_SPEC = env
  assert(vim.uv.chdir(cwd))
  vim.fn.delete(base, "rf")
  assert(ok, tostring(err))
end
