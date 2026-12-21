# Security and privacy

This preview processes banking data and is not independently audited. Use a disposable sandbox account first. Verify the source, artifact origin and checksum. Unsigned-extension mode affects other installed Lua files. Only install code you trust. Protect your Mac, database, backups and private key separately.

## Boundaries

- Only MoneyMoney makes extension HTTP requests to the fixed Enable Banking API origin. The user separately opens the provider authorization link and continues with the bank. No telemetry, service operated by this project, or listening port.
- The application key can carry broader privileges than this read-only client uses. Prefer dedicated credentials with minimum access. MoneyMoney receives the private key in its password field. The OS, clipboard managers, other local software and compromised host processes are part of the trust boundary.
- The callback contains a short-lived secret. Use a private browser, keep localhost HTTPS port 443 unused, check the exact address and never send a link or QR image to someone else. Clear the clipboard after each use. Clipboard clearing cannot erase synced or archived copies.
- Per-login session storage uses native authenticated encryption. Decrypted data necessarily exists in process memory. Saving the key alongside the MoneyMoney login means a compromised unlocked database may expose both key and cache. Hashing IBANs is data minimization, not anonymity.
- The extension emits only fixed debug events when enabled. MoneyMoney's own log can include full HTTP response bodies with session IDs, IBANs, balances and transaction details even when extension debugging is disabled. Do not upload logs or browser network captures. Ignore rules and packaging checks reduce accidents but cannot detect every possible secret.

## Reporting

Use the repository's private vulnerability reporting feature if available. If unavailable, request a private contact channel in a minimal issue without incident details. Do not post a public exploit, identifiers, private keys, payment data, authorization URLs, JWTs, callbacks, session IDs or screenshots. Provide versions, affected operation, a synthetic reproduction and the expected behavior privately.

## Suspected exposure

Stop syncing and remove the affected extension from the active Extensions folder. Restore signature checks when feasible. From a trusted device review the application's credentials, consents and access in Enable Banking and the bank. Coordinate key replacement and consent revocation with every client sharing the application, including GiroCrab. Contact the provider or bank for incident-specific assistance. Revoking a credential takes priority over merely deleting a file or rewriting Git history. Do not paste any compromised value into a report.
