-- MoneyMoney boundary doubles. The extension sees only the sandbox below.
local json = require("tests.vendor.json")
local F = require("tests.fixtures.bank")
local M = {json = json, F = F}
local dir = assert(os.getenv("TEST_TMP"))
local function read(name)
  local f = assert(io.open(dir .. "/" .. name, "rb"))
  local data = f:read("*a")
  f:close()
  return data
end

local function openssl(command, input)
  local f = assert(io.open(dir .. "/input", "wb"))
  f:write(input)
  f:close()
  assert(os.execute('cd "$TEST_TMP" && openssl ' .. command .. ' < input > output 2>/dev/null'))
  return read("output")
end

local function base64(value)
  return openssl("base64 -A", value)
end

local function unbase64(value)
  value = value:gsub("_", "/"):gsub("-", "+")
  return openssl("base64 -A -d", value .. ("="):rep((-#value) % 4))
end

function M.jwt(header)
  local h, c, s = header:match("^Bearer ([%w_-]+)%.([%w_-]+)%.([%w_-]+)$")
  assert(h and c and s, "Invalid compact JWT")
  local signature = unbase64(s)
  local file = assert(io.open(dir .. "/signature", "wb"))
  file:write(signature)
  file:close()
  assert(openssl("dgst -sha256 -verify test.pub -signature signature", h .. "." .. c):match("Verified OK"))
  return json.decode(unbase64(h)), json.decode(unbase64(c))
end

M.pem = read("test.pem")
M.compact = base64(read("key.der"))

local function key(s)
  if s == M.pem or s == read("key.der") then
    return {type = "rsa", n = "modulus", e = "public", d = "private-component", p = "p", q = "q"}
  end
end

local function utcOffset(t)
  local off = os.date("%z", t)
  return (tonumber(off:sub(2, 3)) * 3600 + tonumber(off:sub(4)) * 60) * (off:sub(1, 1) == "-" and -1 or 1)
end

local function date(t, mode)
  if not t then return M.now end
  if mode == "*t" then return os.date("*t", t) end
  assert(type(t) == "table" and (t.from == "GMT" or t.from == "Europe/Berlin"))
  local localTime = os.time{year = t.year, month = t.month, day = t.day, hour = t.hour or 12}
  if t.from == "GMT" then return localTime + utcOffset(localTime) end
  return localTime
end

local function jsonObject(data)
  return {
    dictionary = function() return json.decode(data) end,
    set = function(self, fields) data = json.encode(fields) return self end,
    json = function() return data end
  }
end

local function http()
  return {
    close = function() M.closed = true end,
    request = function(_, method, url, body, contentType, headers)
      local item = {method = method, url = url, body = body and json.decode(body),
        contentType = contentType, headers = headers}
      M.calls[#M.calls + 1] = item
      local response = table.remove(M.queue, 1)
      if not response then M.unexpected = true error("unexpected network call") end
      if type(response) == "function" then response = response(item) end
      return type(response) == "string" and response or json.encode(response)
    end
  }
end

function M.reset(debug)
  M.now = 1774785600 -- 2026-03-29 12:00 UTC
  M.calls, M.queue, M.logs, M.signed = {}, {}, {}, {}
  M.statuses = {}
  M.closed, M.unexpected = false, false
  local nonce, vault, hashes = 0, {}, {}
  local mm = {
    time = function() return M.now + 0.875 end,
    date = date, timezone = function() return "Europe/Berlin" end,
    gmtOffset = function(_, t) return utcOffset(t) end,
    localizeText = function(s) return s end,
    printDebug = function(s) M.logs[#M.logs + 1] = s end,
    printStatus = function(s) M.statuses[#M.statuses + 1] = s end,
    random = function(length)
      nonce = nonce + 1
      return string.rep(string.char(nonce % 255), length)
    end,
    base64decode = unbase64,
    base64urlencode = function(value)
      return (base64(value):gsub("/", "_"):gsub("%+", "-"):gsub("=", ""))
    end,
    pkcs8decode = key,
    rsaSign = function(k, data, alg)
      assert(k.type == "rsa" and alg == "pkcs1-v1_5 sha256")
      M.signed[#M.signed + 1] = data
      return openssl("dgst -sha256 -sign test.pem", data)
    end,
    -- Opaque handles model native key binding and authenticated storage.
    -- No reimplementation of any cryptographic primitive.
    sha256 = function(value)
      if not hashes[value] then
        hashes[#hashes + 1] = value
        hashes[value] = "digest" .. #hashes
      end
      return hashes[value]
    end,
    hmac256 = function(k, data) return k .. "/" .. data end,
    aes256encrypt = function(k, iv, data, alg, aad)
      assert(alg == "aes256 gcm" and #iv == 12)
      local handle = "opaque-" .. nonce
      vault[handle] = {key = k, iv = iv, raw = data, aad = aad}
      return handle, "tag"
    end,
    aes256decrypt = function(k, iv, handle, alg, aad, tag)
      local v = vault[handle]
      if v and v.iv == iv and v.key == k and alg == "aes256 gcm" and v.aad == aad and tag == "tag" then
        return v.raw
      end
    end,
    urlencode = function(s, encoding)
      assert(encoding == "UTF-8")
      return (s:gsub("[^%w_.~-]", function(c) return string.format("%%%02X", c:byte()) end))
    end,
    urldecode = function(s)
      return (s:gsub("%%(%x%x)", function(x) return string.char(tonumber(x, 16)) end))
    end
  }
  M.env = {
    MM = mm, JSON = jsonObject, LocalStorage = {}, Connection = http,
    ProtocolWebBanking = 1, AccountTypeGiro = 2,
    WebBanking = function(spec) M.spec = spec end,
    type = type, error = error, pcall = pcall, ipairs = ipairs, pairs = pairs, tonumber = tonumber,
    math = math, string = string, table = table
  }
  local file = assert(io.open("src/EnableBanking.lua"))
  local source = file:read("*a")
  file:close()
  if debug then source = source:gsub("local DEBUG = false", "local DEBUG = true") end
  assert(load(source, "EnableBanking", "t", M.env))()
end

function M.enqueue(...)
  for i = 1, select("#", ...) do M.queue[#M.queue + 1] = select(i, ...) end
end

function M.init(step, credentials, interactive, session)
  return M.env.InitializeSession2(1, "Enable Banking", step, credentials or {F.app, M.pem},
    interactive ~= false, {}, session)
end

-- MoneyMoney returns the selected TAN method as a table, not a typed command.
function M.choose(prompt, index)
  return M.init(2, {assert(prompt.tanMethods[index])})
end

function M.start()
  M.enqueue(F.appInfo(), F.directory(), {url = F.link})
  local prompt = M.init(1)
  assert(M.choose(prompt, 2).label == "Full redirect URL")
  return F.callback .. "?code=synthetic%2Btest&state=" .. M.calls[#M.calls].body.state
end

function M.login(accounts)
  local callback = M.start()
  M.enqueue(F.session(accounts))
  local err = M.init(3, {callback})
  assert(err == nil, err)
end

function M.refresh(since, account, known)
  return M.env.RefreshAccount(account or {iban = F.iban, currency = "EUR"}, since or 0, known)
end

function M.transactions(rows, since)
  M.enqueue({balances = {F.balance()}}, {transactions = rows})
  return M.refresh(since)
end

return M
