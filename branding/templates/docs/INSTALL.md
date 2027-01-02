<!-- Generated from branding/templates/docs/INSTALL.md by branding/apply-brand.ps1. Edit the template. -->
# Installing {{PRODUCT_NAME}}

## Requirements

| | Minimum | Recommended (IPS + web proxy + many users) |
|---|---|---|
| CPU | 64-bit x86 (amd64), 2 cores | 4+ cores with AES-NI |
| RAM | 4 GB (with smaller block lists) | 8 GB or more |
| Disk | 32 GB | 64 GB+ SSD |
| Network | 2 adapters (LAN + WAN) | Intel NICs on bare metal; virtio / VMXNET3 in VMs |

First verify your download (see the README), then unpack `.xz` files with
`xz -d file.xz` (Linux/macOS) or 7-Zip (Windows).

## Network adapters: first = LAN, second = WAN

On first boot {{PRODUCT_NAME}} assigns the **first** network adapter to **LAN**
(`192.168.1.1/24`, DHCP server for your devices) and the **second** to **WAN**
(gets an address from your internet router by DHCP). The console shows the result.
To change it, log in on the console and choose **1) Assign interfaces**.
The [console guide](CONSOLE.md) shows this with pictures.

## Virtual machines (ready-installed disk images)

Import the disk and boot. On the **first boot** of a VM image:

- the disk grows to fill the virtual disk, and
- a **unique root password** is created and shown on the VM console, right above the login prompt, when startup has finished.
  It keeps appearing on the console at each boot until you change it.

### Proxmox VE (`.qcow2`)

```sh
qm create 900 --name {{PRODUCT_SLUG}} --memory 8192 --cores 2 --cpu host \
  --scsihw virtio-scsi-pci --agent enabled=1 \
  --net0 virtio,bridge=vmbr1 --net1 virtio,bridge=vmbr0     # net0 = LAN, net1 = WAN
qm importdisk 900 {{PRODUCT_NAME}}-<ver>.qcow2 local-lvm
qm set 900 --scsi0 local-lvm:vm-900-disk-0 --boot order=scsi0
qm start 900
```

### KVM / libvirt (`.qcow2`)

```sh
sudo cp {{PRODUCT_NAME}}-<ver>.qcow2 /var/lib/libvirt/images/{{PRODUCT_SLUG}}.qcow2
sudo virt-install --name {{PRODUCT_SLUG}} --memory 8192 --vcpus 2 --import \
  --disk path=/var/lib/libvirt/images/{{PRODUCT_SLUG}}.qcow2,bus=virtio \
  --network bridge=br-lan,model=virtio --network bridge=br-wan,model=virtio \
  --os-variant freebsd14.0 --graphics vnc --noautoconsole
```

### VMware ESXi / Workstation (`.ova`)

1. **Deploy OVF Template** (ESXi) or **File > Open** (Workstation) and choose the `.ova`.
2. Map the **LAN** network (adapter 1) and the **WAN** network (adapter 2).
3. Recommended on ESXi: change both adapters to **VMXNET3** before first boot.

### VirtualBox (`.ova`)

1. **File > Import Appliance** and choose the `.ova`.
2. Adapter 1 (LAN): Internal Network or Host-only. Adapter 2 (WAN): NAT or Bridged.

### Microsoft Hyper-V (`.vhdx.xz`)

1. Unpack to get `{{PRODUCT_NAME}}-<ver>.vhdx`.
2. New VM: **Generation 1**, 8192 MB static memory, use the VHDX as the existing disk.
3. Add a second **Network Adapter** (not legacy). Adapter 1 to an internal/private
   switch (LAN), adapter 2 to an external switch (WAN).

### XCP-ng / XenServer (`.vhd.xz`)

Unpack, then in Xen Orchestra use **Import > Disk**, create a VM from the "Other install
media" template, attach the imported disk and add two VIFs (first = LAN). You can also
install from the ISO.

### Nutanix AHV (`.qcow2`)

Prism: **Settings > Image Configuration > Upload Image** (type Disk), then create a VM
with 2 vCPU, 8 GB RAM, a disk **cloned from the image** and two NICs (first = LAN).

## ISO install (any hypervisor or server)

Unpack `{{PRODUCT_NAME}}-<ver>.iso.xz`, boot it and log in on the console as
`installer` / `opnsense` (the live installer account). Pick the target disk (UFS or ZFS)
and **set a strong root password** when asked. Remove the ISO and reboot.

## Bare metal (USB)

1. Unpack `{{PRODUCT_NAME}}-<ver>-usb.img.xz` (or `-serial.img.xz` for boxes with only a
   serial console, 115200 baud).
2. Write it to a USB stick (8 GB+) with balenaEtcher, Rufus (DD mode) or
   `dd if={{PRODUCT_NAME}}-<ver>-usb.img of=/dev/sdX bs=4M status=progress`.
3. Boot from USB, log in as `installer` / `opnsense`, install to the internal SSD and
   **set a strong root password**.

## First login

1. Connect a computer to the **LAN** port/network. It gets an address by DHCP.
2. Browse to **https://192.168.1.1** and accept the self-signed certificate once.
3. Log in as `root`. If the firewall still has its first password, it asks you to choose
   your own before anything else opens.
4. The **setup guide** opens. It asks everything first and changes nothing until you press
   **Start** at the end. You can leave it and come back.
5. Go to **System > Updates** and press **Update now**.

The [user guide](USER-GUIDE.md) explains every page.

## Updating from 1.0.0

Version 1.0.0 has no update button. Add it once: log in as `root` on the console, choose
**8) Shell** and run these two lines. Your settings stay as they are.

```sh
fetch -o - {{GITHUB_URL}}/raw/v1.2.0/updates/{{PRODUCT_SLUG}}-1.2.0.tar.gz | tar -xzf - -C /usr/local
/usr/local/opnsense/scripts/OPNsense/Edition/update.sh install
```

Then reload the web GUI. From now on use **System > Updates**.
Restart the firewall once, so the new start screen is active too.
