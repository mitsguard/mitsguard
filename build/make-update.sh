#!/bin/bash
#
# Packs this edition's own files (theme, plugin, credits) into a signed update for
# installed firewalls. Run it on the maintainer's PC (Git Bash or Linux), never in CI:
# the release key must not be on GitHub, so that a stolen GitHub account cannot push
# code to installed firewalls.
#
#   build/make-update.sh <private-key.pem> "Short release note" [output-dir]
#
# Writes <output-dir>/{manifest,manifest.sig,<product>-<version>.tar.gz}. The default
# output-dir is updates/. Firewalls see the update once it is on the main branch.

set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(dirname "$HERE")
KEY=${1:?private key missing} NOTES=${2:?release note missing} OUT=${3:-$ROOT/updates}
die() { echo "error: $*" >&2; exit 1; }

. "$HERE/config.env"
. "$ROOT"/plugin/os-*/src/share/edition/brand.conf
PLUGIN=$ROOT/plugin/os-$PRODUCT_SLUG/src
THEME=$ROOT/theme/os-theme-$PRODUCT_SLUG/src
PUB=${UPDATE_PUB:-$PLUGIN/share/edition/update.pub}

[[ $NOTES =~ ^[A-Za-z0-9\ .,:\;\(\)/+\'-]{1,200}$ ]] || die "the release note may only contain letters, digits and simple punctuation"
[[ $MG_VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "MG_VERSION must look like 1.0.1"
[ -f "$PUB" ] || die "public key $PUB is missing"

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/t/share/edition" "$OUT"
cp -R "$PLUGIN/." "$W/t/"
cp -R "$THEME/." "$W/t/"
cp "$PUB" "$W/t/share/edition/update.pub"
cp "$ROOT"/branding/logo/*.svg "$ROOT/NOTICE.md" "$ROOT/LICENSE" "$W/t/share/edition/"
cp -R "$ROOT/licenses" "$W/t/share/edition/"
if grep -rlI $'\r' "$W/t" --include='*.sh' --include='*.php' --include='*.conf' --include='0*' --include='9*'; then
	die "these files have Windows line endings"
fi

FILE=$PRODUCT_SLUG-$MG_VERSION.tar.gz
(cd "$W/t" && find . -type f | sed 's|^\./||' | LC_ALL=C sort > "$W/list")
grep -E '^(opnsense/scripts/.*\.(php|sh)|etc/rc\.syshook\.d/.*)$' "$W/list" > "$W/exec"
grep -vxFf "$W/exec" "$W/list" > "$W/plain"
T="tar -C $W/t --owner=0 --group=0 --numeric-owner"
$T --mode=0644 --mtime='2026-01-01 00:00Z' -cf "$W/u.tar" -T "$W/plain"
$T --mode=0755 --mtime='2026-01-01 00:00Z' -rf "$W/u.tar" -T "$W/exec"
rm -f "$OUT/$PRODUCT_SLUG"-*.tar.gz
gzip -9nc "$W/u.tar" > "$OUT/$FILE"

{
	echo "FORMAT=1"
	echo "VERSION=$MG_VERSION"
	echo "OPNSENSE=$OPNSENSE_VERSION"
	echo "FILE=$FILE"
	echo "SIZE=$(wc -c < "$OUT/$FILE" | tr -d ' ')"
	echo "SHA256=$(sha256sum "$OUT/$FILE" | cut -c1-64)"
	echo "NOTES=$NOTES"
} > "$OUT/manifest"
openssl dgst -sha256 -sign "$KEY" -out "$OUT/manifest.sig" "$OUT/manifest"
# The firewalls check with the public key: do the same before anything is published.
openssl dgst -sha256 -verify "$PUB" -signature "$OUT/manifest.sig" "$OUT/manifest" || die "the private key does not match $PUB"
cat "$OUT/manifest"
