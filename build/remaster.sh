#!/bin/sh
#
# Image remaster: official OPNsense release images -> branded edition images.
#
# 1. Downloads the official images and verifies them three ways: the signed
#    checksum list, the checksum of the download and the OPNsense signature of
#    the image itself, all against the pinned OPNsense release key.
# 2. Adds the theme, the edition plugin (overview page, security profiles,
#    first-boot hook), safer factory defaults and the plugins in plugins.list.
# 3. Writes ready images to ./out.
#
# Runs as root on FreeBSD with the same major version as the OPNsense base
# (OPNsense 26.7 -> FreeBSD 15.1). Uses only FreeBSD base tools.

set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
. "$ROOT/branding/brand.env"
. "$HERE/config.env"
[ -f "$HERE/local.env" ] && . "$HERE/local.env"	# optional local overrides (not in git)

WORK=${WORK:-$ROOT/work}
OUT=${OUT:-$ROOT/out}
V=$OPNSENSE_VERSION
BASEURL=$OPNSENSE_MIRROR/$V
SLUG=$PRODUCT_SLUG
NAME=$PRODUCT_NAME-$MG_VERSION
REPORT=$OUT/build-report.txt
THEME_SRC=$ROOT/theme/os-theme-$SLUG/src/opnsense/www/themes/$SLUG
PLUGIN_SRC=$ROOT/plugin/os-$SLUG/src
MISSING_PLUGINS=""
MDS=""
MNTS=""

log() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

cleanup() {
	for m in $MNTS; do umount -f "$m" 2>/dev/null || true; done
	for d in $MDS; do mdconfig -d -u "$d" 2>/dev/null || true; done
}
trap cleanup EXIT INT TERM

[ "$(uname -s)" = FreeBSD ] || die "must run on FreeBSD"
[ "$(id -u)" = 0 ] || die "must run as root"
[ -d "$THEME_SRC" ] || die "theme not found: $THEME_SRC (run branding/apply-brand.ps1)"
[ -d "$PLUGIN_SRC" ] || die "plugin not found: $PLUGIN_SRC (run branding/apply-brand.ps1)"

mkdir -p "$WORK/dl" "$OUT"
: > "$REPORT"
echo "$PRODUCT_NAME $MG_VERSION on OPNsense $V (built on $(freebsd-version))" >> "$REPORT"

# ---------------------------------------------------------------------------
# 1. Download and verify
# ---------------------------------------------------------------------------

PUB=$WORK/dl/OPNsense-$V.pub
SUMS=$WORK/dl/OPNsense-$V-checksums-amd64.sha256

fetch_file() {	# url dest
	[ -s "$2" ] || fetch -q -o "$2" "$1" || die "download failed: $1"
}

verify_sig() {	# file sigfile
	openssl base64 -d -in "$2" -out "$2.bin" || return 1
	openssl dgst -sha256 -verify "$PUB" -signature "$2.bin" "$1" >/dev/null 2>&1
}

fetch_file "$BASEURL/OPNsense-$V.pub" "$PUB"
[ "$(sha256 -q "$PUB")" = "$OPNSENSE_PUBKEY_SHA256" ] \
	|| die "OPNsense public key does not match the pinned SHA-256 in config.env"
log "OPNsense $V release key matches the pinned fingerprint"

fetch_file "$BASEURL/OPNsense-$V-checksums-amd64.sha256" "$SUMS"
fetch_file "$BASEURL/OPNsense-$V-checksums-amd64.sha256.sig" "$SUMS.sig"
verify_sig "$SUMS" "$SUMS.sig" || die "signature of the checksum list is INVALID"
echo "verified: checksum list signature" >> "$REPORT"

get_image() {	# type ext -> prints path of the verified, decompressed image
	base=OPNsense-$V-$1-amd64.$2
	fetch_file "$BASEURL/$base.bz2" "$WORK/dl/$base.bz2"
	fetch_file "$BASEURL/$base.sig" "$WORK/dl/$base.sig"

	want=$(awk -v f="$base.bz2" 'index($0, "(" f ")") { print $NF; exit }' "$SUMS")
	[ -n "$want" ] || die "no checksum listed for $base.bz2"
	[ "$(sha256 -q "$WORK/dl/$base.bz2")" = "$want" ] || die "checksum mismatch for $base.bz2"

	bunzip2 -c "$WORK/dl/$base.bz2" > "$WORK/$base"
	verify_sig "$WORK/$base" "$WORK/dl/$base.sig" || die "OPNsense signature INVALID for $base"
	echo "verified: $base.bz2 sha256=$want, image signature OK" >> "$REPORT"
	echo "$WORK/$base"
}

# ---------------------------------------------------------------------------
# 2. Customise a mounted OPNsense root file system
# ---------------------------------------------------------------------------

harden_config() {	# root kind file(relative to root)
	[ -f "$1/$3" ] || return 0
	log "  factory defaults: /$3"
	MG_KIND=$2 MG_FILE=/$3 MG_HOST=$DEFAULT_HOSTNAME MG_THEME=$SLUG \
	chroot "$1" /usr/local/bin/php -r '
		$f = getenv("MG_FILE");
		$x = simplexml_load_file($f) or exit(1);
		$s = $x->system;
		$s->hostname = getenv("MG_HOST");
		$s->domain   = "home.arpa";            /* RFC 8375 name for local networks */
		$x->theme    = getenv("MG_THEME");    /* top-level <theme>, read by the MVC layout */
		if (!isset($s->webgui)) $s->addChild("webgui");
		$s->webgui->protocol   = "https";      /* admin GUI over HTTPS only ... */
		$s->webgui->interfaces = "lan";        /* ... and only on LAN */
		if (isset($s->ssh->enabled)) unset($s->ssh->enabled);   /* SSH stays off */
		foreach ($s->user as $u) {
			if ((string)$u->name === "root") $u->landing_page = "/ui/edition/app";   /* our pages open after login */
		}
		if (getenv("MG_KIND") === "vm") {
			/* VM disks keep /var and /tmp on disk: logs, IPS and CrowdSec data persist */
			unset($s->use_mfs_tmpvar);
			unset($s->use_mfs_tmp);
			unset($s->use_mfs_var);
		}
		$tmp = $f . ".new";
		$x->asXML($tmp) or exit(1);
		rename($tmp, $f) or exit(1);
	' || die "could not edit /$3"
}

# OPNsense generates php.ini and /conf/config.xml at boot. Plugin install
# scripts need both (they run the model migrations), so provide them inside
# the chroot for the duration of the build.
CHROOT_MADE_CONF=0
CHROOT_MADE_PHPINI=0

chroot_prepare() {	# root
	r=$1
	mount -t devfs devfs "$r/dev"; MNTS="$r/dev $MNTS"
	if [ -e "$r/etc/resolv.conf" ]; then cp -p "$r/etc/resolv.conf" "$WORK/resolv.conf.orig"; fi
	cp /etc/resolv.conf "$r/etc/resolv.conf"
	CHROOT_MADE_CONF=0; CHROOT_MADE_PHPINI=0
	if [ ! -f "$r/conf/config.xml" ]; then
		mkdir -p "$r/conf"; cp -p "$r/usr/local/etc/config.xml" "$r/conf/config.xml"; CHROOT_MADE_CONF=1
	fi
	if [ ! -f "$r/usr/local/etc/php.ini" ]; then
		inc=$(sed -n 's/^include_path *= *//p' "$r/usr/local/opnsense/service/templates/OPNsense/WebGui/php.ini" | head -1)
		[ -n "$inc" ] || die "cannot find the PHP include_path template"
		printf 'include_path = %s\n' "$inc" > "$r/usr/local/etc/php.ini"; CHROOT_MADE_PHPINI=1
	fi
	for d in cache sessions tests tmp; do mkdir -p "$r/var/lib/php/$d"; done
	chmod 1777 "$r/var/lib/php/tmp"
}

chroot_pids() {	# root -> processes whose root directory is this chroot (never the build itself)
	ino=$(stat -f %i "$1")
	fstat -f "$1" 2>/dev/null | awk -v ino="$ino" 'NR > 1 && $4 == "root" && $6 == ino { print $3 }' | sort -u
}

stop_chroot_processes() {	# root : plugin install scripts may start daemons inside the chroot
	pids=$(chroot_pids "$1")
	[ -n "$pids" ] || return 0
	log "  stopping processes left inside the image: $(echo $pids)"
	kill $pids 2>/dev/null || true
	sleep 3
	pids=$(chroot_pids "$1")
	[ -n "$pids" ] && kill -9 $pids 2>/dev/null || true
	sleep 1
}

chroot_finish() {	# root
	r=$1
	stop_chroot_processes "$r"
	if [ "$CHROOT_MADE_CONF" = 1 ]; then
		# The initialised config (plugin defaults + hardening) becomes the factory default.
		mv "$r/conf/config.xml" "$r/usr/local/etc/config.xml"
		rm -rf "$r/conf/backup"
	fi
	[ "$CHROOT_MADE_PHPINI" = 1 ] && rm -f "$r/usr/local/etc/php.ini"
	# OPNsense writes this file to test for a read-only root. Left behind by a plugin
	# install, it makes install media think they are installed: no "installer" login.
	rm -f "$r/.probe.for.readonly"
	# Drop caches written during the build (menu/ACL are rebuilt with the edition plugin at boot).
	rm -rf "$r/var/lib/php/tmp/"* "$r/var/lib/php/cache/"* "$r/var/lib/php/sessions/"* "$r/tmp/"* 2>/dev/null || true
	if [ -f "$WORK/resolv.conf.orig" ]; then mv "$WORK/resolv.conf.orig" "$r/etc/resolv.conf"; else rm -f "$r/etc/resolv.conf"; fi
	umount "$r/dev"; MNTS=$(echo "$MNTS" | sed "s|$r/dev||")
}

install_plugins() {	# root
	r=$1
	log "  installing plugins from the signature-checked OPNsense repository"
	export ASSUME_ALWAYS_YES=yes IGNORE_OSVERSION=yes
	chroot "$r" /usr/sbin/pkg update -f >/dev/null || die "pkg update failed inside the image"
	# Bring every package to the repository's current 26.x.y level first. Installing
	# plugins into an older image otherwise upgrades only part of the system.
	log "  updating all packages to the current OPNsense release"
	chroot "$r" /usr/sbin/pkg upgrade -y > "$WORK/pkg-upgrade.log" 2>&1 || die "package upgrade failed (see work/pkg-upgrade.log)"
	# Base system and kernel to the matching level (OPNsense's own updater, signature-checked sets).
	log "  updating the base system and kernel to match"
	chroot "$r" /usr/local/sbin/opnsense-update -bk > "$WORK/base-kernel.log" 2>&1 || die "base/kernel update failed (see work/base-kernel.log)"
	rm -rf "$r/var/cache/opnsense-update/"* 2>/dev/null || true
	echo "core: $(chroot "$r" /usr/sbin/pkg query '%n %v' opnsense 2>/dev/null || echo unknown)," \
		"base $(chroot "$r" /usr/local/sbin/opnsense-version -v base), kernel $(chroot "$r" /usr/local/sbin/opnsense-version -v kernel)" >> "$REPORT"
	for p in $(sed -e 's/#.*//' "$HERE/plugins.list"); do
		if chroot "$r" /usr/sbin/pkg install -y "$p" > "$WORK/pkg-$p.log" 2>&1; then
			echo "plugin: $p $(chroot "$r" /usr/sbin/pkg query %v "$p")" >> "$REPORT"
		else
			echo "plugin: $p MISSING (see work/pkg-$p.log)" >> "$REPORT"
			case " $MISSING_PLUGINS " in *" $p "*) ;; *) MISSING_PLUGINS="$MISSING_PLUGINS $p";; esac
		fi
	done
	chroot "$r" /usr/sbin/pkg clean -ay >/dev/null 2>&1 || true

	# Self-test: the package set must be consistent and the runtimes used by
	# configd and the web GUI must load.
	chroot "$r" /usr/sbin/pkg check -d -q > "$WORK/pkg-check.log" 2>&1 || die "package dependencies are broken (see work/pkg-check.log)"
	chroot "$r" /usr/local/bin/python3 -c 'import xml.etree.ElementTree, xml.parsers.expat, sqlite3, ssl, jinja2' \
		|| die "Python runtime check failed inside the image"
	chroot "$r" /usr/local/bin/php -r 'exit(extension_loaded("simplexml") && extension_loaded("phalcon") ? 0 : 1);' \
		|| die "PHP runtime check failed inside the image"
	# Make sure every installed model is migrated into the config.
	chroot "$r" /usr/local/bin/php /usr/local/opnsense/mvc/script/run_migrations.php > "$WORK/migrations.log" 2>&1 \
		|| die "model migrations failed (see work/migrations.log)"
}

customise() {	# root kind(vm|installer)
	r=$1 kind=$2
	log "customising ($kind) $r"

	chroot_prepare "$r"
	install_plugins "$r"
	# Package list with licences, for build/collect-sources.sh and the release notes.
	if [ ! -s "$OUT/packages.tsv" ]; then
		chroot "$r" /usr/local/bin/python3 - < "$HERE/pkg-list.py" > "$OUT/packages.tsv" \
			|| die "could not list the installed packages"
		echo "packages: $(($(wc -l < "$OUT/packages.tsv") - 1)) (list with licences: packages.tsv)" >> "$REPORT"
	fi

	# Theme
	mkdir -p "$r/usr/local/opnsense/www/themes/$SLUG"
	cp -R "$THEME_SRC/" "$r/usr/local/opnsense/www/themes/$SLUG/"

	# Edition plugin (overview page, security profiles, first-boot hook, brand info)
	# Files only, owned by root:wheel: a plain copy as root would keep the build user's
	# uid, also on /usr/local itself, while some of these files run as root at boot.
	(cd "$PLUGIN_SRC" && find . ! -type d | tar -cf - --uid 0 --gid 0 --uname root --gname wheel -T -) \
		| (cd "$r/usr/local" && tar -xpf -)
	for f in . $(cd "$PLUGIN_SRC" && find . ! -type d); do
		[ "$(stat -f %u:%g "$r/usr/local/$f")" = 0:0 ] || die "/usr/local/$f is not owned by root:wheel"
	done
	chmod 0755 "$r/usr/local/etc/rc.syshook.d/early/05-edition" "$r/usr/local/etc/rc.syshook.d/start/95-edition-guest" \
		"$r/usr/local/opnsense/scripts/OPNsense/Edition/"*.php \
		"$r/usr/local/opnsense/scripts/OPNsense/Edition/"*.sh
	# Boot screen. The boot hook installs the same files on the firewall; the image needs them
	# already for its first start. rc.loader must not run here: it would look at the build host.
	boot=$r/usr/local/share/edition/boot
	install -m 0444 "$boot/gfx-$SLUG.lua" "$boot/local.lua" "$r/boot/lua/" || die "could not install the boot screen"
	install -m 0644 "$boot/90-edition" "$r/usr/local/etc/rc.loader.d/90-edition"
	cat "$boot/90-edition" >> "$r/boot/loader.conf"
	# Without this key the firewall cannot check updates of the edition.
	[ -s "$r/usr/local/share/edition/update.pub" ] || die "the update key share/edition/update.pub is missing"
	# Self-test: every PHP file of the edition plugin must parse.
	for f in $(cd "$r" && find usr/local/opnsense/scripts/OPNsense/Edition usr/local/opnsense/mvc/app/controllers/OPNsense/Edition -name '*.php'); do
		chroot "$r" /usr/local/bin/php -l "/$f" >/dev/null || die "PHP syntax error in /$f"
	done

	# Branding, credits and version
	mkdir -p "$r/usr/local/share/edition"
	cp "$ROOT/branding/logo/"*.svg "$ROOT/NOTICE.md" "$ROOT/LICENSE" "$r/usr/local/share/edition/"
	cp -R "$ROOT/licenses" "$r/usr/local/share/edition/"
	core=$(chroot "$r" /usr/sbin/pkg query %v opnsense 2>/dev/null); [ -n "$core" ] || core=$V
	printf '%s %s (OPNsense %s)\n' "$PRODUCT_NAME" "$MG_VERSION" "$core" > "$r/usr/local/share/edition/VERSION"

	install -d -m 0700 "$r/usr/local/etc/edition"
	if [ "$kind" = vm ]; then : > "$r/usr/local/etc/edition/firstboot"; fi

	harden_config "$r" "$kind" conf/config.xml
	[ "$CHROOT_MADE_CONF" = 1 ] || harden_config "$r" "$kind" usr/local/etc/config.xml
	chroot_finish "$r"
}
# ---------------------------------------------------------------------------
# 3. Disk images
# ---------------------------------------------------------------------------

find_ufs() {	# md -> first UFS provider (GPT, MBR slice or bare BSD label)
	for p in /dev/${1}p* /dev/${1}s* /dev/${1}[a-h]; do
		[ -e "$p" ] || continue
		[ "$(fstyp "$p" 2>/dev/null)" = ufs ] && { echo "${p#/dev/}"; return 0; }
	done
	return 1
}

grow_partition() {	# provider
	case "$1" in
	*s[0-9][a-h]) slice=${1%?}; disk=${slice%s*}
		gpart resize -i "${slice##*s}" "$disk" >/dev/null && gpart resize -i 1 "$slice" >/dev/null ;;
	*p[0-9]*) disk=${1%p*}; gpart resize -i "${1##*p}" "$disk" >/dev/null ;;
	*[0-9][a-h]) gpart resize -i 1 "${1%?}" >/dev/null ;;	# bare BSD label (nano image)
	*) return 1 ;;
	esac
}

finish_output() {	# file outname
	if [ "$MG_COMPRESS" = 1 ]; then
		log "compressing $2"
		xz -T0 -6 -c "$1" > "$OUT/$2.xz" && rm -f "$1"
	else
		mv "$1" "$OUT/$2"
	fi
}

remaster_disk() {	# type kind outname
	img=$(get_image "$1" img)
	log "remastering $1 image -> $3"
	truncate -s "+${IMAGE_GROW_MB}M" "$img"
	md=$(mdconfig -a -t vnode -f "$img"); MDS="$md $MDS"
	gpart recover "$md" >/dev/null 2>&1 || true
	prov=$(find_ufs "$md") || die "no UFS root file system in the $1 image"
	if grow_partition "$prov"; then
		growfs -y "/dev/$prov" >/dev/null
	else
		die "could not grow $prov in the $1 image"
	fi
	mnt=$WORK/mnt-$1; mkdir -p "$mnt"
	mount "/dev/$prov" "$mnt"; MNTS="$mnt $MNTS"
	customise "$mnt" "$2"
	sync
	umount "$mnt"; MNTS=$(echo "$MNTS" | sed "s|$mnt||")
	mdconfig -d -u "$md"; MDS=$(echo "$MDS" | sed "s|$md||")
	finish_output "$img" "$3"
}

# ---------------------------------------------------------------------------
# 4. ISO (rebuilt with BIOS + UEFI boot, same volume label as upstream)
# ---------------------------------------------------------------------------

remaster_iso() {
	iso=$(get_image dvd iso)
	log "remastering ISO"
	md=$(mdconfig -a -t vnode -f "$iso"); MDS="$md $MDS"
	label=$(fstyp -l "/dev/$md" | awk '{ print $2 }')
	[ -n "$label" ] || die "could not read the ISO volume label"
	ro=$WORK/iso-ro; tree=$WORK/iso-root
	# the base system sets immutable flags on some libraries: clear them before removing
	[ -d "$tree" ] && chflags -R noschg "$tree"
	rm -rf "$tree"; mkdir -p "$ro" "$tree"
	mount -t cd9660 -o ro "/dev/$md" "$ro"; MNTS="$ro $MNTS"
	(cd "$ro" && tar -cf - .) | (cd "$tree" && tar -xpf -)
	umount "$ro"; MNTS=$(echo "$MNTS" | sed "s|$ro||")
	mdconfig -d -u "$md"; MDS=$(echo "$MDS" | sed "s|$md||")
	rm -f "$iso"

	customise "$tree" installer

	esp=$WORK/esp; rm -rf "$esp"; mkdir -p "$esp/EFI/BOOT"
	cp "$tree/boot/loader.efi" "$esp/EFI/BOOT/BOOTX64.efi"
	# 4 MiB FAT12 needs 4 sectors per cluster: 1 would exceed FAT12's 4084-cluster limit
	# and UEFI firmware rejects the image (BIOS boot still works, which hides the bug).
	makefs -t msdos -o fat_type=12 -o sectors_per_cluster=4 -o volume_label=EFISYS \
		-s 4096k "$WORK/efiboot.img" "$esp" >/dev/null
	fsck_msdosfs -n "$WORK/efiboot.img" >/dev/null 2>&1 || die "the UEFI boot image is not a valid FAT file system"
	makefs -t cd9660 -o rockridge -o label="$label" -o publisher="$PRODUCT_NAME" \
		-o "bootimage=i386;$tree/boot/cdboot" -o no-emul-boot \
		-o "bootimage=i386;$WORK/efiboot.img" -o no-emul-boot -o platformid=efi \
		"$WORK/$NAME.iso" "$tree"
	chflags -R noschg "$tree"
	rm -rf "$tree" "$esp"
	finish_output "$WORK/$NAME.iso" "$NAME.iso"
}

# ---------------------------------------------------------------------------

for t in $MG_IMAGES; do
	case "$t" in
	nano)   remaster_disk nano   vm        "$NAME-vm.img" ;;
	vga)    remaster_disk vga    installer "$NAME-usb.img" ;;
	serial) remaster_disk serial installer "$NAME-serial.img" ;;
	dvd)    remaster_iso ;;
	*)      die "unknown image type: $t" ;;
	esac
done

[ -n "$MISSING_PLUGINS" ] && echo "MISSING PLUGINS:$MISSING_PLUGINS" >> "$REPORT"
if [ -n "$MISSING_PLUGINS" ] && [ "$MG_STRICT_PLUGINS" = 1 ]; then
	die "plugins could not be installed:$MISSING_PLUGINS (see $REPORT)"
fi

log "done:"; ls -lh "$OUT"
