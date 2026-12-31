#!/bin/sh
# Name: Tablica domu - wylacz automat
# Author: Dom
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077
REPORT=/mnt/us/documents/Tablica-domu-wylaczenie.txt
TARGET=/etc/upstart/kindle-dom.conf
FBINK=/mnt/us/libkh/bin/fbink
ROOT_RW=0
trap '[ "$ROOT_RW" = 0 ] || mntroot ro >> "$REPORT" 2>&1' EXIT
trap 'exit 1' HUP INT TERM
{
    echo 'KINDLE DOM DISABLE'
    date
    touch /mnt/us/kindle-dom/disabled
    if [ -f "$TARGET" ] && grep -q '^# KINDLE_DOM_MANAGED_V1$' "$TARGET"; then
        initctl stop kindle-dom
        if mntroot rw; then
            ROOT_RW=1
            # Only this exact, ownership-checked service file is removed.
            rm -f "$TARGET"
            mntroot ro && ROOT_RW=0
            initctl reload-configuration
        fi
    fi
    initctl status kindle-dom
} > "$REPORT" 2>&1
if initctl status kindle-dom 2>/dev/null | grep -q 'start/running'; then
    text='Nie zatrzymano automatu.
Podlacz USB, aby odczytac raport.'
else
    text='AUTOMAT WYLACZONY
Kindle dziala normalnie.
Mozesz ponownie wlaczyc tablice
z biblioteki.'
fi
"$FBINK" -c -f -m -M -S 2 "$text" >> "$REPORT" 2>&1
sync
sleep 5
