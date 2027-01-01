<!-- Generated from branding/templates/docs/HARDENING.md by branding/apply-brand.ps1. Edit the template. -->
# {{PRODUCT_NAME}} hardening checklist

The fastest way: open **Dashboard > Security**. It scores your firewall and lists what still
needs attention, with a link to each setting. **Security Profiles > Protection level** switches
on a complete set of protections in one click.

## What {{PRODUCT_NAME}} does out of the box

- VM images get a **unique root password** on first boot, and you must replace it at the first login.
- The admin web GUI uses **HTTPS** and listens on **LAN only**.
- **SSH is off.**
- WAN drops **private and bogon** addresses.
- **CrowdSec** (community blocklists) is on. It shares the IP addresses that attack you with CrowdSec; see [PRIVACY.md](PRIVACY.md).
- All packages come from the official OPNsense repository and are **signature-checked**.
- No {{PRODUCT_NAME}} telemetry and no proprietary add-ons (the only closed component is the CPU microcode, used on bare metal).

## Security profiles

| | Home | Gaming | Office | School | Strict |
|---|---|---|---|---|---|
| Suricata IPS on WAN (drop) | Malware, botnets, phishing, known attackers | Home, smaller rule set | + exploits, scans, web and SQL attacks, DoS | + peer-to-peer, Tor | + remote-access tools, adware, DNS abuse |
| DNS blocklists | Threat intel + ads/trackers | Threat intel + lightest ad list | Threat intel + scams + badware hosts, adult, gambling | + filter bypass, unsafe search | + aggressive ads/trackers, dynamic DNS |
| CrowdSec | On | On | On | On | On |

You can switch on several profiles together: everything in any of them is active, with the strongest
of their ad lists. Profiles use the open ET Open rules and well-known public blocklists. Switching
profiles switches off rule sets the previous profile enabled; rule sets you enabled
yourself stay as they are. Every setting stays editable on the pages
under *Security Profiles*.

## Do these on day one

1. **Use a long root password** (16+ characters): *Users & Authentication > Users and groups*.
2. **Create your own admin account** for daily use: *Users & Authentication > Users and groups*, group `admins`.
3. **Turn on two-factor login**: create a two-factor code for each user under *Users & Authentication > Users and
   groups*, then follow the steps in the [user guide](USER-GUIDE.md).
4. **Keep the web interface on LAN** (default) and enable **HTTP Strict Transport Security**:
   *Advanced settings > System > Settings, Administration*.
5. **Keep SSH off.** If you need it: LAN only, keys only. Untick *Permit password login*
   and *Permit root user login*.
6. **Update**: *System > Updates*. Repeat weekly.
7. **Back up the settings**: *System > Backup and restore*. Keep the file off the firewall: it
   contains passwords and keys.

## More protection

| Layer | Where | Settings |
|---|---|---|
| Country blocking | *Policy & Objects > Addresses* | Needs a free MaxMind licence key (or a DB-IP Lite URL); use the alias in WAN block rules |
| Web proxy + antivirus | *Security Profiles > Web filter* and *Antivirus* | For schools: category filtering and download scanning |
| Logging | *Advanced settings > System > Settings, Logging* | Add a remote syslog / SIEM target |
| Guest and IoT networks | *Network > Interfaces > Add interface*, type VLAN | Separate VLANs; block access to LAN and the GUI |

## Good habits

- Never expose the web GUI, SSH or the console to the internet.
- Use separate VLANs for management, guests and IoT devices.
- Review IPS alerts and firewall logs weekly.
- Remove rules and services you no longer use.
