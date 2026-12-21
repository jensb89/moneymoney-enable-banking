#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
LUA=${LUA:-lua}
LUAC=${LUAC:-luac}
for file in src/*.lua tests/*.lua tests/*/*.lua; do "$LUAC" -p "$file"; done

# No contact with MoneyMoney or a bank. OpenSSL checks the signing contract
# with a disposable key. Nothing is written to the project or a login store.
umask 077
TEST_TMP=$(mktemp -d "${TMPDIR:-/tmp}/enablebanking-tests.XXXXXXXX")
export TEST_TMP
trap 'rm -rf "$TEST_TMP"' EXIT
trap 'exit 1' HUP INT TERM
openssl genrsa -out "$TEST_TMP/test.pem" 2048 2>/dev/null
openssl rsa -in "$TEST_TMP/test.pem" -pubout -out "$TEST_TMP/test.pub" 2>/dev/null
openssl pkcs8 -topk8 -nocrypt -in "$TEST_TMP/test.pem" -outform DER -out "$TEST_TMP/key.der"
TZ=Europe/Berlin "$LUA" tests/run.lua
