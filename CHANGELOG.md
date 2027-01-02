# What is new

## 1.2.1

Only repairs, no new functions.

- **Fixed: no attack rules after the setup guide.** The firewall now waits for the internet connection and tries again.
  If rules are still missing, it says so in red on the dashboard and under *Intrusion prevention*, and keeps trying by itself.
- **Fixed: no automatic updates.** Attack rules and block lists are now renewed every night.
- **Less memory:** with less than 8 GB, the firewall uses smaller block lists and adds a swap file, so that DNS keeps working.
  We now recommend 8 GB.
- **Fixed: a blocked site could stay open for hours** if somebody had opened it shortly before the block lists were
  loaded. The firewall now forgets old answers as soon as new lists are in use.
- The firewall now counts the names in each block list, and downloads a list again if a part of it is missing.
- **Fixed: crash on virtual machines with a virtio network card** when the internet cable was unplugged while the
  firewall started and was plugged in later.
- Firewalls with an older version are repaired by this update too, right after the installation.
- Before a release, the finished image is now started on GitHub and tested: setup guide, blocking, a real attack
  pattern, updates, restart and a power cut.

## 1.2.0

- **Several protection levels at once:** choose for example Home and School together. The page lists everything that is
  included and which level brings it. *Office* now also blocks adult sites and gambling.
- **Rule tester:** enter from, to and port, and see if the connection is allowed and which policy decides.
- **Block from the Traffic page:** one click stops a device, an address or a service, also connections already open.
- **Reports and alerts by email:** a daily or weekly report with a PDF, and a message when the internet, a VPN tunnel, the
  disk or a protection has a problem, or when somebody logs in from a new address.
- **Kinds of networks:** Work, Home, Guest, Smart devices and Gaming fill in the VLAN, address, DHCP and policies.
- **Certificates:** upload files (.pfx, .p12, .pem, .crt, .key), use one for the firewall's own web page, replace one that
  expires, or make a request for a signing company.
- **More in the menu:** devices, test tools, dynamic routing, dynamic DNS, reverse proxy, mail gateway, login servers, guest
  login, RADIUS server, traffic analysis, packet capture, system health, log settings, high availability, automation,
  service monitor and SNMP.
- **One layout on every page:** same header, menu, edges, sizes and button places; the menu becomes compact on tablets and
  slides in on phones; tables keep their head in view and scroll inside their own box.
- **Full list of functions:** [docs/FEATURES.md](docs/FEATURES.md), menu by menu, down to every field.
- **Fixed:** lists in the memory, network statistics and routing diagnostics pages had no height.
- **Fixed:** settings saved by somebody while a protection level was being switched on were lost.
- **Safer updates:** on ZFS disks a copy of the whole system is kept before each OPNsense update, to go back to.
- **Recovery mode** asks on the screen of a virtual machine. Before, the question was only on the serial console.

## 1.1.0

- **New web interface:** dashboards, policies, network, VPN, security, logs and system in one clear menu. All other
  OPNsense pages stay available under *Advanced settings*, in the same look.
- **Setup guide:** asks everything first, then sets the firewall up with a progress screen.
- **First password:** it stays on the console until you replace it, and the first login asks for your own password,
  in the browser and on the console.
- **Network ports** are assigned by themselves at the first start: first port LAN, second port WAN.
- **VLAN** networks in one form, with DHCP and policies.
- **Gaming page:** open NAT, UPnP for chosen devices only, and low delay. New protection level *Gaming*.
- **Updates:** one button for MITSGuard and OPNsense. It saves a backup on your computer first.
- **User guide** for every page: [docs/USER-GUIDE.md](docs/USER-GUIDE.md).

Coming from 1.0.0? See [Updating from 1.0.0](docs/INSTALL.md#updating-from-100).

## 1.0.0

First release.
