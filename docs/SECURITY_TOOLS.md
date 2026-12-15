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
| Reconnaissance and scanning | `nmap`, `masscan`, `arp-scan`, `fping`, `hping3`, `traceroute`, `mtr-tiny`, `bind9-dnsutils`, `dnsrecon`, `dnsenum`, `whois`, `nbtscan`, `onesixtyone`, `snmp`, `ssldump`, `netdiscover`, `ike-scan`, `sipcalc`, `net-tools`, `netcat-openbsd`, `socat`, `lftp`, `sshpass`, `httpie` |
| SMB, LDAP and Active Directory | `smbclient`, `smbmap`, `ldap-utils`, `krb5-user`, `sslscan`, `openssl`, `chntpw` |
| Web application testing | `nikto`, `sqlmap`, `dirb`, `gobuster`, `ffuf`, `wfuzz`, `whatweb`, `cewl`, `sipvicious`, `python3-impacket`, `python3-scapy`, `python3-requests` |
| Packet capture and MITM | `wireshark`, `tcpdump`, `tshark`, `wireshark-common`, `dsniff`, `bettercap`, `ettercap-text-only`, `tcpflow`, `ngrep`, `sslsplit` |
| Graphical front ends | `wireshark` (protocol analyzer), `zenmap` (Nmap), `gufw` (firewall), `clamtk` (antivirus) |
| Wireless | `aircrack-ng`, `reaver`, `bully`, `pixiewps`, `hcxdumptool`, `hcxtools`, `macchanger`, `hostapd`, `dnsmasq`, `iw`, `wireless-tools`, `wireless-regdb`, `rfkill`, `mdk4`, `cowpatty` |
| Password attacks | `hashcat`, `john`, `john-data`, `hydra`, `medusa`, `crunch`, `ncrack`, `fcrackzip`, `pdfcrack` |
| Exploitation | `metasploit-framework` |
| Forensics and anti-malware | `binwalk`, `foremost`, `scalpel`, `sleuthkit`, `testdisk`, `ewf-tools`, `dcfldd`, `dc3dd`, `hashdeep`, `chkrootkit`, `rkhunter`, `lynis`, `clamav`, `aide`, `libimage-exiftool-perl`, `afflib-tools`, `pff-tools`, `ssdeep`, `regripper`, `yara` |
| Reverse engineering | `gdb`, `gdb-multiarch`, `strace`, `ltrace`, `valgrind`, `binutils`, `upx-ucl`, `patchelf`, `apktool`, `python3-ropgadget`, `python3-capstone`, `python3-unicorn`, `python3-pwntools` |
| Anonymity and tunnels | `tor`, `torsocks`, `proxychains4`, `openvpn`, `wireguard-tools`, `iodine`, `ptunnel`, `knockd` |
| Hardware, RF and steganography | `flashrom`, `openocd`, `minicom`, `picocom`, `screen`, `zbar-tools`, `qrencode`, `steghide`, `outguess`, `rtl-sdr`, `soapysdr-tools`, `bladerf`, `hackrf` |
| Python tooling | `python3-pip`, `pipx` |
| Host hardening | `apparmor`, `apparmor-profiles`, `apparmor-utils`, `ufw`, `auditd`, `debsums`, `libpam-pwquality` |

This is a curated set, not a mirror of the full Kali archive. It covers the
workflows most people need on a live image; additional tools can be installed
from the Debian or Kali repositories as described below.

All of the command-line tools above have launchers under **Applications >
Eagle Security**, grouped by category. A launcher opens a terminal with the
tool's help text and a ready shell, so a new user does not have to remember
package names or binary paths. The graphical front ends start directly from
the same menu. The launchers are generated during the image build by
`config/hooks/normal/0250-security-menu.hook.chroot`; tools that are not
installed are skipped instead of leaving a broken entry.

## Hardening defaults

The image ships conservative defaults; [SECURITY.md](SECURITY.md) documents the
threat model and the deliberately permissive choices.

- Firewall: `ufw` is enabled at boot with incoming `DROP`, outgoing `ACCEPT`
  and forwarded `DROP`.
- AppArmor: the `apparmor` service is enabled with Debian's profile set.
- Kernel and network: `/etc/sysctl.d/99-eagle-hardening.conf`.
- sudo: `use_pty`, `env_reset`, a 15-minute timestamp, logging to
  `/var/log/sudo.log`; `/etc/sudoers.d/00-eagle-hardening` is mode `0440`.
- The root account is locked and `/root` is mode `0700`.
- No SSH server is installed.
- `auditd` is enabled; `debsums` and `libpam-pwquality` are installed.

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
  `powershell` explicitly. Apt installs Metasploit from the pin-100 Kali
  archive because an explicit request is allowed even at that priority, while
  `powershell` and `libaio1t64` have narrow pin-500 exceptions. The general
  pin keeps Kali from replacing core Debian packages. PowerShell's ICU
  requirement is met by Debian's `libicu76`.
- `config/live-build/build.sh` copies every `packages*.list.chroot` file into
  live-build's `config/package-lists/` directory, so the security, hardware and
  low-RAM lists are staged without editing the build script.

The third-party repository is a deliberate trade-off. If you do not want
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
```

Wireless attacks require a adapter that supports monitor mode and packet
injection; not every laptop Wi-Fi card does. `airmon-ng` reports what the
driver supports.

Metasploit runs without a database for basic use:

```bash
msfconsole
```

For the database-backed workflow, start PostgreSQL and initialize the
database. The live image disables PostgreSQL at boot, so start it on demand:

```bash
sudo systemctl start postgresql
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
   `apt-get -s install --no-install-recommends <packages>`.
4. Rebuild the ISO with `./scripts/docker-build.sh` (or CI). The kernel does
   not need to be rebuilt.
5. Verify the result with `sha256sum -c` on the produced `.sha256` file and
   `bash scripts/smoke-test.sh`.

See [BUILD.md](BUILD.md) for the build workflow and
[USAGE.md](USAGE.md) for using the live session and installer.
