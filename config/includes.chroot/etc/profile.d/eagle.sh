# shellcheck shell=bash
# Eagle OS shell defaults
# Sourced by interactive login shells.

case "$-" in
    *i*) ;;
    *) return 0 2>/dev/null || exit 0 ;;
esac

if [ -n "${BASH_VERSION:-}" ]; then
    PS1='\[\033[38;5;208m\]\u@\h\[\033[0m\]:\[\033[38;5;45m\]\w\[\033[0m\]\$ '
else
    PS1='$(whoami)@$(hostname):$(pwd)$ '
fi

alias ll='ls -alF'
alias la='ls -A'
alias info='eagle-info'

EDITOR=nano
VISUAL=nano
BROWSER=firefox-esr
export EDITOR VISUAL BROWSER
