# Security policy and defaults

Eagle OS is a Debian 13 (trixie) install-only XFCE distribution aimed
at penetration testing, forensics and everyday desktop use. Its 594-entry
security toolkit is installed in the image. The USB medium always installs
to a disk; it never opens a live desktop. This document describes what is
hardened by default, what is permissive, and how to report a
vulnerability.

The authoritative package list is
`config/live-build/packages-security.list.chroot`; the hardening files live in
`config/includes.chroot/etc/` and `config/hooks/normal/0600-hardening.hook.chroot`.

## Threat model

**What the defaults protect against**

- Accidental exposure of the machine on untrusted networks (coffee-shop Wi-Fi,
  conference LANs): the host firewall drops unsolicited inbound traffic.
- Casual local information leaks and post-exploitation helpers: kernel
  pointers and the kernel ring buffer are restricted, `dmesg` needs root,
  hardlinks/symlinks are protected, and setuid core dumps are disabled.
- Abuse of the root account: root has no usable password and `/root` is
  `0700`; administration goes through `sudo`.
- Remote login: no SSH server is installed, so port 22 stays closed.
- Accidental privilege mistakes in `sudo`: commands run on a pseudo-terminal
  with a reset environment and a 15-minute credential cache.

**What it does not protect against**

- You are the primary risk. These tools are dual-use: running an exploit,
  connecting to a target or opening a reverse-shell listener is your action.
- The boot medium has no disk encryption. It creates a live account only
  because live-config needs one, locks it immediately, and never starts
  LightDM, so there is no live login and no autologin. Any sudo rule for
  that account requires a password; it is never NOPASSWD.
- The installer does not implement LUKS full-disk encryption. If an attacker
  with physical access to the powered-off disk is in your threat model,
  encrypt the disk before or after installation (for example with the Debian
  installer or `cryptsetup`); the rest of the hardening in this document still
  applies to the installed system.
- AppArmor only enforces the profiles that ship and are loaded. It is not a
  sandbox for arbitrary binaries you run yourself.
- Optional security daemons (alternative firewalls, IDS/IPS engines, proxies,
  Tor, access-point and smartcard services) ship installed but disabled at
  boot. Enabling one changes network exposure, so review the service
  configuration first;
  see [SECURITY_TOOLS.md](SECURITY_TOOLS.md#optional-security-services).

## Defaults at a glance

| Area | Default | Check |
| --- | --- | --- |
| Firewall | ufw enabled at boot, incoming `DROP`, outgoing `ACCEPT`, forwarded `DROP` | `sudo ufw status verbose` |
| AppArmor | `apparmor` service enabled, Debian profiles installed | `sudo aa-status` |
| Kernel/network sysctls | see `99-eagle-hardening.conf` and `99-eagle-performance.conf` | `sudo sysctl --system` |
| sudo | `use_pty`, `env_reset`, 15-minute timestamp, log to `/var/log/sudo.log` | `sudo -l`, `sudo cat /etc/sudoers.d/00-eagle-hardening` |
| root account | password locked, home `0700` | `sudo passwd -S root`, `ls -ld /root` |
| SSH server | not installed | `ss -ltnp \| grep :22` |
| Optional security daemons | installed but disabled at boot | `systemctl is-enabled fail2ban tor suricata` |
| auditd | enabled when installed | `systemctl status auditd` |
| Password quality | `libpam-pwquality` requires at least 8 characters and rejects the username; class, repeat and dictionary checks are disabled, matching Kali | `sudo cat /etc/security/pwquality.conf` |

### Kernel and network hardening

`/etc/sysctl.d/99-eagle-hardening.conf` sets conservative values:

- `kernel.kptr_restrict=1`, `kernel.dmesg_restrict=1`,
  `kernel.randomize_va_space=2`, `fs.suid_dumpable=0`
- `kernel.kexec_load_disabled=1`, `kernel.unprivileged_bpf_disabled=1`
- `kernel.yama.ptrace_scope=1` (only a parent may trace a process by default)
- `fs.protected_hardlinks=1`, `fs.protected_symlinks=1`
- `net.ipv4.tcp_syncookies=1`, `rp_filter=1`, no source routing, no ICMP
  redirects accepted or sent, martian logging, broadcast-ping ignored
- the same redirect/source-route restrictions for IPv6

Apply them manually with `sudo sysctl --system`, inspect a value with
`sysctl kernel.yama.ptrace_scope` and override one at runtime with
`sudo sysctl -w key=value`.

Unprivileged user namespaces and `ptrace` are **not** disabled: browsers use
namespaces for their sandboxes and `gdb`/`strace` need to attach to processes.

The `hardening-runtime` package stays installed for its sysctl defaults, but
`/etc/sysctl.d/99-eagle-performance.conf` sorts later and overrides the values
that break desktop use or hurt performance:

- `user.max_user_namespaces=15000` instead of `0`, so browser and `bwrap`
  sandboxes keep working while unprivileged namespace creation stays bounded
- `kernel.perf_event_paranoid=2` instead of `3`, keeping unprivileged
  user-space profiling available
- `net.core.bpf_jit_harden=0` instead of `2`; unprivileged BPF stays disabled
  by `99-eagle-hardening.conf`

The package's `/etc/default/grub.d/01_hardening.cfg` drop-in, which appended
`slab_nomerge slub_debug page_poison nosmt` after Eagle OS's GRUB defaults, is
removed from the live image and from the installed target. The kernel fragment
sets full preemption, keeps transparent huge pages in `madvise` mode, and
builds out the debug and oversized-server options that cost memory and CPU.

## Permissive choices for a pentesting distro

- **A live account and a password-required sudo rule on the boot medium.**
  live-config creates the account at boot and the shipped `0042` component
  locks it; LightDM is disabled on the medium by its condition drop-in. The
  sudo rule written by `0041-eagle-sudo-password` (replacing live-config's
  NOPASSWD rule) is only a fallback. The installer removes both from
  the installed system (`sanitize_live_artifacts` in `eagle-installer`).
- **Outgoing traffic is allowed.** Tooling needs to reach targets, package
  mirrors, VPNs and `tor`.
- **No mandatory-access-control confinement of user-run tools.** AppArmor
  ships Debian's profiles, not a restrictive jail around `nmap`, `metasploit`
  or a debugger.
- **Raw sockets and monitor mode** are available to root, as the tools require.
- **`ptrace_scope=1`** still allows a debugger started by the same user to
  attach to that user's processes; it only blocks tracing unrelated processes.

## Opening ports (reverse shells, listeners, services)

The firewall drops inbound connections by default, so a reverse-shell
listener or a lab service will not receive traffic until you allow the port.
Allow it only for the session, then remove it:

```bash
sudo ufw allow 4444/tcp          # allow a listener / reverse shell
sudo ufw status numbered        # find the rule number
sudo ufw delete allow 4444/tcp   # remove it when finished
```

Use a narrow source when possible, e.g.
`sudo ufw allow from 192.0.2.0/24 to any port 4444 proto tcp`. To hand a port
to a local service without ufw rules, bind it to `127.0.0.1` instead of
`0.0.0.0`.

Disable the firewall temporarily only when you understand the exposure:

```bash
sudo ufw disable
sudo ufw enable
```

The toolkit's optional daemons are installed but disabled at boot, so they
do not open ports or alter the UFW ruleset. Start only the services you need
and check their configuration first. In particular, do not enable an
alternative firewall manager (`firewalld`, `shorewall`, `firehol`,
`arno-iptables-firewall` or `ferm`) at the same time as UFW unless you intend
it to replace UFW.

## Secure Boot and signed code

Secure Boot is **not supported**. The kernel is a custom unsigned build
(`6.12.121-eagle`), so firmware with Secure Boot enabled will refuse to boot
it. Keep Secure Boot disabled in firmware settings; the image boots in UEFI and
legacy BIOS modes.

Because the kernel is unsigned and there is no enforced module-signature
policy, you can load out-of-tree modules normally, for example a wireless
driver or a VirtualBox/VMware guest module. A root attacker can load
a module too. That is part of the trust model for this distro. To list
loaded modules:

```bash
lsmod
sudo dmesg | grep -i taint      # check for out-of-tree/unsigned module taints
```

Downloads are verified by SHA-256 checksum (`sha256sum -c`); there is no
release signing yet in v1.0.2.

## Boot medium vs installed system

| | Boot medium | Installed system |
| --- | --- | --- |
| Root password | locked | locked |
| Live user | created by live-config, locked (no login) | removed by the installer |
| Graphical login | LightDM disabled | LightDM greeter, password required |
| Your account | - | `sudo` group, password (minimum 8 characters) |
| Persistence | none (install-only) | changes persist |
| Firewall/AppArmor/sysctl | same defaults, applied from the squashfs | same defaults on disk |
| Optional security daemons | disabled at boot | disabled at boot |
| SSH server | not installed | not installed |

The boot medium runs from a read-only squashfs with an overlay, so hardening
you change at runtime disappears on reboot; install the system to keep it.

## Reporting a vulnerability

If you find a security problem in Eagle OS itself (a build script, an included
default, the installer, or a shipped configuration), report it privately
through GitHub Security Advisories for the repository:
https://github.com/CyberRageAnonymous/eagle-os/security/advisories/new
Do not open a public issue with exploit details. Include:

- the Eagle OS version and whether you are on the boot medium or an installed
  system,
- the affected file or package,
- reproduction steps and the expected vs. actual behaviour.

For vulnerabilities in an upstream Debian package, report them to Debian's
security team (https://www.debian.org/security/) as well; Eagle OS tracks
Debian trixie and receives its security updates.

Use the bundled tools only against systems you own or have written permission
to test.
