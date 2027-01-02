#!/bin/bash
#
# Starts an image in a virtual machine with a small network around it (Linux with KVM, as root):
#   client (network namespace "lan") -- bridge -- LAN [firewall] WAN -- internet
#
#   start.sh <disk image> <memory in MB> [bios|uefi] [disk|cdrom]
#
# Files in /tmp/vm: console.log, console.sock, monitor.sock, www/ (served to the firewall as http://10.0.2.2:8080)

set -euo pipefail
IMAGE=$1 MEMORY=$2 FIRMWARE=${3:-bios} KIND=${4:-disk} NIC=${NIC:-virtio-net-pci}
mkdir -p /tmp/vm/www; cd /tmp/vm

modprobe br_netfilter 2>/dev/null || true
sysctl -qw net.bridge.bridge-nf-call-iptables=0 2>/dev/null || true
if ! ip netns list | grep -qw lan; then
	ip netns add lan
	mkdir -p /etc/netns/lan; echo "nameserver 192.168.1.1" > /etc/netns/lan/resolv.conf
	ip link add brlan type bridge; ip link set brlan up
	ip link add vlan0 type veth peer name eth0 netns lan
	ip link set vlan0 master brlan up
	ip tuntap add fwlan mode tap; ip link set fwlan master brlan up
	ip netns exec lan ip link set lo up; ip netns exec lan ip link set eth0 up
	# what an infected server would answer: a rule of Emerging Threats looks for exactly this text
	echo "nothing special" > www/normal.txt
	echo "uid=0(root) gid=0(root) groups=0(root)" > www/attack.txt
	(cd www && setsid python3 -m http.server 8080 --bind 127.0.0.1 > ../www.log 2>&1 &)
fi

case $IMAGE in *.qcow2) F=qcow2 ;; *.vmdk) F=vmdk ;; *.vhdx) F=vhdx ;; *.vhd) F=vpc ;; *) F=raw ;; esac
if [ "$KIND" = cdrom ]; then
	DISK="-drive file=$IMAGE,format=raw,if=none,id=d0,media=cdrom,readonly=on -device scsi-cd,drive=d0,bus=scsi0.0"
else
	# never write to the image that will be published
	qemu-img create -q -f qcow2 -b "$IMAGE" -F $F disk.qcow2
	[ $F = raw ] || qemu-img resize -q disk.qcow2 48G
	DISK="-drive file=disk.qcow2,if=none,id=d0,discard=unmap -device scsi-hd,drive=d0,bus=scsi0.0"
fi
[ "$FIRMWARE" = uefi ] && DISK="$DISK -bios /usr/share/ovmf/OVMF.fd"

rm -f console.log console.sock monitor.sock
qemu-system-x86_64 -machine q35 -accel kvm -cpu host -smp 4 -m "$MEMORY" -display none -vga std -daemonize \
	-device virtio-scsi-pci,id=scsi0 $DISK \
	-netdev tap,id=lan,ifname=fwlan,script=no,downscript=no -device $NIC,netdev=lan,id=nlan,mac=52:54:00:12:00:01 \
	-netdev user,id=wan -device $NIC,netdev=wan,id=nwan,mac=52:54:00:12:00:02 \
	-chardev socket,id=c,path=console.sock,server=on,wait=off,logfile=console.log -serial chardev:c \
	-monitor unix:monitor.sock,server=on,wait=off -pidfile qemu.pid
echo "started $(basename "$IMAGE") with $MEMORY MB, $FIRMWARE, $NIC"
