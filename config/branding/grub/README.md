# Optional graphical GRUB theme (not enabled by default)

Eagle OS uses the plain text GRUB console for both the live install medium
and the installed system. The text console is the reliable default: no
graphical theme, splash image, font loading or video driver probing is
performed, which avoids crashes and hangs on some laptops.

This theme is supplied as an optional asset only. It is NOT enabled by
default. The build stages `theme.txt` and a `background.png` under
`/boot/grub/themes/eagle/`, but `/etc/default/grub` intentionally has no
`GRUB_THEME` line and sets `GRUB_TERMINAL=console`.

If you want to opt in on your own installed system, note that enabling a
graphical theme also requires switching the terminal to `gfxterm`:

1. Set `GRUB_THEME="/boot/grub/themes/eagle/theme.txt"` in
   `/etc/default/grub`.
2. Set `GRUB_TERMINAL=gfxterm` (remove or override the shipped
   `GRUB_TERMINAL=console` line).
3. Regenerate the boot configuration with `update-grub` (or
   `grub-mkconfig -o /boot/grub/grub.cfg`).
4. Reboot to check the theme. Use the GRUB command line (press `c`) if the
   menu does not appear.

Be aware that `gfxterm` loads fonts and video drivers and can crash or
hang some laptops, which is why Eagle OS does not enable it. To revert,
remove `GRUB_THEME` again, restore `GRUB_TERMINAL=console`, and run
`update-grub`.
