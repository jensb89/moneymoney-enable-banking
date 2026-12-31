local test, M, F, has = ...

test("registration and protocol isolation", function()
  assert(#M.spec.services == 1 and M.spec.services[1] == "Enable Banking")
  assert(M.env.SupportsBank(1, "Enable Banking") and not M.env.SupportsBank(2, "Enable Banking"))
  assert(not M.env.SupportsBank(1, "N26") and not M.env.SubmitPayment)
  assert(#M.calls == 0 and #M.logs == 0)
end)

test("application preflight and JWT verified with disposable OpenSSL key", function()
  M.enqueue(F.appInfo())
  local challenge = M.init(1, {F.app, M.compact}, true, "new account")
  assert(not challenge.label and not challenge.challenge and #M.calls == 1)
  has(challenge.title, "N26 Germany")
  local qr, link = challenge.tanMethods[1], challenge.tanMethods[2]
  assert(qr.name == "QR Code" and qr.isPreferred and link.name == "Browser link")
  assert(qr.hbciMethod and link.hbciMethod and qr.hbciMethod ~= link.hbciMethod)
  local call = M.calls[1]
  assert(call.url == "https://api.enablebanking.com/application" and call.method == "GET")
  assert(not call.body and not call.contentType)
  local h, c = M.jwt(call.headers.Authorization)
  assert(h.alg == "RS256" and h.typ == "JWT" and h.kid == F.app)
  assert(c.iss == "enablebanking.com" and c.aud == "api.enablebanking.com")
  assert(c.iat == M.now and c.exp == M.now + 300)
end)

test("JWT uses whole wall-clock seconds even when calendar time differs", function()
  M.env.MM.date = function() return M.now - 7200 end
  M.enqueue(F.appInfo())
  assert(M.init(1).tanMethods)
  local _, claims = M.jwt(M.calls[1].headers.Authorization)
  assert(claims.iat == M.now and claims.exp == M.now + 300)
end)

test("an immediate JWT rejection exposes only safe timing information", function()
  M.enqueue(function()
    M.now = M.now + 5
    return {code = 401, message = "JWT has expired", detail = "sensitive"}
  end)
  local message = M.init(1)
  has(message, "expired JWT")
  has(message, ("issued %d, expires %d, now %d"):format(M.now - 5, M.now + 295, M.now))
  assert(#M.calls == 1 and not message:find("sensitive") and not message:find(F.app, 1, true))
  assert(#M.logs == 0)
end)

test("retry a delayed expired GET once with a newly signed JWT", function()
  local function delayed()
    M.now = M.now + 301
    return {code = 401, message = "JWT has expired"}
  end
  M.enqueue(delayed, F.appInfo())
  assert(M.init(1).tanMethods)
  assert(#M.calls == 2 and #M.signed == 2)
  local _, claims = M.jwt(M.calls[2].headers.Authorization)
  assert(claims.iat == M.now)
  M.enqueue(delayed, delayed)
  has(M.init(1), "expired JWT")
  assert(#M.calls == 4)
end)

test("never replay a POST when the JWT expires during a request", function()
  M.enqueue(F.appInfo(), F.directory(), function()
    M.now = M.now + 301
    return {code = 401, message = "JWT has expired"}
  end)
  has(M.choose(M.init(1), 2), "expired JWT")
  assert(#M.calls == 3 and M.calls[3].method == "POST")
end)

test("reject millisecond clocks before sending a request", function()
  M.env.MM.time = function() return M.now * 1000 end
  has(M.init(1), "Invalid Unix time")
  assert(#M.calls == 0)
end)

test("reject malformed credentials before network access", function()
  has(M.init(1, {"wrong", M.pem}), "UUID")
  has(M.init(1, {F.app, "truncated"}), "RSA private key")
  M.env.MM.rsaSign = nil
  has(M.init(1), "native cryptography")
  assert(#M.calls == 0)
end)

test("inactive, mismatched and unregistered applications fail closed", function()
  for field, value in pairs({active = false, environment = "OTHER", kid = F.other, services = {}, redirect_urls = {}}) do
    local app = F.appInfo()
    app[field] = value
    M.enqueue(app)
    assert(type(M.init(1)) == "string")
  end
end)

test("AIS consent uses bank limit, personal scope and fresh JWT after browser delay", function()
  local callback = M.start()
  local req = M.calls[3]
  assert(M.calls[2].url:match("/aspsps%?country=DE&service=AIS$"))
  assert(req.url:match("/auth$") and req.method == "POST" and req.contentType == "application/json")
  local b = req.body
  assert(b.aspsp.name == "N26" and b.aspsp.country == "DE" and b.psu_type == "personal")
  assert(b.access.balances and b.access.transactions and not b.language and #b.state == 43)
  assert(b.redirect_url == F.callback and b.access.valid_until == os.date("!%Y-%m-%dT%H:%M:%SZ", M.now + 1234507))
  assert(#M.signed == 1)
  M.now = M.now + 301
  M.enqueue(F.session())
  assert(M.init(3, {callback}) == nil)
  local post = M.calls[4]
  assert(post.method == "POST" and post.url:match("/sessions$") and post.body.code == "synthetic+test")
  assert(#M.signed == 2 and M.signed[1] ~= M.signed[2])
  assert(#M.logs == 0)
  M.env.EndSession()
  assert(M.closed and #M.calls == 4)
end)

test("sandbox QR uses the localized renderer and accepts a two-step host advance", function()
  M.env.MM.localizeText = function(s) assert(s == "QR Code") return "QR-Code" end
  local app = F.appInfo()
  app.environment = "SANDBOX"
  M.enqueue(app, F.directory(3600, "Mock ASPSP"), {url = F.link}, F.session(nil, "Mock ASPSP"))
  local prompt = M.init(1)
  has(prompt.title, "sandbox")
  assert(prompt.tanMethods[1].name == "QR-Code")
  local qr = M.choose(prompt, 1)
  assert(qr.tanMethod.name == "QR-Code" and qr.challenge == F.link and qr.label)
  assert(qr.tanMethod.isNumeric == false and qr.tanMethod.isUppercase == false and qr.tanMethod.maxLength > 256)
  local b = M.calls[3].body
  assert(b.aspsp.name == "Mock ASPSP" and b.access.valid_until == "2026-03-29T12:59:00Z")
  assert(M.init(4, {F.callback .. "?state=" .. b.state .. "&code=fake"}) == nil)
end)

test("an unselectable link can become a QR code without a second authorization", function()
  M.reset(true)
  M.enqueue(F.appInfo(), F.directory(), {url = F.link}, F.session())
  local link = M.choose(M.init(1), 2)
  assert(not link.challenge:match("^https://") and not link.tanMethod)
  has(link.challenge, F.link)
  has(link.title, "QR")
  local qr = M.init(3, {"qr"})
  assert(qr.challenge == F.link and qr.tanMethod.name == "QR Code" and #M.calls == 3)
  local callback = F.callback .. "?state=" .. M.calls[3].body.state .. "&code=fake"
  assert(M.init(5, {callback}) == nil and #M.calls == 4)
  assert(not M.json.encode(M.env.LocalStorage):find(F.link, 1, true))
  assert(not table.concat(M.logs):find(F.link, 1, true))
  has(M.init(6, {callback}), "Unexpected login step")
end)

test("the QR dialog can switch to unrestricted input on the same attempt", function()
  M.enqueue(F.appInfo(), F.directory(), {url = F.link}, F.session())
  local qr = M.choose(M.init(1), 1)
  local link = M.init(4, {"LINK"})
  assert(not link.tanMethod and #M.calls == 3)
  has(link.challenge, qr.challenge)
  assert(M.init(5, {F.callback .. "?state=" .. M.calls[3].body.state .. "&code=fake"}) == nil)
end)

test("switching display never accepts stale state or replays the exchange", function()
  local old = M.start()
  M.env.EndSession()
  local fresh = M.start()
  assert(old ~= fresh and M.init(3, {"QR"}).tanMethod)
  has(M.init(5, {old}), "Invalid callback or state")
  has(M.init(6, {fresh}), "Unexpected login step")
  assert(#M.calls == 6 and not M.env.LocalStorage.enableBanking)
end)

test("cancelled, invalid and background choices never start bank consent", function()
  M.enqueue(F.appInfo(), F.appInfo(), F.appInfo())
  assert(M.init(1).tanMethods)
  M.env.EndSession()
  has(M.init(2, {{hbciMethod = "700"}}), "Unexpected login step")
  assert(M.init(1).tanMethods)
  has(M.init(2, {{name = "QR Code", hbciMethod = "999"}}), "Choose")
  local prompt = M.init(1)
  has(M.init(2, {prompt.tanMethods[1]}, false), "Unexpected login step")
  assert(#M.calls == 3)
end)

test("limited N26 fallback only after explicit parameter rejection", function()
  M.enqueue(F.appInfo(), F.directory(180 * 86400, "N26 Bank"),
    {code = 400, error = "WRONG_REQUEST_PARAMETERS"}, {url = F.link})
  has(M.choose(M.init(1), 2).challenge, F.link)
  local a, b = M.calls[3].body, M.calls[4].body
  assert(a.aspsp.name == "N26 Bank" and a.state ~= b.state)
  assert(b.access.valid_until == os.date("!%Y-%m-%dT%H:%M:%SZ", M.now + 90 * 86400 - 60))
end)

test("no consent when validity or bank is missing", function()
  local directory = F.directory()
  directory.aspsps[2].maximum_consent_validity = nil
  M.enqueue(F.appInfo(), directory)
  has(M.choose(M.init(1), 2), "validity")
  M.enqueue(F.appInfo(), F.directory(3600, "N26 Lookalike"))
  has(M.choose(M.init(1), 2), "unavailable")
end)

test("reject foreign authorization destination and ambiguous POST retry", function()
  M.enqueue(F.appInfo(), F.directory(), {url = "https://auth.enablebanking.com.invalid/ais/start?x=1"})
  has(M.choose(M.init(1), 2), "Unexpected authorization")
  M.enqueue(F.appInfo(), F.directory(180 * 86400), function() error("private detail") end)
  has(M.choose(M.init(1), 2), "network")
end)

test("validate full callback origin, exact path, state, encoding and uniqueness before exchange", function()
  for _, mutate in ipairs({
    function() return "bare-code" end,
    function(c) return c:gsub("localhost", "localhost.invalid") end,
    function(c) return c:gsub("/callback", "/other") end,
    function(c) return c:gsub("&state=.*", "") end,
    function(c) return c .. "x" end,
    function(c) return c .. "&%73tate=second" end,
    function(c) return c .. "&code=second" end,
    function(c) return c .. "&bad=%X" end,
    function(c) return c .. "#fragment" end,
    function(c) return c .. "&error=denied" end
  }) do
    M.reset()
    local callback = M.start()
    assert(type(M.init(3, {mutate(callback)})) == "string" and #M.calls == 3)
    has(M.init(3, {callback}), "Unexpected login step")
    assert(not M.unexpected)
  end
end)

test("reject a consent for a different bank", function()
  local cb = M.start()
  M.enqueue(F.session(nil, "Another bank"))
  has(M.init(3, {cb}), "does not match")
  assert(not M.env.LocalStorage.enableBanking)
end)

test("cache protected, reused in background, never explicitly revoked", function()
  M.login()
  M.env.ListAccounts()
  local storage = M.json.encode(M.env.LocalStorage)
  for _, sensitive in ipairs({F.sid, F.uid, F.iban, F.app, "private-component", "Test Person", "Bearer"}) do
    assert(not storage:find(sensitive, 1, true))
  end
  M.env.EndSession()
  M.enqueue(F.appInfo(), F.status())
  assert(M.init(1, nil, false) == nil)
  assert(M.calls[6].url == "https://api.enablebanking.com/sessions/" .. F.sid and #M.calls == 6)
  M.env.LocalStorage.enableBanking.tag = "damaged"
  M.enqueue(F.appInfo())
  has(M.init(1), "cannot be verified")
end)

test("renewal explains a background failure without exposing provider messages", function()
  for _, case in ipairs({{F.status("EXPIRED"), "expired"}, {F.status("REVOKED"), "revoked"},
    {{error = "CLOSED_SESSION"}, "closed"}, {{error = "SESSION_DOES_NOT_EXIST"}, "no longer"},
    {{error = "EXPIRED_SESSION", message = "private"}, "expired"}}) do
    M.reset()
    M.login()
    M.enqueue(F.appInfo(), case[1], F.appInfo())
    has(M.init(1, nil, false), "foreground")
    assert(M.env.LocalStorage.enableBanking == nil)
    local prompt = M.init(1, nil, true, "refresh")
    assert(prompt.button == "next" and #M.calls == 7)
    has(prompt.title, case[2])
    assert(not prompt.title:find("private") and not prompt.title:find(F.sid, 1, true))
    M.env.EndSession()
    M.login()
    assert(not M.env.LocalStorage.enableBankingReason)
  end
end)

test("missing and mismatched local sessions are distinguished from bank expiry", function()
  M.enqueue(F.appInfo(), F.appInfo())
  M.env.LocalStorage.enableBankingReason = "untrusted text"
  local prompt = M.init(1, nil, true, "refresh")
  has(prompt.title, "No saved session")
  assert(not prompt.title:find("untrusted"))
  M.env.LocalStorage.enableBanking = {binding = "other"}
  has(M.init(1, nil, true, "refresh").title, "different application")
  assert(#M.calls == 2)
end)

test("honor offset-aware expiration even with stale authorized status", function()
  M.login()
  local response = F.status()
  response.access.valid_until = "2026-03-29T13:59:59.999+02:00"
  M.enqueue(F.appInfo(), response)
  has(M.init(1).title, "expired")
end)

test("transient session check failure preserves consent", function()
  M.login()
  M.enqueue(F.appInfo(), {code = 500, message = "private"}, F.appInfo(), F.status())
  has(M.init(1), "rejected")
  assert(M.init(1) == nil and #M.calls == 8)
end)

test("a valid foreground refresh after renewal bypasses all consent prompts", function()
  M.login()
  M.env.EndSession()
  M.enqueue(F.appInfo(), F.status("EXPIRED"), F.directory(), {url = F.link}, F.session())
  local prompt = M.init(1, nil, true, "refresh")
  has(prompt.title, "expired")
  assert(M.choose(prompt, 1).tanMethod)
  local callback = F.callback .. "?state=" .. M.calls[8].body.state .. "&code=fake"
  assert(M.init(3, {callback}) == nil)
  M.env.EndSession()
  M.enqueue(F.appInfo(), F.status())
  assert(M.init(1, nil, true, "refresh") == nil and #M.calls == 11)
  assert(M.calls[11].method == "GET" and not M.env.LocalStorage.enableBankingReason)
end)

test("network, JSON, access and throttle failures stay redacted", function()
  M.reset(true)
  for _, example in ipairs({
    {"{broken private", "Invalid JSON"}, {function() error("private") end, "network"},
    {{code = 401, message = "private"}, "denied"}, {{code = 429, message = "private"}, "rate limit"},
    {{error = "ASPSP_RATE_LIMIT_EXCEEDED"}, "rate limit"}
  }) do
    M.enqueue(example[1])
    local message = M.init(1)
    has(message, example[2])
    assert(not message:find("private", 1, true))
  end
  M.reset(true)
  M.login()
  assert(table.concat(M.logs, "|") == "Enable Banking: Application check passed|Enable Banking: Authorization completed")
end)

test("non-AIS sessions and explicitly partial access fail closed", function()
  has(M.env.InitializeSession2(1, "Enable Banking", 1, {F.app, M.pem}, true, {}, "payment"), "read-only")
  assert(#M.calls == 0)
  local callback = M.start()
  local partial = F.session()
  partial.access.transactions = false
  M.enqueue(partial)
  has(M.init(3, {callback}), "does not grant")
  assert(not M.env.LocalStorage.enableBanking)
end)
