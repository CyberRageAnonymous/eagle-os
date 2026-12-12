# Security tools

Eagle OS 1.0 ships a broad, Kali-style security toolkit on top of Debian 13
(trixie). The goal is coverage of every major penetration-testing and forensics
category while keeping the image small enough to run on a 2 GB machine.

The authoritative package list is
`config/live-build/packages-security.list.chroot`. The base desktop list
(`packages.list.chroot`) adds general-purpose tools such as GnuPG, the OpenSSH
client, `curl`, `wget` and `jq`.

## What is in the image

| Category | Tools |
| --- | --- |
| Reconnaissance and scanning | `nmap`, `masscan`, `arp-scan`, `fping`, `hping3`, `traceroute`, `mtr-tiny`, `dnsrecon`, `dnsenum`, `whois`, `nbtscan` |
| SMB, LDAP and Active Directory | `smbclient`, `smbmap`, `ldap-utils`, `krb5-user`, `sslscan`, `openssl` |
| Web application testing | `nikto`, `sqlmap`, `dirb`, `gobuster`, `ffuf`, `wfuzz`, `whatweb`, `python3-impacket`, `python3-scapy` |
| Packet capture and MITM | `tcpdump`, `tshark`, `wireshark-common`, `dsniff`, `bettercap`, `ettercap-text-only` |
| Wireless | `aircrack-ng`, `reaver`, `bully`, `pixiewps`, `hcxdumptool`, `hcxtools`, `macchanger`, `hostapd`, `dnsmasq`, `iw`, `wireless-tools`, `wireless-regdb` |
| Password attacks | `hashcat`, `john`, `john-data`, `hydra`, `medusa`, `crunch` |
| Exploitation | `metasploit-framework` |
| Forensics and anti-malware | `binwalk`, `foremost`, `scalpel`, `sleuthkit`, `testdisk`, `ewf-tools`, `dcfldd`, `dc3dd`, `hashdeep`, `chkrootkit`, `rkhunter`, `lynis`, `clamav`, `aide`, `libimage-exiftool-perl` |
| Reverse engineering | `gdb`, `gdb-multiarch`, `strace`, `ltrace`, `valgrind`, `binutils`, `upx-ucl`, `patchelf`, `apktool` |
| Anonymity and tunnels | `tor`, `torsocks`, `proxychains4`, `openvpn`, `wireguard-tools` |
| Hardware, RF and steganography | `flashrom`, `openocd`, `minicom`, `picocom`, `screen`, `zbar-tools`, `qrencode`, `steghide`, `outguess` |

This is a curated set, not a mirror of the full Kali archive. It covers the
workflows most people need on a live image; additional tools can be installed
from the Debian or Kali repositories as described below.

## Repository policy

- Debian archive areas are `main contrib non-free non-free-firmware`.
- Debian trixie is the authoritative distribution. `config/archives/kali.list.chroot`
  adds Kali rolling only as a source for `metasploit-framework`.
- `config/archives/kali.pref.chroot` pins every Kali package to priority 100, so
  a Debian package always wins when both archives provide it. Kali-only
  dependencies are still installable, and `libaio1t64` has a narrow exception
  at priority 500 because Metasploit needs a newer build than trixie ships.
- The Kali archive key is `config/archives/kali.key.chroot`; it is a binary
  keyring so apt accepts it from `trusted.gpg.d`.
- The security list names `metasploit-framework` explicitly. Apt installs it at
  priority 100 because an explicit request is allowed even for a pinned
  archive, while the pin keeps Kali from replacing core Debian packages.
- `config/live-build/build.sh` copies every `packages*.list.chroot` file into
  live-build's `config/package-lists/` directory, so the security, hardware and
  low-RAM lists are staged without editing the build script.

The third-party repository is a deliberate trade-off. If you do not want
Metasploit or the Kali source, remove `metasploit-framework` from the security
list and delete `config/archives/kali.*`; the rest of the toolkit is pure
Debian. Rebuild and re-run the lint and dry-run checks afterwards.

## Using the tools

Most tools need root privileges for raw sockets, monitor mode or packet
capture:

```bash
sudo nmap -sS -A 192.0.2.10
sudo airmon-ng start wlan0
sudo tcpdump -i wlan0 -w capture.pcap
```

Wireless attacks require a adapter that supports monitor mode and packet
injection; not every laptop Wi-Fi card does. `airmon-ng` reports what the
driver supports.

Metasploit runs without a database for basic use:

```bash
msfconsole
```

For the database-backed workflow, install PostgreSQL and initialize the
database:

```bash
sudo apt-get install postgresql
sudo msfdb init
```

Use these tools only on systems you own or have explicit permission to test.
Several of them are dual-use and may be restricted by law in your
jurisdiction.

## Installing more tools on a system

On the installed system (or a networked live session), use apt:

```bash
sudo apt-get update
apt-cache search <term>
sudo apt-get install <package>
```

Debian packages are preferred. Kali-only tools can be installed from the
pinned source, but read the package list first and prefer tools that do not
replace Debian libraries. The Kali repository remains pinned, so an explicit
`apt-get install <package>` is required.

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
   `apt-get -s install --no-install-recommends <packages>`.
4. Rebuild the ISO with `./scripts/docker-build.sh` (or CI). The kernel does
   not need to be rebuilt.
5. Verify the result with `sha256sum -c` on the produced `.sha256` file and
   `bash scripts/smoke-test.sh`.

See [BUILD.md](BUILD.md) for the build workflow and
[USAGE.md](USAGE.md) for using the live session and installer.
