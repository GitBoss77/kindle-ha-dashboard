#!/bin/sh
# Kindle Dom v1.4-eco - Paperwhite 4, firmware 5.18.1.1.1.
IMAGE_URI='http://homeassistant.local:8123/api/eink_dashboard/YOUR_ENTRY_ID/image.png'
INTERVAL_SECONDS=1800
FULL_REFRESH_EVERY=6
TZ='CET-1CEST,M3.5.0,M10.5.0/3'
export TZ
RUNTIME=/tmp/kindle-dom
FBINK="$RUNTIME/fbink"
LOGFILE="$RUNTIME/client.log"
CACHE="$RUNTIME/last-good.png"
