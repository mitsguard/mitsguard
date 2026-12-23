<!-- Generated from branding/templates/docs/BUILDING.md by branding/apply-brand.ps1. Edit the template. -->
# Building {{PRODUCT_NAME}} images

Both ways run the same script, [`build/remaster.sh`](../build/remaster.sh), inside a
FreeBSD VM whose version matches the OPNsense base (`FREEBSD_VERSION` in `build/config.env`).

## What the build does

1. Downloads the official OPNsense images and verifies them three ways against the
   **pinned** OPNsense release key (`OPNSENSE_PUBKEY_SHA256`):
   the signature of the checksum list, the checksum of the download and the signature
   of the decompressed image. Any mismatch stops the build.
2. Installs the plugins in [`build/plugins.list`](../build/plugins.list) from the
   signature-checked OPNsense repository and initialises their settings.
3. Adds the theme and the edition plugin, and sets the factory defaults:
   host name, `home.arpa`, theme, HTTPS GUI on LAN only, SSH off, and on VM images
   persistent `/var` + `/tmp` plus the first-boot password marker.
4. Writes `out/build-report.txt` (verification results, plugin versions).

## On GitHub

Push a tag such as `v1.0.0`, or start *Actions > Build and release > Run workflow*
(manual runs build without publishing). See [RELEASING.md](RELEASING.md).

## On Windows: the local lab

`tools/windows-lab/lab.ps1` runs everything on your own PC with portable QEMU:
no admin rights, no Hyper-V, no GitHub needed.

Needs: Windows 10/11, Python 3, about 60 GB free disk. QEMU runs in software
emulation, so it is slow: count 30 to 60 minutes for a VM-image build.

```powershell
# one time: portable QEMU + 7-Zip, FreeBSD build VM (checksum verified), lab SSH key
powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 setup

# build the VM image (fast path) and convert it to qcow2 / vhdx / vmdk / ova
powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 build

# build everything (VM image, USB, serial, ISO)
powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 build -Images "nano vga serial dvd"

# boot the result: GUI on https://127.0.0.1:8443, console in test-serial.log
powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 test

# stop the VMs
powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 stop
```

The lab lives next to the repository in `..\mitsguard-lab` (change it with `-LabDir`
or the `MG_LAB` environment variable). Images land in `<lab>\out`.

Faster builds: enable **Windows Hypervisor Platform** (needs admin, then reboot) and
replace `-accel tcg,...` with `-accel whpx` in `lab.ps1`.

## Changing what goes into the image

| To change | Edit |
|---|---|
| Name, colours, logo, domain, contacts | `branding/brand.env`, then run `branding\apply-brand.ps1` |
| Preinstalled plugins | `build/plugins.list` |
| OPNsense version | `OPNSENSE_VERSION`, `FREEBSD_VERSION`, `OPNSENSE_PUBKEY_SHA256` in `build/config.env`, and `release:` in the workflow |
| Overview page, profiles | `branding/templates/plugin/...` (then run `apply-brand.ps1`) |
| Factory defaults | `harden_config` in `build/remaster.sh` |
