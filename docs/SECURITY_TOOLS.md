# Security tools

Eagle OS 1.0.2 ships a 594-entry penetration-testing and forensics toolkit on
top of Debian 13 (trixie). The list is **144 core tools plus a 450-package
extended toolkit** (385 entries from 1.0 plus 65 added in 1.0.1), covering
major offensive, defensive, forensic, hardware and cryptography workflows
while keeping the installed desktop usable on a 2 GB machine.

The authoritative package list is
`config/live-build/packages-security.list.chroot`. All 594 entries are Debian
trixie packages except `metasploit-framework`, which comes from the strictly
pinned Kali build source. The base desktop list (`packages.list.chroot`) adds
general-purpose tools such as GnuPG, the OpenSSH client, `curl`, `wget` and
`jq`.

Four names (`openssl`, `iw`, `rfkill`, `wireless-regdb`) also appear in the
base or hardware lists; apt installs each package once. The 594 count is the
number of package entries in the security list, not the count of unique
installed files or graphical applications.

## What is in the image

### Core toolkit (144 entries)

| Category | Entries | Representative packages |
| --- | --- | --- |
| Reconnaissance and scanning | 24 | `nmap`, `masscan`, `arp-scan`, `fping`, `hping3`, `traceroute`, `mtr-tiny`, `bind9-dnsutils`, `dnsrecon`, `dnsenum`, `whois`, `nbtscan`, `onesixtyone`, `snmp`, `ssldump`, `netdiscover`, `ike-scan`, `sipcalc`, `netcat-openbsd`, `socat`, `sshpass`, `httpie` |
| SMB / LDAP / Active Directory | 7 | `smbclient`, `smbmap`, `ldap-utils`, `krb5-user`, `openssl`, `sslscan`, `chntpw` |
| Web application testing | 12 | `nikto`, `sqlmap`, `dirb`, `gobuster`, `ffuf`, `wfuzz`, `whatweb`, `cewl`, `sipvicious`, `python3-impacket`, `python3-scapy`, `python3-requests` |
| Graphical security tools | 4 | `wireshark`, `zenmap`, `gufw`, `clamtk` |
| Packet sniffing | 8 | `tcpdump`, `tshark`, `wireshark-common`, `dsniff`, `bettercap`, `ettercap-text-only`, `tcpflow`, `ngrep` |
| TLS interception | 1 | `sslsplit` |
| Wireless | 15 | `aircrack-ng`, `reaver`, `bully`, `pixiewps`, `hcxdumptool`, `hcxtools`, `macchanger`, `hostapd`, `dnsmasq`, `rfkill`, `iw`, `wireless-tools`, `wireless-regdb`, `mdk4`, `cowpatty` |
| Password attacks | 9 | `hashcat`, `john`, `john-data`, `hydra`, `medusa`, `crunch`, `ncrack`, `fcrackzip`, `pdfcrack` |
| Exploitation | 1 | `metasploit-framework` |
| Forensics and anti-malware | 20 | `binwalk`, `foremost`, `scalpel`, `sleuthkit`, `testdisk`, `ewf-tools`, `dcfldd`, `dc3dd`, `hashdeep`, `chkrootkit`, `rkhunter`, `lynis`, `clamav`, `aide`, `libimage-exiftool-perl`, `afflib-tools`, `pff-tools`, `ssdeep`, `regripper`, `yara` |
| Reverse engineering | 13 | `gdb`, `gdb-multiarch`, `strace`, `ltrace`, `valgrind`, `binutils`, `upx-ucl`, `patchelf`, `apktool`, `python3-ropgadget`, `python3-capstone`, `python3-unicorn`, `python3-pwntools` |
| Anonymity and tunnels | 8 | `tor`, `torsocks`, `proxychains4`, `openvpn`, `wireguard-tools`, `iodine`, `ptunnel`, `knockd` |
| Hardware, RF and steganography | 13 | `flashrom`, `openocd`, `minicom`, `picocom`, `screen`, `zbar-tools`, `qrencode`, `steghide`, `outguess`, `rtl-sdr`, `soapysdr-tools`, `bladerf`, `hackrf` |
| Python tooling | 2 | `python3-pip`, `pipx` |
| Host hardening | 7 | `apparmor`, `apparmor-profiles`, `apparmor-utils`, `ufw`, `auditd`, `debsums`, `libpam-pwquality` |

### Extended toolkit (385 entries from 1.0)

| Extended category | Entries | Representative packages |
| --- | --- | --- |
| Reconnaissance, scanning and network analysis | 73 | `2ping`, `4g8`, `6tunnel`, `bittwist`, `certspotter`, `cloud-enum`, `dirsearch`, `dnscap`, `dnstop`, `fierce`, `govulncheck`, `graudit`, `ncat`, `netsniff-ng`, `nfdump`, `p0f`, `packeth`, `pocsuite3`, `recon-ng`, `sublist3r`, `suricata`, `tcpick`, `tcpreplay`, `testssl.sh`, `wafw00f`, `zmap` |
| Wireless, RF and SDR | 28 | `airspy`, `airspyhf`, `bluez-hcidump`, `btscanner`, `cubicsdr`, `gnss-sdr`, `gqrx-sdr`, `gr-osmosdr`, `iwd`, `linssid`, `mdk3`, `nmapsi4`, `quisk`, `soapysdr-module-rtlsdr`, `ubertooth`, `wavemon`, `wifi-qr`, `wifite`, `wmwave` |
| Web application testing | 3 | `siege`, `slowloris`, `wrk` |
| Exploitation frameworks and payloads | 1 | `websploit` |
| Password attacks, hashing and cryptanalysis | 138 | `age`, `apg`, `argon2`, `b3sum`, `botan`, `bruteforce-luks`, `ccrypt`, `checkpw`, `cmospwd`, `cryptsetup`, `ecryptfs-utils`, `git-crypt`, `gpg`, `hashid`, `hashrat`, `jwt`, `keepass2`, `keepassxc`, `kleopatra`, `krb5-strength`, `libpam-passwdqc`, `libpam-yubico`, `makepasswd`, `mandos`, `mkcert`, `nthash`, `oathtool`, `opensc`, `ophcrack`, `ophcrack-cli`, `pass`, `pass-otp`, `passwdqc`, `pgpdump`, `pwgen`, `pwman3`, `python3-bcrypt`, `python3-cryptography`, `python3-passlib`, `python3-pycryptodome`, `python3-pyotp`, `rhash`, `samdump2`, `softhsm2`, `stoken`, `tang`, `tomb`, `xca`, `xxhash`, `yubico-piv-tool`, `yubikey-manager`, `zlint` |
| Reverse engineering, debugging and binary analysis | 20 | `binutils-multiarch`, `bvi`, `capstone-tool`, `ddd`, `dhex`, `gdbserver`, `ghex`, `hexedit`, `lldb`, `nasm`, `okteta`, `procyon-decompiler`, `python3-distorm3`, `python3-pefile`, `python3-pyelftools`, `udcli`, `yasm`, `z80dasm`, `zydis-tools` |
| Fuzzing and software testing | 5 | `afl++`, `doona`, `fuzz`, `trinity`, `zzuf` |
| Forensics, anti-malware and incident response | 39 | `bfbtester`, `clamav-daemon`, `clamdscan`, `clamfs`, `forensic-artifacts`, `forensics-all`, `forensics-extra`, `guymager`, `jhead`, `mac-robber`, `mat2`, `mfoc`, `pasco`, `python3-artifacts`, `python3-dfdatetime`, `rifiuti`, `samhain`, `stegcracker`, `stegosuite`, `stegseek`, `stegsnow`, `stepic`, `tiger`, `unhide`, `urlextractor`, `vbindiff` |
| Anonymity, tunnels, proxies and VPNs | 24 | `apt-transport-tor`, `connect-proxy`, `corkscrew`, `dnscrypt-proxy`, `dnsproxy`, `ffproxy`, `gnunet`, `obfs4proxy`, `ocproxy`, `onionshare`, `onionshare-cli`, `privoxy`, `proxychains`, `proxytunnel`, `ptunnel-ng`, `redsocks`, `shadowsocks-libev`, `snowflake-proxy`, `sshuttle`, `stunnel4`, `tinyproxy`, `tsocks`, `wireguard` |
| Hardware, embedded and smartcard security | 10 | `avrdude`, `dislocker`, `i2c-tools`, `pcscd`, `pulseview`, `sigrok-cli`, `spi-tools`, `urjtag`, `zbarcam-gtk`, `zbarcam-qt` |
| Hardening, defensive monitoring and network defense | 44 | `arno-iptables-firewall`, `blhc`, `bubblewrap`, `crowdsec`, `crowdsec-firewall-bouncer`, `debsigs`, `fail2ban`, `ferm`, `filtergen`, `firehol`, `firejail`, `firetools`, `firewalld`, `fwknop-client`, `fwknop-server`, `iptables`, `nftables`, `openconnect`, `openfortivpn`, `openscap-scanner`, `opensnitch`, `opensnitch-ebpf-modules`, `portsentry`, `proxycheck`, `proxytrack`, `psad`, `python3-opensnitch-ui`, `seccomp`, `shorewall`, `shorewall6`, `spectre-meltdown-checker`, `sshguard`, `tripwire`, `usbauth`, `usbauth-notifier` |

### 1.0.1 additions (65 entries)

| Added category | Entries | Packages |
| --- | --- | --- |
| Recon, DNS and IPv6 | 9 | `dnstwist`, `dnsdiag`, `dnsviz`, `dnsperf`, `dnsdbq`, `urlscan`, `dnsmap`, `arping`, `thc-ipv6` |
| Web, HTTP/2 and VoIP | 5 | `cadaver`, `nghttp2-client`, `sipsak`, `sip-tester`, `sofia-sip-bin` |
| Password attacks | 2 | `princeprocessor`, `patator` |
| Reverse engineering and binary analysis | 11 | `edb-debugger`, `checksec`, `elfkickers`, `vtable-dumper`, `abi-dumper`, `cgdb`, `seergdb`, `wxhexeditor`, `z3`, `python3-z3`, `scanmem` |
| Forensics and file analysis | 10 | `python3-plaso`, `registry-tools`, `python3-evtx`, `dumpet`, `qpdf`, `python3-pdfminer`, `python3-msoffcrypto-tool`, `python3-exifread`, `exifprobe`, `exiflooter` |
| Hardware, embedded, NFC, mobile and SDR | 17 | `libnfc-bin`, `libfreefare-bin`, `cardpeek`, `esptool`, `dfu-util`, `dfu-programmer`, `stlink-tools`, `stlink-gui`, `qflipper`, `adb`, `dexdump`, `dexlist`, `rtl-433`, `cutesdr`, `can-utils`, `usbview`, `sigrok-firmware-fx2lafw` |
| Hardening, auditing and anonymity | 11 | `usbguard`, `suricata-update`, `debsecan`, `python3-bandit`, `flawfinder`, `ssg-debian`, `nyx`, `torbrowser-launcher`, `mimic`, `scanlogd`, `bpftrace` |

The 65 direct additions select about 171 packages including transitive
dependencies (roughly +193 MB installed and +47 MB download in the apt
dry-run). All come from Debian trixie; no new Kali packages were added.
`ssg-base` is pulled by `ssg-debian` for the OpenSCAP contents.

Some entries are libraries, Python bindings, plugins or support packages
rather than standalone commands (for example `python3-*`, `*-common`,
`openssl-provider-*`, `soapysdr-module-*`). They are part of the toolkit for
scripting and tool dependencies; the authoritative package list is the
complete inventory.

## Launchers and the applications menu

The image installs 149 curated tool launchers plus a **Security Shell**
terminal launcher under **Applications > Eagle Security**. The hook
`config/hooks/normal/0250-security-menu.hook.chroot` generates them from a
single table; a launcher is skipped if its command is not installed,
so no broken entries reach the menu.

| Menu category | Launchers | Examples |
| --- | --- | --- |
| Recon and Scanning | 25 | Nmap, Zenmap, Masscan, Netdiscover, DNSRecon, WHOIS, ARP Scan, FPing, Hping3, Zmap, Sublist3r, Wafw00f, Dirsearch, testssl.sh, Recon-ng, DNSTwist, DNSDiag, DNSViz, DNSMap, Arping, THC IPv6 Toolkit |
| Web and Exploitation | 11 | Metasploit Framework, SQLMap, Nikto, Gobuster, FFUF, Wfuzz, WhatWeb, WebSploit, Slowloris, Cadaver, nghttp2 Client |
| Passwords | 15 | Hashcat, John the Ripper, Hydra, Medusa, Crunch, Ncrack, HashID, Ophcrack, KeePassXC, RHash, fcrackzip, PDFCrack, Patator, PRINCEprocessor |
| Wireless | 11 | Aircrack-ng, Reaver, Bully, HCXDumptool, HCXPCAPNGTool, MAC Changer, MDK3, MDK4, Wifite, LinSSID, CuteSDR |
| Sniffing and MITM | 14 | Wireshark, TShark, TCPDump, Bettercap, Ettercap, Netsniff-ng, p0f, tcpick, tcpflow, nfdump, Suricata, Sngrep, SipSAK, SIPp |
| Forensics | 17 | Binwalk, Foremost, Sleuth Kit (fls), TestDisk, ClamTK, RKHunter, Lynis, Hashdeep, ClamAV Scanner, YARA, Guymager, Plaso, EVTX Parser, Registry Shell, Dumpet, QPDF, ExifProbe |
| Reverse Engineering | 17 | GDB, UPX, APKTool, ROPgadget, LLDB, Okteta, Procyon Decompiler, cstool, EDB Debugger, checksec, ABI Dumper, VTable Dumper, CGDB, SeerGDB, wxHexEditor, Z3, Scanmem |
| Hardware and Embedded | 13 | CardPeek, esptool, DFU-Util, dfu-programmer, ST-Link Tools, ST-Link GUI, qFlipper, ADB, DEXDump, RTL_433, CAN Utils, USBView, NFC List |
| Anonymity and Tunnels | 9 | Tor, Proxychains, OpenVPN, WireGuard, Torsocks, sshuttle, OnionShare CLI, Nyx, Tor Browser Launcher |
| Firewall and Hardening | 17 | Gufw, UFW, AIDE, AppArmor Status, Fail2ban, Firejail, CrowdSec CLI, OpenSCAP, Spectre/Meltdown Checker, Bubblewrap, Tripwire, USBGuard, Debsecan, Bandit, Flawfinder, Suricata Update, bpftrace |

Most launchers open QTerminal with the tool's help text, a suggested example
and a ready shell. Graphical tools (Zenmap, Ophcrack, KeePassXC, LinSSID,
Wireshark, ClamTK, Guymager, Okteta, Gufw, EDB Debugger, SeerGDB,
wxHexEditor, ST-Link GUI, qFlipper, CardPeek, USBView, CuteSDR and Tor
Browser Launcher) start directly. Launcher mode does not mean a tool
works without its hardware or configuration; for example OpenSCAP needs
a SCAP content file and Tripwire needs a configuration and database
initialization. The trixie `ssg-debian` package supplies Debian 11 and 12
SCAP content (`ssg-debian12-ds.xml`), not a Debian 13 datastream.

The remaining packages in the 594-entry toolkit do not have dedicated menu
entries; run them from QTerminal or any shell. To find a package's binaries:

```bash
dpkg -L nmap | grep '/bin/'        # files installed by a package
dpkg -S "$(command -v nmap)"       # package that owns a command
compgen -c | grep -i '^hash'       # search current PATH commands
```

## Optional security services

The expanded toolkit includes many daemons. They are installed but **disabled
at boot** by `config/hooks/normal/0500-performance.hook.chroot`, so an idle
desktop does not lose RAM to background scanners, open unexpected ports or
fight the default UFW firewall. Start only the service you need, for the
session or persistently:

```bash
sudo systemctl start fail2ban          # until reboot
sudo systemctl enable --now fail2ban  # also at future boots
sudo systemctl stop fail2ban
```

| Units disabled at boot | Notes |
| --- | --- |
| `firewalld.service`, `shorewall.service`, `shorewall6.service`, `firehol.service`, `arno-iptables-firewall.service`, `ferm.service` | Alternative firewall managers. Configure one before starting; do not run it together with UFW unless you intend it to replace the UFW ruleset. `iptables` and `nftables` command-line tools are installed and available on demand. |
| `fail2ban.service`, `crowdsec.service`, `crowdsec-firewall-bouncer.service`, `opensnitch.service`, `suricata.service`, `psad.service`, `portsentry.service`, `sshguard.service`, `fwknop-server.service` | Intrusion detection, banning and application-firewall services. Most need configuration before they are useful. |
| `tor.service`, `snowflake-proxy.service`, `privoxy.service`, `tinyproxy.service`, `redsocks.service`, `dnscrypt-proxy.service`, `dnsproxy.service`, `stunnel4.service` | Anonymity, proxy, DNS and TLS tunnel daemons. Configure before enabling. |
| `dnsmasq.service`, `hostapd.service`, `iwd.service` | Network and wireless access-point services. NetworkManager already handles ordinary Wi-Fi; avoid enabling `iwd` alongside it. |
| `pcscd.service`, `usbauth.service`, `usbguard.service`, `usbguard-dbus.service`, `mandos.service`, `mandos-client.service`, `tangd.socket` | Smartcard, USB authorization and network-unlock services. Start `pcscd` when using a PC/SC reader or YubiKey, or `usbguard` after writing a policy. |
| `clamav-freshclam.timer`, `clamav-freshclam.service`, `clamav-daemon.service` | Antivirus daemon and signature updates. On-demand scans with `clamscan` or ClamTK still work; run `sudo freshclam` manually to update signatures. |
| `postgresql.service` | Metasploit database backend. Start it before `msfdb init`. |

Interface names for systemd units omit the `.service` suffix:
`sudo systemctl start fail2ban` is the same as
`sudo systemctl start fail2ban.service`. Socket-activated units such as
`pcscd` may start when a device is accessed even if the service is disabled
at boot.

Check the current state with:

```bash
systemctl list-unit-files --state=enabled
systemctl is-enabled fail2ban tor suricata
sudo ufw status verbose
```

## Hardware, permissions and scope

- **Raw sockets, monitor mode and packet capture** need root (use `sudo`).
  Wireless attacks also need an adapter and driver that support monitor mode
  and packet injection; `airmon-ng` reports what the driver allows.
- **SDR and RF tools** (`rtl-sdr`, `hackrf`, `bladerf`, `airspy`, Airspy HF+,
  `soapysdr-tools`, `gqrx-sdr`, `gnss-sdr`, `cubicsdr`, `quisk`, `ubertooth`,
  `cutesdr`, `rtl-433`, `sigrok-firmware-fx2lafw`) need the matching USB
  radio, logic analyzer or ISM-band device; most need udev rules or root
  access.
  `hackrf`, `bladerf`, `airspy`, `ubertooth` and similar packages may pull
  firmware, GNU Radio or Qt dependencies, which add considerable disk use.
- **Hardware and embedded tools** (`flashrom`, `openocd`, `urjtag`,
  `avrdude`, `i2c-tools`, `spi-tools`, `minicom`, `picocom`, `esptool`,
  `dfu-util`, `dfu-programmer`, `stlink-tools`, `stlink-gui`, `adb`,
  `can-utils`, `qflipper`, `usbview`) need a supported programmer, debug
  adapter, mobile device or serial/CAN bus device and appropriate
  permissions (root, `dialout`, or a udev rule).
- **Smartcard, NFC, USB and Bluetooth tools** (`pcscd`, `cardpeek`,
  `libnfc-bin`, `libfreefare-bin`, `usbguard`, `usbauth`) need the
  corresponding reader, token, YubiKey, contactless tag, USB authorization
  policy or Bluetooth adapter. Start `pcscd` on demand when using a PC/SC
  smartcard reader.
- **Cameras, barcode and RFID** tools (`zbar-tools`, `zbarcam-gtk`,
  `zbarcam-qt`, `mfoc`) need a camera or compatible reader.
- **Some packages are Python modules or libraries** (see the package list)
  and provide no standalone executable; use them from Python or with the
  tools that depend on them.
- **Disk and memory footprint.** The core and extended packages, especially
  Java, LLVM/clang, Qt, GNU Radio and SDR dependencies, make the installed
  system much larger than a plain desktop. Plan for at least 16 GiB of disk
  (20 GiB or more recommended). On a 2 GB RAM machine, run heavy daemons and
  GUI tools one at a time; the default zram swap and `earlyoom` policy keep
  the desktop responsive.

## Hardening defaults

The image ships conservative defaults; [SECURITY.md](SECURITY.md) documents the
threat model and the permissive choices.

- Firewall: `ufw` is enabled at boot with incoming `DROP`, outgoing `ACCEPT`
  and forwarded `DROP`. Optional alternative firewalls are disabled at boot
  as described above; enable only one firewall manager at a time.
- AppArmor: the `apparmor` service is enabled with Debian's profile set.
- Kernel and network: `/etc/sysctl.d/99-eagle-hardening.conf`.
- sudo: `use_pty`, `env_reset`, a 15-minute timestamp, logging to
  `/var/log/sudo.log`; `/etc/sudoers.d/00-eagle-hardening` is mode `0440`.
- The root account is locked and `/root` is mode `0700`.
- No SSH server is installed.
- `auditd` is enabled; `debsums` and `libpam-pwquality` are installed.
- Password quality: at least 8 characters; class, repeat, sequence and
  dictionary checks are off, and the username is rejected, matching the
  installer's policy.

Check the state with:

```bash
sudo ufw status verbose
sudo aa-status
sudo sysctl --system          # apply/reload; query one value with: sysctl <key>
sudo passwd -S root
ss -ltnp | grep :22           # expected: no output
```

To receive a reverse shell or run a listener, allow the port first:

```bash
sudo ufw allow 4444/tcp
sudo ufw delete allow 4444/tcp   # when finished
```

## Repository policy

- Debian archive areas are `main contrib non-free non-free-firmware`.
- Debian trixie is the authoritative distribution. `config/archives/kali.list.chroot`
  adds Kali rolling only as a build-time source for `metasploit-framework` and
  PowerShell 7.
- `config/archives/kali.pref.chroot` pins every Kali package to priority 100, so
  a Debian package always wins when both archives provide it. Kali-only
  dependencies are still installable, with a narrow priority-500 exception for
  `libaio1t64` (Metasploit needs a newer build than trixie ships) and
  `powershell`. Kali's `libicu78` is pinned to -1 so PowerShell uses Debian's
  `libicu76`, which satisfies its version range.
- The Kali archive key is `config/archives/kali.key.chroot` (ASCII-armored);
  live-build detects the PGP block and installs it in the build chroot as
  `/etc/apt/trusted.gpg.d/kali.key.chroot.asc`.
- The Kali source, pin and key are chroot-only. live-build removes them before
  the binary stage, so the installed system has a Debian-only `sources.list`;
  this also means the installed system does not automatically gain new Kali
  packages.
- The security and desktop lists name `metasploit-framework` and
  `powershell`. Apt installs Metasploit from the pin-100 Kali
  archive because an explicit request is allowed even at that priority, while
  `powershell` and `libaio1t64` have narrow pin-500 exceptions. The general
  pin keeps Kali from replacing core Debian packages. PowerShell's ICU
  requirement is met by Debian's `libicu76`.
- `config/live-build/build.sh` copies every `packages*.list.chroot` file into
  live-build's `config/package-lists/` directory, so the security, hardware and
  low-RAM lists are staged without editing the build script.

If you do not want
Metasploit, PowerShell or the Kali source, remove `metasploit-framework` from
the security list, remove `powershell` from the desktop list and delete
`config/archives/kali.*`; the rest of the toolkit is pure Debian. Rebuild and
re-run the lint and dry-run checks afterwards.

## Using the tools

Most tools need root privileges for raw sockets, monitor mode or packet
capture:

```bash
sudo nmap -sS -A 192.0.2.10
sudo airmon-ng start wlan0
sudo tcpdump -i wlan0 -w capture.pcap
sudo hashcat -b
sudo wifite --help
```

Wireless attacks require an adapter that supports monitor mode and packet
injection; not every laptop Wi-Fi card does. `airmon-ng` reports what the
driver supports. Hardware/SDR tools additionally require the matching device
and are documented in the package's files under `/usr/share/doc/<package>/`.

Metasploit runs without a database for basic use:

```bash
msfconsole
```

For the database-backed workflow, start PostgreSQL (disabled at boot) and
initialize the database:

```bash
sudo systemctl start postgresql
sudo msfdb init
```

Optional daemons are not running after boot. For example, to use Suricata,
Fail2ban, CrowdSec or Tor in a session:

```bash
sudo systemctl start suricata
sudo systemctl start fail2ban
sudo systemctl start crowdsec
sudo systemctl start tor
```

Check each service's configuration before enabling it persistently; several
ship with example configs that must be adapted to your interfaces and rules.

Use these tools only on systems you own or have explicit permission to test.
Several of them are dual-use and may be restricted by law in your
jurisdiction.

## Installing more tools on a system

On the installed system, use apt:

```bash
sudo apt-get update
apt-cache search <term>
sudo apt-get install <package>
```

Debian packages are preferred. The released image does not keep the Kali
source: live-build strips `config/archives/*` before the binary stage, so the
installed system has a Debian-only `sources.list`. To install additional
Kali-only tools on an installed system, add the repository and the same pin
manually:

```bash
sudo wget -qO /etc/apt/trusted.gpg.d/kali.asc \
    https://archive.kali.org/archive-key.asc
echo 'deb http://http.kali.org/kali kali-rolling main contrib non-free non-free-firmware' \
    | sudo tee /etc/apt/sources.list.d/kali.list
sudo tee /etc/apt/preferences.d/kali.pref >/dev/null <<'EOF'
Package: *
Pin: release o=Kali
Pin-Priority: 100
EOF
sudo apt-get update
sudo apt-cache policy <package>
sudo apt-get install -y --no-install-recommends <package>
```

Keep the pin in place. Without it, a rolling Kali suite can replace core
Debian libraries. If a tool needs a newer library than trixie provides, prefer
a backport or a container instead of raising the archive priority globally.

Because the custom `-eagle` kernel is unsigned, keep Secure Boot disabled when
a tool needs a kernel module (for example packet-capture or driver modules).

## Adding tools to a custom ISO

1. Add one exact lowercase package name per line to
   `config/live-build/packages-security.list.chroot` (or a new
   `packages-*.list.chroot` file). Comments start with `#`.
2. Run `bash scripts/lint.sh`; the lint script enforces lowercase, one name per
   line and ASCII-only source.
3. Run a package dry-run in a `debian:trixie` container with all four archive
   areas enabled before building:
   `apt-get -s install --no-install-recommends <packages>`. Simulate the whole
   combined set (base, hardware, low-RAM and security lists) so dependency
   conflicts and removals are caught. The two Kali-only names
   (`metasploit-framework` and `powershell`) are excluded from a Debian-only
   simulation; include the pinned Kali source when checking the complete
   image.
4. Rebuild the ISO with `./scripts/docker-build.sh` (or CI). The kernel does
   not need to be rebuilt.
5. Verify the result with `sha256sum -c` on the produced `.sha256` file and
   `bash scripts/smoke-test.sh`.

See [BUILD.md](BUILD.md) for the build workflow and
[USAGE.md](USAGE.md) for using the installer and the installed system.
