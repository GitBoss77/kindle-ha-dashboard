#!/bin/bash
set -eu
cd "$(dirname "$0")"
. ../kindle-dom/config.sh
. ../kindle-dom/common.sh
actual=$(next_update_epoch 1792783740); test "$actual" = 1792785540 || { echo "FAIL next 2026-10-23T21:29:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-23T21:29:00+02:00'
actual=$(next_update_epoch 1792783800); test "$actual" = 1792814400 || { echo "FAIL next 2026-10-23T21:30:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-23T21:30:00+02:00'
actual=$(next_update_epoch 1792785300); test "$actual" = 1792814400 || { echo "FAIL next 2026-10-23T21:55:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-23T21:55:00+02:00'
actual=$(next_update_epoch 1792785600); test "$actual" = 1792814400 || { echo "FAIL next 2026-10-23T22:00:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-23T22:00:00+02:00'
actual=$(next_update_epoch 1792792500); test "$actual" = 1792814400 || { echo "FAIL next 2026-10-23T23:55:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-23T23:55:00+02:00'
actual=$(next_update_epoch 1792793400); test "$actual" = 1792814400 || { echo "FAIL next 2026-10-24T00:10:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-24T00:10:00+02:00'
actual=$(next_update_epoch 1792810800); test "$actual" = 1792814400 || { echo "FAIL next 2026-10-24T05:00:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-24T05:00:00+02:00'
actual=$(next_update_epoch 1792814400); test "$actual" = 1792816200 || { echo "FAIL next 2026-10-24T06:00:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-24T06:00:00+02:00'
actual=$(next_update_epoch 1792836000); test "$actual" = 1792837800 || { echo "FAIL next 2026-10-24T12:00:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-24T12:00:00+02:00'
actual=$(next_update_epoch 1792872000); test "$actual" = 1792904400 || { echo "FAIL next 2026-10-24T22:00:00+02:00 $actual"; exit 1; }
echo 'PASS next 2026-10-24T22:00:00+02:00'
actual=$(next_update_epoch 1806181200); test "$actual" = 1806206400 || { echo "FAIL next 2027-03-27T22:00:00+01:00 $actual"; exit 1; }
echo 'PASS next 2027-03-27T22:00:00+01:00'
test "$(morning_epoch 1792872000)" = 1792904400
echo 'PASS morning 2026-10-24T22:00:00+02:00'
test "$(morning_epoch 1806181200)" = 1806206400
echo 'PASS morning 2027-03-27T22:00:00+01:00'
test "$(morning_epoch 1792727999)" = 1792728000
echo 'PASS morning 2026-10-23T05:59:59+02:00'

for hour in 00 01 02 03 04 05 06 12 21 22 23; do
    date() { if [ "$1" = +%H ]; then echo "$hour"; else command date "$@"; fi; }
    case "$hour" in 22|23|00|01|02|03|04|05) quiet_now ;; *) ! quiet_now ;; esac
    unset -f date
    echo "PASS quiet-hour $hour"
done
# Verify periodic flash without screen clear, using the actual draw function.
RUNTIME="./qa-render"
mkdir -p "$RUNTIME"
LOGFILE="$RUNTIME/client.log"
rm -f "$RUNTIME/draw-count" "$RUNTIME/draws"
cat > "$RUNTIME/fbink-mock" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$RUNTIME/draws"
EOF
chmod +x "$RUNTIME/fbink-mock"
echo 0 > "$RUNTIME/draw-count"
export RUNTIME
FBINK="$RUNTIME/fbink-mock"
idle() { return 0; }
for n in 1 2 3 4 5 6 7; do draw sample.png; done
test "$(grep -c -- '-f -w --image' "$RUNTIME/draws")" = 2
test "$(wc -l < "$RUNTIME/draws")" = 7
! grep -q -- '-c' "$RUNTIME/draws"
echo 'PASS 7 draws: first and seventh flash; no explicit clear'
echo 'PASS all schedule/render tests'
