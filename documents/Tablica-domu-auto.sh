#!/bin/sh
# Name: Tablica domu - wlacz automat
# Author: Dom
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077
PAYLOAD=/mnt/us/kindle-dom
REPORT=/mnt/us/documents/Tablica-domu-instalacja.txt
TARGET=/etc/upstart/kindle-dom.conf
FBINK=/mnt/us/libkh/bin/fbink
ROOT_RW=0
HAD_PREVIOUS=0
INSTALLED=0

message() {
    "$FBINK" -c -f -m -M -S 2 "$1" >> "$REPORT" 2>&1
}
readonly_root() {
    if [ "$ROOT_RW" = 1 ]; then
        mntroot ro >> "$REPORT" 2>&1 && ROOT_RW=0
    fi
}
trap readonly_root EXIT
trap 'exit 1' HUP INT TERM
fail() {
    printf 'INSTALL_FAILED: %s\n' "$1" >> "$REPORT"
    readonly_root
    message 'Nie uruchomiono automatu.
Podlacz USB, aby odczytac raport.'
    sync
    sleep 8
    exit 1
}
rollback() {
    initctl stop kindle-dom >> "$REPORT" 2>&1
    if mntroot rw >> "$REPORT" 2>&1; then
        ROOT_RW=1
        if [ "$HAD_PREVIOUS" = 1 ]; then
            cp "$PAYLOAD/previous.conf" "$TARGET"
        elif [ "$INSTALLED" = 1 ]; then
            rm -f "$TARGET"
        fi
        readonly_root
        initctl reload-configuration >> "$REPORT" 2>&1
    fi
}

{
    echo 'KINDLE DOM AUTOMATIC CLIENT INSTALL v1.4 ECO'
    date
    id
    lipc-get-prop com.lab126.volumd userstoreIsAvailable
} > "$REPORT" 2>&1
[ "$(id -u)" = 0 ] || fail 'root required'
[ -d /etc/upstart ] || fail 'upstart absent'
[ -x "$FBINK" ] || fail 'FBInk absent'
for cmd in initctl mntroot curl sha256sum lipc-get-prop lipc-set-prop lipc-send-event lipc-wait-event; do
    command -v "$cmd" >/dev/null 2>&1 || fail "missing $cmd"
done
cd "$PAYLOAD" || fail 'payload absent'
sha256sum -c SHA256SUMS >> "$REPORT" 2>&1 || fail 'payload checksum mismatch'
[ "$(lipc-get-prop com.lab126.volumd userstoreIsAvailable 2>/dev/null)" = 1 ] ||
    fail 'userstore unavailable'
if grep -q YOUR_ENTRY_ID ./config.sh; then fail 'edit config.sh first'; fi
# Reject incompatible date/TZ before stopping the existing service.
. ./config.sh
[ "$(date -d '2026-01-15 12:00:00' +%z)" = +0100 ] || fail 'Polish winter timezone unsupported'
[ "$(date -d '2026-07-15 12:00:00' +%z)" = +0200 ] || fail 'Polish summer timezone unsupported'
clock_epoch=$(date +%s)
case "$clock_epoch" in ''|*[!0-9]*) fail 'invalid clock' ;; esac
[ "$clock_epoch" -ge 1792706400 ] || fail 'clock older than package; verify Kindle time'
[ "$(date -d "@$clock_epoch" +%s)" = "$clock_epoch" ] || fail 'epoch date parsing unsupported'
if [ -e "$TARGET" ]; then
    grep -q '^# KINDLE_DOM_MANAGED_V1$' "$TARGET" || fail 'unowned service exists'
    cp "$TARGET" "$PAYLOAD/previous.conf" || fail 'backup failed'
    HAD_PREVIOUS=1
    initctl stop kindle-dom >> "$REPORT" 2>&1
fi
rm -f "$PAYLOAD/disabled"
mntroot rw >> "$REPORT" 2>&1 || fail 'cannot mount root writable'
ROOT_RW=1
if ! cp "$PAYLOAD/kindle-dom.conf" "$TARGET.new"; then
    fail 'cannot stage service'
fi
chmod 644 "$TARGET.new"
if ! mv -f "$TARGET.new" "$TARGET"; then
    fail 'cannot install service'
fi
INSTALLED=1
readonly_root
[ "$ROOT_RW" = 0 ] || fail 'root read-only restore failed'
initctl reload-configuration >> "$REPORT" 2>&1
if ! initctl start kindle-dom >> "$REPORT" 2>&1; then
    rollback
    fail 'service start failed; rollback attempted'
fi
sleep 3
service_state=$(initctl status kindle-dom 2>&1)
echo "$service_state" >> "$REPORT"
case "$service_state" in
    *"start/running"*) ;;
    *) rollback; fail 'service not running; rollback attempted' ;;
esac
echo 'INSTALL_OK; first sleep and RTC cycle still require on-device verification' >> "$REPORT"
message 'AUTOMAT v1.4 ECO WLACZONY
Co 30 minut w godz. 06-22.
W nocy bez pobierania.

Po zniknieciu komunikatu
nacisnij KROTKO przycisk zasilania.
Tablica pojawi sie w uspieniu.

Przycisk zasilania przywraca Kindle.'
sync
sleep 8
exit 0
