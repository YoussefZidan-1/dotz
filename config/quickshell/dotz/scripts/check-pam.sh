#!/usr/bin/env sh
# Detect the first installed PAM service suitable for dotz LockScreen.
set -eu

for c in hyprlock login system-auth; do
    if [ -f "/etc/pam.d/$c" ]; then
        printf '%s' "$c"
        exit 0
    fi
done
printf 'login'
