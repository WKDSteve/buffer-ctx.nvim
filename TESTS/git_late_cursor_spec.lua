-- TESTS/git_late_cursor_spec.lua -- the answer of git comes later: it is inserted where it was asked for, also when
-- the cursor has moved in that buffer by then.

return function(H)
  local api = vim.api
  local commands = require("buffer_ctx.commands")
  local git = require("buffer_ctx.ops.git")
  local real_get, real_notify = git.get_async, vim.notify
  local register = vim.fn.getreginfo('"')

  local answers, said = {}, {}
  git.get_async = function(_, on_done)
    answers[#answers + 1] = on_done
    return { stop = function() end }
  end
  vim.notify = function(msg)
    said[#said + 1] = tostring(msg)
  end

  local buf = api.nvim_create_buf(true, true)
  api.nvim_win_set_buf(0, buf)
  local function ask()
    api.nvim_buf_set_lines(buf, 0, -1, false, { "one ", "two", "three" })
    api.nvim_win_set_cursor(0, { 1, 3 })
    answers, said = {}, {}
    commands._dispatch("git", { "short" }, "cursor")
  end
  local function text()
    return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "|")
  end
  local ok, err = pcall(function()
    ask()
    answers[1]("abc1234")
    H.eq(text(), "oneabc1234 |two|three", "nothing moved: inserted at the cursor")
    H.eq(api.nvim_win_get_cursor(0)[2], 10, "and the cursor goes behind it")

    ask()
    api.nvim_win_set_cursor(0, { 3, 2 })
    answers[1]("abc1234")
    H.eq(text(), "oneabc1234 |two|three", "inserted where it was asked for")
    H.eq(api.nvim_win_get_cursor(0)[1], 3, "the cursor stays where it went")
    H.eq(api.nvim_win_get_cursor(0)[2], 2)

    ask()
    api.nvim_buf_set_lines(buf, 0, 1, false, {})
    answers[1]("abc1234")
    H.eq(text(), "two|three", "the line it was asked in is gone: nothing inserted")
    H.eq(vim.fn.getreg('"'), "abc1234", "the text is not lost")
    H.ok(table.concat(said):find("nothing inserted", 1, true) ~= nil, "said")
  end)

  git.get_async, vim.notify = real_get, real_notify
  vim.fn.setreg('"', register)
  api.nvim_win_set_buf(0, api.nvim_create_buf(true, false))
  pcall(api.nvim_buf_delete, buf, { force = true })
  if not ok then
    error(err, 0)
  end
end
