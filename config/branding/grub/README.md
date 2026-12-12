Install this theme by copying this directory to `/boot/grub/themes/18-19`, together with the rendered `background.png`.
Set `GRUB_THEME="/boot/grub/themes/18-19/theme.txt"` in `/etc/default/grub`.
Regenerate the boot configuration with `update-grub` (or `grub-mkconfig -o /boot/grub/grub.cfg`).
Reboot to check the theme; use the GRUB command line (press `c`) if the menu does not appear.
To revert, comment out `GRUB_THEME` in `/etc/default/grub` and run `update-grub` again.
