#!/bin/bash
# Tools for the virtual machine test on a GitHub runner (KVM, QEMU, a DHCP client; Chrome is already there).
set -euo pipefail
sudo apt-get update -q
sudo apt-get install -yq --no-install-recommends qemu-system-x86 qemu-utils ovmf busybox dnsutils > /tmp/apt.log || { tail -20 /tmp/apt.log; exit 1; }
[ -e /dev/kvm ] || { echo "::error::this runner has no KVM"; exit 1; }
google-chrome --version
