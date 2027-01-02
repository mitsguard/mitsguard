# {{PRODUCT_NAME}} user guide

How to install, set up and manage the firewall, section by section. The order is the
same as the menu on the left of the firewall's web page.

**Contents**

1. [Before you start](#1-before-you-start)
2. [Install](#2-install)
3. [First login and setup guide](#3-first-login-and-setup-guide)
4. [How the pages work](#4-how-the-pages-work)
5. [Dashboard](#5-dashboard)
6. [Network](#6-network)
7. [Policy & Objects](#7-policy--objects)
8. [Security Profiles](#8-security-profiles)
9. [VPN](#9-vpn)
10. [Users & Authentication](#10-users--authentication)
11. [Logs & Reports](#11-logs--reports)
12. [System](#12-system)
13. [Recipes: common jobs](#13-recipes-common-jobs)
14. [Regular work](#14-regular-work)
15. [When something does not work](#15-when-something-does-not-work)

---

## 1. Before you start

You need a PC, server or virtual machine with **two network ports**, 8 GB of memory
(4 GB works with smaller block lists) and a 32 GB disk. The first port is your own network (**LAN**), the
second is the internet (**WAN**).

```
Internet -- provider's router or modem -- [WAN]  {{PRODUCT_NAME}}  [LAN] -- switch / Wi-Fi -- your devices
```

Useful words:

| Word | Meaning |
|---|---|
| LAN / WAN | Your own network / the internet side |
| DHCP | Gives every device an address automatically |
| DNS | Turns names such as example.com into addresses |
| NAT | All devices share one internet address |
| Policy | A rule: who may reach what |
| VPN | A private, encrypted way into your network from outside |

## 2. Install

[INSTALL.md](INSTALL.md) has the exact steps for each system: USB stick for a real PC,
and ready images for Proxmox, VMware, VirtualBox, Hyper-V and KVM.

After the first start the screen of the firewall shows two things: the **web address**
and the **first password**. Wait until startup has finished, because the password is
printed at the end. It stays on the screen, also after a restart, until you choose your
own password.

## 3. First login and setup guide

1. Connect a computer to the LAN port. It gets an address by itself.
2. Open the address from the screen, normally `https://192.168.1.1`.
3. The browser warns about the certificate. This is normal for a new firewall, because
   it made its own certificate. Continue.
4. Log in as `root` with the password from the screen.
5. Choose your own password: at least 10 characters. Nothing else opens before this is
   done, and the first password then disappears from the screen of the firewall.
6. The **setup guide** opens.

You can also log in on the firewall itself. It asks for your own password there in the
same way. The password is the same for the screen and the web pages.
The [console guide](CONSOLE.md) shows every step with pictures.

The guide asks everything first. **Nothing changes until you press Start at the end.**
You can skip a step, leave, and come back. If you reload the page, only passwords are asked again.

| Step | What to choose |
|---|---|
| Password | Already done at the first login. |
| Name and time zone | Any name, for example `office-fw`. The time zone matters for logs and schedules. |
| Internet | **Automatic** for most providers. **User name and password** for PPPoE. **Fixed address** if your provider gave you one. |
| Local network | Keep it if you are not sure. Change it when your provider's router uses the same range; the guide warns you. |
| Protection level | Home, Gaming, Office, School or Strict. See [Protection level](#protection-level). |
| Internet access rules | Everybody may go online, or nobody until you create policies. |
| Remote access | WireGuard VPN for phones and laptops, or not now. |
| Check and start | A list of your answers. **Start** switches everything on and shows the progress. |

If a step fails, the guide says why. You can try it again or continue without it.
If you changed the address of the local network, the last page shows the new address:
unplug and reconnect your computer, then open it.

Download a backup at the end and keep it somewhere safe.

## 4. How the pages work

- **Menu**: click a section to open it. The button next to the logo makes it small.
- **Search** (top): type a word such as `port` or `vpn` to find the page.
- **Lists**: click a column to sort. **Create** is at the top left. At the end of each
  row are Edit, Copy and Delete. The switch turns an entry off without deleting it.
- **Forms**: only the usual settings are shown. **More settings** opens the rest.
  Mistakes are shown in red under the field.
- **Create new inside a form**: click a field such as Source, then **Create new**. The new
  address or service is selected for you, and nothing you typed is lost.
- **Save** makes a change active at once. Each change is kept in the
  [Change history](#change-history), so you can go back.
- **Advanced settings** (bottom of the menu): all pages of OPNsense, the system
  {{PRODUCT_NAME}} is built on. You rarely need them.
- What you see depends on your permissions. Pages you may not open are hidden.

## 5. Dashboard

**Status** shows whether the internet works, how many devices are online, open and blocked
connections, processor, memory and disk, and traffic now. Use **Add widget** to add a box, drag
a box to move it, use its buttons to resize or remove it. **Reset layout** brings
back the original.

**Security** shows what is protecting you, and the newest attacks and blocked connections.

**Network overview** draws your ports, networks and devices.

**Devices** lists every device the firewall has seen, with its address, maker and when it was last seen.

## 6. Network

### Interfaces
Every port and network of the firewall, with its address and speed.
- **Change an address**: click the name, choose *Fixed address* or *Automatic (DHCP)*, save.
- **Add a network**: press *Add interface* and choose what it is for: *Work*, *Home*, *Guest*, *Smart devices* or
  *Gaming*. The name, the address and the policies are filled in, and you can change them. As *Type* choose:
  - **Network port**: a free port of the firewall.
  - **VLAN**: a separate network on a cable you already use. Enter the VLAN number.

  The same form switches on DHCP and creates the policies: *Only the internet*, *Everything* or *Nothing yet*.

| Kind of network | Its devices may reach |
|---|---|
| Work, Home | The internet and your other networks |
| Guest | Only the internet |
| Smart devices | Only the internet. Your LAN can still reach them |
| Gaming | Only the internet. Set open NAT and low delay under [Gaming](#gaming) |

### VLAN
The list of all VLANs. A VLAN makes several separate networks on one cable, for example staff and guests.
Your switch or access point must support VLANs and use the same number. To create one together
with its network, use *Interfaces*, *Add interface*, type *VLAN*.

### Gateways
The way out to the internet. *Test it all the time* checks the connection, and is
needed for automatic switching between two providers.

### Static routes
Tells the firewall which router leads to another network. Only for networks with more than one router.

### SD-WAN (multi-WAN)
Two internet connections together. Put both under *Use first* to share the
traffic, or one under *Use first* and one under *Then* as a spare. Then choose the group in your
internet policy: *More settings*, *Internet connection*.

### DNS
- **Settings**: DNS server on or off, safe search for children, DNS report.
- **Own names**: your own names, for example `printer.home.arpa` = `192.168.1.20`.
- **DNS servers**: ask chosen servers, also encrypted.

### DHCP server
- **Address ranges**: which addresses devices get.
- **Fixed addresses**: the same address for one device every time.
- **Devices**: who has an address now. *Always this address* makes it fixed with one click.

### Traffic shaping
Limits the speed of a network or gives important traffic its share. Create a **limit**
first, then a **rule** that says who it applies to.

### Gaming
For consoles and gaming PCs. Choose the devices, then:
- **Keep the same port** solves "Strict NAT" in many games.
- **Open ports by itself (UPnP)** needs the UPnP plugin. Only the chosen devices may open ports.
- **Keep games fast when others download**: enter about 95 % of your real internet speed.

The box on the right tells you if your provider gives you a public address. Without one, no
firewall can give you a fully open NAT.

### Dynamic routing (OSPF, BGP)
For larger networks: routes are exchanged with other routers by OSPF, BGP or RIP. Needs the FRR plugin, which is included.

### Dynamic DNS
Keeps a name such as `office.example.com` pointed at your internet address when your provider changes it. Needed if you
connect from outside and have no fixed address. Press **+**, choose your DNS service, and enter its login and the name.

### Test tools
Ping, trace route, port probe and DNS lookup from the firewall, and the tables of known devices (ARP, NDP).

## 7. Policy & Objects

### Firewall policies
A policy says **who** (source) may reach **what** (destination) with **which service**, and **when**.
They are checked from top to bottom, and **the first match decides**. What no policy allows is blocked.

Create one: *Create policy*, give it a name, choose the network it comes from, source, destination,
service and action. The box on the right repeats it in plain words.

| Action | Result |
|---|---|
| Accept | Allowed |
| Deny | Blocked without an answer |
| Reject | Blocked, and the sender is told at once |

New policies go to the end of the list. **Drag** a blocking policy above the general "allow" policy,
otherwise it never matches. The *Traffic* column shows which policies are used.

### Rule tester
Answers one question: would this connection be allowed, and which policy decides? Enter from where, to where,
and the port. The result shows each step (DNS filter, port forward, policy) and a link to the policy that decided.
The test only reads the active policies. It sends nothing and changes nothing. Intrusion prevention, CrowdSec
updates and the web filter are not part of it.

### Port forwards
Lets people on the internet reach a device inside. Choose the port, the device and its
port. Limit *Allowed from* when only some people need it. For staff, a VPN is safer.

### Internet sharing (NAT)
Lets all devices use one internet address. *Automatic* is right for almost everyone.

### Addresses
Names for devices, networks, countries, websites, lists from the internet, or groups of these. A name can be
used in many policies: change it once and all of them follow.

### Services
Names for ports, for example `Web_Ports` = 80 and 443. The usual ones already exist.

### Interface groups
Several networks as one, so one policy covers all of them.

### Schedules
Times for policies, for example work hours. For a time over midnight, add two lines.

### Virtual IPs
Extra addresses for the firewall, for example more public addresses, or a shared address for two firewalls.

## 8. Security Profiles

### Protection level
One click sets up intrusion prevention, the DNS filter and blocking of known attackers. You can choose one level
or **several together**. Below the levels you see everything that is included, and which level brings it.

| Level | For | Adds |
|---|---|---|
| Home | Families | Malware, phishing and known attackers, ads and trackers |
| Gaming | Consoles and gaming PCs | Lighter checks, so games and voice chat work |
| Office | Companies | Home, plus exploits, scans, web attacks, scam sites, adult sites and gambling |
| School | Schools, children | Office, plus file sharing, ways around the filter and unsafe search engines |
| Strict | High security | School, plus remote access tools and strict ad blocking. You will need to allow some sites. |

With several levels, everything from all of them is on. *Gaming* has lighter checks, so together with another level
its advantage is gone: for the fastest games choose only *Gaming*, or put consoles in their own network.
You can change the levels at any time.

Attack rules and block lists are **renewed every night**, at a time between 2 and 6 o'clock that each firewall chooses
by itself. You see the job under *Advanced settings > System > Settings > Cron*.

With **less than 8 GB of memory**, the firewall uses the small versions of the big block lists and adds a 2 GB swap file.
More sites get through than with the full lists. After adding memory, choose the level again to get the full lists.

### Intrusion prevention
Compares traffic with known attacks.
- **Status**: how many attack rules are installed, and when they were renewed. *None* means that nothing is blocked:
  check the internet connection and press *Update rules now*.
- **Settings**: on or off, and *Block attacks*. With this off, attacks are only written down.
- **Rule sets**: which kinds of attack. After changing them, press *Apply changes*.
- **Events**: what was found.

### DNS filter
Blocks bad or unwanted sites by name for the whole network. Choose lists, add your own names, and
put sites that must work under *Always allow*. *Test a name* tells you if a site is blocked.

It only works for devices that use this firewall as their DNS server. Devices with DHCP do this by themselves.

### Known attackers
CrowdSec blocks addresses that attack others. *Unblock* lets one in again. The addresses that attack
you are shared with CrowdSec; you can switch this off under *Settings*.

### Web filter
Checks web pages through a proxy. Most networks do not need it, because the DNS filter is easier.
**SSL inspection** looks inside encrypted pages: every device must first trust a certificate from
this firewall. Tell the people who use the network, and check the law in your country.

### Antivirus
Scans web downloads with ClamAV. Needs the web filter and about 1.5 GB of memory.

### Reverse proxy (HAProxy)
Publishes servers from your network under their own names, with certificates, and spreads the load over several servers.

### Mail gateway (Postfix)
Receives mail for your own mail server, filters spam and passes it on. Only needed if you run a mail server yourself.
The spam filter is the Rspamd plugin. Ports stay closed until you create a policy for them.

## 9. VPN

| VPN | Best for |
|---|---|
| WireGuard | Phones and laptops. Fast and easy. |
| OpenVPN | Staff who log in with a user name and password |
| IPsec | Connecting two offices, also with firewalls of other brands |
| Tailscale | When your provider gives you no public address |

**Overview** shows all connections in one list.

### WireGuard
1. *Server settings*: check the public address or name, save. The policies are created for you.
2. *People and devices*, *Add device*: enter a name.
3. On the phone, open the WireGuard app and scan the code. On a computer, import the file.

The code is shown only once. Add one entry for each device. To block a lost phone, delete its entry.

### IPsec
Connects two offices. Enter the public address of the other side, both networks and a shared password of
at least 16 characters. The box on the right shows what the other side must enter. The two offices must not use
the same network range.

### OpenVPN (SSL VPN)
Press *Set up*. Then *Download client file* and send it to your people. They open it
in the **OpenVPN Connect** app and log in with their [user](#users-and-groups). *Group* limits
who may connect.

### Tailscale
Needs a Tailscale account. Create an auth key there, paste it and save.

## 10. Users & Authentication

### Users and groups
Create one user for each person, and choose what they may do:

| Role | May |
|---|---|
| VPN only | Connect from outside. Cannot open the firewall pages. |
| Look only | See everything, change nothing |
| Network team | Policies, addresses, network and VPN |
| Administrator | Everything |

For something in between, create your own group and switch on only the sections it needs.
After saving a user you can create a **two-factor code** for them. The person scans it with an
authenticator app. The firewall asks for the code only after you switch on a two-factor login server:

1. *Advanced settings > System > Access, Servers*: add one with the type *Local + Timebased One Time Password*.
2. Test it with *Advanced settings > System > Access, Tester*. The person types the code and the password together, as one text.
3. *Advanced settings > System > Settings, Administration*: choose it under *Authentication*. Do this only after
   the test worked for an administrator, or you lock yourself out.

 *Login rules* sets password rules, the automatic
logout, and company directories (LDAP, RADIUS).


### Login servers (LDAP, RADIUS)
Connect a Windows domain, LDAP or RADIUS, or add a two-factor server. The *Tester* tab checks a name and password
before you rely on it.

### RADIUS server
Lets Wi-Fi access points and switches ask this firewall who may connect. Add the access point under *Clients* with a
shared secret, then the people under *Users*. These are separate from the users of the firewall.

### Guest login (portal)
Visitors see a login page before they can use the internet. Create a zone for the guest network and, if you
like, vouchers with a time limit.

## 11. Logs & Reports

- **Traffic**: speed now, and history for 1 hour, 24 hours or 7 days. Click a device or service to see only that. *Block* next to a device, address or service creates a policy that stops it, and closes its open connections. For a device you choose *Only the internet* or *Everything*. To undo it, delete that policy. The history must be switched on once.
- **Forward traffic**: each connection, allowed or blocked. *Block* or *Allow* at the end of a line opens a ready policy.
- **Open connections**: what is connected now. *Close* ends one.
- **Security events**: attacks found by intrusion prevention.
- **DNS report**: which names were asked and blocked. *Always allow* frees a blocked site with one click. Must be switched on once.
- **System events**: what the firewall itself did, including logins and changes.

### Reports and alerts
The firewall can send you email, through your own mail server.
1. Under *Mail server* press your provider, or enter the server yourself. Gmail and Yahoo need an
   *app password*, which you create in your account there. Microsoft 365 often refuses this kind of login.
2. Enter *From* and *To*, choose what you want to get, and save.
3. Press *Send a test email*.

- **Reports**: every day, every Monday, or both, with a PDF: traffic, devices, blocked websites, attacks, logins and the
  state of the firewall. *Look at a report now* makes the same PDF without sending it.
- **Alerts**: an internet connection or a VPN tunnel to another site stops, the disk is almost full, a protection
  stops, the firewall restarts, or somebody logs in from a new address. The firewall checks every 5 minutes, and
  writes again when the problem is over. Without internet, the mail is sent later. The firewall sees
  by itself that a cable is unplugged or the provider gives no address. To notice other problems, switch on the test under *Gateways*.

For devices in the report, switch on the traffic history. For websites, switch on the DNS report. Both contain
personal data: send reports only to people who may see that.

### Packet capture, system health, log settings
- **Packet capture** records traffic to a file, which you open with Wireshark.
- **System health** shows graphs of processor, memory, traffic and states over time.
- **Log settings**: how long logs are kept, and sending them to a log server (syslog).

### Traffic analysis (ntopng)
Detailed live view of who uses the connection. It needs the Redis plugin switched on, and uses extra memory.

## 12. System

### Settings
Name, time zone, DNS servers of the firewall, services (start, stop, restart), restart and switch off.

### Certificates
Proof of identity for web pages and VPN.

- **Upload**: a `.pfx` or `.p12` file, or the certificate and its private key together (`.pem`, `.crt`, `.key`).
  Enter the password if the file has one. Certificates of the signing company in between are added too.
- **Use for web page**: this firewall's own web page uses the certificate. The page restarts.
  Open it with the name in the certificate, otherwise the browser still warns.
- **Replace**: upload the new file when a certificate is about to expire. Everything that uses it keeps using it.
- **Add certificate**: create one yourself, or choose *Ask a signing company* to make a request (CSR). Press
  *Download request*, send that file to the company, then press *Upload certificate* when you get the certificate back.
- **Download**, **With key** and delete. A certificate that is in use cannot be deleted.
- **Authorities**: upload or create the authorities this firewall trusts.

If the web page does not open any more, choose *Set interface IP address* on the console. At the end it offers
to make a new certificate for the web page.

For free certificates that browsers trust, use the ACME plugin.

### Plugins
- **Installed**: *Settings* opens a plugin. The menu at the end turns it off or removes it.
- **More plugins**: install others. We have not tested these with {{PRODUCT_NAME}}.

Before removing one, the firewall tells you what stops working. Its settings are kept, so installing it again brings them back.

### Updates
Press *Update now*. One click does everything: it checks for updates, saves a backup on your computer,
and installs {{PRODUCT_NAME}} and OPNsense updates. If the backup fails, nothing is updated. If a restart is needed,
the page asks first. *Only check* shows what is new without installing it. Updates are signed: a changed or damaged file is refused.

**Safety copies**: on a disk with ZFS, the firewall also keeps a copy of the whole system before each OPNsense update.
If an update causes problems, press *Go back to this*. The last three are kept. The installer offers ZFS. The ready VM images use
UFS, which cannot do this: take a snapshot in your VM software instead.

### Backup and restore
A backup is one file with all settings. It contains passwords and keys, so keep it safe. Restoring replaces
everything and restarts the firewall. Automatic backups to your server, Nextcloud or Git are possible.

### Change history
Every change, with time and user. *Show* displays the difference. *Go back to this* undoes all later changes and restarts the firewall.

### High availability, automation, service monitor, SNMP
- **High availability**: a second firewall gets the same settings and takes over when this one fails.
- **Automation** runs jobs at fixed times, for example a restart at night.
- **Service monitor** (Monit) watches services and can start them again.
- **SNMP** lets a monitoring system read this firewall. It appears when the SNMP plugin is installed.

## 13. Recipes: common jobs

**Guest Wi-Fi that cannot reach the office**
1. Interfaces, *Add interface*. Choose *Guest*, and type *VLAN* on your LAN port.
2. Look at the suggested number and address, for example 20 and `192.168.20.1/24`. Save.
3. Set VLAN 20 for the guest Wi-Fi in your access point, and on the switch ports in between.

**Block a website**: DNS filter, open your filter, add the name under *Own names to block*.

**A site is blocked by mistake**: DNS report, find it, press *Always allow*.

**No internet for the children at night**: DHCP server, *Devices*, *Always this address* for their devices.
Create an address group with them, and a schedule 21:00 to 23:59 plus 0:00 to 6:00. Create a *Deny* policy with both and drag it to the top.

**Work from home**: VPN, WireGuard, *Add device*, scan the code.

**Publish a web server**: Port forwards, port 443, choose the server. Keep the server up to date.

**Two internet connections**: add the second port as an interface. Under Gateways, switch on the test for both. Create an SD-WAN group and choose it in your internet policy.

**A new colleague**: Users, *Create user*, choose *VPN only*. Under OpenVPN, download the client file for them.

## 14. Regular work

| When | What |
|---|---|
| Every week | Look at Security events. Check for updates. |
| Before bigger changes | Download a backup |
| Every month | Store a backup outside the firewall. Remove users and VPN devices nobody uses. |
| Every year | Change shared VPN passwords. Check port forwards and policies: is each one still needed? |

## 15. When something does not work

| Problem | Try |
|---|---|
| No web page | Is your computer on the LAN port? Does it have an address from the firewall? Use `https://`, not `http://`. |
| No internet at all | Dashboard: is the internet connection online? Check the cable on the WAN port. Do both sides use the same address range? Then change the Local network. |
| One site or app does not work | *Rule tester* shows which policy decides. DNS report and Security events show if it was blocked. *Forward traffic* shows which policy matched. |
| A new policy has no effect | Another policy above it matches first. The *Rule tester* names it. Drag yours higher. |
| VPN does not connect | Has your firewall a public address (see the Gaming page)? If there is a router in front, forward the VPN port to the firewall there. |
| Something broke after a change | Change history: go back to the state before. |
| Password forgotten | See [Lost password](CONSOLE.md#lost-password) in the console guide. |
| Still stuck | Ask at https://github.com/{{GITHUB_REPO}}/issues. Never post passwords, keys or a backup file there. |

---

{{PRODUCT_NAME}} is made by {{COMPANY_NAME}} and is based on [OPNsense](https://opnsense.org), which is made by Deciso B.V.
{{PRODUCT_NAME}} is not affiliated with or supported by Deciso.
