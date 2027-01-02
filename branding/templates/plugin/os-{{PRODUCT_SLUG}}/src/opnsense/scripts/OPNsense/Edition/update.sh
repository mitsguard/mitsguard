#!/bin/sh
#
# Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
# All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
#
# Updates the edition's own files (theme, overview page, profiles, boot hooks).
# OPNsense, its plugins and FreeBSD are updated by OPNsense's own updater, not here.
#
#   update.sh check      look for a newer edition version, print JSON
#   update.sh start      install it in the background (used by the web GUI)
#   update.sh install    install it now
#   update.sh progress   print the state of the last installation as JSON
#
# Nothing is installed unless the manifest is signed with the release key and the
# downloaded file matches the manifest. Older versions are never installed.
# The firewall contacts GitHub only when an administrator starts a check.

PATH=/sbin:/bin:/usr/sbin:/usr/bin:/usr/local/sbin:/usr/local/bin
export PATH
umask 077

SHARE=/usr/local/share/edition
KEY=$SHARE/update.pub
PROGRESS=/var/run/edition-update.json
WORK=/var/cache/edition-update
LOCK=/var/run/edition-update.lock
BACKUP=/var/cache/edition-backup.tar

. $SHARE/brand.conf
URL="https://raw.githubusercontent.com/${GITHUB_URL#https://github.com/}/main/updates"

installed() { sed -n "s/^$PRODUCT_NAME \([0-9][0-9.]*\).*/\1/p" $SHARE/VERSION | head -1; }

# Messages are fixed texts from this script and checked values: no JSON escaping needed.
result() { # status message
	printf '{"status":"%s","installed":"%s","latest":"%s","notes":"%s","message":"%s"}\n' \
		"$1" "$(installed)" "$VERSION" "$NOTES" "$2"
}

progress() { # state message
	printf '{"state":"%s","message":"%s"}\n' "$1" "$2" > $PROGRESS.tmp
	chmod 0644 $PROGRESS.tmp
	mv -f $PROGRESS.tmp $PROGRESS
}

value() { sed -n "s/^$1=//p" "$2" | head -1; }
matches() { printf '%s\n' "$1" | grep -Eqx "$2"; }

# Fetches and verifies the manifest. Sets VERSION, FILE, SIZE, SHA256, NOTES; on failure ERR.
VERSION="" NOTES="" ERR=""
load_manifest() { # dir
	fetch -q -T 20 -o "$1/manifest" "$URL/manifest" 2>/dev/null &&
		fetch -q -T 20 -o "$1/manifest.sig" "$URL/manifest.sig" 2>/dev/null || {
		ERR="Could not reach the $PRODUCT_NAME update server."; return 1; }
	openssl dgst -sha256 -verify $KEY -signature "$1/manifest.sig" "$1/manifest" >/dev/null 2>&1 || {
		ERR="The $PRODUCT_NAME update has no valid signature and was ignored."; return 1; }
	v=$(value VERSION "$1/manifest") n=$(value NOTES "$1/manifest")
	FILE=$(value FILE "$1/manifest") SIZE=$(value SIZE "$1/manifest")
	SHA256=$(value SHA256 "$1/manifest") SERIES=$(value OPNSENSE "$1/manifest")
	matches "$v" '[0-9]+\.[0-9]+\.[0-9]+' && matches "$FILE" '[A-Za-z0-9._-]+\.tar\.gz' &&
		matches "$SIZE" '[0-9]{1,8}' && matches "$SHA256" '[0-9a-f]{64}' &&
		matches "$SERIES" '[0-9]+\.[0-9]+' && matches "$n" "[A-Za-z0-9 .,:;()/+'-]{0,200}" || {
		ERR="The $PRODUCT_NAME update information is damaged."; return 1; }
	VERSION=$v NOTES=$n
}

newer() { [ "$(pkg version -t "$VERSION" "$(installed)")" = ">" ]; }

# The update must match this OPNsense series or an older one (26.7 update on 27.1 is fine).
series_ok() { [ "$(pkg version -t "$(opnsense-version -a)" "$SERIES")" != "<" ]; }

check() {
	d=$(mktemp -d /tmp/edition-check.XXXXXX) || exit 1
	trap 'rm -rf "$d"' EXIT
	if ! load_manifest "$d"; then result error "$ERR"
	elif ! newer; then result none "$PRODUCT_NAME is up to date."
	elif ! series_ok; then result blocked "$PRODUCT_NAME $VERSION needs OPNsense $SERIES. Update OPNsense first."
	else result update "$PRODUCT_NAME $VERSION is available."
	fi
}

fail() { progress error "$1"; logger -t edition-update "failed: $1"; rm -rf $WORK; exit 1; }

# Only the edition's own paths may be written.
allowed() {
	case "$1" in
	*..*) return 1 ;;
	share/edition/?*|opnsense/www/themes/$PRODUCT_SLUG/?*) ;;
	opnsense/mvc/app/controllers/OPNsense/Edition/?*|opnsense/mvc/app/models/OPNsense/Edition/?*) ;;
	opnsense/mvc/app/views/OPNsense/Edition/?*|opnsense/scripts/OPNsense/Edition/?*) ;;
	opnsense/service/conf/actions.d/actions_edition.conf) ;;
	etc/rc.syshook.d/early/05-edition|etc/rc.syshook.d/start/95-edition-guest) ;;
	*) return 1 ;;
	esac
}

rollback() {
	# Remove files the update added, then put the old ones back.
	while read -r f; do [ -e "$WORK/new/$f" ] && ! grep -Fqx "$f" $WORK/old.list && rm -f "/usr/local/$f"; done < $WORK/files
	tar -xpf $BACKUP -C /usr/local
}

install_update() {
	progress running "Downloading the $PRODUCT_NAME update"
	rm -rf $WORK; mkdir -p $WORK/new || fail "No space for the update."
	load_manifest $WORK || fail "$ERR"
	newer || { rm -rf $WORK; progress done "$PRODUCT_NAME is up to date."; exit 0; }
	series_ok || fail "This update needs OPNsense $SERIES. Update OPNsense first."
	fetch -q -T 60 -o $WORK/u.tar.gz "$URL/$FILE" 2>/dev/null || fail "The download failed. Nothing was changed."
	[ "$(stat -f %z $WORK/u.tar.gz)" = "$SIZE" ] && [ "$(sha256 -q $WORK/u.tar.gz)" = "$SHA256" ] ||
		fail "The downloaded file is damaged. Nothing was changed."

	progress running "Checking the $PRODUCT_NAME update"
	# Regular files only: no links, devices or folders.
	tar -tvzf $WORK/u.tar.gz > $WORK/long && [ -s $WORK/long ] && ! grep -qv '^-' $WORK/long ||
		fail "The update contains unexpected files. Nothing was changed."
	tar -tzf $WORK/u.tar.gz > $WORK/files
	while read -r f; do
		allowed "$f" || fail "The update contains unexpected files. Nothing was changed."
	done < $WORK/files
	tar -xzf $WORK/u.tar.gz -C $WORK/new --no-same-owner || fail "The update could not be unpacked. Nothing was changed."
	while read -r f; do
		case "$f" in
		*.php) php -l "$WORK/new/$f" >/dev/null 2>&1 ;;
		*.sh|etc/rc.syshook.d/*) sh -n "$WORK/new/$f" 2>/dev/null ;;
		*) true ;;
		esac || fail "The update did not pass its self-test. Nothing was changed."
	done < $WORK/files
	openssl pkey -pubin -in "$WORK/new/share/edition/update.pub" -noout 2>/dev/null ||
		fail "The update did not pass its self-test. Nothing was changed."

	progress running "Installing $PRODUCT_NAME $VERSION"
	while read -r f; do [ -e "/usr/local/$f" ] && printf '%s\n' "$f"; done < $WORK/files > $WORK/old.list
	grep -Fqx share/edition/VERSION $WORK/old.list || echo share/edition/VERSION >> $WORK/old.list
	tar -cf $BACKUP -C /usr/local -T $WORK/old.list || fail "Could not back up the current files. Nothing was changed."
	while read -r f; do
		mode=0644
		case "$f" in opnsense/scripts/*.php|opnsense/scripts/*.sh|etc/rc.syshook.d/*) mode=0755 ;; esac
		# install(1) -S replaces each file in one step, so a power cut leaves no half-written file.
		mkdir -p -m 0755 "/usr/local/$(dirname "$f")" &&
			install -S -o root -g wheel -m $mode "$WORK/new/$f" "/usr/local/$f" ||
			{ rollback; fail "The installation failed. The previous version was restored."; }
	done < $WORK/files
	printf '%s %s\n' "$PRODUCT_NAME" "$VERSION" > $WORK/VERSION
	install -S -o root -g wheel -m 0644 $WORK/VERSION $SHARE/VERSION ||
		{ rollback; fail "The installation failed. The previous version was restored."; }

	# Menu, permissions and page templates are cached.
	rm -f /var/lib/php/tmp/opnsense_menu_cache.xml /var/lib/php/tmp/opnsense_acl_cache.json
	rm -f /var/lib/php/cache/*
	logger -t edition-update "installed $PRODUCT_NAME $VERSION"
	rm -rf $WORK
	# Load new backend commands, then report success.
	service configd restart >/dev/null 2>&1
	progress done "$PRODUCT_NAME $VERSION is installed."
}

case "$1" in
check) check ;;
start)
	progress running "Starting the $PRODUCT_NAME update"
	exec daemon -f "$0" install ;;
install)
	# lockf keeps a second start from running at the same time.
	[ "$2" = locked ] || exec lockf -s -t 0 $LOCK "$0" install locked
	install_update ;;
progress)
	# The page asks this after an update. Repair then what versions up to 1.2.0 left out.
	if [ -f /usr/local/etc/edition/profile.json ] && [ ! -f /usr/local/etc/edition/protection-1 ] &&
		grep -q '"state":"done"' $PROGRESS 2>/dev/null; then
		daemon -f /usr/local/opnsense/scripts/OPNsense/Edition/protection.php catchup
	fi
	if [ -f $PROGRESS ]; then cat $PROGRESS; else echo '{"state":"idle","message":""}'; fi ;;
*) echo "usage: $0 check|start|install|progress" >&2; exit 64 ;;
esac
