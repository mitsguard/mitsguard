<!-- Generated from branding/templates/docs/CONSOLE.md by branding/apply-brand.ps1. Edit the template. -->
# The console (screen and keyboard of the firewall)

Most work is done on the web pages. You need the console to read the first password, to change
network ports or addresses when you cannot reach the web pages, and to reset a lost password.

The console is the screen and keyboard of the PC. On a virtual machine, it is the window or
*Console* tab of your hypervisor. The serial image uses a serial cable (115200 baud).

- [Start screen](#start-screen)
- [First login](#first-login)
- [The menu](#the-menu)
- [Choose which port is LAN and WAN](#choose-which-port-is-lan-and-wan)
- [Change the address of a port](#change-the-address-of-a-port)
- [Test the internet connection](#test-the-internet-connection)
- [Lost password](#lost-password)

## Start screen

![Start screen with the choices Start, Recovery mode, Restart and More options](images/console-boot.png)

{{PRODUCT_NAME}} starts by itself after two seconds. Press the space bar to stop the countdown.

## First login

Wait until startup has finished. The screen then shows the web address and the first password.
The password below is an example: every VM image makes its own.

![The console shows the web address, the user root and the first password](images/console-ready.png)

You can now open the web address on a computer connected to the LAN port. To use the console instead,
log in as `root` with that password. It asks for your own password, at least 10 characters.
Nothing appears on the screen while you type a password. That is normal.

![The console asks for a new password at the first login](images/console-password.png)

## The menu

![Console menu with the addresses of LAN and WAN and 14 options](images/console-menu.png)

The top shows the address of each port. Type a number and press Enter.

| Option | What it does |
|---|---|
| 0) Logout | Always log out when you are done |
| 1) Assign interfaces | Choose which port is LAN and which is WAN |
| 2) Set interface IP address | Change the address of a port, and DHCP |
| 3) Reset the root password | Set a new password for `root` |
| 4) Reset to factory defaults | **Deletes all settings.** Download a backup first |
| 5) Power off system | Switch off safely |
| 6) Reboot system | Restart |
| 7) Ping host | Test a connection |
| 8) Shell | Command line, for experts |
| 9) pfTop | Live list of connections. Press `q` to leave |
| 10) Firewall log | Live log. Press Ctrl+C to leave |
| 11) Reload all services | Start all services again without a restart |
| 12) Update from console | Updates OPNsense only. For everything, use *System > Updates* on the web pages |
| 13) Restore a backup | Go back to earlier settings saved on the firewall |

## Choose which port is LAN and WAN

{{PRODUCT_NAME}} does this by itself: first port LAN, second port WAN. To change it, choose **1**.

1. Answer `n` to LAGGs and VLANs. VLANs are easier on the web pages.
2. Type the name of the **WAN** port (internet), then of the **LAN** port (your network). The list shows the names.

   ![List of network ports, and the question for the WAN port](images/console-ports.png)

3. Press Enter at *Optional interface* if you have no more ports.
4. Check the result. `y` saves it, `n` changes nothing.

   ![Overview: WAN is vtnet1, LAN is vtnet0](images/console-ports-check.png)

## Change the address of a port

For example when your provider's router also uses `192.168.1.x`. Choose **2**, then the number of the port.

![List of ports to configure](images/console-address.png)

For a LAN with the address `192.168.50.1`, answer like this:

| Question | Answer |
|---|---|
| Configure IPv4 address via DHCP? | `n` |
| New LAN IPv4 address | `192.168.50.1` |
| Subnet bit count | `24` |
| Upstream gateway address | Enter (empty) |
| IPv6 via WAN tracking / DHCP6 | `n` if you do not use IPv6 |
| New LAN IPv6 address | Enter (empty) |
| Enable the DHCP server on LAN? | `y`, so that your devices get an address |
| Start and end of the range | `192.168.50.100` and `192.168.50.200` |
| Change the web GUI from HTTPS to HTTP? | **`n`**, keep it encrypted |
| New self-signed certificate? | `n` |
| Restore web GUI access defaults? | `n` |

![The questions about the DHCP server and its range](images/console-address-dhcp.png)

At the end the console shows the new web address. Unplug and reconnect your computer, then open it.

![The new web address and LAN address](images/console-address-done.png)

## Test the internet connection

Choose **7** and enter `1.1.1.1`. *0.0% packet loss* means the internet connection works. Then try a name such as
`example.com`. If only the name fails, the problem is DNS.

![A successful test with no lost packets](images/console-ping.png)

## Lost password

If you can still log in on the console, choose **3** and answer `y`.

![Option 3 asks before it resets the password](images/console-reset.png)

If you cannot log in:

1. Restart the firewall. Press the space bar at the start screen and choose **2. Recovery mode**.
2. At *Enter full pathname of shell*, press Enter.
3. Type these lines. The second one asks for the new password:

```sh
mount -uw /
opnsense-shell password
reboot
```

**Recovery mode** asks on the screen. If your firewall has no screen, connect to its serial port and choose
**Recovery mode (serial port)** instead.

**Versions 1.1.0 and older** ask only on the serial port, also on a virtual machine: the screen seems to stop at
*Dual Console: Serial Primary*. Add a serial port to the VM and open it. On Proxmox:
`qm set 900 --serial0 socket`, start the VM, then `qm terminal 900`.

Anybody who can reach the console can do this, so keep the firewall in a locked place.
