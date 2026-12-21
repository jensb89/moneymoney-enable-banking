-- Deliberately synthetic. The account numbers have invalid check digits.
local F = {}
F.app = string.rep("a", 8) .. "-0000-4000-8000-" .. string.rep("0", 12)
F.uid = string.rep("b", 8) .. F.app:sub(9)
F.other = string.rep("c", 8) .. F.app:sub(9)
F.sid = string.rep("d", 8) .. F.app:sub(9)
F.iban = "DE00" .. string.rep("0", 17) .. "1"
F.callback = "https://localhost/moneymoney-enablebanking/callback"
F.link = "https://auth.enablebanking.com/ais/start?demo=synthetic"
F.date = "2026-03-29"
F.untilDate = "2026-09-10T12:00:00.000000+00:00"

function F.appInfo()
  return {kid = F.app, active = true, environment = "PRODUCTION", services = {"AIS"},
    redirect_urls = {"https://localhost/girocrab/callback", F.callback}}
end

function F.bank(name)
  return {name = name or "N26", country = "DE"}
end

function F.directory(limit, name)
  local bank = F.bank(name)
  bank.maximum_consent_validity = limit or 1234567
  bank.psu_types = {"personal"}
  return {aspsps = {F.bank("Other Bank"), bank}}
end

function F.account(uid)
  return {uid = uid or F.uid, currency = "EUR", cash_account_type = "CACC", name = "Test Person",
    account_id = {iban = F.iban}, account_servicer = {bic_fi = "TESTDE00"}, product = "Current account"}
end

function F.session(accounts, name)
  return {session_id = F.sid, aspsp = F.bank(name), psu_type = "personal", accounts = accounts or {F.account()},
    access = {valid_until = F.untilDate, balances = true, transactions = true}}
end

function F.status(status, uid)
  local data = F.session({uid or F.uid})
  data.session_id = nil
  data.accounts_data = {{uid = uid or F.uid}}
  data.status = status or "AUTHORIZED"
  return data
end

function F.balance(value, kind, direction)
  return {balance_type = kind or "ITBD", balance_amount = {amount = value or "12.34", currency = "EUR"},
    credit_debit_indicator = direction}
end

function F.booking(id, direction, value)
  return {entry_reference = id, status = "BOOK", credit_debit_indicator = direction or "DBIT",
    transaction_amount = {currency = "EUR", amount = value or "8.90"}, booking_date = F.date,
    value_date = "2026-03-30", remittance_information = {"Synthetic purchase", "Test invoice"},
    creditor = {name = "Test Shop"}, creditor_account = {iban = "DE00" .. string.rep("1", 18)},
    creditor_agent = {bic_fi = "MOCKDE00"}, bank_transaction_code = {description = "Card"}}
end

return F
