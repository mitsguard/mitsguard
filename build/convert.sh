#!/usr/bin/env bash
#
# Converts the edition VM disk image into every hypervisor format and writes
# SHA256SUMS. Runs on Linux (GitHub Actions ubuntu runner) after remaster.sh.
# Needs: qemu-img (package qemu-utils), xz, tar, sha256sum.
#
#   out/<Product>-<ver>-vm.img.xz  ->  dist/
#     <Product>-<ver>.qcow2         Proxmox, KVM, OpenStack, Nutanix AHV
#     <Product>-<ver>.ova           VMware ESXi/Workstation, VirtualBox
#     <Product>-<ver>.vmdk          VMware (manual import)
#     <Product>-<ver>.vhdx.xz       Hyper-V
#     <Product>-<ver>.vhd.xz        XCP-ng / XenServer, Azure-style tooling
#   and copies: -usb.img.xz, -serial.img.xz, .iso.xz, build-report.txt

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
# shellcheck source=../branding/brand.env
. "$ROOT/branding/brand.env"
# shellcheck source=config.env
. "$HERE/config.env"

OUT=${OUT:-$ROOT/out}
DIST=${DIST:-$ROOT/dist}
NAME=$PRODUCT_NAME-$MG_VERSION
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

log() { printf '==> %s\n' "$*"; }

mkdir -p "$DIST"
[ -f "$OUT/$NAME-vm.img.xz" ] || { echo "missing $OUT/$NAME-vm.img.xz" >&2; exit 1; }

log "decompressing VM image"
xz -dc "$OUT/$NAME-vm.img.xz" > "$TMP/disk.raw"
# Sparse-grow to the target virtual disk size (first boot expands the file system).
truncate -s "$VM_DISK_SIZE" "$TMP/disk.raw"

log "qcow2"
qemu-img convert -p -f raw -O qcow2 -c "$TMP/disk.raw" "$DIST/$NAME.qcow2"

log "vmdk (streamOptimized)"
qemu-img convert -p -f raw -O vmdk -o subformat=streamOptimized,adapter_type=lsilogic \
	"$TMP/disk.raw" "$DIST/$NAME.vmdk"

log "vhdx (dynamic)"
qemu-img convert -p -f raw -O vhdx -o subformat=dynamic "$TMP/disk.raw" "$TMP/$NAME.vhdx"
xz -T0 -6 -c "$TMP/$NAME.vhdx" > "$DIST/$NAME.vhdx.xz"

log "vhd (dynamic)"
qemu-img convert -p -f raw -O vpc -o subformat=dynamic,force_size=on "$TMP/disk.raw" "$TMP/$NAME.vhd"
xz -T0 -6 -c "$TMP/$NAME.vhd" > "$DIST/$NAME.vhd.xz"

log "ova"
capacity=$(stat -c %s "$TMP/disk.raw")
cp "$DIST/$NAME.vmdk" "$TMP/$NAME-disk1.vmdk"
vmdk_size=$(stat -c %s "$TMP/$NAME-disk1.vmdk")
sed -e "s|@NAME@|$NAME|g" \
    -e "s|@PRODUCT@|$PRODUCT_NAME|g" \
    -e "s|@VENDOR@|$COMPANY_NAME|g" \
    -e "s|@SITE_URL@|https://$WEBSITE_DOMAIN/|g" \
    -e "s|@COMPANY_URL@|$COMPANY_URL|g" \
    -e "s|@VERSION@|$MG_VERSION|g" \
    -e "s|@VMDK@|$NAME-disk1.vmdk|g" \
    -e "s|@VMDK_SIZE@|$vmdk_size|g" \
    -e "s|@CAPACITY@|$capacity|g" \
    "$HERE/appliance.ovf.in" > "$TMP/$NAME.ovf"
(
	cd "$TMP"
	{
		echo "SHA256($NAME.ovf)= $(sha256sum "$NAME.ovf" | cut -d' ' -f1)"
		echo "SHA256($NAME-disk1.vmdk)= $(sha256sum "$NAME-disk1.vmdk" | cut -d' ' -f1)"
	} > "$NAME.mf"
	# OVF descriptor must be the first file in the archive.
	tar --format=ustar -cf "$DIST/$NAME.ova" "$NAME.ovf" "$NAME.mf" "$NAME-disk1.vmdk"
)

log "installer images and report"
for f in "$NAME-usb.img.xz" "$NAME-serial.img.xz" "$NAME.iso.xz" build-report.txt packages.tsv; do
	[ -f "$OUT/$f" ] && cp "$OUT/$f" "$DIST/"
done

# Corresponding source (from collect-sources.sh). GitHub release files must be
# under 2 GiB, so the archive is split; join with: cat <name>-sources.tar.* > sources.tar
if [ -d "$OUT/sources" ]; then
	log "source archive"
	cp "$OUT/sources/SOURCES.txt" "$DIST/$NAME-SOURCES.txt"
	cp "$OUT/sources/LICENSES.txt" "$DIST/$NAME-LICENSES.txt"
	tar -C "$OUT" -cf - sources | split -b 1900m -d -a 2 - "$DIST/$NAME-sources.tar."
fi

log "SHA256SUMS"
( cd "$DIST" && sha256sum -- * | grep -v ' SHA256SUMS$' > SHA256SUMS )

ls -lh "$DIST"
