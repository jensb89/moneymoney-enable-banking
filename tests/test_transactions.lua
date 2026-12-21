local test, M, F, has = ...

test("card debit maps counterparties, payment references and calendar dates across DST", function()
  M.login()
  local tx = F.booking("booking-1", "DBIT", "-8.90")
  tx.reference_number, tx.end_to_end_id = "Demo invoice", "E2E-demo"
  tx.transaction_id, tx.purpose_code = "temporary-detail-handle", "GDDS"
  local row = M.transactions({tx}).transactions[1]
  assert(row.booked and row.amount == -8.90 and row.currency == "EUR" and row.name == "Test Shop")
  assert(row.accountNumber == tx.creditor_account.iban and row.bankCode == "MOCKDE00")
  assert(row.transactionId == "booking-1" and row.endToEndReference == "E2E-demo")
  assert(row.bookingText == "Card" and row.purposeCode == "GDDS")
  assert(row.purpose == "Synthetic purchase\nTest invoice\nDemo invoice")
  assert(os.date("!%Y-%m-%d %H", row.bookingDate) == "2026-03-29 10")
  assert(os.date("%Y-%m-%d", row.valueDate) == "2026-03-30")
end)

test("refund credit uses debtor and includes no invented identifier", function()
  M.login()
  local tx = F.booking(nil, "CRDT", "5.40")
  tx.debtor, tx.debtor_agent, tx.debtor_account = {name = "Refund Shop"}, {bic_fi = "TESTDE00"}, {iban = F.iban}
  tx.booking_date, tx.transaction_id = "2026-10-25", "volatile"
  local row = M.transactions({tx}).transactions[1]
  assert(row.amount == 5.4 and row.name == "Refund Shop" and row.transactionId == nil)
  assert(row.bankCode == "TESTDE00" and row.accountNumber == F.iban)
  assert(os.date("!%Y-%m-%d %H", row.bookingDate) == "2026-10-25 11")
end)

test("internal transfer, missing optional fields, mandate and null-safe date fallback", function()
  M.login()
  M.enqueue({balances = {F.balance()}}, [[{"transactions":[{
    "booking_date":null,"transaction_date":"2026-04-01","value_date":null,
    "status":"BOOK","credit_debit_indicator":"DBIT",
    "transaction_amount":{"amount":"12.50","currency":"EUR"},
    "creditor":null,"remittance_information":null,"reference_number":"internal",
    "reference_number_schema":"SDDM","entry_reference":null}],"continuation_key":null}]])
  local row = M.refresh().transactions[1]
  assert(row.amount == -12.5 and row.name == nil and row.mandateReference == "internal")
  assert(row.purpose == "internal" and not row.valueDate and not row.transactionId)
  assert(os.date("%Y-%m-%d", row.bookingDate) == "2026-04-01")
end)

test("unknown direction, malformed amount, currency, status and date abort a whole refresh", function()
  M.login()
  for _, changes in ipairs({
    {credit_debit_indicator = "OTHER"}, {transaction_amount = {currency = "EUR", amount = "1,23"}},
    {transaction_amount = {currency = "USD", amount = "5"}}, {transaction_amount = {}},
    {booking_date = "2026-02-29"}, {status = "UNKNOWN"}
  }) do
    local broken = F.booking("broken")
    for k, v in pairs(changes) do broken[k] = v end
    assert(type(M.transactions({F.booking("ok"), broken})) == "string")
  end
end)

test("pending and cancelled rows are excluded, subsequently booked item imports", function()
  M.login()
  local tx = F.booking("card")
  tx.status = "PDNG"
  assert(#M.transactions({tx, {status = "CNCL"}}).transactions == 0)
  tx.status = "BOOK"
  assert(#M.transactions({tx}).transactions == 1)
end)

test("inclusive date, encoded pagination, exact overlap and stable newest-first ordering", function()
  M.login()
  local recent = F.booking("recent")
  recent.booking_date = "2026-04-01"
  M.enqueue({balances = {F.balance()}},
    {transactions = {F.booking("first"), F.booking("repeat")}, continuation_key = "a+/= &"},
    {transactions = {F.booking("repeat"), recent, F.booking("different")}})
  local since = os.time{year = 2026, month = 3, day = 29, hour = 0}
  local result = M.refresh(since, nil, function() error("must not use ID lookup to drop bookings") end)
  local rows = result.transactions
  assert(#rows == 4 and rows[1].transactionId == "recent" and rows[2].transactionId == "first")
  assert(rows[3].transactionId == "repeat" and rows[4].transactionId == "different")
  has(M.calls[6].url, "?transaction_status=BOOK&date_from=2026-03-29")
  assert(M.calls[7].url == M.calls[6].url .. "&continuation_key=a%2B%2F%3D%20%26")
end)

test("preserve identical amounts, missing references, same-page ID repeats and ID collisions", function()
  M.login()
  local collision = F.booking("same")
  collision.remittance_information = {"Another purchase"}
  M.enqueue({balances = {F.balance()}},
    {transactions = {F.booking(), F.booking(), F.booking("same"), F.booking("same")}, continuation_key = "2"},
    {transactions = {F.booking(), collision}})
  assert(#M.refresh().transactions == 6)
  has(M.calls[6].url, "strategy=longest")
end)

test("deduplicate exact reference line in purpose only", function()
  M.login()
  local tx = F.booking()
  tx.reference_number = "Test invoice"
  assert(M.transactions({tx}).transactions[1].purpose == "Synthetic purchase\nTest invoice")
end)

test("bank history rejection falls back to longest with same lower bound", function()
  M.login()
  M.enqueue({balances = {F.balance()}}, {error = "WRONG_TRANSACTIONS_PERIOD", code = 400},
    {transactions = {F.booking("first")}})
  assert(#M.refresh(M.now).transactions == 1)
  has(M.calls[7].url, "date_from=2026-03-29&strategy=longest")
end)

test("no partial import on pagination loop, broken page, network error or rate limit", function()
  M.login()
  for _, page in ipairs({
    {transactions = {}, continuation_key = "loop"}, {message = "synthetic", code = 429},
    "not-json", function() error("offline") end, {transactions = {unexpected = true}}
  }) do
    M.enqueue({balances = {F.balance()}}, {transactions = {F.booking("first")}, continuation_key = "loop"}, page)
    assert(type(M.refresh()) == "string")
    assert(M.env.LocalStorage.enableBanking)
  end
end)

test("first import preserves MoneyMoney's lower bound with longest strategy", function()
  M.enqueue(F.appInfo(), F.directory(), {url = F.link}, F.session())
  local challenge = M.env.InitializeSession2(1, "Enable Banking", 1, {F.app, M.pem}, true, {}, "new account")
  assert(challenge.label)
  M.init(2, {"LINK"})
  local cb = F.callback .. "?code=synthetic&state=" .. M.calls[3].body.state
  assert(M.init(3, {cb}) == nil)
  assert(#M.transactions({}, M.now).transactions == 0)
  has(M.calls[6].url, "date_from=2026-03-29&strategy=longest")
end)

test("sparse response lists cannot silently hide later transactions", function()
  M.login()
  M.enqueue({balances = {F.balance()}}, [[{"transactions":[{"status":"PDNG"},null,{"status":"PDNG"}]}]])
  assert(type(M.refresh()) == "string")
end)
