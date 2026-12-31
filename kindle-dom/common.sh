#!/bin/sh
# Powerd event / RTC approach adapted from cryptomilk/kndl-online-screensaver.
# See LICENSE and README.md. Logs, images and executable copies stay in RAM.

log() {
    if [ -f "$LOGFILE" ] && [ "$(wc -c < "$LOGFILE")" -gt 65536 ]; then
        tail -n 200 "$LOGFILE" > "$LOGFILE.trim" &&
            mv -f "$LOGFILE.trim" "$LOGFILE"
    fi
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOGFILE"
}

idle() {
    case "$(lipc-get-prop com.lab126.powerd status 2>/dev/null)" in
        *"Powerd state: Screen Saver"*|*"Powerd state: Ready"*|*"Powerd state: Suspended"*)
            [ "$(lipc-get-prop com.lab126.volumd userstoreIsAvailable 2>/dev/null)" = 1 ]
            ;;
        *) return 1 ;;
    esac
}

valid_png() {
    [ -s "$1" ] || return 1
    png_size=$(wc -c < "$1")
    [ "$png_size" -ge 33 ] && [ "$png_size" -le 4194304 ] || return 1
    png_signature=$(dd if="$1" bs=1 count=8 2>/dev/null | od -An -tx1 | tr -d ' \n\r')
    png_dimensions=$(dd if="$1" bs=1 skip=16 count=8 2>/dev/null | od -An -tx1 | tr -d ' \n\r')
    [ "$png_signature" = 89504e470d0a1a0a ] &&
        [ "$png_dimensions" = 00000430000005a8 ]
}

draw() {
    idle || return 2
    draw_count=$(cat "$RUNTIME/draw-count" 2>/dev/null)
    case "$draw_count" in ''|*[!0-9]*) draw_count=0 ;; esac
    if [ "$((draw_count % ${FULL_REFRESH_EVERY:-6}))" -eq 0 ]; then
        "$FBINK" -f -w --image "file=$1" > "$RUNTIME/render.log" 2>&1
    else
        "$FBINK" -w --image "file=$1" > "$RUNTIME/render.log" 2>&1
    fi
    draw_rc=$?
    if [ "$draw_rc" -ne 0 ]; then
        log "FBINK_FAILED rc=$draw_rc; trying eips"
        idle || return 2
        eips -f -g "$1" >> "$RUNTIME/render.log" 2>&1
        draw_rc=$?
    fi
    [ "$draw_rc" -ne 0 ] || echo "$((draw_count + 1))" > "$RUNTIME/draw-count"
    return "$draw_rc"
}

offline_message() {
    idle || return 0
    if valid_png "$CACHE"; then
        draw "$CACHE" || return 1
        idle || return 0
        "$FBINK" -S 2 -y -2 -m -p 'BRAK POLACZENIA - ostatnie pobrane dane' \
            >> "$RUNTIME/render.log" 2>&1
    else
        "$FBINK" -c -f -m -M -S 2 'TABLICA DOMU
Brak polaczenia z Home Assistant.
Ponowna proba w nastepnym cyklu.
Przycisk zasilania przywraca Kindle.' > "$RUNTIME/render.log" 2>&1
    fi
}

# Clock is forced to Polish civil time; Kindle's own zone is not trusted.
# date -d and TZ support must be verified by the installer.
quiet_now() {
    case "$(date +%H)" in 22|23|00|01|02|03|04|05) return 0 ;; *) return 1 ;; esac
}
morning_epoch() {
    morning_now=$1
    morning_day=$(date -d "@$morning_now" +%F) || return 1
    morning_target=$(date -d "$morning_day 06:00:00" +%s) || return 1
    if [ "$morning_target" -le "$morning_now" ]; then
        morning_day=$(date -d "@$((morning_now + 86400))" +%F) || return 1
        morning_target=$(date -d "$morning_day 06:00:00" +%s) || return 1
    fi
    echo "$morning_target"
}
next_update_epoch() {
    next_candidate=$(($1 + INTERVAL_SECONDS))
    case "$(date -d "@$next_candidate" +%H)" in
        22|23|00|01|02|03|04|05) morning_epoch "$next_candidate" ;;
        *) echo "$next_candidate" ;;
    esac
}
