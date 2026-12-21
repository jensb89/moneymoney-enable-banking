#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/enablebanking-package-test.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
mkdir "$tmp/src" "$tmp/docs" "$tmp/scripts" "$tmp/dist"
cp src/EnableBanking.lua "$tmp/src/"
cp docs/installation*.md "$tmp/docs/"
cp scripts/build.sh scripts/distribution.sha256 "$tmp/scripts/"
cd "$tmp"
printf '%s\n' synthetic > src/unexpected.pem
zip -q dist/moneymoney-enablebanking.zip src/unexpected.pem
scripts/build.sh
printf '%s\n' EnableBanking.lua installation.md installation-de.md > expected
unzip -Z1 dist/moneymoney-enablebanking.zip > actual
cmp expected actual
cmp src/EnableBanking.lua dist/EnableBanking.lua
unzip -p dist/moneymoney-enablebanking.zip EnableBanking.lua | cmp - src/EnableBanking.lua
cp dist/SHA256SUMS first-build
scripts/build.sh >/dev/null
cmp first-build dist/SHA256SUMS
printf '%s\n' '-- local edit' >> src/EnableBanking.lua
if scripts/build.sh >rejection 2>&1; then exit 1; fi
grep -q 'Distribution inputs changed' rejection
printf '%s\n' '-- -----BEGIN SYNTHETIC PRIVATE KEY-----' >> src/EnableBanking.lua
(cd src && shasum -a 256 EnableBanking.lua; cd ../docs && shasum -a 256 installation.md installation-de.md) > scripts/distribution.sha256
if scripts/build.sh >rejection 2>&1; then exit 1; fi
grep -q 'Possible private data' rejection
echo "Archive contents, modified inputs and secret rejection verified."
