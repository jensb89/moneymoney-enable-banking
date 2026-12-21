# Protect an existing N26 history

**Leave the original account in place during setup.** A new connection can expose only a short window of bookings. It cannot reconstruct years of notes, category corrections or past balances. An account with the same IBAN can still be a different MoneyMoney account.

## What is verified

MoneyMoney [documents three options for duplicate accounts](https://moneymoney.app/help/dual-account/), including its own transfer tool. The [Web Banking API](https://moneymoney.app/api/webbanking/) exposes account discovery and refresh. It provides no documented operation to bind an existing account to another extension, preserve its internal database ID, or edit categories. The extension never reads or writes the database directly.

The documented full merge starts on the old account with **no bookings selected**, then uses **Werkzeuge → Umsätze übertragen** with the new account as destination. The installed MoneyMoney 3.0.2 transfer dialog warns that identical transactions are skipped and that the operation cannot be undone. The documentation does not promise that skipped transactions inherit categories or notes. The two feeds may also describe the same purchase differently enough to create duplicates. Statements and templates have separate reassignment steps. **This guide stops before account removal.**

## Choose the right operation

| What is missing from the new account? | Recommended action |
| --- | --- |
| Only a few categories on existing bookings | Compare the two entries side by side and assign the category on the new booking. Leave the old booking intact. |
| Many categories on bookings present in both feeds | Compare the overlap first. Consider a separate, local AppleScript helper with a read-only preview as described below. |
| Older transactions that the new feed never retrieved | Rehearse MoneyMoney's native transfer on an isolated copy. Verify the cutoff and all overlapping days before deciding whether to merge. |
| Individual notes, split allocations or disputed matches | Review each separately. A category assignment alone cannot recreate a split or a note. |

[MoneyMoney applies its category rules to new transactions](https://moneymoney.app/categorization/). This explains why many labels can reappear while one-off corrections are missing. Reapplying rules to all bookings can overwrite manual work. A bank refresh cannot retrieve local category decisions.

### A possible helper for overlapping dates

[MoneyMoney's AppleScript API](https://moneymoney.app/api/applescript/) supports exporting accounts, categories and transactions as property lists and assigning a category to an existing transaction by its MoneyMoney ID. The 3.0.2 scripting dictionary accepts an account UUID, which distinguishes two logins with the same IBAN. No migration helper ships with this extension. AppleScript access is unnecessary for normal banking.

If automating a large comparison, keep it separate from the extension and rehearse against a copy after taking the backup below.

1. Select the old and new **account UUIDs** explicitly. Export only their overlapping dates locally. Keep exports and reports out of the repository. Never compare the two accounts by IBAN alone.
2. Compare booked transactions in both directions. Require a unique one-to-one match using signed amount, currency, booking date and independent evidence such as a matching payment reference or matching counterparty and remittance. Never infer identity from date and amount alone. A MoneyMoney transaction ID identifies one local row. It cannot establish a match across providers.
3. Preview only pairs where the old booking has a category and the destination is **Unkategorisiert**. A difference does not prove that the original assignment was manual. Keep conflicting categories, repeated purchases, unmatched items, pending items and splits (including rows with `splitId`) out of automatic changes.
4. Review the proposed changes before allowing any writes. Recheck each destination and its category immediately before applying an approved change. Use `set transaction … category to …` with the **destination transaction ID** and **source category UUID**. Never add, move or delete transactions to copy a label.
5. Verify the count and total value of bookings are unchanged in both accounts. Confirm old categories, destination notes and checkmarks are intact. Keep an encrypted rollback copy and remove any temporary exports securely.

## 1. Create a recovery point

1. Let outstanding bookings settle if practical. Avoid concurrent imports, category-rule reruns and edits during the comparison. Record the last confirmed booking, current booked balance and date. Keep the information locally.
2. Choose **Werkzeuge → Datenbank sichern**. Also follow [MoneyMoney's complete backup procedure](https://moneymoney.app/help/backup/). Use **Hilfe → Datenbank im Finder zeigen**, quit MoneyMoney, then copy the entire MoneyMoney folder including Database, Statements and Extensions to an encrypted location. A database-only backup omits PDF statements. Protect the database password.
3. Check that the copy is complete and can be reopened in an isolated macOS user or separate test environment. Keep an untouched backup. Do not experiment on the sole live database or run two clients against the same folder.
4. Record baseline totals by month and category, the earliest and latest bookings, selected month-end balances across several years, and samples of notes, split bookings, transfers, rules limited to this account, templates and linked statements. Include identical purchases on one day and a refund.

## 2. Compare two connections

1. Use **Konto → Konto hinzufügen → Enable Banking** as a separate login. Stop if the dialog proposes replacing an existing account or the IBAN is ambiguous. Never identify an account by the name or last four digits alone.
2. Confirm full IBAN, currency and booked balance. Compare both feeds as of the same booking cutoff. If MoneyMoney reports an expected balance (XPCD), pending items may already affect it. Compare booked totals to an N26 statement and repeat after any holds settle. Do not transfer history or create a correcting entry to offset an unexplained difference.
3. Refresh the new account twice, then after restarting MoneyMoney. Check that repeated refreshes do not grow the same day's count. Keep the feeds separate in reports during this period so totals are not doubled.
4. Record the oldest booking delivered to the new account and the last day covered by the old one. If there is a gap, stop. Obtain complete statements and resolve missing history before any merge.
5. In the overlap, compare day-by-day counts, signed sums and individual payees, references and purposes. Check renamed merchants, refunds and same-amount pairs. Different providers often format names and references differently. MoneyMoney uses date, amount, name and purpose for matching. A bank reference alone does not force a match.

## 3. Rehearse the transfer

On the isolated working copy, make another dated backup after importing the new feed. Then:

1. Select the **old** N26 account in the sidebar. Ensure **no transaction is highlighted**. Choose **Werkzeuge → Umsätze übertragen** and select the **new** Enable Banking account. Carefully read the current dialog, including its treatment of existing destination data. Cancel if the scope, direction, or overlap handling is unclear.
2. Rehearse the transfer and verify that the older annotated version of every sampled overlapping booking survives exactly once. Never bulk-delete overlapping dates or deduplicate by amount. If the transfer duplicates rows, replaces annotations, or loses older balances, restore the rehearsal copy and seek MoneyMoney support before merging. Keeping the accounts separate is safer than guessing which records to remove.
3. Compare the union of both feeds with each overlap counted once. Check totals and transaction counts per month, the opening balance, historical balance chart, selected month ends, today's booked balance, manual categories, notes, attachments, splits and transfer pairs. Verify the oldest year as well as the cutoff week. Repeat the new login refresh and compare again.
4. Review account-specific category rules, favorite accounts, exports, automation references and budgets that may depend on the old internal ID. Do not reapply all rules to previously categorized transactions as a migration shortcut. In **Kontoauszüge**, filter to the old account and inspect the context-menu reassignment. Review each **Vorlagen** entry separately. Reassign only after verifying the destination.
5. Only after a successful rehearsal, take a fresh backup and repeat the verified steps on the live database if you choose to merge. Keep the old login and backups until several successful refreshes and a full statement cycle have reconciled. This extension never deletes an account. If preserving the original identity is essential, retain the original separately and ask MoneyMoney support about your particular login before transferring.

## Roll back on any discrepancy

Stop refreshing. Locate the MoneyMoney folder through Help, quit the application and save a separate copy of the current state. Restore the **entire** known-good folder from the matching backup or Time Machine as described by MoneyMoney. Reopen, verify the old history and categories against the baseline, and account for any edits or bookings since the backup. A restore rewinds all accounts in that database. It cannot reverse a bank-side consent change. Check GiroCrab independently. Never patch SQLite, transplant records, or disclose database contents in an issue.
