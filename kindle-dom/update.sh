#!/bin/sh
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077
cd /tmp/kindle-dom || exit 1
. ./config.sh
. ./common.sh
DOWNLOAD="$RUNTIME/downloading.png"
OWN_WAKE=0

usb_available() {
    [ "$(lipc-get-prop com.lab126.volumd userstoreIsAvailable 2>/dev/null)" = 1 ]
}
active() {
    case "$(lipc-get-prop com.lab126.powerd status 2>/dev/null)" in
        *"Powerd state: Active"*) return 0 ;;
        *) return 1 ;;
    esac
}
may_fetch() {
    usb_available || return 1
    idle || { [ "$OWN_WAKE" = 1 ] && active; }
}
return_to_sleep() {
    [ "$OWN_WAKE" = 1 ] || return 0
    # At most one toggle, only after this process woke a sleeping reader.
    # Never toggle a reader already active on entry or in USB mode.
    OWN_WAKE=0
    usb_available || return 1
    if active; then
        lipc-send-event com.lab126.powerd.debug dbg_power_button_pressed >> "$RUNTIME/network.log" 2>&1
        sleep_rc=$?
        log "AUTO_SLEEP rc=$sleep_rc"
        [ "$sleep_rc" = 0 ] || return 1
        sleep_try=0
        while [ "$sleep_try" -lt 8 ]; do
            if idle; then
                sleep 2
                idle
                return $?
            fi
            usb_available || return 1
            sleep 1
            sleep_try=$((sleep_try + 1))
        done
        log 'AUTO_SLEEP_NOT_CONFIRMED'
        return 1
    fi
    idle
}
cleanup_update() {
    return_to_sleep
    rm -f "$DOWNLOAD"
}
trap cleanup_update EXIT
trap 'exit 1' HUP INT TERM

idle || exit 2
log 'UPDATE_START client=1.4-eco'
: > "$RUNTIME/network.log"
# Respect airplane mode. Do not change radio preferences.
if [ "$(lipc-get-prop com.lab126.cmd wirelessEnable 2>/dev/null)" != 1 ]; then
    log 'WIFI_DISABLED'
    offline_message
    exit 1
fi
wifi_state=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null)
log "WIFI_INITIAL state=$wifi_state"
if [ "$wifi_state" != CONNECTED ]; then
    idle || exit 2
    # PW4 5.18.1.1.1: radio toggles returned success but RTC wakes remained NA.
    # A real Active transition follows the user's successful manual wake test.
    lipc-set-prop -i com.lab126.powerd wakeUp 1 >> "$RUNTIME/network.log" 2>&1
    wake_rc=$?
    log "AUTO_WAKE rc=$wake_rc"
    if [ "$wake_rc" != 0 ]; then
        offline_message
        exit 1
    fi
    OWN_WAKE=1
    wifi_try=0
    while [ "$wifi_try" -lt 20 ]; do
        usb_available || exit 2
        if [ "$(lipc-get-prop com.lab126.cmd wirelessEnable 2>/dev/null)" != 1 ]; then
            log 'WIFI_DISABLED_DURING_UPDATE'
            return_to_sleep
            offline_message
            exit 1
        fi
        wifi_state=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null)
        log "WIFI_AFTER_WAKE attempt=$wifi_try state=$wifi_state"
        [ "$wifi_state" = CONNECTED ] && break
        sleep 1
        wifi_try=$((wifi_try + 1))
    done
fi
may_fetch || exit 2
if [ "$wifi_state" != CONNECTED ]; then
    log 'WIFI_NOT_READY; retaining last-good image'
    return_to_sleep
    offline_message
    exit 1
fi
{
    echo 'NETWORK_INTERFACE'
    ifconfig wlan0
    echo 'ROUTE'
    route -n
} >> "$RUNTIME/network.log" 2>&1

# Send only validated readings to the already configured local HA endpoint.
FETCH_URI="$IMAGE_URI"
battery=$(lipc-get-prop com.lab126.powerd battLevel 2>/dev/null)
charging=$(lipc-get-prop com.lab126.powerd isCharging 2>/dev/null)
case "$battery" in
    ''|*[!0-9]*) ;;
    *)
        if [ "${#battery}" -le 3 ] && [ "$battery" -le 100 ]; then
            case "$FETCH_URI" in
                *\?*) FETCH_URI="${FETCH_URI}&batteryLevel=${battery}" ;;
                *) FETCH_URI="${FETCH_URI}?batteryLevel=${battery}" ;;
            esac
            case "$charging" in 0|1) FETCH_URI="${FETCH_URI}&isCharging=${charging}" ;; esac
            log "BATTERY_REPORTED level=$battery charging=$charging"
        fi ;;
esac

for attempt in 1 2; do
    may_fetch || exit 2
    [ "$(lipc-get-prop com.lab126.cmd wirelessEnable 2>/dev/null)" = 1 ] || exit 1
    curl -4 --noproxy '*' --fail --silent --show-error \
        --connect-timeout 5 --max-time 15 --max-filesize 4194304 \
        --output "$DOWNLOAD" "$FETCH_URI" >> "$RUNTIME/network.log" 2>&1
    fetch_rc=$?
    log "FETCH attempt=$attempt rc=$fetch_rc"
    if [ "$fetch_rc" -eq 0 ] && valid_png "$DOWNLOAD"; then
        return_to_sleep || exit 2
        if draw "$DOWNLOAD"; then
            mv -f "$DOWNLOAD" "$CACHE"
            date '+%Y-%m-%d %H:%M:%S' > "$RUNTIME/last-success.txt"
            log "UPDATE_OK bytes=$(wc -c < "$CACHE")"
            exit 0
        fi
        log 'DRAW_FAILED_OR_DEVICE_ACTIVE'
        idle && offline_message
        exit 2
    fi
    [ "$attempt" -eq 2 ] || sleep 3
done
log 'UPDATE_FAILED; retaining last-good image'
return_to_sleep
offline_message
exit 1
