# Troubleshooting

| Symptom | Next safe check |
| --- | --- |
| Service missing | Check Help → Show Database in Finder → Extensions, the exact .lua suffix, one installed copy, build version and signature policy. The archive itself is not loaded. |
| Key rejected before login | Recreate one-line DER Base64 locally. Confirm RSA, correct PEM path, no paste truncation and the installed build's native crypto. Stop if MoneyMoney limits the field. |
| Access denied | Verify that UUID, key and environment belong together, AIS is enabled and system time is accurate. An arbitrary 401 need not mean expired bank consent. |
| JWT has expired | Check that build 0.11 or later is loaded. On a repeat failure, compare the three reported Unix timestamps with `date +%s`. Expiry should be 300 seconds after issuance. Share only those numbers and the extension version for diagnosis. Never share the token, key, callback or raw HTTP logs. |
| Redirect missing | Add the full dedicated URL, matching case, path and lack of trailing slash. Preserve the GiroCrab entry. |
| Unexpected bank | The key determines the environment. Cancel immediately if the verified application prompt shows the wrong target. Do not select another institution to see what happens. |
| Authorization link unreadable | Retry via QR. If the QR input restricts punctuation, try LINK. If neither works, report the dialog behavior and build number only. Native browser approval would require MoneyMoney support. |
| Parameter rejection | Check allowed URL and personal AIS eligibility. A restricted N26 consent may need a shorter maximum. The extension retries one recognized rejection when appropriate. It does not retry unknown POST failures. |
| Localhost failed to connect | Expected with no listener. Copy the full final address from the private browser. Stop if an unexpected service responds, redirects elsewhere or asks for credentials. Do not install a server. |
| Invalid state, code or callback | Start one new login, use only its newest page and paste the full return address into the same prompt. Never combine attempts. Never send anyone the address. |
| Consent revoked or expired | Refresh in the foreground. If multiple clients keep dropping access, stop alternating authorizations and investigate bank limits. |
| Stored consent cannot be verified | Verify your original application and key, database and backup. Avoid replacing a login that contains important history. Ask MoneyMoney support about recovery before changing the account. |
| No matching account | Check linked accounts, selected IBAN, CACC type, EUR, bank consent and Spaces exclusions. Never map a different account by position. |
| No EUR booked balance on 0.11 | Replace the extension with 0.12 and refresh the existing account. N26 can return XPCD alone. Earlier versions stopped before requesting transactions. No new login is needed while consent remains active. |
| Expected balance (XPCD) | This is informational. Pending items can affect the balance while the imported list includes only booked rows. Check again after holds settle and compare with a bank statement before merging. |
| No supported EUR balance | Verify the bank supplies ITBD, CLBD or, for N26, XPCD. Available funds alone are insufficient. Share only the balance type codes if reporting this. |
| Missing older transactions | Review the earliest returned date, timing of strong authentication, MoneyMoney's date range and [history limits](architecture.md). Preserve your old account. |
| New bookings lack manual categories | Rules run on new imports, but manual categories belong to the old rows. The native transfer skips identical bookings. See [how to compare the overlap](migration.md#choose-the-right-operation) before merging anything. |
| Duplicate entries or category changes | Stop further transfers and rule processing. Follow the [migration rollback](migration.md). |
| Rate limit or temporary failure | Stop repeated refreshes and wait for the bank's quota or outage to clear. Multiple clients can contribute. Host errors without a JSON status may appear as network/JSON failures. |

If you report an issue, share only the app version, extension version, environment, operation and static error wording. Use invented examples. Never share unreviewed host logs, screenshots or backups. See [SECURITY.md](../SECURITY.md).
