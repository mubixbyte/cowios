[← CowiOS](README.md) · **English** · [Русский](ROADMAP.ru.md)

# Pixel 5 test notes and roadmap

These observations come from one Google Pixel 5 (`redfin`) in December 2026. Our test phone runs development builds. The [public branch](README.md) contains the iOS 16 work.

## Switching systems

On iOS 17.7, **Settings → Port Modification** shows the running version and offers to switch to iOS 16. The phone restarts and keeps each system’s apps and settings. Holding **Volume Up** during startup opens the version menu.

<p align="center">
  <img src="docs/cowios/switch.png" width="420" alt="Port Modification on the test phone. iOS 17.7 is running and Switch to iOS 16 is available.">
</p>

## What we tested on iOS 17.7

| Test | Observation |
| --- | --- |
| Switch to iOS 16.7.16 from Settings, Dec 24 | One switch took about **50 seconds** from the tap. Boot times can vary. |
| Lock the phone, open an app, scroll and return home, Dec 24 | **Seven cycles** on a test build produced no new crash reports. |
| Set the largest standard text size and switch between light and dark mode, Dec 27 | The labels and controls in Display & Brightness still fit. Settings and the Home Screen stayed responsive. |

There are still visible pauses when opening an app and immediately swiping home. Rapid changes of direction can also make Home Screen pages stutter. We’re testing whether the wallpaper and device temperature change how often this happens.

## What comes next

1. **iOS 16 and 17.** Repeat the same gestures after a cold boot and after the phone warms up. Measure time to the first visible response, missed frames and battery drain while unplugged. Check idle drain separately with the screen off.
2. **iOS 18.7.** We reached the lock screen, Home Screen and Settings in a temporary boot. Scrolling in Settings still falls behind the Home Screen. The next goal is a steady **60 FPS** through both, then **90 FPS** if the phone can sustain it without excessive heat.
3. **Hardware.** Check Bluetooth pairing, two-way audio on a cellular call, fingerprint recognition, GPS and NFC. Until we verify each feature on this phone, we’ll leave it off the working list.

A 90 Hz display can show the same frame more than once. For 60 FPS, each new frame has about 16.7 ms. At 90 FPS it has 11.1 ms. We want to count late frames over repeated runs, including the first run, so a short smooth stretch can’t hide the pauses.

## In development

A Windows installer is in development. There’s no public download yet.

If you’ve tested a build, [tell us on the forum](https://forum.cowios.dev/) which version you used, what you did and what happened. Leave out serial numbers, account details, network names and raw logs.
