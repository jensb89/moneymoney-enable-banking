# Architecture and evidence

Research reviewed 21 December 2026. **Documented** describes published interfaces. **Design** describes this implementation. **Verify** means an installed MoneyMoney build or bank session must confirm the result. Tests use synthetic data only. A user-reported N26 response established that a EUR current account can return only XPCD.

## MoneyMoney host contract

The [Web Banking reference](https://moneymoney.app/api/webbanking/) covers all MoneyMoney calls below. The [extensions directory](https://moneymoney.app/extensions/) explains the loading convention. The extension ships as a single UTF-8 Lua file.

| Area | Documented contract and design |
| --- | --- |
| Registration | `WebBanking` provides a numeric version, service list and description. `SupportsBank` accepts only `ProtocolWebBanking` and the exact service name. |
| Lifecycle | `InitializeSession2` receives ordered credentials on step 1 and challenge answers on subsequent steps. A successful login returns nil. Setup calls `ListAccounts`. A refresh may go straight to `RefreshAccount`. `EndSession` closes the connection and releases transient references. No payment or statement callbacks are exported. |
| Credentials | A new service defaults to username and password. MoneyMoney centrally controls labels and length limits. There is no documented per-extension Keychain or private-file picker. [MoneyMoney security](https://moneymoney.app/security/) describes encrypted credential storage and optional password retention. Use the application UUID and private key in those two fields. Verify long input, exact preservation, retention and logging on 3.0.2. |
| Crypto | `MM.pkcs8decode` accepts PEM and DER and distinguishes public/private material. `MM.base64decode` unwraps compact DER. `MM.rsaSign(key, input, "pkcs1-v1_5 sha256")` hashes and signs the original bytes. `MM.base64urlencode` emits URL-safe characters without padding. No double hashing or hand-written primitives. |
| HTTP | `Connection()`, `connection:request(method, absoluteURL, content, contentType, headers)`, `connection:close()`. Set Accept to application/json so error bodies are accessible. The five documented outputs are content, charset, MIME type, filename and headers. No numeric HTTP status is returned separately. Inspect the JSON ErrorResponse and protect calls with `pcall`. No custom TLS, proxy or redirect settings are assumed. |
| JSON and encodings | `JSON():set(table):json()` and `JSON(bytes):dictionary()`. Optional fields use type checks. `MM.urlencode(value, "UTF-8")` encodes query values and `MM.urldecode` decodes callback fields. Verify native handling of JSON null and arrays. |
| Time | `math.floor(MM.time())` provides whole Unix seconds for JWT and consent lifetimes. The `MM.date` table constructor, `"*t"`, `MM.timezone()` and `MM.gmtOffset` handle calendar conversion and DST. Booking dates use Berlin noon. The requested start day uses the host's calendar, consistent with MoneyMoney's day input. Test travel outside Germany separately. |
| Persistence | `LocalStorage` is per bank login and saves strings including binary data and nested tables across runs. Its documentation does not specify a separate at-rest protection guarantee. We store a binding digest and an authenticated encrypted session envelope. |
| Interactive prompts | `tanMethods` offers a native selection. MoneyMoney returns the chosen table in `credentials[1]` and can remember its `hbciMethod`. A text `challenge` plus `label` accepts arbitrary text. The localized `MM.localizeText("QR Code")` method displays an HTTPS URL as a QR image with a labeled field. Disable numeric and uppercase conversion and set explicit length limits. Verify copyability, punctuation and full callback length. |
| Diagnostics | `MM.printDebug` receives only fixed event names if enabled. `MM.printStatus` displays a fixed notice when the expected balance is used. MoneyMoney's own HTTP logs can include full response bodies even with extension debugging off. Do not share them. |

The extension uses core Lua control flow, scalar operations, strings, tables, arithmetic, `math`, iteration, `error` and `pcall`. The test sandbox exposes only the subset in use. The reference does not guarantee every desktop Lua library. There is no runtime `io`, `os`, `package`, module loader, dynamic compilation, shell, Python, Node.js or background helper. The vendor's submission checklist excludes file I/O and module loading. [YAXI's file loader](https://github.com/yaxitech/moneymoney/blob/f5d1bf1d381d189f6ac0400c31ab22faa1f0415e/yaxi/config.lua) uses `package.path` and `io.open` in its own distribution. That is insufficient evidence for a supported secret store. There is deliberately no runtime JSON configuration.

### Versions, unsigned extensions and subscriptions

The [MoneyMoney changelog](https://moneymoney.app/changelog/) records crypto and documentation improvements in 2.5.5 and lists 3.0.2 on 18 December 2026. One user of retail 3.0.2 with a legacy license and no active subscription reported completing setup on 0.11 and importing N26 transactions on 0.12. Other installations may differ. The API reference does not provide a complete per-build availability matrix. Required signing and storage functions are checked at login.

The developer reference describes turning off signature verification under Settings → Extensions. This weakens a host-wide safeguard. There is no bundled signature or guarantee that the option is available in every distribution. The extension does not branch on `MM.subscription()`. [Existing-license information](https://moneymoney.app/bestandskundeninformation-abo-modell/) and the changelog distinguish continued use by purchasers, new features and renewal of MoneyMoney's own PSD2 service. They do not prove this unsigned service runs without a subscription for every license. Verify your build and entitlement. No pricing or future access guarantee is implied.

## Enable Banking interface

Sources include the [documentation index](https://enablebanking.com/docs/), [reference and schemas](https://enablebanking.com/docs/api/reference/), [quick start](https://enablebanking.com/docs/api/quick-start/), [control panel](https://enablebanking.com/docs/api/control-panel/), [sandbox](https://enablebanking.com/docs/api/sandbox/) and [FAQ](https://enablebanking.com/docs/faq/). Research used the indexed reference sections for authentication, endpoints, schema examples and errors. The automated test suite makes no API requests.

The origin is fixed at `https://api.enablebanking.com`. Application registration selects the environment. A production key cannot be switched to sandbox with a URL flag. The JWT header carries `typ=JWT`, `alg=RS256`, and the application ID as `kid`. The payload uses `iss=enablebanking.com`, `aud=api.enablebanking.com`, integer `iat` and `exp`. We choose five minutes, within the documented 24-hour ceiling, and regenerate on demand 30 seconds before expiry. Authorization is a Bearer header. An expired application JWT and expired bank consent are distinct events.

| Request | Purpose and controls |
| --- | --- |
| GET /application | Verify matching kid, active flag, AIS, environment and exact allowed redirect. A fresh setup pauses here before opening consent. |
| GET /sessions/{id} | Check an existing consent. Verify personal scope, bank, status and offset-aware valid_until. Use current account IDs. Only terminal states, missing sessions and explicit expiry or revocation end reuse. Network and ambiguous access errors retain the cache. |
| GET /aspsps?country=DE&service=AIS | Select a personal N26 or N26 Bank entry for production, Mock ASPSP for sandbox. Use the actual directory spelling and maximum_consent_validity in seconds. Missing limits stop authorization. |
| POST /auth | Request balances and transactions only. Subtract up to one minute from the bank maximum. Do not send a language override. On an explicit parameter rejection of a longer N26 request, try the restricted-mode 90-day ceiling once with fresh state. No retry on uncertain delivery, throttle or rejected credentials. |
| POST /sessions | Exchange the verified one-time code exactly once. Check returned bank, scope and expiration. Keep the session ID separate from the authorization ID. |
| GET /accounts/{uid}/details | Resolve partial account resources when needed. A saved route avoids this during a normal refresh if the bank still lists the UID. Only UUID-shaped identifiers enter paths. |
| GET /accounts/{uid}/balances | Prefer interim booked (ITBD), then closing booked (CLBD). The N26 profile also accepts expected (XPCD) as a last resort. Select the latest reference day within each type. Reject conflicting same-day values and available-only responses. |
| GET /accounts/{uid}/transactions | Request BOOK, a date bound or longest strategy, and each URL-encoded continuation key. Fail the complete refresh on malformed bookings, repeated keys or more than 200 pages. |

Version 0.11 explicitly renders integer timestamp claims. A GET that receives an explicit expired-JWT response after the token actually elapsed is retried once with a fresh signature. No POST is replayed for token expiry. An immediate expiry response shows only the issuance, expiry and current Unix seconds for diagnosis. The 0.10 failure on 3.0.2 did not include the signed timestamps, so the precise runtime cause remains unconfirmed.

### Browser and callback boundary

MoneyMoney's native browser handoff requires an approved host and a redirect agreed with MoneyMoney support. It delivers the code in the next credentials array. The reference does not promise to return the raw callback or a separate observed state to Lua. No host approval is assumed. No clipboard writer or selectable-text guarantee is documented. This build uses user-assisted navigation and a full callback paste.

The [Web Banking API](https://moneymoney.app/api/webbanking/) sections “InitializeSession2” and “Datenstruktur eines TAN-Verfahrens” describe the chooser, QR renderer and step counter. Version 0.13 offers QR first for new logins. The identifiers 700 and 701 are local to this service. The extension accepts only those choices before starting consent. A direct `tanMethod` can advance the counter by two, so the pending interaction determines how to handle each response after step 1. Switching between text and QR reuses the same validated URL and state in memory. The first callback consumes both. A new login, cancellation via EndSession or failure discards them.

The allowed entry is an HTTPS URL at the exact Enable Banking authentication host and AIS start path. The provider handles the bank redirect. No bearer header is sent by this script to the browser. The registered callback is `https://localhost/moneymoney-enablebanking/callback`. There is no listener. A browser may attempt a loopback connection, so keep port 443 unused. Copy the full address even on a connection error. The extension checks exact prefix and path, malformed escapes, duplicate decoded parameters, error indicators and the state from 32 bytes of `MM.random` before exchange. A bare code cannot pass. State is consumed once and lives only in the current login. Verify the browser and bank preserve the URL.

### Storage and reuse

If a session ends, only a fixed reason code is retained in `LocalStorage.enableBankingReason` to explain a later prompt, including after a background refresh. A successful session save clears it. Missing local data and an application mismatch are reported separately from provider expiry. A reason never authorizes access. No authorization starts in the background.

The cached payload contains the session UUID, bank, application binding and a map of IBAN digests to session-scoped UIDs. It excludes names, plaintext IBANs, transactions, PEM, JWT, state, code and cookies. `MM.sha256` binds it to the application/environment. `MM.hmac256` with the private RSA component and a versioned, application-specific label provides 32 bytes for local encryption. Only MoneyMoney's `MM.aes256encrypt` and `MM.aes256decrypt` in AES-256-GCM mode handle the payload, with fresh 12-byte random IVs, the binding as authenticated data and a 16-byte tag. Authentication failure stops the login. Protect the original key, local database and backups. Access to both stored credentials and cache defeats this separation. Lua cannot guarantee memory erasure.

A renewed consent has new account UIDs. A matching EUR CACC IBAN is required to reconnect a MoneyMoney account. A missing or ambiguous match stops the refresh. Normal logout ends HTTP and clears transient Lua references. No DELETE is sent. The [FAQ](https://enablebanking.com/docs/faq/) warns that some banks invalidate an earlier session for the same user. A second application does not guarantee isolation at the bank. This project neither reads GiroCrab storage nor revokes any consent.

### N26 expected balance

The [Enable Banking FAQ](https://enablebanking.com/docs/faq/) explains that a bank can supply only some balance types. In the reported N26 setup the only EUR balance was XPCD. Version 0.11 rejected it before requesting transactions. Version 0.12 returns that figure as MoneyMoney's account balance if neither booked type is present. The host has no separate field for the balance type, so the extension issues a fixed status notice once per session. The sandbox profile still requires a booked balance.

An expected balance can reflect holds that have not yet booked. MoneyMoney's `pendingBalance` is the sum of pending items. A lone XPCD does not establish that sum. The extension leaves it unset, never subtracts estimated holds and never fabricates balancing transactions. Verify booked totals independently before migration.

## Transaction model

| Source | MoneyMoney result |
| --- | --- |
| booking_date, then transaction_date or value_date | bookingDate at Berlin noon. No invented current date. valueDate is separate when supplied. |
| transaction_amount and credit_debit_indicator | EUR amount with absolute magnitude and DBIT negative or CRDT positive. Signed balances without an indicator retain their sign. |
| creditor for debits, debtor for credits | name, accountNumber from IBAN and bankCode from agent bic_fi. Missing fields are omitted. Card refunds follow the reported direction. |
| remittance_information, reference_number | Newline-separated purpose. Append a reference absent from the lines. SDDM also sets mandateReference. |
| bank_transaction_code | bookingText from description, falling back to code. Never force a nonnumeric ISO family into MoneyMoney's numeric transactionCode. |
| entry_reference | transactionId. Enable Banking's transaction_id is a temporary details lookup. It is not stable. |
| status | Only BOOK becomes booked=true. Exclude holds, pending, scheduled, rejected, cancelled and other non-booked records. Unknown or absent status fails closed. |
| Optional enrichment | Pass through literal purpose_code and end_to_end_id if supplied. The standard AIS examples do not guarantee them. Do not derive an end-to-end ID from a bank reference or assume a payment-initiation field is available. |

MoneyMoney documents matching by booking day, amount, name and purpose. Its optional `isKnownTransactionId` callback finds uniquely identified stored transactions. The ID itself does not control duplicate detection. Return the complete overlap newest first. Suppress only identical mapped bookings sharing an entry reference across pages. Keep same-page repeats, missing IDs and changed fields, even if date and amount match. A provider reusing an ID for identical separate rows across pages is intrinsically ambiguous. Verify these cases and category retention in MoneyMoney.

Initial account setup or zero since uses `strategy=longest`. A positive since retains an inclusive local date_from. Later requests use that date with no upper bound. An explicit WRONG_TRANSACTIONS_PERIOD on the first incremental page retries with longest and the same lower bound. The bank may still return less history or none. No invented end date, per-transaction detail fan-out, synthetic PSU address, retry storm or fabricated zero balance. JSON throttling errors stop the refresh immediately. Errors without an API code can be diagnosed only generically.

## Reference projects and limits of evidence

- [YAXI lifecycle](https://github.com/yaxitech/moneymoney/blob/f5d1bf1d381d189f6ac0400c31ab22faa1f0415e/yaxi/extension.lua) and [N26 profile](https://github.com/yaxitech/moneymoney/blob/f5d1bf1d381d189f6ac0400c31ab22faa1f0415e/yaxi/connections/n26.lua) informed callback ordering, service selection and the need to distinguish Spaces. Its [MIT license](https://github.com/yaxitech/moneymoney/blob/f5d1bf1d381d189f6ac0400c31ab22faa1f0415e/LICENSE) applies to that project.
- [GiroCrab connector](https://github.com/GiroCrab/GiroCrab/blob/cac996c381130cae9732eab385d3cadc58778057/girocrab-core/src/connectors/enable_banking.rs), [history logic](https://github.com/GiroCrab/GiroCrab/blob/cac996c381130cae9732eab385d3cadc58778057/girocrab-core/src/connectors/history.rs) and [setup](https://github.com/GiroCrab/GiroCrab/blob/cac996c381130cae9732eab385d3cadc58778057/docs/enable-banking-setup.md) were behavioral references. Its [GPLv3 license](https://github.com/GiroCrab/GiroCrab/blob/cac996c381130cae9732eab385d3cadc58778057/LICENSE) remains separate. No reference-project code was copied or linked.
- GiroCrab reports a restricted N26 consent issue with an advertised 180 days and uses a shorter ceiling. That is different from the first-history window. Its generic connector asks for longest history initially, then incremental listings. Its shared history policy discusses a 90-day quiet range. No fixed lifetime N26 history entitlement was established. Availability can vary after strong authentication.
- N26 Spaces have provider-specific representations. Exclude non-current accounts and recognizable Space labels. A mislabeled current account cannot always be distinguished. Pending-to-booked linkage was insufficiently established. No pending amounts or synthetic reversals are imported.
