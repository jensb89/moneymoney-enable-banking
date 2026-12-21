# Contributing

Start with [the design and upstream sources](docs/architecture.md). Keep changes small, readable and AIS-only. No production credentials are needed to build, test or review a change.

1. Reproduce the behavior with invented fixture data. Keep account and transaction examples synthetic. Never include copied API responses, logs, screenshots or databases, even in a draft PR.
2. Verify each host function against the [Web Banking API](https://moneymoney.app/api/webbanking/) and each endpoint against [Enable Banking](https://enablebanking.com/docs/api/reference/). Link the relevant section in your description. Label any unverified bank behavior.
3. Add a regression test that exercises the public lifecycle. Verify error paths, confidentiality, the ordering and multiplicity of bookings, and how the change handles an existing account. A new bank needs a separate profile with verified AIS data and explicit consent behavior.
4. Run `scripts/test.sh`. Prefix with `LUA=lua5.4 LUAC=luac5.4` if needed. Tests use an ephemeral key and a restricted mock. Document manual steps separately in [testing](docs/testing.md).
5. If any of the three release inputs changed, inspect the entire diff for financial data, credentials, URLs, debug switches and unintended code. **Only after review**, refresh the distribution manifest from the repository root.

   ```sh
   (cd src && shasum -a 256 EnableBanking.lua; cd ../docs && shasum -a 256 installation.md installation-de.md) > scripts/distribution.sha256
   scripts/test-build.sh
   scripts/build.sh
   (cd dist && unzip -l moneymoney-enablebanking.zip && shasum -a 256 -c SHA256SUMS)
   ```

6. Keep the manifest diff reviewable alongside the source change. Update the changelog and installation guides as needed. Describe the tests actually performed. A checksum records reviewed bytes and does not establish author identity.

The tag workflow uses read-only repository permissions and uploads only the explicit artifacts for review. Publishing a release is a separate maintainer decision. Never use a tag to test private data. For sensitive reports see [SECURITY.md](SECURITY.md).
