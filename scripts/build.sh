#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export LC_ALL=C COPYFILE_DISABLE=1 TZ=UTC
unset ZIPOPT UNZIP UNZIPOPT
stage=$(mktemp -d "${TMPDIR:-/tmp}/enablebanking-build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM

# Stage a closed set of files before inspection. A previous ZIP is never updated.
for file in src/EnableBanking.lua docs/installation.md docs/installation-de.md; do
  if [ ! -f "$file" ] || [ -L "$file" ]; then
    echo "Missing or linked release input: $file" >&2
    exit 1
  fi
  cp "$file" "$stage/"
done
cp scripts/distribution.sha256 "$stage/"
(
  cd "$stage"
  shasum -a 256 EnableBanking.lua installation.md installation-de.md > actual.sha256
  if ! cmp -s distribution.sha256 actual.sha256; then
    echo "Distribution inputs changed. Review for secrets and update the audited checksums." >&2
    exit 1
  fi
  # The manifest above protects against arbitrary edits. Also reject common
  # secret formats even when a manifest is accidentally refreshed.
  pattern='-----BEGIN .*PRIVATE KEY|eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.|[A-Za-z0-9+/=_-]{120,}|[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}|[?&](code|state)=[^[:space:]]+|[A-Z]{2}[0-9]{2}[A-Z0-9]{13,30}'
  if grep -Eq -e "$pattern" EnableBanking.lua installation.md installation-de.md; then
    echo "Possible private data in distribution. Refusing to package." >&2
    exit 1
  else
    [ "$?" -eq 1 ] || exit 1
  fi
  # Normalize ZIP metadata so repeated builds on a given toolchain agree.
  chmod 644 EnableBanking.lua installation.md installation-de.md
  touch -t 200001010000 EnableBanking.lua installation.md installation-de.md
  zip -q -X moneymoney-enablebanking.zip EnableBanking.lua installation.md installation-de.md
  unzip -tq moneymoney-enablebanking.zip
  shasum -a 256 EnableBanking.lua moneymoney-enablebanking.zip > SHA256SUMS
)
[ ! -L dist ] || { echo "Refusing linked dist directory." >&2; exit 1; }
mkdir -p dist
for file in EnableBanking.lua moneymoney-enablebanking.zip SHA256SUMS; do
  [ ! -d "dist/$file" ] && [ ! -L "dist/$file" ] || exit 1
  mv -f "$stage/$file" "dist/$file"
done
(cd dist && shasum -a 256 -c SHA256SUMS)
