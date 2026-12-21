# Changelog

## Unreleased · Extension 0.12

- Extension 0.12 continues to booked transactions when N26 supplies only its expected EUR balance (XPCD). Booked balance types retain priority and a status notice explains the fallback.
- Extension 0.11 uses explicit wall-clock seconds and integer JWT claims, reports safe timing details on early expiry and retries genuinely expired GET requests once.
- Added a single-file MoneyMoney Web Banking extension for personal N26 Germany and the German Mock ASPSP.
- Added native application signing, application preflight, manual link and QR authorization, validated callbacks and encrypted consent reuse.
- Added EUR checking discovery, booked balances, paginated transactions and conservative overlap handling.
- Added offline tests, English and German setup, migration and rollback guidance, and checksum-checked packaging.

One MoneyMoney 3.0.2 user reported a successful live N26 transaction import after upgrading to 0.12. Migration, duplicate reconciliation and complete history coverage remain unverified. No release has been published.
