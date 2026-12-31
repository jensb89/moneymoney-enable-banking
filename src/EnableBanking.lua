-- SPDX-License-Identifier: MIT
WebBanking{
  version = 0.13,
  services = {"Enable Banking"},
  description = "N26 Germany via Enable Banking — EUR checking balances and booked transactions"
}

local API = "https://api.enablebanking.com"
local CALLBACK = "https://localhost/moneymoney-enablebanking/callback"
local DEBUG = false
local run = {}

-- Only literal milestones reach the log. Never pass URLs, responses or errors.
local function debugEvent(event)
  if DEBUG then MM.printDebug("Enable Banking: " .. event) end
end

local safe = {}
local function fail(message)
  error({[safe] = message}, 0)
end

local function check(condition, message)
  if not condition then fail(message or "Unexpected Enable Banking response. No partial data imported.") end
  return condition
end

local function guarded(fn, ...)
  local ok, value = pcall(fn, ...)
  if ok then return value end
  if type(value) == "table" and value[safe] then return value[safe] end
  return "Enable Banking could not complete this operation. Check the extension and MoneyMoney version."
end

local function stringValue(s)
  if type(s) == "string" and s:find("%S") then return s end
end

local function object(value)
  if type(value) == "table" then return value end
  return {}
end

local function array(value)
  check(type(value) == "table")
  local count = 0
  for key in pairs(value) do
    check(type(key) == "number" and key >= 1 and key <= #value and key % 1 == 0)
    count = count + 1
  end
  -- JSON null may leave a hole. ipairs would stop and lose later records.
  check(count == #value, "Incomplete API list. No partial data imported.")
  return value
end

local function contains(values, expected)
  for _, value in ipairs(object(values)) do
    if value == expected then return true end
  end
  return false
end

local function uuid(value)
  return stringValue(value) and #value == 36 and
    value:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")
end

-- MM.date("*t") uses local time. Ask for the calendar day at local
-- noon, independent of DST, after determining the intended UTC day.
local function utcDay(seconds)
  local noon = seconds - seconds % 86400 + 43200
  local t = MM.date(noon - MM.gmtOffset(MM.timezone(), noon), "*t")
  return string.format("%04d-%02d-%02d", t.year, t.month, t.day)
end

local function isoUTC(seconds)
  return string.format("%sT%02d:%02d:%02dZ", utcDay(seconds),
    math.floor(seconds / 3600) % 24, math.floor(seconds / 60) % 60, seconds % 60)
end

local function calendarDay(day, zone)
  local y, m, d = string.match(stringValue(day) or "", "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  check(y and tonumber(m) >= 1 and tonumber(m) <= 12 and tonumber(d) >= 1 and tonumber(d) <= 31,
    "Invalid or missing bank date. Refresh stopped.")
  local noon = MM.date{year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, from = zone}
  check(noon and utcDay(noon) == day, "Invalid calendar date. Refresh stopped.")
  return noon
end

local function expiresAt(access)
  local value = stringValue(object(access).valid_until) or ""
  local day, h, m, s, zone = value:match("^(%d%d%d%d%-%d%d%-%d%d)T(%d%d):(%d%d):(%d%d)(.*)$")
  check(day and tonumber(h) < 24 and tonumber(m) < 60 and tonumber(s) < 60)
  zone = zone:gsub("^%.%d+", "")
  local offset = 0
  if zone ~= "Z" then
    local sign, hours, mins = zone:match("^([+-])(%d%d):?(%d%d)$")
    check(sign and tonumber(hours) < 24 and tonumber(mins) < 60)
    offset = (tonumber(hours) * 3600 + tonumber(mins) * 60) * (sign == "-" and -1 or 1)
  end
  return calendarDay(day, "GMT") - 43200 + tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s) - offset
end

local function loadKey(password)
  check(type(MM.pkcs8decode) == "function" and type(MM.rsaSign) == "function"
    and type(MM.base64urlencode) == "function" and type(MM.random) == "function"
    and type(MM.hmac256) == "function" and type(MM.aes256encrypt) == "function"
    and type(MM.aes256decrypt) == "function",
    "This MoneyMoney build lacks required native cryptography.")
  check(stringValue(password), "Enter the application private key in the password field.")
  local function decode()
    if password:find("-----BEGIN", 1, true) then return MM.pkcs8decode(password) end
    return MM.pkcs8decode(MM.base64decode(password))
  end
  local ok, key = pcall(decode)
  check(ok and type(key) == "table" and key.type == "rsa" and key.d and key.p and key.q,
    "Cannot read the RSA private key. Check format and whether MoneyMoney truncated the password.")
  return key
end

local function encode(data)
  return JSON():set(data):json()
end

-- MM.time is the wall clock in fractional Unix seconds. Keep calendar
-- operations (MM.date) out of token and consent lifetime calculations.
local function nowSeconds()
  check(type(MM.time) == "function", "MoneyMoney wall clock is unavailable.")
  local now = math.floor(MM.time())
  check(now >= 1609459200 and now < 10000000000, "Invalid Unix time. Check the Mac clock.")
  return now
end

local function token()
  local now = nowSeconds()
  if not run.jwt or now < run.issuedAt or now >= run.expiresAt - 30 then
    local header = {typ = "JWT", alg = "RS256", kid = run.app}
    run.issuedAt, run.expiresAt = now, now + 300
    -- Fixed JSON with only numeric substitutions keeps both timestamps
    -- decimal integers regardless of the host JSON number formatter.
    local claims = string.format(
      '{"iss":"enablebanking.com","aud":"api.enablebanking.com","iat":%d,"exp":%d}',
      run.issuedAt, run.expiresAt)
    local input = MM.base64urlencode(encode(header)) .. "." .. MM.base64urlencode(claims)
    local signature = MM.rsaSign(run.key, input, "pkcs1-v1_5 sha256")
    check(stringValue(signature), "MoneyMoney could not sign the application request.")
    run.jwt = input .. "." .. MM.base64urlencode(signature)
  end
  return run.jwt
end

local sessionErrors = {
  EXPIRED_SESSION = "EXPIRED", REVOKED_SESSION = "REVOKED",
  CLOSED_SESSION = "CLOSED", SESSION_DOES_NOT_EXIST = "MISSING"
}

local terminal = {
  EXPIRED = "The previous session expired.",
  REVOKED = "The previous consent was revoked.",
  CLOSED = "The previous session was closed.",
  CANCELLED = "The previous authorization was cancelled.",
  INVALID = "The previous authorization failed."
}

local function endConsent(reason)
  LocalStorage.enableBanking = nil
  -- A background refresh can discover expiry before we can display a dialog.
  -- Save only a known reason, never an API message or the expired session.
  LocalStorage.enableBankingReason = reason
  run.session = nil
end

-- MoneyMoney exposes the response body and headers, no separate HTTP status.
-- Return only explicitly anticipated API errors to the caller for recovery.
local function request(path, body, recover, retried)
  local headers = {Accept = "application/json", Authorization = "Bearer " .. token()}
  local payload = body and encode(body)
  local ok, raw = pcall(function()
    return run.http:request(body and "POST" or "GET", API .. path, payload,
      body and "application/json" or nil, headers)
  end)
  check(ok and stringValue(raw), "Enable Banking network error or empty response. Try again later.")
  local parsed, result = pcall(function() return JSON(raw):dictionary() end)
  check(parsed and type(result) == "table", "Invalid JSON from Enable Banking. Refresh stopped.")
  local err, status = stringValue(result.error), tonumber(result.code)
  if err or (status and status >= 400) or result.message ~= nil then
    if status == 429 or err == "ASPSP_RATE_LIMIT_EXCEEDED" then
      fail("Bank or API rate limit reached. Wait before refreshing again.")
    end
    if err and sessionErrors[err] then
      endConsent(sessionErrors[err])
      if recover and recover[err] then return nil, err end
      fail("Consent ended. Refresh in the foreground to authorize again.")
    end
    if status == 401 and result.message == "JWT has expired" then
      run.jwt = nil
      -- A certificate dialog may have held a GET past its expiry. Never
      -- replay a POST or resend the same freshly signed token in a loop.
      if not body and not retried and nowSeconds() >= run.expiresAt then
        return request(path, nil, recover, true)
      end
      fail(string.format("Enable Banking reported an expired JWT. Unix seconds: issued %d, expires %d, now %d.",
        run.issuedAt, run.expiresAt, nowSeconds()))
    end
    if status == 401 or status == 403 then
      fail("Enable Banking denied access. Check application credentials, access rights and Mac clock.")
    end
    if err and recover and recover[err] and (not status or status == 400 or status == 422) then
      return nil, err
    end
    if err == "WRONG_AUTHORIZATION_CODE" or err == "EXPIRED_AUTHORIZATION_CODE" then
      fail("The authorization code is invalid or expired. Start a new foreground login.")
    end
    if err == "WRONG_TRANSACTIONS_PERIOD" then fail("Bank rejected the requested history period.") end
    if err == "NO_ACCOUNTS_ADDED" then fail("Link your own accounts in the Enable Banking control panel.") end
    fail("Enable Banking rejected the request. Check application access and bank availability.")
  end
  return result
end

local profiles = {
  PRODUCTION = {
    label = "N26 Germany", names = {"N26", "N26 Bank"}, country = "DE",
    balanceTypes = {"ITBD", "CLBD", "XPCD"}
  },
  SANDBOX = {
    label = "Mock ASPSP (sandbox)", names = {"Mock ASPSP"}, country = "DE",
    balanceTypes = {"ITBD", "CLBD"}
  }
}

local function application()
  local app = request("/application")
  check(app.kid == run.app, "Enable Banking returned an unexpected application ID.")
  check(app.active == true, "Activate the application and link the account in Enable Banking.")
  check(contains(app.services, "AIS"), "This application does not allow account information access.")
  check(contains(app.redirect_urls, CALLBACK), "Register the exact MoneyMoney callback in Allowed redirect URLs.")
  run.profile = check(profiles[app.environment], "Unknown Enable Banking environment.")
  run.binding = MM.sha256(run.app .. "/" .. app.environment)
  debugEvent("Application check passed")
end

function SupportsBank(protocol, bankCode)
  return protocol == ProtocolWebBanking and bankCode == "Enable Banking"
end

-- Consent is a separate lifetime from the short-lived application JWT.
local function selectBank()
  local profile = run.profile
  local banks = array(request("/aspsps?country=" .. profile.country .. "&service=AIS").aspsps)
  for _, name in ipairs(profile.names) do
    for _, bank in ipairs(banks) do
      if bank.name == name and bank.country == profile.country and contains(bank.psu_types, "personal") then
        local limit = bank.maximum_consent_validity
        check(type(limit) == "number" and limit > 0 and limit % 1 == 0,
          "The bank did not report a usable maximum consent validity.")
        return {name = name, country = profile.country}, limit
      end
    end
  end
  fail("The selected bank is unavailable for personal AIS access in this environment.")
end

-- Stable method identifiers let MoneyMoney remember the choice per login.
local QR, LINK = "700", "701"

local function chooseMethod()
  local cache = LocalStorage.enableBanking
  local reason = terminal[LocalStorage.enableBankingReason]
  if type(cache) == "table" and cache.binding ~= run.binding then
    reason = "The saved session belongs to a different application or environment."
  elseif run.firstImport then
    reason = "Enable Banking application verified."
  elseif LocalStorage.enableBankingReason == "MISSING" then
    reason = "Enable Banking no longer has the previous session."
  elseif not reason then
    reason = "No saved session for this login."
  end
  run.choosing = true
  return {
    title = reason .. " Choose how to grant read access to " .. run.profile.label .. ".",
    tanMethods = {
      {name = MM.localizeText("QR Code"), hbciMethod = QR, mediumName = run.profile.label,
        isPreferred = run.firstImport},
      {name = "Browser link", hbciMethod = LINK, mediumName = run.profile.label}
    },
    button = "next"
  }
end

local function showAuthorization(method)
  run.method = method
  if method == QR then
    return {
      title = "Scan privately. After approval, paste the full localhost address, even if the page fails to load.",
      challenge = run.link,
      tanMethod = {
        name = MM.localizeText("QR Code"), isNumeric = false, isUppercase = false,
        minLength = 1, maxLength = 8192
      },
      label = "Full redirect URL"
    }
  end
  -- A bare URL invokes MoneyMoney's host-approved browser flow. Keep this
  -- a text challenge with unrestricted input for the complete callback.
  return {
    title = "Open in a private browser, then paste the full localhost address. Can't copy the link? Enter QR instead.",
    challenge = "Authorization link\n" .. run.link,
    label = "Full redirect URL"
  }
end

local function beginConsent(selection)
  local method = object(selection).hbciMethod
  check(method == QR or method == LINK, "Choose QR code or browser link in MoneyMoney.")
  local bank, limit = selectBank()
  local function start(seconds, recover)
    local entropy = MM.random(32)
    check(type(entropy) == "string" and #entropy == 32, "Cannot generate authorization state.")
    run.state = MM.base64urlencode(entropy)
    -- Allow for clock differences without extending the bank's limit.
    local validUntil = nowSeconds() + seconds - math.min(60, math.floor(seconds / 10))
    return request("/auth", {
      access = {valid_until = isoUTC(validUntil), balances = true, transactions = true},
      aspsp = bank, state = run.state, redirect_url = CALLBACK, psu_type = "personal"
    }, recover)
  end

  -- Some restricted N26 applications reject the published maximum (GiroCrab).
  -- Retry only an explicit parameter rejection, never an ambiguous POST.
  local fallback = 90 * 86400
  local canRetry = run.profile == profiles.PRODUCTION and limit > fallback
  local response = start(limit, canRetry and {WRONG_REQUEST_PARAMETERS = true, invalid_request = true})
  if not response then response = start(fallback) end
  local link = stringValue(response.url)
  check(link and link:match("^https://auth%.enablebanking%.com/ais/start%?[^%s<>\\#]+$")
      and not link:find("%c"), "Unexpected authorization URL. No link opened.")
  run.bank, run.link = bank, link
  return showAuthorization(method)
end

local function callbackCode(input, expected)
  local message = "Invalid callback or state. Restart authorization and paste the complete redirect URL."
  local prefix = CALLBACK .. "?"
  check(expected and stringValue(input) and input:sub(1, #prefix) == prefix
    and not input:find("[%s#%c]"), message)
  local params = {}
  for pair in input:sub(#prefix + 1):gmatch("[^&]+") do
    local key, value = pair:match("^([^=]+)=(.*)$")
    check(key and not pair:gsub("%%%x%x", ""):find("%%"), message)
    key, value = MM.urldecode(key), MM.urldecode(value)
    check(key and value and params[key] == nil and not value:find("%c"), message)
    params[key] = value
  end
  check(params.state == expected, message)
  check(not params.error, "Authorization was declined or interrupted. Try again when ready.")
  return check(stringValue(params.code), message)
end

local function validateScope(response, bank)
  local actual = object(response.aspsp)
  check(actual.name == bank.name and actual.country == bank.country and response.psu_type == "personal",
    "The consent does not match the requested bank or user type.")
  local access = object(response.access)
  check(access.balances ~= false and access.transactions ~= false,
    "The consent does not grant both balance and transaction access.")
  return expiresAt(response.access)
end

-- Bind the encrypted cache to this login. Use a domain-separated key and
-- a fresh nonce for every write, including changes to the account routes.
local function cacheKey()
  return MM.hmac256(run.key.d, "moneymoney-enablebanking/cache/v1/" .. run.binding)
end

local function saveSession()
  local iv = MM.random(12)
  check(type(iv) == "string" and #iv == 12, "Session storage unavailable.")
  local data, tag = MM.aes256encrypt(cacheKey(), iv, encode(run.session), "aes256 gcm", run.binding)
  check(stringValue(data) and stringValue(tag), "MoneyMoney could not protect the session.")
  LocalStorage.enableBanking = {binding = run.binding, iv = iv, data = data, tag = tag}
  LocalStorage.enableBankingReason = nil
end

local function storeSession(id, bank, accounts, previous)
  check(uuid(id), "Invalid session identifier from Enable Banking.")
  run.session = {id = id, binding = run.binding, bank = bank, routes = previous or {}}
  run.resources = array(accounts)
  saveSession()
end

local function finishConsent(input)
  -- Switch presentation only. The original state and URL stay together.
  local command = type(input) == "string" and #input <= 4 and input:upper()
  if run.method == LINK and command == "QR" then return showAuthorization(QR) end
  if run.method == QR and command == "LINK" then return showAuthorization(LINK) end
  local expected = run.state
  run.state, run.link, run.method = nil, nil, nil
  local code = callbackCode(input, expected)
  local response = request("/sessions", {code = code})
  check(validateScope(response, run.bank) > nowSeconds(), "The new bank consent already expired.")
  storeSession(response.session_id, run.bank, response.accounts)
  debugEvent("Authorization completed")
end

local function resume()
  local cache = LocalStorage.enableBanking
  if type(cache) ~= "table" or cache.binding ~= run.binding then return false end
  local raw = MM.aes256decrypt(cacheKey(), cache.iv, cache.data, "aes256 gcm", run.binding, cache.tag)
  check(raw, "Stored consent cannot be verified. Check the original application key and database backup.")
  local saved = JSON(raw):dictionary()
  check(saved.binding == run.binding and uuid(saved.id), "Invalid stored consent.")
  check(contains(run.profile.names, object(saved.bank).name) and saved.bank.country == run.profile.country,
    "Stored consent is for another bank. Check the login.")
  local response = request("/sessions/" .. saved.id, nil, sessionErrors)
  if not response then return false end
  if terminal[response.status] then
    endConsent(response.status)
    return false
  end
  check(response.status == "AUTHORIZED", "Consent is not ready. Retry later.")
  if validateScope(response, saved.bank) <= nowSeconds() then
    endConsent("EXPIRED")
    return false
  end
  storeSession(saved.id, saved.bank, response.accounts, saved.routes)
  debugEvent("Consent reused")
  return true
end

function EndSession()
  local http = run.http
  run = {}
  if http then pcall(function() http:close() end) end
end

local function initialize(protocol, service, step, credentials, interactive, session)
  check(SupportsBank(protocol, service), "Unsupported service.")
  if step == 1 then
    EndSession()
    check(not session or session == "" or session == "new account" or session == "refresh",
      "Enable Banking supports only account setup and read-only refresh.")
    run.firstImport = session == "new account"
    run.app = check(uuid(credentials[1]), "Enter the Enable Banking application UUID as username.")
    run.key = loadKey(credentials[2])
    run.http = Connection()
    application()
    if resume() then return end
    check(interactive, "Open MoneyMoney and refresh in the foreground to authorize access.")
    return chooseMethod()
  -- MoneyMoney can advance by two when a challenge specifies tanMethod.
  -- The pending interaction determines what the answer means.
  elseif interactive and run.choosing then
    run.choosing = nil
    return beginConsent(credentials[1])
  elseif interactive and run.state then
    return finishConsent(credentials[1])
  end
  fail("Unexpected login step. Restart the Enable Banking login.")
end

function InitializeSession2(protocol, bankCode, step, credentials, interactive, hbciTanMethods, session)
  local result = guarded(initialize, protocol, bankCode, step, credentials, interactive, session)
  if type(result) == "string" then EndSession() end
  return result
end

-- Account UIDs change with consent. Key routes by IBAN digest, never list
-- position, account label or balance. No owner name or IBAN in LocalStorage.
local function ibanOf(value)
  if not stringValue(value) then return end
  local iban = value:gsub("%s", ""):upper()
  if #iban >= 15 and #iban <= 34 and iban:match("^%u%u%d%d[A-Z0-9]+$") then return iban end
end

local function accountDetails(resource)
  local uid = type(resource) == "string" and resource or object(resource).uid
  if uid == nil then return end -- closed or inaccessible account
  check(uuid(uid), "Invalid account identifier.")
  local info = object(resource)
  if (info.currency and info.currency ~= "EUR") or
      (info.cash_account_type and info.cash_account_type ~= "CACC") then return end
  if not info.cash_account_type or not info.currency or not object(info.account_id).iban then
    info = request("/accounts/" .. uid .. "/details")
    check(info.uid == nil or info.uid == uid, "Account details do not match the session.")
  end
  local iban = ibanOf(object(info.account_id).iban)
  local label = (stringValue(info.product) or "") .. " " .. (stringValue(info.details) or "")
  if not iban or info.currency ~= "EUR" or info.cash_account_type ~= "CACC"
      or label:lower():find("space", 1, true) then return end
  return uid, {
    name = run.profile.label .. " · " .. iban:sub(-4), owner = stringValue(info.name),
    accountNumber = iban, iban = iban, bic = stringValue(object(info.account_servicer).bic_fi),
    currency = "EUR", type = AccountTypeGiro, portfolio = false
  }
end

local function discover()
  check(run.session, "Sign in to Enable Banking again.")
  if run.accounts then return run.accounts end
  local accounts, routes, identities = {}, {}, {}
  for _, resource in ipairs(run.resources) do
    local uid, account = accountDetails(resource)
    if account then
      local key = MM.sha256(account.iban)
      check(not routes[key] or routes[key] == uid, "Ambiguous account IBAN. Refresh stopped.")
      check(not identities[uid] or identities[uid] == key, "Ambiguous account identifier. Refresh stopped.")
      identities[uid] = key
      if not routes[key] then accounts[#accounts + 1] = account end
      routes[key] = uid
    end
  end
  check(#accounts > 0, "No accessible EUR checking account with IBAN. Check linked accounts and consent.")
  run.accounts = accounts
  run.session.routes = routes
  saveSession()
  return accounts
end

function ListAccounts()
  return guarded(discover)
end

local function accountUID(account)
  check(run.session, "Refresh in the foreground to renew consent.")
  local primary, number = ibanOf(account.iban), ibanOf(account.accountNumber)
  check(not (primary and number and primary ~= number), "Conflicting account IBANs. Refresh stopped.")
  local iban = primary or number
  check(iban and (not account.currency or account.currency == "EUR"), "Expected a EUR account with IBAN.")
  local key = MM.sha256(iban)
  local uid = run.session.routes[key]
  -- A normal refresh may omit ListAccounts entirely.
  if not uuid(uid) or not contains(run.resources, uid) then
    discover()
    uid = run.session.routes[key]
  end
  check(uuid(uid), "This IBAN is missing from the consent. Verify the selected accounts.")
  return uid
end

local function amount(money, direction, isBalance)
  check(object(money).currency == "EUR", "Unexpected currency. Only EUR account amounts are supported.")
  local raw = money.amount
  if type(raw) == "string" then
    check(raw:match("^[+-]?%d+$") or raw:match("^[+-]?%d+%.%d+$"), "Invalid decimal amount.")
  end
  local value = tonumber(raw)
  check(value and math.abs(value) < 1e13, "Missing or invalid amount.")
  if direction == "CRDT" then return math.abs(value) end
  if direction == "DBIT" then return -math.abs(value) end
  check(isBalance and direction == nil, "Missing or unknown credit/debit direction.")
  return value
end

local function accountBalance(path)
  local balances = array(request(path .. "/balances").balances)
  for _, kind in ipairs(run.profile.balanceTypes) do
    local best
    for _, balance in ipairs(balances) do
      if balance.balance_type == kind and object(balance.balance_amount).currency == "EUR" then
        local day = stringValue(balance.reference_date) or ""
        if not best or day > best.day then
          best = {day = day, value = amount(balance.balance_amount, balance.credit_debit_indicator, true)}
        elseif day == best.day then
          check(best.value == amount(balance.balance_amount, balance.credit_debit_indicator, true),
            "Conflicting balances for the same day. Verify directly with the bank.")
        end
      end
    end
    if best then
      -- N26 may expose only the expected balance. It can include holds.
      -- No separate pending total can be inferred from that single figure.
      if kind == "XPCD" and not run.warnedExpected then
        MM.printStatus("Using the expected balance (XPCD). Pending items may affect the total.")
        run.warnedExpected = true
      end
      return best.value
    end
  end
  fail("No supported EUR balance. Check which balance types the bank provides.")
end

local function purpose(tx)
  local lines = {}
  for _, line in ipairs(object(tx.remittance_information)) do
    if stringValue(line) then lines[#lines + 1] = line end
  end
  local reference = stringValue(tx.reference_number)
  if reference and not contains(lines, reference) then lines[#lines + 1] = reference end
  if #lines > 0 then return table.concat(lines, "\n") end
end

local function mapBooking(tx)
  local side = tx.credit_debit_indicator == "DBIT" and "creditor" or "debtor"
  local party = object(tx[side])
  local code = object(tx.bank_transaction_code)
  local day = stringValue(tx.booking_date) or stringValue(tx.transaction_date) or stringValue(tx.value_date)
  local booking = calendarDay(day, "Europe/Berlin")
  local value = stringValue(tx.value_date)
  return {
    booked = true, bookingDate = booking, valueDate = value and calendarDay(value, "Europe/Berlin"),
    amount = amount(tx.transaction_amount, tx.credit_debit_indicator), currency = "EUR",
    name = stringValue(party.name) or stringValue(object(tx["ultimate_" .. side]).name),
    accountNumber = ibanOf(object(tx[side .. "_account"]).iban),
    bankCode = stringValue(object(tx[side .. "_agent"]).bic_fi),
    purpose = purpose(tx), bookingText = stringValue(code.description) or stringValue(code.code),
    purposeCode = stringValue(tx.purpose_code),
    mandateReference = tx.reference_number_schema == "SDDM" and stringValue(tx.reference_number) or nil,
    endToEndReference = stringValue(tx.end_to_end_id),
    -- transaction_id is a temporary details lookup handle, not a booking ID.
    transactionId = stringValue(tx.entry_reference)
  }
end

local function sameBooking(a, b)
  for key, value in pairs(a) do if b[key] ~= value then return false end end
  for key, value in pairs(b) do if a[key] ~= value then return false end end
  return true
end

local nonBooked = {CNCL = true, HOLD = true, OTHR = true, PDNG = true, RJCT = true, SCHD = true}

local function bookings(path, since)
  local url = path .. "/transactions?transaction_status=BOOK"
  local query = "&strategy=longest"
  if since and since > 0 then
    -- MoneyMoney supplies a local calendar day. Enable Banking accepts an
    -- inclusive ISO date. Leave the upper bound open to include today's data.
    local parts = MM.date(since, "*t")
    query = string.format("&date_from=%04d-%02d-%02d", parts.year, parts.month, parts.day)
    if run.firstImport then query = query .. "&strategy=longest" end
  end

  local results, seen, pages, order = {}, {}, {}, {}
  local nextPage = ""
  for page = 1, 200 do
    local incremental = page == 1 and not run.firstImport and since and since > 0
    local data = request(url .. query .. nextPage, nil, incremental and {WRONG_TRANSACTIONS_PERIOD = true})
    if not data then
      query = query .. "&strategy=longest"
      data = request(url .. query)
      debugEvent("Requested available history after bank period limit")
    end
    for _, tx in ipairs(array(data.transactions)) do
      check(tx.status == "BOOK" or nonBooked[tx.status], "Missing or unknown transaction status.")
      if tx.status == "BOOK" then
        local row = mapBooking(tx)
        local id = row.transactionId
        local old = id and seen[id]
        -- Only suppress an exact repeated booking across pages. Preserve
        -- identical purchases on one page, absent IDs and conflicting ID data.
        if not old or old.page == page or not sameBooking(old.row, row) then
          results[#results + 1] = row
          order[row] = #results
          if id then seen[id] = {page = page, row = row} end
        end
      end
    end
    local key = data.continuation_key
    if key == nil or key == "" then
      table.sort(results, function(a, b)
        if a.bookingDate == b.bookingDate then return order[a] < order[b] end
        return a.bookingDate > b.bookingDate
      end)
      return results
    end
    check(stringValue(key) and not pages[key], "Invalid or repeated pagination key. No partial import.")
    pages[key] = true
    nextPage = "&continuation_key=" .. MM.urlencode(key, "UTF-8")
  end
  fail("Transaction page limit exceeded. No partial import.")
end

local function refresh(account, since)
  local path = "/accounts/" .. accountUID(account)
  local balance = accountBalance(path)
  local transactions = bookings(path, since)
  debugEvent("Refresh complete")
  return {balance = balance, transactions = transactions}
end

-- Return the full overlap for MoneyMoney's native reconciliation. Its
-- isKnownTransactionId lookup alone does not determine duplication.
function RefreshAccount(account, since, isKnownTransactionId)
  return guarded(refresh, account, since)
end
