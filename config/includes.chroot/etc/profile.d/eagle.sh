# shellcheck shell=bash
# Eagle OS shell defaults
# Sourced by interactive login shells. The prompt itself comes from the
# Kali-style block in ~/.bashrc, so it is identical in login and non-login
# terminals.

case "$-" in
    *i*) ;;
    *) return 0 2>/dev/null || exit 0 ;;
esac

alias ll='ls -alF'
alias la='ls -A'
alias info='eagle-info'

EDITOR=nano
VISUAL=nano
BROWSER=firefox-esr
export EDITOR VISUAL BROWSER
