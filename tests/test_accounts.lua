local test, M, F, has = ...

test("discover only accessible EUR checking accounts and omit labeled Spaces", function()
  local savings, card, space, usd, blocked = F.account(), F.account(), F.account(), F.account(), F.account()
  savings.cash_account_type, card.cash_account_type = "SVGS", "CARD"
  space.details, usd.currency, blocked.uid = "N26 Space", "USD", nil
  M.login({savings, card, space, usd, blocked, F.account(), F.account()})
  local accounts = M.env.ListAccounts()
  local a = accounts[1]
  assert(#accounts == 1 and a.accountNumber == F.iban and a.iban == F.iban)
  assert(a.owner == "Test Person" and a.bic == "TESTDE00" and a.currency == "EUR")
  assert(a.type == M.env.AccountTypeGiro and a.portfolio == false)
end)

test("empty or ambiguous account list is not a successful sync", function()
  M.login({})
  has(M.env.ListAccounts(), "No accessible")
  M.reset()
  M.login({F.account(), F.account(F.other)})
  has(M.env.ListAccounts(), "Ambiguous")
end)

test("UID-only session discovery uses details and checks returned UID", function()
  M.login({F.uid})
  M.enqueue(F.account(F.other))
  has(M.env.ListAccounts(), "do not match")
  assert(M.calls[5].url == "https://api.enablebanking.com/accounts/" .. F.uid .. "/details")
end)

test("consent renewal remaps the original IBAN without ListAccounts", function()
  M.login()
  local account = M.env.ListAccounts()[1]
  M.env.EndSession()
  M.enqueue(F.appInfo(), F.status("REVOKED"), F.directory(), {url = F.link})
  local prompt = M.init(1, nil, true, "refresh")
  has(prompt.title, "revoked")
  assert(M.choose(prompt, 1).tanMethod)
  M.enqueue(F.session({F.account(F.other)}))
  local input = F.callback .. "?code=synthetic&state=" .. M.calls[8].body.state
  assert(M.init(4, {input}) == nil)
  local result = M.transactions({})
  assert(result.balance == 12.34 and #result.transactions == 0)
  assert(M.calls[10].url == "https://api.enablebanking.com/accounts/" .. F.other .. "/balances")
  has(M.refresh(0, {iban = "DE00" .. string.rep("3", 18)}), "missing from")
  assert(account.accountNumber == F.iban)
end)

test("cached route avoids details calls until the list of UIDs changes", function()
  M.login()
  M.env.ListAccounts()
  M.enqueue(F.appInfo(), F.status())
  assert(M.init(1) == nil)
  assert(M.transactions({}).balance == 12.34 and #M.calls == 8)
  M.enqueue(F.appInfo(), F.status("AUTHORIZED", F.other), F.account(F.other))
  assert(M.init(1) == nil)
  assert(M.transactions({}).balance == 12.34)
  assert(M.calls[11].url == "https://api.enablebanking.com/accounts/" .. F.other .. "/details")
end)

test("prefer current booked balance and honor signed debit or zero", function()
  M.login()
  for _, case in ipairs({
    {{F.balance("99", "ITAV"), F.balance("42", "CLBD"), F.balance("0")}, 0},
    {{F.balance("19.75", "CLBD", "DBIT")}, -19.75},
    {{F.balance("-5.00", "ITBD", "DBIT")}, -5},
    {{F.balance("-42", "ITBD")}, -42}
  }) do
    M.enqueue({balances = case[1]}, {transactions = {}})
    assert(M.refresh().balance == case[2])
  end
end)

test("reused N26 consent with only XPCD reaches booked transactions", function()
  M.login()
  local account = M.env.ListAccounts()[1]
  M.env.EndSession()
  M.enqueue(F.appInfo(), F.status())
  assert(M.init(1, nil, false) == nil)
  local expected = F.balance("71.25", "XPCD")
  expected.name, expected.reference_date = "Expected balance", F.date
  M.enqueue({balances = {expected}}, {transactions = {F.booking("demo"), {status = "PDNG"}}})
  local result = M.refresh(M.now, account)
  assert(type(result) == "table", result)
  assert(result.balance == 71.25 and result.pendingBalance == nil)
  assert(#result.transactions == 1 and result.transactions[1].booked)
  assert(#M.calls == 8 and M.calls[7].url:match("/balances$"))
  has(M.calls[8].url, "/transactions?transaction_status=BOOK")
  assert(#M.statuses == 1 and #M.logs == 0)
  has(M.statuses[1], "XPCD")
  assert(not M.statuses[1]:find("71.25", 1, true))
end)

test("booked types outrank expected, including a zero closing balance", function()
  M.login()
  for _, case in ipairs({
    {{F.balance("42", "XPCD"), F.balance("0", "CLBD")}, 0},
    {{F.balance("42", "XPCD"), F.balance("12", "CLBD"), F.balance("-7", "ITBD")}, -7}
  }) do
    M.enqueue({balances = case[1]}, {transactions = {}})
    assert(M.refresh().balance == case[2] and #M.statuses == 0)
  end
end)

test("expected balance preserves signed EUR and rejects conflicts or invalid currency", function()
  M.login()
  local older, newer = F.balance("2", "XPCD"), F.balance("-3.45", "XPCD")
  older.reference_date, newer.reference_date = "2026-03-28", "2026-03-29"
  M.enqueue({balances = {older, newer}}, {transactions = {}})
  assert(M.refresh().balance == -3.45)
  local other = F.balance("12", "XPCD")
  other.balance_amount.currency = "USD"
  M.enqueue({balances = {other}})
  has(M.refresh(), "No supported EUR balance")
  older.reference_date = newer.reference_date
  M.enqueue({balances = {older, newer}})
  has(M.refresh(), "Conflicting")
  M.enqueue({balances = {F.balance("invalid", "XPCD")}})
  has(M.refresh(), "Invalid decimal")
end)

test("the N26 fallback does not change the sandbox balance policy", function()
  local app = F.appInfo()
  app.environment = "SANDBOX"
  M.enqueue(app, F.directory(3600, "Mock ASPSP"), {url = F.link}, F.session(nil, "Mock ASPSP"))
  assert(M.choose(M.init(1), 2).label)
  assert(M.init(3, {F.callback .. "?code=synthetic&state=" .. M.calls[3].body.state}) == nil)
  M.enqueue({balances = {F.balance("42", "XPCD")}})
  has(M.refresh(), "No supported EUR balance")
  assert(#M.statuses == 0)
end)

test("do not fabricate zero or substitute available funds", function()
  M.login()
  for _, balances in ipairs({{}, {F.balance("4.20", "ITAV")}, {F.balance("NaN")},
    {F.balance("1"), F.balance("2")}}) do
    M.enqueue({balances = balances})
    assert(type(M.refresh()) == "string")
  end
end)

test("session can also expire during a refresh", function()
  M.login()
  M.enqueue({error = "EXPIRED_SESSION", code = 401})
  has(M.refresh(), "Consent ended")
  assert(M.env.LocalStorage.enableBanking == nil)
  M.env.EndSession()
  M.enqueue(F.appInfo())
  has(M.init(1, nil, true, "refresh").title, "expired")
end)

test("reject one API account ID mapped to two IBANs", function()
  local second = F.account()
  second.account_id.iban = "DE00" .. string.rep("3", 18)
  M.login({F.account(), second})
  has(M.env.ListAccounts(), "Ambiguous account identifier")
  assert(#M.calls == 4)
end)

test("reject conflicting MoneyMoney IBANs before requesting balances", function()
  M.login()
  local conflict = {iban = F.iban, accountNumber = "DE00" .. string.rep("2", 18)}
  has(M.refresh(0, conflict), "Conflicting account IBANs")
  assert(#M.calls == 4)
end)
