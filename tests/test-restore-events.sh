#!/bin/bash
set -eu
RUNTIME=./qa-restore
mkdir -p "$RUNTIME"
CACHE="$RUNTIME/last-good.png"
rm -f "$RUNTIME/restore-needed"
DRAWS=0; ARMS=0; IDLE=1; CACHE_OK=1; DRAW_RC=0
log() { printf '%s\n' "$*" >> "$RUNTIME/events.log"; }
idle() { [ "$IDLE" = 1 ]; }
valid_png() { [ "$CACHE_OK" = 1 ]; }
draw() { DRAWS=$((DRAWS+1)); return "$DRAW_RC"; }
arm_rtc() { ARMS=$((ARMS+1)); }
curl() { echo 'UNEXPECTED NETWORK'; exit 99; }
lipc-set-prop() { echo 'UNEXPECTED POWER CHANGE'; exit 98; }
request_cache_restore() {
    # A system wake may redraw the stock screensaver even during quiet hours.
    # Record a pending restore, but never draw over an active user or USB screen.
    if [ ! -e "$RUNTIME/restore-needed" ]; then
        : > "$RUNTIME/restore-needed"
        log "CACHE_RESTORE_PENDING reason=$1"
    fi
}

restore_cached_image() {
    [ -e "$RUNTIME/restore-needed" ] || return 0
    idle || return 2
    if ! valid_png "$CACHE"; then
        log 'CACHE_RESTORE_NO_VALID_IMAGE'
        return 1
    fi
    if draw "$CACHE"; then
        rm -f "$RUNTIME/restore-needed"
        log 'CACHE_RESTORED_OFFLINE'
    else
        restore_rc=$?
        log "CACHE_RESTORE_FAILED rc=$restore_rc"
        return "$restore_rc"
    fi
}

handle_power_event() {
    case "$1" in
        readyToSuspend*)
            # Draw at most once successfully per wake/sleep transition.
            # Failed rendering is retried by the next existing power event.
            restore_cached_image || :
            arm_rtc ;;
        wakeupFromSuspend*|resuming*|goingToScreenSaver*)
            request_cache_restore "$1"
            arm_rtc ;;
        outOfScreenSaver*)
            request_cache_restore user_wake
            return 10 ;;
    esac
    return 0
}


request_cache_restore initial
restore_cached_image
test "$DRAWS" = 1; test ! -e "$RUNTIME/restore-needed"
echo 'PASS initial cached restore'
for n in 10 8 7 7 6 2 1; do handle_power_event "readyToSuspend $n"; done
test "$DRAWS" = 1
echo 'PASS countdown events do not repeatedly redraw'

# Replay the actual extra night wakes from the device report.
handle_power_event 'wakeupFromSuspend 3588'
test "$DRAWS" = 1; test -e "$RUNTIME/restore-needed"
handle_power_event 'readyToSuspend 10'
test "$DRAWS" = 2; test ! -e "$RUNTIME/restore-needed"
for n in 8 7 6 2 2 1; do handle_power_event "readyToSuspend $n"; done
test "$DRAWS" = 2
echo 'PASS 22:41 system wake restores once without network'
handle_power_event 'wakeupFromSuspend 4587'
handle_power_event 'resuming '
handle_power_event 'readyToSuspend 10'
for n in 8 7 7 6 2 1; do handle_power_event "readyToSuspend $n"; done
test "$DRAWS" = 3
echo 'PASS midnight wake and resuming restore once without network'

IDLE=0
handle_power_event 'outOfScreenSaver' && exit 11
test "$?" = 10
handle_power_event 'readyToSuspend 10'
test "$DRAWS" = 3; test -e "$RUNTIME/restore-needed"
echo 'PASS active user or USB prevents redraw and retains pending'
IDLE=1
handle_power_event 'goingToScreenSaver'
restore_cached_image
test "$DRAWS" = 4
echo 'PASS manual return to sleep restores cached image'

request_cache_restore test_failure
DRAW_RC=1
handle_power_event 'readyToSuspend 10'
test "$DRAWS" = 5; test -e "$RUNTIME/restore-needed"
DRAW_RC=0
handle_power_event 'readyToSuspend 8'
test "$DRAWS" = 6; test ! -e "$RUNTIME/restore-needed"
echo 'PASS failed draw retries on next existing event'

request_cache_restore test_missing
CACHE_OK=0
handle_power_event 'readyToSuspend 10'
test "$DRAWS" = 6; test -e "$RUNTIME/restore-needed"
CACHE_OK=1
handle_power_event 'readyToSuspend 8'
test "$DRAWS" = 7; test ! -e "$RUNTIME/restore-needed"
echo 'PASS missing cache never marks success; later valid cache works'
