# moneymoney-enablebanking

A read-only [MoneyMoney](https://moneymoney.app/) extension for German N26 accounts. It uses your own [Enable Banking](https://enablebanking.com/docs/) application to fetch EUR checking accounts, balances and booked transactions directly from macOS.

**Status · unsigned preview 0.13** — The new authorization chooser has been tested offline. One user reported a successful N26 transaction import with 0.12 in MoneyMoney 3.0.2. Full history coverage, balance reconciliation, repeat imports and migration of manually assigned categories still require checks. See [what was tested](docs/testing.md).

> **Already have years of N26 history?** Back up the entire MoneyMoney folder before adding a connection. Add a separate login and keep the original account intact. Read the [migration guide](docs/migration.md) before transferring anything.

## What it does

| Environment | Bank | Scope |
| --- | --- | --- |
| Production | N26 Germany, personal | EUR current accounts with IBAN, booked or expected balance and booked transactions |
| Sandbox | Mock ASPSP, Germany | Synthetic EUR current accounts with IBAN, an ITBD or CLBD booked balance and booked transactions |

- Signs short-lived RS256 application tokens using MoneyMoney's native functions.
- Checks the application before requesting bank consent. Choose QR code or browser link in MoneyMoney, then paste the full return address for validation.
- Caches an encrypted session per login and matches refreshed account IDs by IBAN.
- Fetches paginated history, preserves stable booking references, and returns overlapping entries for MoneyMoney's native reconciliation.
- Stops on incomplete pages, unsupported balances and invalid booked data. No payments, bank transfers, telemetry, custom server, proxy, or GiroCrab dependency.

**N26 balance caveat.** When no booked balance is supplied, the extension can use the expected balance (XPCD). MoneyMoney shows a status message when this happens. Pending items may affect the total even though the transaction list contains only booked entries. Verify the balance again after holds settle before migrating history.

## How it works

```mermaid
flowchart LR
  subgraph Mac
    M[MoneyMoney] --> L[EnableBanking.lua]
    L <--> S[(Encrypted session cache)]
  end
  L -->|Signed HTTPS requests| E[Enable Banking API]
  E -->|Accounts and booked data| L
  L -->|Link or QR| B[User browser]
  B -->|Consent| A[Enable Banking authorization]
  A <--> N[N26]
  B -->|Paste full callback URL| L
```

The extension uses the Enable Banking API independently of MoneyMoney's PSD2 service. MoneyMoney requires prior host approval for native browser capture. This build uses a manual browser step and validates the whole return URL. No process listens on localhost. [Architecture, references and constraints](docs/architecture.md)

## Requirements

- MoneyMoney on macOS with Web Banking extensions, the documented cryptographic APIs and permission to run unsigned extensions.
- An active Enable Banking application with AIS access, Application ID, matching RSA private key and the redirect below.
- An eligible personal N26 Germany account for production, or synthetic data in Mock ASPSP for sandbox.
- A private browser window. The optional key preparation command uses macOS Terminal, OpenSSL and pbcopy once at setup. Normal sync needs only MoneyMoney.

The reported setup used an existing MoneyMoney retail license without an active subscription or MoneyMoney PSD2 service. Entitlements and provider terms vary. Check your license and current access conditions.

## Quick start

[English installation](docs/installation.md) · [Deutsche Installationsanleitung](docs/installation-de.md) · [Configuration](docs/configuration.md)

1. **Back up first.** In MoneyMoney use **Werkzeuge → Datenbank sichern**. Also save a complete, verified copy of the MoneyMoney folder with the app closed.
2. **Register or reuse an application.** Open [API applications](https://enablebanking.com/cp/applications). Choose sandbox or production when registering, secure the private key and complete any required activation and linking. For an existing GiroCrab application, preserve its key and all current redirects. Add this exact allowed URL if editing is available.

   `https://localhost/moneymoney-enablebanking/callback`

   Use a separate registration if needed. Do not start a local server. A new consent can invalidate another client's access at some banks.
3. **Install.** Review [EnableBanking.lua](src/EnableBanking.lua) or build the ZIP below. In **Hilfe → Datenbank im Finder zeigen**, copy only the Lua file into **Extensions**. Under **MoneyMoney → Einstellungen → Erweiterungen**, disable extension signature verification only if you accept the risk for all installed extensions.
4. **Configure the login.** Choose **Konto → Konto hinzufügen** and search for **Enable Banking**. Use the Application ID as username. For an existing PEM, follow the [local one-line key preparation steps](docs/configuration.md#prepare-an-existing-pem) and paste the result as password. Keep the key outside the repository. Never supply your N26 PIN to this extension.
5. **Test the connection.** A new login checks the signed application endpoint. Verify the bank and environment in the method chooser. You can cancel here before requesting consent.
6. **Authorize.** Select **QR Code** to scan privately or **Browser link** to copy the URL into a private browser. If the link cannot be selected, enter **QR** in the redirect field to switch views without restarting. Verify the bank and read permissions. After approval, a localhost connection error is expected. Paste the complete address including the query into **Full redirect URL**. Clear the clipboard. Reject any unexpected destination or certificate prompt.
7. **Verify.** Select the matching checking IBAN. Compare the balance, signs and dates. Check for an XPCD status message. Refresh again within the bank's quota and restart MoneyMoney to check for duplicates and consent reuse.

### Update

Back up, review the new file and replace the single installed Lua file. Keep the same login. Verify one foreground refresh. A valid saved session skips the chooser. If asked to authorize again, [check the reason](docs/troubleshooting.md) before continuing. Restore the earlier file if needed. A file rollback cannot undo a bank consent or database change.

## Migrating from MoneyMoney PSD2

MoneyMoney applies category rules to newly imported bookings. Manual assignments stay with the original bookings. The Web Banking API has no documented way to rebind an existing account or copy its categories.

**Werkzeuge → Umsätze übertragen** can help with missing history. MoneyMoney 3.0.2 warns that it skips identical transactions and that the transfer cannot be undone. Do not rely on it to update categories on bookings already present in both accounts. Keep the original account, back up and rehearse on an isolated copy. See the [migration guide](docs/migration.md) for separate approaches to missing history and missing categories.

## Security and known limits

The host receives the application key through its credential dialog. Clipboard history, browser history, backups and other unsigned extensions are sensitive. MoneyMoney's own logs can include full bank responses even with extension debugging off. Never share raw logs. Use a dedicated AIS application where possible and check [SECURITY.md](SECURITY.md).

N26 Spaces, pending transaction imports, foreign-currency accounts, payments and PDF statements are outside this release. Some banks expose short history windows, reuse references or limit parallel consents. If the key is truncated, the redirect is rejected or no supported balance is supplied, consult [troubleshooting](docs/troubleshooting.md).

## Build and test

For development use Lua 5.4, OpenSSL, zip, unzip and shasum. No banking credentials are required.

```sh
scripts/test.sh
scripts/test-build.sh
scripts/build.sh
(cd dist && shasum -a 256 -c SHA256SUMS)
```

The build produces `dist/EnableBanking.lua`, `dist/moneymoney-enablebanking.zip` and `dist/SHA256SUMS`. The ZIP contains the Lua file plus the two installation guides. The build compares these inputs to a reviewed manifest before packaging. Version tags prepare GitHub Actions artifacts for review. They do not publish releases.

<details>
<summary>Repository structure</summary>

```text
moneymoney-enablebanking/
├── .editorconfig
├── .gitignore
├── .github/workflows/
│   ├── tests.yml
│   └── release.yml
├── AGENTS.md
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
├── README.md
├── SECURITY.md
├── src/
│   └── EnableBanking.lua
├── docs/
│   ├── architecture.md
│   ├── configuration.md
│   ├── installation.md
│   ├── installation-de.md
│   ├── migration.md
│   ├── testing.md
│   └── troubleshooting.md
├── scripts/
│   ├── build.sh
│   ├── distribution.sha256
│   ├── test-build.sh
│   └── test.sh
├── tests/
│   ├── fixtures/bank.lua
│   ├── mocks/moneymoney.lua
│   ├── vendor/json.lua
│   ├── run.lua
│   ├── test_accounts.lua
│   ├── test_auth.lua
│   └── test_transactions.lua
└── dist/                         (generated, ignored by Git)
    ├── EnableBanking.lua
    ├── moneymoney-enablebanking.zip
    └── SHA256SUMS
```

</details>

## Roadmap and contributing

Next, check repeat refreshes, historical coverage, reconciliation after card holds settle and both authorization modes on more installations. Consider approved native browser capture, reliable Space identification and pending reconciliation only with supporting evidence. See [Contributing](CONTRIBUTING.md) and [Testing](docs/testing.md) for a credential-free workflow.

## License and disclaimer

Original code is [MIT licensed](LICENSE). The test-only JSON library retains its own MIT notice. [Reference projects and licenses](docs/architecture.md#reference-projects-and-limits-of-evidence) are documented separately.

This independent community project is unaffiliated with MoneyMoney, Enable Banking and N26. It carries no warranty. Verify all financial data against your bank and maintain recoverable backups.
