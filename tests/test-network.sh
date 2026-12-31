#!/bin/bash
# Exercise actual update script with simulated power, USB, radio and HTTP.
set -e
BASE=$(cd "$(dirname "$0")" && pwd)
FIXTURE="$BASE/sample.png"
for scenario in connected rtc_reconnect delayed no_network awake usb airplane \
    http_error malformed wake_error sleep_error interrupted user_wake bad_battery; do
    CASE_DIR="$BASE/qa-v1.3/$scenario"
    export CASE_DIR
    mkdir -p "$CASE_DIR"
    cp "$BASE/../kindle-dom/common.sh" "$CASE_DIR/common.sh"
    sed 's|cd /tmp/kindle-dom|cd "$CASE_DIR"|' "$BASE/../kindle-dom/update.sh" > "$CASE_DIR/update.sh"
    cat > "$CASE_DIR/config.sh" <<EOF
IMAGE_URI=http://test.invalid/image.png
RUNTIME='$CASE_DIR'
FBINK='$CASE_DIR/fbink-mock'
LOGFILE="\$RUNTIME/client.log"
CACHE="\$RUNTIME/last-good.png"
EOF
    cat > "$CASE_DIR/fbink-mock" <<'EOF'
#!/bin/sh
test "$(cat "$CASE_DIR/state")" = saver || exit 99
printf '%s\n' "$*" >> "$CASE_DIR/draw.txt"
EOF
    chmod +x "$CASE_DIR/fbink-mock"
    for name in fetch draw wake sleep client last-success; do : > "$CASE_DIR/$name.txt"; done
    : > "$CASE_DIR/client.log"
    echo saver > "$CASE_DIR/state"
    echo 0 > "$CASE_DIR/polls"
    echo 0 > "$CASE_DIR/interrupted"
    [ "$scenario" != awake ] || echo active > "$CASE_DIR/state"
    cp "$FIXTURE" "$CASE_DIR/last-good.png"
    set +e
    (
        sleep() {
            if [ "$scenario" = interrupted ] && [ -s "$CASE_DIR/wake.txt" ] &&
                [ "$(cat "$CASE_DIR/interrupted")" = 0 ]; then
                echo 1 > "$CASE_DIR/interrupted"
                exit 1
            fi
        }
        ifconfig() { :; }
        route() { :; }
        lipc-get-prop() {
            case "$2" in
                status)
                    if [ "$(cat "$CASE_DIR/state")" = active ]; then
                        echo 'Powerd state: Active'
                    else echo 'Powerd state: Screen Saver'; fi ;;
                userstoreIsAvailable)
                    if [ "$scenario" = usb ]; then echo 0; else echo 1; fi ;;
                wirelessEnable)
                    if [ "$scenario" = airplane ]; then echo 0; else echo 1; fi ;;
                battLevel)
                    if [ "$scenario" = bad_battery ]; then echo 'unknown'; else echo 73; fi ;;
                isCharging) echo 0 ;;
                cmState)
                    n=$(cat "$CASE_DIR/polls"); echo $((n+1)) > "$CASE_DIR/polls"
                    case "$scenario" in
                        connected|awake|usb|airplane|user_wake|bad_battery) echo CONNECTED ;;
                        *)
                            if [ "$scenario" = no_network ] || [ ! -s "$CASE_DIR/wake.txt" ] ||
                               { [ "$scenario" = delayed ] && [ "$n" -lt 7 ]; } ||
                               [ "$scenario" = interrupted ]; then echo NA
                            else echo CONNECTED; fi ;;
                    esac ;;
            esac
        }
        lipc-set-prop() {
            [ "$*" = '-i com.lab126.powerd wakeUp 1' ] || return 91
            [ "$(cat "$CASE_DIR/state")" = saver ] || return 92
            echo wake >> "$CASE_DIR/wake.txt"
            [ "$scenario" != wake_error ] || return 1
            echo active > "$CASE_DIR/state"
        }
        lipc-send-event() {
            [ "$*" = 'com.lab126.powerd.debug dbg_power_button_pressed' ] || return 93
            [ "$(cat "$CASE_DIR/state")" = active ] || return 94
            echo sleep >> "$CASE_DIR/sleep.txt"
            [ "$scenario" != sleep_error ] || return 1
            echo saver > "$CASE_DIR/state"
        }
        curl() {
            printf '%s\n' "$*" >> "$CASE_DIR/fetch.txt"
            while [ "$#" -gt 0 ]; do
                if [ "$1" = --output ]; then output=$2; shift; fi
                shift
            done
            case "$scenario" in
                http_error) return 7 ;;
                malformed) echo BAD_IMAGE > "$output"; return 0 ;;
                user_wake) echo active > "$CASE_DIR/state" ;;
            esac
            cp "$FIXTURE" "$output"
        }
        . "$CASE_DIR/update.sh"
    )
    rc=$?
    set -e
    case "$scenario" in
        connected|rtc_reconnect|delayed|bad_battery)
            [ "$rc" = 0 ]
            grep -q UPDATE_OK "$CASE_DIR/client.log"
            [ "$(wc -l < "$CASE_DIR/fetch.txt")" = 1 ]
            [ -s "$CASE_DIR/last-success.txt" ] ;;
        no_network|airplane|wake_error)
            [ "$rc" = 1 ]
            [ ! -s "$CASE_DIR/fetch.txt" ] ;;
        http_error|malformed)
            [ "$rc" = 1 ]
            [ "$(wc -l < "$CASE_DIR/fetch.txt")" = 2 ]
            grep -q 'BRAK POLACZENIA' "$CASE_DIR/draw.txt" ;;
        awake|usb|user_wake|sleep_error)
            [ "$rc" = 2 ]
            [ ! -s "$CASE_DIR/draw.txt" ] ;;
        interrupted)
            [ "$rc" = 1 ]
            [ ! -s "$CASE_DIR/fetch.txt" ] ;;
    esac
    case "$scenario" in
        rtc_reconnect|delayed|no_network|http_error|malformed|interrupted)
            [ "$(cat "$CASE_DIR/state")" = saver ]
            [ "$(wc -l < "$CASE_DIR/wake.txt")" = 1 ]
            [ "$(wc -l < "$CASE_DIR/sleep.txt")" = 1 ] ;;
        awake|usb|airplane|connected|user_wake|bad_battery)
            [ ! -s "$CASE_DIR/wake.txt" ]
            [ ! -s "$CASE_DIR/sleep.txt" ] ;;
    esac
    if [ "$scenario" = connected ]; then
        grep -q 'batteryLevel=73&isCharging=0' "$CASE_DIR/fetch.txt"
    fi
    if [ "$scenario" = bad_battery ]; then
        ! grep -q 'batteryLevel' "$CASE_DIR/fetch.txt"
    fi
    cmp "$FIXTURE" "$CASE_DIR/last-good.png"
    [ ! -e "$CASE_DIR/downloading.png" ]
    printf 'PASS %s (exit %s)\n' "$scenario" "$rc"
done
