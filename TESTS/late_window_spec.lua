-- TESTS/late_window_spec.lua -- a prompt stays open while another window is entered: its answer goes where it was
-- asked for, the focus stays, and nothing is inserted when that place is gone.

return function(H)
  local api = vim.api
  local eq, ok = H.eq, H.ok
  local commands = require("buffer_ctx.commands")
  local snippet = require("buffer_ctx.ops.snippet")
  local home = api.nvim_get_current_win()
  local hidden, register = vim.o.hidden, vim.fn.getreginfo('"')
  local real = {
    kit = package.loaded["ui.kit"],
    get = snippet.get,
    list = snippet.list_keys,
    notify = vim.notify,
  }
  vim.o.hidden = true

  -- the kit as it is seen from here: the answer comes later; a cancel is `on_cancel`
  local open
  local function opened(o)
    open = o
    return {}
  end
  package.loaded["ui.kit"] = { input = opened, select = opened, form = opened }
  snippet.list_keys = function()
    return { "one" }
  end
  snippet.get = function()
    return { "snip" }
  end
  local said
  vim.notify = function(msg)
    said[#said + 1] = tostring(msg)
  end

  local bufs = {}
  local a, b
  local function fresh(lines)
    api.nvim_set_current_win(home)
    vim.cmd("silent! only!")
    said = {}
    a, b = { buf = api.nvim_create_buf(true, true) }, { buf = api.nvim_create_buf(true, true) }
    vim.list_extend(bufs, { a.buf, b.buf })
    for t, tag in pairs({ [a] = "a", [b] = "b" }) do
      api.nvim_buf_set_lines(t.buf, 0, -1, false, lines or { tag .. "1", tag .. "2", tag .. "3" })
    end
    b.win = home
    api.nvim_win_set_buf(home, b.buf)
    vim.cmd("split")
    a.win = api.nvim_get_current_win()
    api.nvim_win_set_buf(a.win, a.buf)
    api.nvim_win_set_cursor(a.win, { 2, 0 })
  end
  local function text(t)
    return table.concat(api.nvim_buf_get_lines(t.buf, 0, -1, false), "|")
  end
  local function marks(buf)
    return #api.nvim_buf_get_extmarks(
      buf,
      api.nvim_create_namespace("lib.nvim.buffer.hold"),
      0,
      -1,
      {}
    )
  end

  local ways = {
    snippet = {
      args = { "snippet" },
      answer = function()
        open.on_select("one", 1)
      end,
      want = "snip",
    },
    ["boilerplate picker"] = {
      args = { "boilerplate" },
      answer = function()
        open.on_select(nil, 1)
      end,
      want = table.concat(require("buffer_ctx.ops.boilerplate").get("lua-module"), "|"),
    },
    ["guard form"] = {
      args = { "boilerplate", "guard-clause" },
      answer = function()
        open.on_submit({ condition = "ready", negation = "n" })
      end,
      want = table.concat(
        require("buffer_ctx.ops.boilerplate.templates.guard").guard("ready", false),
        "|"
      ),
    },
  }

  for what, way in pairs(ways) do
    local function ask()
      commands._dispatch(way.args[1], { way.args[2] }, "insert")
    end
    local function detour(before)
      fresh()
      ask()
      api.nvim_set_current_win(b.win)
      if before then
        before()
      end
      way.answer()
      eq(text(b), "b1|b2|b3", what .. ": the other buffer")
      eq(api.nvim_get_current_win(), b.win, what .. ": the focus stays")
      if api.nvim_buf_is_valid(a.buf) then
        eq(marks(a.buf), 0, what .. ": no mark is left")
      end
    end
    detour()
    eq(text(a), "a1|" .. way.want .. "|a2|a3", what .. ": inserted where it was asked for")
    eq(
      api.nvim_win_get_cursor(a.win)[1],
      3 + select(2, way.want:gsub("|", "")),
      what .. ": the cursor there"
    )

    detour(function()
      api.nvim_buf_set_lines(a.buf, 0, 0, false, { "a0" })
    end)
    eq(text(a), "a0|a1|" .. way.want .. "|a2|a3", what .. ": the place moves with the text")

    detour(function()
      api.nvim_win_close(a.win, true)
    end)
    eq(text(a), "a1|" .. way.want .. "|a2|a3", what .. ": window closed, still in the buffer")

    local gone = {
      ["line deleted"] = function()
        api.nvim_buf_set_lines(a.buf, 1, 2, false, {})
      end,
      ["line deleted, undone"] = function()
        api.nvim_buf_call(a.buf, function()
          vim.cmd("let &undolevels = &undolevels | silent 2delete _ | silent undo")
        end)
      end,
      ["all replaced"] = function()
        api.nvim_buf_set_lines(a.buf, 0, -1, false, { "x", "y", "z" })
      end,
      ["not modifiable"] = function()
        vim.bo[a.buf].modifiable = false
      end,
      ["buffer closed"] = function()
        api.nvim_buf_delete(a.buf, { force = true })
      end,
    }
    for why, before in pairs(gone) do
      vim.fn.setreg('"', "")
      local left
      detour(function()
        before()
        left = api.nvim_buf_is_valid(a.buf) and text(a)
      end)
      eq(
        api.nvim_buf_is_valid(a.buf) and text(a),
        left,
        what .. ", " .. why .. ": nothing inserted"
      )
      ok(
        table.concat(said):find("nothing inserted", 1, true) ~= nil,
        what .. ", " .. why .. ": said"
      )
      ok(#vim.fn.getreg('"') > 0, what .. ", " .. why .. ": the text is not lost")
    end

    fresh()
    ask()
    ok(marks(a.buf) > 0, what .. ": held")
    open.on_cancel()
    eq(marks(a.buf), 0, what .. ": a cancel leaves no mark")
  end

  -- the Telescope picker: it is closed by then, the form of a template is not
  local fakes, enter = {
    ["telescope"] = {
      register_extension = function(ext)
        return ext
      end,
    },
    ["telescope.pickers"] = {
      new = function(_, o)
        o.attach_mappings(1)
        return { find = function() end }
      end,
    },
    ["telescope.finders"] = { new_table = function() end },
    ["telescope.config"] = { values = { generic_sorter = function() end } },
    ["telescope.previewers"] = { new_buffer_previewer = function() end },
    ["telescope.actions"] = { close = function() end },
    ["telescope.actions.state"] = {
      get_current_picker = function()
        return {
          get_selection = function()
            return { value = "guard-clause" }
          end,
        }
      end,
    },
  }
  fakes["telescope.actions"].select_default = {
    replace = function(_, f)
      enter = f
    end,
  }
  for name, mod in pairs(fakes) do
    fakes[name], package.loaded[name] = package.loaded[name] or false, mod
  end
  package.loaded["telescope._extensions.buffer_ctx"] = nil
  fresh()
  require("telescope._extensions.buffer_ctx").exports.boilerplate({})
  enter()
  api.nvim_set_current_win(b.win)
  open.on_submit({ condition = "ready", negation = "n" })
  eq(
    text(a),
    "a1|" .. ways["guard form"].want .. "|a2|a3",
    "telescope: inserted where it was asked for"
  )
  eq(text(b), "b1|b2|b3", "telescope: the other buffer")
  eq(marks(a.buf), 0, "telescope: no mark is left")
  package.loaded["telescope._extensions.buffer_ctx"] = nil
  for name, mod in pairs(fakes) do
    package.loaded[name] = mod or nil
  end

  -- :Format column without a number: two prompts, then the asked selection
  local align = require("buffer_ctx.format.column_align")
  local function ask_align(keys)
    fresh({ "ab cd", "ab cd" })
    for _, t in ipairs({ b, a }) do
      api.nvim_set_current_win(t.win)
      api.nvim_win_set_cursor(t.win, { 1, 3 })
      vim.cmd.normal({ keys .. "\27", bang = true })
    end
    align.align_interactive()
    api.nvim_set_current_win(b.win)
  end
  local function answer_align()
    open.on_submit("8")
    open.on_submit(".")
    eq(text(b), "ab cd|ab cd", "align: the other buffer")
    eq(api.nvim_get_current_win(), b.win, "align: the focus stays")
  end
  for keys, want in pairs({ v = "ab ....cd|ab cd", ["\22j"] = "ab ....cd|ab ....cd" }) do
    ask_align(keys)
    answer_align()
    eq(text(a), want, "align: the asked selection")

    ask_align(keys)
    api.nvim_buf_set_lines(a.buf, 0, 0, false, { "new" })
    answer_align()
    eq(text(a), "new|" .. want, "align: moved lines")

    ask_align(keys)
    api.nvim_win_close(a.win, true)
    answer_align()
    eq(text(a), want, "align: window closed")

    for _, col in ipairs({ 0, 4 }) do
      ask_align(keys)
      api.nvim_buf_set_text(a.buf, 0, col, 0, col, { "x" })
      local left = text(a)
      answer_align()
      eq(text(a), left, "align: a changed line stays")
      ok(table.concat(said):find("nothing aligned", 1, true) ~= nil, "align: said")
    end

    ask_align(keys)
    open.on_cancel()
    eq(marks(a.buf), 0, "align: a cancel leaves no mark")
    ask_align(keys)
    open.on_submit("8")
    open.on_cancel()
    eq(marks(a.buf), 0, "align: a cancel of the second prompt leaves none either")
  end

  package.loaded["ui.kit"] = real.kit
  snippet.get, snippet.list_keys, vim.notify = real.get, real.list, real.notify
  api.nvim_set_current_win(home)
  vim.cmd("silent! only!")
  api.nvim_win_set_buf(home, api.nvim_create_buf(true, false))
  for _, buf in ipairs(bufs) do
    pcall(api.nvim_buf_delete, buf, { force = true })
  end
  vim.fn.setreg('"', register)
  vim.o.hidden = hidden
end
