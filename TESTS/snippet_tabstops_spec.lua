-- TESTS/snippet_tabstops_spec.lua -- placeholders within placeholders and escaped dollar signs in a snippet body.

return function(H)
  local snippet = require("buffer_ctx.ops.snippet")
  ---@param body string
  ---@return string
  local function strip(body)
    local path = vim.fn.tempname()
    vim.fn.writefile({ vim.json.encode({ s = { prefix = "s", body = { body } } }) }, path)
    snippet.set_sources({ path })
    return (snippet.get("s") or {})[1]
  end
  H.eq(strip("a ${1:foo ${2:bar}} z$0"), "a foo bar z", "nested")
  H.eq(strip("cost \\$100, ${1:x}"), "cost $100, x", "escaped dollar sign")
  H.eq(strip("${1|x,y|} ${2}! $3{}"), "x ! {}", "choice, empty stops, plain braces")
  H.eq(
    strip("$NAME ${NAME} ${1:open"),
    "$NAME ${NAME} ${1:open",
    "variables and an unclosed one stay"
  )
  snippet.set_sources({})
end
