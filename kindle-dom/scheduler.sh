#!/bin/sh
# Adapted from kndl-online-screensaver (MIT); 30-minute daytime updates and quiet nights.
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077
cd /tmp/kindle-dom || exit 1
. ./config.sh
. ./common.sh
UPDATE_PID=
RTC_ARMED=0

cleanup() {
    if [ -n "$UPDATE_PID" ]; then
        kill "$UPDATE_PID" 2>/dev/null
        wait "$UPDATE_PID" 2>/dev/null
    fi
    lipc-set-prop -i com.lab126.powerd deferSuspend 0 2>/dev/null
    if [ "$RTC_ARMED" = 1 ] && [ -w /sys/class/rtc/rtc0/wakealarm ]; then
        echo 0 > /sys/class/rtc/rtc0/wakealarm
    fi
    log 'SCHEDULER_STOP'
}
trap cleanup EXIT
trap 'exit 0' TERM INT HUP QUIT

arm_rtc() {
    rtc_delay=$((NEXT_UPDATE - $(date +%s)))
    [ "$rtc_delay" -gt 0 ] || return 0
    rtc_rc=0
    rtc_result=$(lipc-set-prop -i com.lab126.powerd rtcWakeup "$rtc_delay" 2>&1) || rtc_rc=$?
    if [ "$rtc_rc" -eq 0 ]; then
        RTC_ARMED=1
        log "RTC_ARMED seconds=$rtc_delay"
    else
        log "RTC_NOT_READY rc=$rtc_rc $rtc_result"
    fi
}

update_cycle() {
    lipc-set-prop -i com.lab126.powerd deferSuspend 120 2>/dev/null
    sh ./update.sh &
    UPDATE_PID=$!
    elapsed=0
    while kill -0 "$UPDATE_PID" 2>/dev/null && [ "$elapsed" -lt 90 ]; do
        sleep 2
        elapsed=$((elapsed + 2))
    done
    if kill -0 "$UPDATE_PID" 2>/dev/null; then
        log 'UPDATE_WATCHDOG_TIMEOUT'
        kill "$UPDATE_PID" 2>/dev/null
        sleep 2
        kill -9 "$UPDATE_PID" 2>/dev/null
    fi
    wait "$UPDATE_PID"
    cycle_rc=$?
    UPDATE_PID=
    log "CYCLE_FINISHED rc=$cycle_rc elapsed=$elapsed"
    if [ "$cycle_rc" -eq 0 ]; then
        rm -f "$RUNTIME/restore-needed"
    else
        request_cache_restore update_failed
    fi
    lipc-set-prop -i com.lab126.powerd deferSuspend 0 2>/dev/null
}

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

wait_until_update() {
    # A best-effort first arm also handles a readyToSuspend event that arrived
    # just before the event listener started. Powerd rejects it while active.
    arm_rtc
    while idle; do
        remaining=$((NEXT_UPDATE - $(date +%s)))
        [ "$remaining" -gt 0 ] || return 0
        event=$(lipc-wait-event -s "$remaining" com.lab126.powerd \
            readyToSuspend,wakeupFromSuspend,resuming,outOfScreenSaver,goingToScreenSaver 2>/dev/null)
        event_rc=$?
        log "POWER_EVENT rc=$event_rc ${event:-timeout}"
        handle_power_event "$event" || return 0
        # Avoid a hot loop if an old LIPC implementation rejects a subscription.
        [ "$event_rc" -eq 0 ] || sleep 2
    done
}

log "SCHEDULER_START client=1.4-eco pid=$$ interval=$INTERVAL_SECONDS"
request_cache_restore scheduler_start
while true; do
    if idle; then
        # Allow the stock screensaver to finish its first draw.
        sleep 2
        idle || continue
        if quiet_now; then
            # Restore a cached dashboard once after a manual return to sleep.
            # Never wake Wi-Fi or download in the quiet interval.
            restore_cached_image || :
            NEXT_UPDATE=$(morning_epoch "$(date +%s)")
            log "QUIET_NIGHT next=$NEXT_UPDATE"
        else
            update_cycle
            NEXT_UPDATE=$(next_update_epoch "$(date +%s)")
        fi
        case "$NEXT_UPDATE" in
            ''|*[!0-9]*)
                log 'CLOCK_ERROR; retry planning in 30 minutes'
                NEXT_UPDATE=$(($(date +%s) + INTERVAL_SECONDS))
                ;;
        esac
        wait_until_update
    else
        request_cache_restore active_or_usb
        lipc-wait-event -s 180 com.lab126.powerd goingToScreenSaver >/dev/null 2>&1
        sleep 2
    fi
done
