# Testing and release criteria

## Offline suite

The local macOS run for 0.13 passed 54 of 54 offline tests with Lua 5.4.8 and OpenSSL 3.6.1. The mock covers the method chooser, both possible QR step increments, switching views without another authorization request, rejection of stale state, renewal reasons and reuse on the next refresh. The dialogs and the host's remembered selection have not been verified in MoneyMoney. The [GitHub-hosted tests for 0.12](https://github.com/jensb89/moneymoney-enable-banking/actions/runs/50820382342) passed separately.

Use Lua 5.4 with its compiler, OpenSSL, a POSIX shell and timezone data for Europe/Berlin. Packaging also needs zip, unzip, cmp and shasum. These tools are for development. MoneyMoney runs the installed Lua file directly.

```sh
scripts/test.sh
scripts/test-build.sh
scripts/build.sh
(cd dist && shasum -a 256 -c SHA256SUMS && unzip -l moneymoney-enablebanking.zip)
```

Set `LUA` and `LUAC` if your executables have version suffixes. The runner parses each Lua file before loading the production extension in a restricted environment. Test fixtures generate invalid-checksum example account numbers and dummy identifiers. The mock records every request, rejects unplanned calls and supplies local responses. No credentials, real accounts, browser, localhost service or network are needed.

OpenSSL generates a disposable 2048-bit RSA key in a private temporary directory, signs the extension's JWT input through a test adapter, and verifies the result with the public key. The adapter checks the exact MoneyMoney algorithm name. Native PEM decoding, RNG, encryption, per-login persistence, HTTP and UI behavior are simulated. The storage double uses opaque handles, not real encryption. JSON is parsed with test-only [rxi/json.lua v0.1.2](https://github.com/rxi/json.lua/tree/v0.1.2), MIT notice retained in the file. The packaging test starts with a contaminated old ZIP, checks exact contents and verifies refusal of changed or suspect release inputs.

## Reported production result

On one MoneyMoney 3.0.2 retail installation, 0.11 completed application authentication, N26 consent via the full localhost callback, account discovery and subsequent session reuse. That version stopped at an XPCD-only balance. After upgrading to 0.12, the account owner reported that transactions appeared. Many categories matched while manual assignments from the older account were missing. A later refresh prompted for consent again and the displayed authorization link could not be copied. The reason for that prompt is unknown. This report does not establish exact totals, complete history, duplicate handling, migration safety, sandbox operation or both browser modes.

## Manual macOS checklist

Use this repeatable checklist for a new installation. Start with a separate macOS user, fresh database and sandbox application. Never put secrets into a bug report or a test fixture.

### MoneyMoney 3.0.2 and sandbox

- [ ] Record build, distribution, license type and whether an active subscription exists. Confirm availability of signature settings and service discovery. Check the effect of restoring signature verification.
- [ ] Follow the [installation guide](installation.md). Check that the credential field accepts the full one-line key and that cancellation after the application test produces no bank consent.
- [ ] Verify the signed application result identifies sandbox. Deliberately test the wrong redirect on a disposable application only. Confirm a local error before authorization.
- [ ] Check the chooser shows the expected bank and QR option. Select **Browser link**, then enter **QR** to see the same request. Test the reverse switch with **LINK**. Confirm that switching makes no new authorization request and that MoneyMoney remembers the chooser selection on a later renewal.
- [ ] Complete a sandbox attempt through each view. Verify the browser address stays available after the loopback failure. Confirm input preserves punctuation, length and mixed case.
- [ ] Change one character of a sandbox state before submitting. Verify rejection with no session exchange. Start over with a fresh authorization. Check cancellation and denied access.
- [ ] Use synthetic EUR CACC data with a booked balance, over ten rows for multiple pages, a refund, two identical purchases, a missing counterparty, a pending entry and DST boundary dates. Compare exact count, signs, ordering and dates. Verify no real data entered the sandbox.
- [ ] Restart MoneyMoney and repeat foreground and background syncs. Check there is no new approval while consent is valid. Confirm a second login cannot reuse the first one's stored state.
- [ ] End only a disposable sandbox consent in the provider UI. Confirm background refresh requests foreground action and the chooser explains the reason on the next foreground refresh. Renew and verify unchanged IBAN routing with a different account UID.
- [ ] Check the host's log and credential retention locally without exporting anything. If a token or key appears, stop and follow [SECURITY.md](../SECURITY.md). Confirm the cache survives a restart and an extension update.
- [ ] Check the date range on a non-Berlin Mac time zone. Check network interruption without deliberately exhausting bank quotas. A failed page must never produce a partial success.

### Optional production verification by the account owner

- [ ] Verify recent full backup and rehearsal restore first. Record a local baseline. Select the existing application's new allowed URL without replacing GiroCrab's entry, or use a dedicated application.
- [ ] Verify production and N26 in the preflight. Compare the bank's requested consent period and read-only scope. Record only whether authorization works with the reported limit. Verify GiroCrab separately after the new consent.
- [ ] Upgrade an existing 0.11 connection without recreating the login. When only XPCD is provided, check the status notice, verify that booked entries arrive and compare the balance after pending holds settle. An expected balance alone cannot verify historical reconciliation.
- [ ] Confirm the IBAN and actual balance type, earliest history available, credit/debit handling, transfer direction, merchant names, references and value dates. Check labeled Spaces are excluded. Compare pending-to-booked changes after settlement.
- [ ] Confirm two successive updates and an app restart do not duplicate or erase entries. Verify renewal with normal bank expiration when available. Do not intentionally revoke a shared consent for a test.
- [ ] Rehearse [native migration](migration.md) on a copy. Check months, balances, notes, splits, categories, rules, templates and statements before making any decision about live data.

Treat every unchecked item as unverified. A passing mock suite does not establish bank compatibility or security certification.
