# Kindle as a Home Assistant dashboard

Scripts that turn a jailbroken Kindle into a low-power wall dashboard. The Kindle wakes up, downloads one PNG from Home Assistant, draws it and goes back to sleep.

![Example layout with made-up data](layout/preview.png)

- Updates every 30 minutes from 06:00 to 22:00. No downloads at night.
- Keeps the last good picture when Wi-Fi or Home Assistant is down, and says so on the screen.
- The power button brings back the normal Kindle.
- Can report the battery level to Home Assistant.

**Tested on one device only:** Kindle Paperwhite 4, firmware 5.18.1.1.1. Other models may need a different image size and may not work at all. On-screen messages are in Polish.

> **Warning.** The installer adds a service to the Kindle system partition as root. Use it at your own risk. This repository does not explain how to jailbreak a Kindle.

## You need

- a jailbroken Kindle that runs `.sh` files from the library, with FBInk at `/mnt/us/libkh/bin/fbink`;
- Home Assistant with [hass-eink-dashboard](https://github.com/cryptomilk/hass-eink-dashboard), which draws the picture (1072 × 1448 px, greyscale).

## Install

1. In `kindle-dom/config.sh` set `IMAGE_URI` to the image address of your dashboard. The address works like a password: do not publish it.
2. Connect the Kindle by USB. Copy the `kindle-dom` folder to the main folder of the Kindle, and the files from `documents` to its `documents` folder.
3. Eject the Kindle, unplug the cable and open **Tablica domu - wlacz automat** in the library.
4. When the message disappears, press the power button briefly.

To turn it off, open **Tablica domu - wylacz automat**.

The clock is set to Polish time, and the installer checks this. For another time zone change `TZ` in `config.sh` and the two time zone checks in `Tablica-domu-auto.sh`.

**Do not publish the file made by "zapisz raport".** It contains network details of your home.

## Layout

[layout/widgets.example.json](layout/widgets.example.json) is an example layout with made-up entity names. Replace them with your own.

## Tests

Run in Bash; they simulate the Kindle and need no device:

```
cd tests && bash test-eco.sh && bash test-restore-events.sh && bash test-network.sh
```

## Credits

The power and wake-up handling is adapted from [kndl-online-screensaver](https://codeberg.org/cryptomilk/kndl-online-screensaver/) by Andreas Schneider (MIT). The code was written with the help of AI tools. MIT licence, see [LICENSE](LICENSE).
