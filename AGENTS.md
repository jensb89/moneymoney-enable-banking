# Repository instructions

- Keep the installed extension self-contained in `src/EnableBanking.lua`. Use documented MoneyMoney APIs only. No shell, external files, custom cryptography, telemetry or payment capability in runtime code.
- Consult `docs/architecture.md` before changing consent, routing or transaction behavior. Preserve independent account identity and complete overlap for native reconciliation. Never modify a live database or existing account.
- Use only synthetic fixtures. Do not open personal financial data or request live credentials. Avoid raw exception or HTTP logging. Keep keys, tokens and callbacks out of code, tests, terminal output and artifacts.
- Run `scripts/test.sh` and `scripts/test-build.sh`. Follow `CONTRIBUTING.md` to review modified distribution inputs before refreshing their checksums. Run `scripts/build.sh` and verify the resulting archive and checksums.
- Record mock results separately from manual verification. Do not publish, push, create a release or trigger a real authorization without explicit user permission.
