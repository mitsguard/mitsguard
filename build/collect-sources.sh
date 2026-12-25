#!/bin/sh
#
# Collects the complete corresponding source code for one release, so that
# MITSGuard meets the GPL/LGPL/AGPL obligations of the binaries it distributes.
#
#   sh build/collect-sources.sh <packages.tsv | image file | root directory>
#
# Writes to $OUT/sources (default ./out/sources):
#   opnsense-{core,plugins,ports,src}-<tag>.tar.gz
#       OPNsense at the release tag: the web GUI and tools (core), every
#       plugin (plugins), the build recipes and patches of every package
#       (ports) and the FreeBSD-based kernel and base system (src).
#   distfiles/
#       The original upstream source archive of every installed package,
#       fetched with the recipe of that release's ports tree.
#   packages.tsv     every package: name, version, origin, flavor, licences
#   LICENSES.txt     packages per licence, with licences that need review
#   SOURCES.txt      what was collected and anything that could not be
#   SHA256SUMS       checksums of everything above
#
# Runs as root on FreeBSD (the build VM). Uses only FreeBSD base tools; the
# package list is read with the image's own Python (build/pkg-list.py).

set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
. "$ROOT/branding/brand.env"
. "$HERE/config.env"
[ -f "$HERE/local.env" ] && . "$HERE/local.env"

WORK=${WORK:-$ROOT/work}
OUT=${OUT:-$ROOT/out}
SRC=$OUT/sources
MNT=$WORK/src-mnt
MD=""
MOUNTED=0

log() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

cleanup() {
	[ "$MOUNTED" = 1 ] && umount -f "$MNT" 2>/dev/null || true
	[ -n "$MD" ] && mdconfig -d -u "$MD" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

[ "$(uname -s)" = FreeBSD ] || die "must run on FreeBSD"
[ "$(id -u)" = 0 ] || die "must run as root"
[ $# -eq 1 ] || die "usage: $0 <packages.tsv | image file | root directory>"
IN=$1

mkdir -p "$WORK" "$SRC/distfiles"
LIST=$SRC/packages.tsv

# ---------------------------------------------------------------------------
# 1. Package list
# ---------------------------------------------------------------------------

list_from_root() {	# root
	[ -x "$1/usr/local/bin/python3" ] || die "no Python in $1: is this an OPNsense root?"
	chroot "$1" /usr/local/bin/python3 - < "$HERE/pkg-list.py" > "$LIST" || die "could not read the package database"
}

if [ -d "$IN" ]; then
	list_from_root "$IN"
elif [ "${IN%.tsv}" != "$IN" ]; then
	[ "$(cd "$(dirname "$IN")" && pwd)/$(basename "$IN")" = "$LIST" ] || cp "$IN" "$LIST"
elif [ -f "$IN" ]; then
	MD=$(mdconfig -a -t vnode -o readonly -f "$IN")
	mkdir -p "$MNT"
	if [ "$(fstyp "/dev/$MD" 2>/dev/null)" = cd9660 ]; then
		mount -t cd9660 -o ro "/dev/$MD" "$MNT"
	else
		prov=""
		for p in /dev/${MD}p* /dev/${MD}s* /dev/${MD}[a-h]; do
			[ -e "$p" ] || continue
			[ "$(fstyp "$p" 2>/dev/null)" = ufs ] && { prov=$p; break; }
		done
		[ -n "$prov" ] || die "no UFS file system in $IN"
		mount -o ro "$prov" "$MNT"
	fi
	MOUNTED=1
	list_from_root "$MNT"
	umount "$MNT"; MOUNTED=0
	mdconfig -d -u "$MD"; MD=""
else
	die "not found: $IN"
fi

count=$(($(wc -l < "$LIST") - 1))
[ "$count" -gt 0 ] || die "the package list is empty"
log "$count packages"

core=$(awk -F '\t' '$1 == "opnsense" { print $2 }' "$LIST")
[ -n "$core" ] || die "the opnsense core package is not in the list"
TAG=$(echo "$core" | sed -e 's/_.*//' -e 's/p[0-9]*$//')	# 26.7.11_3 / 26.7.11p3 -> 26.7.11
log "OPNsense $core: source tag $TAG"

# ---------------------------------------------------------------------------
# 2. OPNsense repositories at the release tag
# ---------------------------------------------------------------------------

for repo in core plugins ports src; do
	f=$SRC/opnsense-$repo-$TAG.tar.gz
	if [ ! -s "$f" ]; then
		log "downloading opnsense/$repo $TAG"
		fetch -q -o "$f.part" "https://codeload.github.com/opnsense/$repo/tar.gz/refs/tags/$TAG" \
			|| die "could not download opnsense/$repo at tag $TAG"
		mv "$f.part" "$f"
	fi
done

PORTS=$WORK/ports-$TAG
if [ ! -d "$PORTS/Mk" ]; then
	log "unpacking the ports tree"
	rm -rf "$PORTS"; mkdir -p "$PORTS"
	tar -xzf "$SRC/opnsense-ports-$TAG.tar.gz" -C "$PORTS" --strip-components 1
fi

# ---------------------------------------------------------------------------
# 3. Upstream source of every package
# ---------------------------------------------------------------------------

# pkg installs the download helpers above from the FreeBSD package repository.
[ -x /usr/local/sbin/pkg ] || ASSUME_ALWAYS_YES=yes pkg bootstrap -f >/dev/null || die "could not bootstrap pkg"
export ASSUME_ALWAYS_YES=yes

MISSING=$WORK/sources-missing.txt
FETCHLOG=$WORK/sources-fetch.log
: > "$MISSING"; : > "$FETCHLOG"
n=0
# Empty fields become "-": read collapses consecutive tabs, which would shift the columns.
tail -n +2 "$LIST" | awk -F '\t' -v OFS='\t' '{ for (i = 1; i <= 5; i++) if ($i == "") $i = "-"; print }' |
while IFS="$(printf '\t')" read -r name version origin flavor lic; do
	n=$((n + 1))
	[ "$flavor" = - ] && flavor=""
	case "$name" in
	opnsense|opnsense-*|os-*)	# built from opnsense/core and opnsense/plugins: in the archives above
		continue ;;
	esac
	dir=$PORTS/$origin
	if [ ! -f "$dir/Makefile" ]; then
		printf '%s\t%s\t%s\tno recipe in ports %s\n' "$name" "$version" "$origin" "$TAG" >> "$MISSING"
		continue
	fi
	printf '[%d/%d] %s %s\n' "$n" "$count" "$name" "$version"
	# Some recipes need a tool to download (Go modules, Rust crates...): install it as a
	# FreeBSD binary package instead of compiling it (USE_PACKAGE_DEPENDS_ONLY).
	ok=0
	for try in 1 2; do
		if make -C "$dir" ${flavor:+FLAVOR=$flavor} PORTSDIR="$PORTS" DISTDIR="$SRC/distfiles" \
			BATCH=yes DISABLE_LICENSES=yes DISABLE_VULNERABILITIES=yes NO_IGNORE=yes \
			USE_PACKAGE_DEPENDS_ONLY=yes WRKDIRPREFIX="$WORK/src-wrk" \
			fetch > "$WORK/fetch-one.log" 2>&1; then
			ok=1
		fi
		cat "$WORK/fetch-one.log" >> "$FETCHLOG"
		[ "$ok" = 1 ] && break
		# A download helper is missing (e.g. lang/go127 for Go modules): install the
		# FreeBSD binary package of that origin, then try once more.
		need=$(sed -n "s|.*depends on package: $PORTS/\([^/]*/[^/]*\)/.*not found.*|\1|p" "$WORK/fetch-one.log" | sort -u)
		[ -n "$need" ] && [ "$try" = 1 ] || break
		printf '      installing download helper: %s\n' "$need"
		pkg install -y $need >> "$FETCHLOG" 2>&1 || break
	done
	if [ "$ok" != 1 ]; then
		printf '%s\t%s\t%s\tdownload failed (see work/sources-fetch.log)\n' "$name" "$version" "$origin" >> "$MISSING"
	fi
done

# Go modules: the ports framework keeps both the module zip files (the complete,
# go.sum-verifiable source) and unpacked copies with test data. Keep the zips only.
for gm in "$SRC"/distfiles/go/*/pkg/mod; do
	[ -d "$gm" ] || continue
	chmod -R u+w "$gm"
	find "$gm" -mindepth 1 -maxdepth 1 ! -name cache -exec rm -rf {} +
	find "$gm/cache" -mindepth 1 -maxdepth 1 ! -name download -exec rm -rf {} + 2>/dev/null || true
done

# ---------------------------------------------------------------------------
# 4. Reports
# ---------------------------------------------------------------------------

# Licences that are not plain open source, or are unknown: check by hand.
REVIEW='EULA|Proprietary|proprietary|RESTRICTED|SSPL|RSAL|BUSL|Commercial|NONE|UNKNOWN|NoDist|no-dist|intel|INTEL|AMD|amd-ucode'

{
	echo "$PRODUCT_NAME $MG_VERSION: licences of the $count packages in the images (OPNsense $core)"
	echo
	echo "Packages per licence:"
	tail -n +2 "$LIST" | cut -f 5 | tr ',' ' ' | tr -s ' ' '\n' | grep -v -e '^OR$' -e '^AND$' -e '^$' | sort | uniq -c | sort -rn
	echo
	echo "Needs review (not plain open source, or no licence declared):"
	tail -n +2 "$LIST" | awk -F '\t' -v re="$REVIEW" '$5 ~ re { printf "  %-40s %-20s %s\n", $1, $2, $5 }'
} > "$SRC/LICENSES.txt"

{
	echo "$PRODUCT_NAME $MG_VERSION: corresponding source code"
	echo
	echo "Collected $(date -u '+%Y-%m-%d %H:%M UTC') for OPNsense $core (tag $TAG)."
	echo "OPNsense repositories: https://github.com/opnsense/{core,plugins,ports,src}/tree/$TAG"
	echo "Upstream archives in distfiles/: $(find "$SRC/distfiles" -type f | wc -l | tr -d ' ') files," \
		"$(du -sh "$SRC/distfiles" | cut -f 1)."
	echo
	if [ -s "$MISSING" ]; then
		echo "NOT COLLECTED (fetch these by hand before publishing the release):"
		sed 's/^/  /' "$MISSING"
	else
		echo "Every package's source was collected."
	fi
	echo
	echo "Source requests: $SECURITY_EMAIL - see NOTICE.md (offer valid for 3 years after each release)."
} > "$SRC/SOURCES.txt"

(cd "$SRC" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256 -r | sed 's| \./|  |' > SHA256SUMS)

log "done: $SRC ($(du -sh "$SRC" | cut -f 1))"
[ -s "$MISSING" ] && log "WARNING: $(wc -l < "$MISSING" | tr -d ' ') packages not collected, see $SRC/SOURCES.txt"
exit 0
