# Application and local credentials

The only persistent configuration you supply locally is a MoneyMoney login. There is no config file, credentials template, key embedded in Lua or second banking client to run.

| Setting | Where it goes |
| --- | --- |
| Application ID | MoneyMoney username, the exact UUID from the control panel with no label, braces or extension |
| Matching RSA private key | MoneyMoney password, preferably the one-line PKCS#8 representation below |
| Redirect | Add `https://localhost/moneymoney-enablebanking/callback` to the application's allowed URLs |
| Environment | Determined from the response to the authenticated application request. Production selects N26 in Germany. Sandbox selects Mock ASPSP in Germany. |
| Account | Select the correct EUR current account by full IBAN after bank consent. |

## If you already use GiroCrab

1. Open [API applications](https://enablebanking.com/cp/applications). Check that the selected ID belongs to the existing PEM. The original filename may be a useful clue, but verify the ID in the panel. Keep the original file and its name unchanged.
2. The [control panel](https://enablebanking.com/docs/api/control-panel/) documents editing applications and the [API](https://enablebanking.com/docs/api/reference/) supports a list of allowed redirects. If **Edit** permits it, add the new URL as a separate entry. Preserve the existing list including GiroCrab's callback. Never rotate or regenerate a shared key just to add this extension. If editing is restricted or you need separate credentials, register another application instead.
3. Review any conditions on personal or restricted access. Confirm the application is active and allowed to access your own N26 account. Avoid a new authorization in GiroCrab while testing. A successful MoneyMoney application check makes no request to a bank. Continuing to consent may end the other session at a bank that only allows one. There is no documented guarantee for parallel N26 sessions. Verify both clients afterwards, and stop if they repeatedly invalidate each other.

## If registering from scratch

Sign in and register an application following the [quick start](https://enablebanking.com/docs/api/quick-start/). Choose sandbox or production, add the redirect exactly and supply accurate application and privacy details. Use the provider's registration options to generate the key locally or register a matching public certificate. Never upload an existing private key to a converter. Store the PEM outside this repository in a protected location. Sandbox and production are separate registrations. Production may require activation, approval, or account linking. Check current provider terms.

For [Mock ASPSP](https://enablebanking.com/docs/api/sandbox/), set up synthetic data in the control panel. Use a German EUR CACC account with IBAN, an ITBD or CLBD balance and BOOK transactions. Avoid copying real statements into the sandbox.

## Prepare an existing PEM

First turn off clipboard history and cross-device sharing. In macOS Terminal, replace the quoted path. The file is read locally. A protected PEM can prompt for its passphrase in Terminal. Never include a passphrase in a command.

```sh
set -o pipefail
openssl pkcs8 -topk8 -nocrypt -in "/path/to/application.pem" -outform DER | openssl base64 -A | pbcopy
```

This converts a readable RSA key into unencrypted PKCS#8 DER and places its Base64 text in the clipboard. This text is **as sensitive as the PEM**. Only paste it into MoneyMoney's password field after a successful conversion. Immediately run `pbcopy < /dev/null`. Do the same after handling the callback. A raw, unencrypted PEM can also be decoded if the field preserves line breaks. There is no file access from the extension. Never use your banking PIN in this dialog.

Saving the password is optional. [MoneyMoney describes encrypted local storage](https://moneymoney.app/security/). A saved key grants access to the application, potentially beyond this extension's read-only scope. Use a strong database password, protect backups, consider a dedicated AIS-only application and minimize other unsigned extensions. If the host truncates the credential, do not split it between fields, downgrade key strength, or write a secret file inside Extensions.

## Development diagnostics

Debugging is off. Developers can switch the one `local DEBUG = false` line in a private development copy to true. Only fixed event names are emitted. Never add raw response logging. Reinstall the reviewed distribution after testing. The build rejects modified inputs until separately reviewed.
