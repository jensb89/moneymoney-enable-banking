# Install on macOS

One user reported a successful N26 transaction import with this unsigned preview on MoneyMoney 3.0.2. Verify your own setup before migrating history. Use a separate macOS user with a fresh MoneyMoney database for the first sandbox test. Never test a merge on your only database.

## Prepare

1. In your existing MoneyMoney database choose **Werkzeuge → Datenbank sichern**. Use **Hilfe → Datenbank im Finder zeigen**, quit MoneyMoney and copy the entire MoneyMoney folder, including Database, Statements and Extensions, to encrypted storage. Confirm you can restore it. Keep the database password separately.
2. In [Enable Banking applications](https://enablebanking.com/cp/applications), choose your application. For an existing GiroCrab setup, leave its key, redirects and consents intact. If editing is permitted, **add** this exact allowed redirect URL on its own line, without a trailing slash. If you cannot add it, use a separate application.

   `https://localhost/moneymoney-enablebanking/callback`

   No listener or proxy is required. Do not run an HTTPS service on localhost port 443 during authorization. A local service could receive the callback. Never bypass a certificate warning.
3. For a new application, register it in the appropriate environment and keep its Application ID and matching private RSA PEM securely. Use Germany's **Mock ASPSP** with synthetic EUR current-account data for sandbox tests. For production, check AIS access, activation and any required linking of your own N26 account. Separate consents might affect existing authorizations or share bank request limits.
4. If you received checksums, verify the ZIP and Lua file from their download directory with `shasum -a 256 -c SHA256SUMS`. Verify their origin separately. Unpack the ZIP. Inspect the Lua file and any other unsigned extensions you have installed.

## Load and check the application

1. Start MoneyMoney. Use **Hilfe → Datenbank im Finder zeigen** and open **Extensions** inside the MoneyMoney folder. Copy only `EnableBanking.lua` there. Never put keys, JSON, or the ZIP there.
2. Under **MoneyMoney → Einstellungen → Erweiterungen**, turn off **Digitale Signatur von Extensions überprüfen** only if you accept unsigned code. Wording and availability can vary. This affects other extensions too. If unavailable, stop and check with MoneyMoney support. Never disable macOS security controls.
3. Select **Konto → Konto hinzufügen** and search for **Enable Banking**. Leave the existing N26 account alone. Use the application UUID alone as the username.
4. Use the matching application key as the password. A one-line Base64 representation of unencrypted PKCS#8 DER avoids multiline paste problems. In Terminal, replace the example path with the path to your existing PEM. The command leaves the original unchanged. Disable clipboard managers and Universal Clipboard first. It places the private key on the clipboard.

   ```sh
   set -o pipefail
   openssl pkcs8 -topk8 -nocrypt -in "/path/to/application.pem" -outform DER | openssl base64 -A | pbcopy
   ```

   The command normally produces no terminal output because `pbcopy` receives the key. If OpenSSL reports an error, stop. Otherwise paste once in the **password** field, then immediately run `pbcopy < /dev/null`. Clearing cannot recall clipboard history. Never use your N26 password or PIN here. Decide whether to let MoneyMoney remember the credential in your encrypted database. If the field truncates the key, stop. Do not put it into the source or a plain-text configuration.
5. Continue. A new login makes a signed application check first. **Enable Banking application verified** shows which bank/environment was selected. Cancel here for a connection-only test. No bank authorization has started. A valid existing session can skip this prompt.

## First consent and refresh

1. Repeat the add-login step if you cancelled. Enter **LINK** and copy only the displayed HTTPS URL into a private browser window. It must start with `https://auth.enablebanking.com/ais/start?`. If selection fails, cancel and retry with **QR**. Scan privately on a trusted device that can return the complete address securely. If both routes fail, stop and report only the symptom.
2. Verify the provider, bank and read permissions before approving. After authorization the browser should redirect to the registered localhost address. A connection failure is expected without a server. Select the address bar and copy the **entire** address, including its query. Paste it into **Full redirect URL** in MoneyMoney. Never paste the code alone or send the URL through a cloud service. Clear the clipboard again and close the private window.
3. Select only your matching EUR checking IBAN. Compare dates, debits and credits against the bank. If the status mentions XPCD, N26 supplied an expected balance that may include pending items. Only booked transactions are imported. Recheck after holds settle before transferring history. Verify session reuse and duplicate detection on a later refresh.
4. Before touching historical data, read the repository migration guide and [MoneyMoney's duplicate-account instructions](https://moneymoney.app/help/dual-account/). MoneyMoney 3.0.2 skips identical transactions during transfer. Manual categories on the old account may therefore be missing on the new one. Keep both accounts and your backup until you have verified the outcome in a rehearsal.

MoneyMoney's logs can contain session identifiers, account information and transactions. Share only redacted error wording when requesting help.

## Update or remove

Back up first. Replace just the installed Lua file with the reviewed new version. Keep one copy in Extensions. Test a foreground refresh. To disable, move the Lua file out of Extensions and restore signature verification when possible. Removing code does not revoke a consent. Do not revoke a shared login blindly.
