![CowiOS • iOS on Google Pixel 5, 3D render](docs/cowios/cover.png)

<p align="center">
  <a href="README.ru.md"><b>Русский</b></a> ·
  <a href="ROADMAP.md">Roadmap</a> · <a href="https://cowios.dev/">Website</a> · <a href="https://forum.cowios.dev/">Forum</a>
</p>

# Two versions of iOS on one Pixel 5

**CowiOS** runs iOS natively on the Google Pixel 5 (`redfin`). On our test phone, we can switch between **iOS 16.7.16** and **iOS 17.7** from Settings. The phone reboots into the other version without a computer and remembers that choice the next time it starts.

<p align="center">
  <img src="docs/cowios/home.jpg" width="49%" alt="Pixel 5 running the iOS 17 Home Screen, with the camera cutout in the top left">
  <img src="docs/cowios/ios-17-7.jpg" width="49%" alt="Settings on the same phone showing iOS Version 17.7 and Model Name Pixel 5">
</p>

*Two frames from our Pixel 5. The banner above is a 3D render.*

## What you can get here

| Version | On our Pixel 5 | On GitHub |
| --- | --- | --- |
| **16.7.16** | Boots on its own after setup. | [XNU for iOS 16](xnu/src/) and [CowiOS apps](cowios/apps/) |
| **17.7** | [Switch versions](docs/cowios/switch.png) in Settings. | [Test notes](ROADMAP.md) only |
| **18.7** | Home Screen and Settings in a temporary boot. | No public code or build |

The public `cowios` branch contains the **iOS 16** work. Building it alone will not reproduce our dual-boot setup. We do not distribute iOS, SDKs, device firmware or ready-to-flash images.

> [!WARNING]
> Installation erases Android user data. Several iOS security protections are disabled. Use a spare Pixel 5 and keep personal accounts and data off it.

## What works on iOS 16 and 17

- **Display and touch.** The screen runs at 90 Hz with accelerated graphics through HakiosMetal. Fast gestures and App Library still drop frames.
- **Camera and audio.** We took photos, recorded video and tested sound, haptics and the flashlight.
- **Wireless.** Wi-Fi works. Bluetooth can find devices. We still need to verify pairing and two-way cellular calls.

Our [test notes](ROADMAP.md) cover switching systems and how we plan to measure battery drain and animation smoothness.

## Explore the code

CowiOS builds on [DenialOfGravity’s ios-redfin](https://github.com/DenialOfGravity/ios-redfin). Its XNU kernel and drivers bring iOS to the Pixel’s Snapdragon 765G. Our additions include [Moof](cowios/apps/moof/), a [flashlight app](cowios/apps/torch/) and [status bar changes](cowios/apps/statusbar/).

For the original iOS 16 build notes and required inputs, see [ios-redfin documentation](UPSTREAM.md). The [MIT license](LICENSE) covers the main project. XNU changes use APSL 2.0. See [credits and licenses](CREDITS.md) for the other components.

[Discuss CowiOS](https://forum.cowios.dev/) · [Support the project](https://boosty.to/cowios)
