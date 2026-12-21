local M = require("tests.mocks.moneymoney")
local count, failed = 0, 0
local function test(name, fn)
  count = count + 1
  local ok, err = pcall(function()
    M.reset()
    fn()
    assert(not M.unexpected, "unplanned network call")
    assert(#M.queue == 0, "unused response")
    for _, call in ipairs(M.calls) do
      assert(call.url:match("^https://api%.enablebanking%.com/"))
      assert(call.method == "GET" or call.method == "POST")
      assert(call.headers.Accept == "application/json" and call.headers.Authorization:match("^Bearer "))
    end
  end)
  if ok then print("ok  " .. name)
  else
    failed = failed + 1
    print("FAIL  " .. name .. "  " .. tostring(err))
  end
end

local function has(s, expected)
  assert(type(s) == "string" and s:find(expected, 1, true), "expected " .. expected .. ", got " .. tostring(s))
end

for _, group in ipairs({"auth", "accounts", "transactions"}) do
  assert(loadfile("tests/test_" .. group .. ".lua"))(test, M, M.F, has)
end
print(("%d passed, %d failed"):format(count - failed, failed))
if failed > 0 then os.exit(1) end
