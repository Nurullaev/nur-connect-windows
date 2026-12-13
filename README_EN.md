<p align="center"><img src="docs/assets/banner.svg" alt="Nur Connect · Windows · macOS · Android" width="100%"></p>

<p align="center"><a href="README.md">Русский</a> · <a href="README_ZH.md">简体中文</a> · <a href="https://nurconnect.app">Website</a> · <a href="https://github.com/Nurullaev/nur-connect-windows/releases">Releases</a> · <a href="docs/windows/roadmap.md">Project roadmap (RU)</a></p>

# Nur Connect for Windows, macOS and Android

Add a Mihomo subscription, choose a server and connect in one click. The Android app is called **Nur Connect M**.
An independent client built on [FlClashX](https://github.com/pluralplay/FlClashX), [FlClash](https://github.com/chen08209/FlClash) and [Mihomo](https://github.com/MetaCubeX/mihomo).

## Download

| Platform | Requirements | File |
| --- | --- | --- |
| Windows | 10 and 11 · x64 | [EXE installer](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-windows-amd64-setup.exe) · [Portable ZIP](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-windows-amd64.zip) |
| macOS | 13 or later · Intel and Apple Silicon | [Universal DMG](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-macos-universal.dmg) |
| Android · Nur Connect M | 7 or later · ARM64 | [APK](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-M-android-arm64-v8a.apk) |

[Latest release and SHA-256 checksums](https://github.com/Nurullaev/nur-connect-windows/releases/latest) · [What changed in 1.0.12](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.12)

- **Windows.** The installer is unsigned and may trigger a SmartScreen warning.
- **macOS.** Version 1.0.12 has no Developer ID signature or Apple notarization. See the [first launch instructions in Russian](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.12).
- **Android.** Android may ask you to allow APK installation from the selected source.

In 1.0.12, “Proxy only” means that only apps configured to use the local proxy send traffic through it. On Windows, the app adapts to display scaling and restores your previous system proxy settings when you disconnect.

<p align="center">
  <img src="docs/assets/screenshots/home-wide-en.png" alt="Nur Connect home screen, connected" width="100%">
</p>
<p align="center">
  <img src="docs/assets/screenshots/home-narrow-en.png" alt="Home screen in a narrow window" width="45%">
  &nbsp;
  <img src="docs/assets/screenshots/servers-en.png" alt="Servers page" width="45%">
</p>

<sub>Screenshots use a demo subscription.</sub>

## Windows features

- **One button.** A dashed ring when idle, a running gold arc while connecting, and a lit ring with the time and speed once connected.
- **VPN or proxy.** A VPN (TUN) / Proxy switch under the button; VPN by default.
- **Your plan at a glance.** Days left, remaining traffic, refresh and the provider's announcement on top; three days before the end and after it, "Subscription ends…" with Renew.
- **Servers.** The full list on the home screen with flags, latency, descriptions from the panel, search and sorting; the chosen server is marked in gold.
- **Provider links.** Site → Bot → Subscription → Support straight from the subscription headers; Happ's keys for the brand name, promotion, renewal link, fallback domain and hidden settings or subscription link work too.
- **Split tunnelling.** Only the chosen programs through the VPN, or everything except them.
- **Torrents and local services bypass the VPN.** Torrent clients and the sites on your subscription's list (banks, government services, marketplaces) connect directly; both are on by default and can be turned off.
- **Tray.** The icon shows whether you are connected; closing the window can leave the app in the tray.
- **Clear refusals.** "Subscription has ended" with Renew, and a device-limit dialog with the provider's words and support.
- **Subscription import** with clear errors and a retry that keeps what you typed.
- **Updates.** The app offers each new version with Update / Later; see [updates](docs/windows/updates.md).
- **Older graphics cards.** Runs on DirectX 10 class cards too, such as the GeForce 9800 GT.
- **Logs for support.** In Logs and diagnostics: turn on log capture, repeat the problem and press Share logs; the archive opens in Explorer.
- **Installs on its own.** Separate processes, helper service, data folders and URI schemes, so it sits beside FlClashX.
- Translated into Russian, English, Spanish, French, Japanese, Korean and Chinese.

If you still use **Nur Connect Pre**, install the current Windows release separately and add your subscription again. You can remove the preview after testing the connection.

## Build for Windows

Build on Windows with Flutter, Go, Rust MSVC (`1.99.0` for the native API), Visual Studio C++ tools/CMake/Windows SDK/ATL and Inno Setup 6:

```powershell
flutter pub get
flutter analyze
flutter test
dart setup.dart windows --env stable --arch amd64
```

`--env pre` builds the separate "Nur Connect Pre" preview copy.

Outputs go to `dist/`. Add `--targets zip` for a portable archive only. Provider-signed updates require our own signing keys; the upstream key is no longer trusted.

[GPL v3](LICENSE). Original author credits and third-party licenses are retained; see [NOTICE](NOTICE.md). Source base: FlClashX `a9bbb66f6aec3e47359819c93976148a1d270e23`, Mihomo `v1.19.35`. This is an independent project.
