#!/bin/sh
# Name: Tablica domu - zapisz raport
# Author: Dom
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077
REPORT=/mnt/us/documents/Tablica-domu-automat-raport.txt
{
    echo 'KINDLE DOM AUTOMATIC REFRESH REPORT'
    date
    date -u
    echo 'RUNTIME_VERSION'
    grep 'client=' /tmp/kindle-dom/update.sh
    sha256sum /tmp/kindle-dom/update.sh
    initctl status kindle-dom
    echo 'CLOCK_AND_CONFIG'
    date '+%s %F %T %z'
    TZ='CET-1CEST,M3.5.0,M10.5.0/3' date '+%s %F %T %z'
    sed '/^IMAGE_URI=/d' /tmp/kindle-dom/config.sh
    echo 'BATTERY_AND_LIGHT'
    lipc-get-prop com.lab126.powerd battLevel
    lipc-get-prop com.lab126.powerd flIntensity
    cat /sys/class/power_supply/*/uevent 2>/dev/null
    echo 'PROCESSES'
    ps
    echo 'POWER'
    lipc-get-prop com.lab126.powerd status
    echo 'WIFI'
    lipc-get-prop com.lab126.cmd wirelessEnable
    lipc-get-prop com.lab126.wifid enable
    lipc-get-prop com.lab126.wifid cmState
    echo 'NETWORK_INTERFACE'
    ifconfig wlan0
    route -n
    echo 'USERSTORE'
    lipc-get-prop com.lab126.volumd userstoreIsAvailable
    echo 'AUTOSTART'
    cat /etc/upstart/kindle-dom.conf
    echo 'RUNTIME_CACHE_AND_SCHEDULER'
    grep 'SCHEDULER_START' /tmp/kindle-dom/scheduler.sh
    sha256sum /tmp/kindle-dom/scheduler.sh /tmp/kindle-dom/common.sh
    ls -l /tmp/kindle-dom/last-good.png /tmp/kindle-dom/restore-needed 2>/dev/null
    cat /tmp/kindle-dom/draw-count 2>/dev/null
    echo 'LAST_SUCCESS' 
    cat /tmp/kindle-dom/last-success.txt
    echo 'CLIENT_LOG'
    tail -n 250 /tmp/kindle-dom/client.log
    echo 'LAST_NETWORK'
    tail -n 100 /tmp/kindle-dom/network.log
    echo 'LAST_RENDER'
    tail -n 35 /tmp/kindle-dom/render.log
    echo 'ROOT_MOUNT'
    mount | head -n 6
} > "$REPORT" 2>&1
/mnt/us/libkh/bin/fbink -c -f -m -M -S 2 'RAPORT ZAPISANY
Teraz podlacz kabel USB.
Raport jest w folderze documents.' >> "$REPORT" 2>&1
sync
sleep 5
