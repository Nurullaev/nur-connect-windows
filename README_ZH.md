<p align="center"><img src="docs/assets/banner.svg" alt="Nur Connect · Windows · macOS · Android" width="100%"></p>

<p align="center"><a href="README.md">Русский</a> · <a href="README_EN.md">English</a> · <a href="https://nurconnect.app">官网</a> · <a href="docs/windows/roadmap.md">项目路线图（俄语）</a></p>

# Nur Connect 适用于 Windows、macOS 和 Android

添加 Mihomo 订阅，选择服务器，即可一键连接。Android 版名为 **Nur Connect M**。基于 [FlClashX](https://github.com/pluralplay/FlClashX)、[FlClash](https://github.com/chen08209/FlClash) 和 [Mihomo](https://github.com/MetaCubeX/mihomo) 的独立客户端。

## 下载

**1.0.16 正式版**（2026 年 12 月 26 日），适用于 Windows 和 Android · 源代码版本 [`1.0.16+29`](https://github.com/Nurullaev/nur-connect-windows/blob/0268931d6ddcab638c8c400c9f3eac37e878b19a/pubspec.yaml)。
macOS 目前仍为 1.0.15 版，1.0.16 版文件将稍后提供。

| 平台 | 系统要求 | 文件 |
| --- | --- | --- |
| Windows | 10 和 11 · x64 | [EXE 安装程序](https://github.com/Nurullaev/nur-connect-windows/releases/download/v1.0.16/NurConnect-windows-amd64-setup.exe) · [ZIP 便携版](https://github.com/Nurullaev/nur-connect-windows/releases/download/v1.0.16/NurConnect-windows-amd64.zip) |
| macOS | 13 及以上 · Intel 和 Apple Silicon | [通用版 DMG](https://github.com/Nurullaev/nur-connect-windows/releases/download/v1.0.15/NurConnect-macos-universal.dmg) |
| Android · Nur Connect M | 7 及以上 · ARM64 | [APK](https://github.com/Nurullaev/nur-connect-windows/releases/download/v1.0.16/NurConnect-M-android-arm64-v8a.apk) |

[1.0.16 更新说明和 SHA-256 校验值](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.16) · [最新版本](https://github.com/Nurullaev/nur-connect-windows/releases/latest)

- **Windows** 安装程序尚未签名，可能会出现 SmartScreen 提示。
- **macOS** 1.0.15 版尚未使用 Developer ID 签名，也未通过 Apple 公证。请参阅[首次启动说明（俄语）](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.15)。
- **Android** 安装 APK 时，系统可能会要求允许从当前来源安装应用。

自 1.0.12 版起，“仅代理”表示只有配置了本地代理的应用才会通过它连接。Windows 版可适应显示缩放，并在断开连接后恢复之前的系统代理设置。

### 1.0.16 版更新

- **Windows 和 Android**：更新检查的技术性维护。请安装此版本，以便继续接收更新。

### 1.0.15 版更新

- **所有平台**：提高了检查和下载更新的可靠性，并改进了 GitHub 暂时无法访问时的处理。

### 1.0.13 和 1.0.14 版更新

- **Windows 和 macOS**：核心启动后未能与应用建立连接时，应用会在 2 秒后自动重试启动一次；若仍失败，下次执行“连接”操作时可恢复核心。在首页或首次启动的使用条款页面按 Escape 键，不再退出应用。
- **macOS**：菜单栏提供“路由模式”和“服务器”菜单；服务器选择与首页同步，自动选择项排在前面，延迟以毫秒显示。直连模式下，服务器选择和延迟测试不可用。
- **Android**：通过 GitHub 检查更新时，不再将缺少适合当前设备 APK 的版本作为可用更新。服务商更新清单机制保持不变。

已发布版本、已确认的设备测试及待验证项目请参阅[项目路线图](docs/windows/roadmap.md)和[更新历史](docs/windows/history.md)（俄语）。

<p align="center">
  <img src="docs/assets/screenshots/home-wide-en.png" alt="Nur Connect 首页（已连接）" width="100%">
</p>
<p align="center">
  <img src="docs/assets/screenshots/home-narrow-en.png" alt="窄窗口中的首页" width="45%">
  &nbsp;
  <img src="docs/assets/screenshots/servers-en.png" alt="服务器页面" width="45%">
</p>

<sub>截图使用演示订阅。</sub>

## Windows 版功能

- **一键连接**：未连接时为虚线圆环，连接中为流动的金色弧线，连接后圆环点亮并显示时长与速度。
- **VPN 或代理**：按钮下方可切换 VPN (TUN) / 代理，默认 VPN。
- **订阅一目了然**：剩余天数、剩余流量、刷新，以及置顶的服务商公告；到期前 3 天及到期后显示“订阅即将到期”和续订按钮。
- **服务器**：首页显示完整列表，含国旗、延迟、面板提供的描述、搜索与排序，所选服务器以金色标记。
- **服务商链接**：按“网站 → 机器人 → 订阅 → 客服”的顺序，直接来自订阅响应头；也支持 Happ 的品牌名称、推广、续订链接、备用域名，以及隐藏设置和订阅链接。
- **分应用代理**：仅让所选程序走 VPN，或除所选程序外全部走 VPN。
- **种子和本地服务不走 VPN**：种子客户端和订阅列表中的网站（银行、政务服务、电商）直接连接；两项默认开启，可以关闭。
- **托盘**：图标显示连接状态；关闭窗口时可以最小化到托盘。
- **清晰的拒绝提示**：“订阅已结束”并提供续订按钮；设备数量上限对话框显示服务商说明和客服入口。
- **订阅导入**：清晰的错误提示，重试时保留已输入的链接。
- **更新**：有新版本时提示“更新 / 稍后”。
- **老显卡**：也能在 DirectX 10 级别的显卡上运行，例如 GeForce 9800 GT。
- **日志协助排查**：在“日志与诊断”中开启日志捕获，重现问题后点击“分享日志”，压缩包会在资源管理器中打开。
- **独立安装**：独立的进程、服务、数据目录和导入协议，可与 FlClashX 并存。
- 已翻译为俄语、英语、西班牙语、法语、日语、韩语和中文。

如果仍在使用 **Nur Connect Pre**，请另行安装最新的 Windows 版并重新添加订阅。确认连接正常后即可卸载预览版。

## 构建 Windows 版

在 Windows 上安装 Flutter、Go、Rust MSVC（本机 API 使用 `1.99.0`）、Visual Studio C++/CMake/Windows SDK/ATL 和 Inno Setup 6 后：

```powershell
flutter pub get
flutter analyze
flutter test
dart setup.dart windows --env stable --arch amd64
```

`--env pre` 会构建独立的预览版“Nur Connect Pre”。

构建产物位于 `dist/`。仅生成便携压缩包可添加 `--targets zip`。

采用 [GNU GPL v3](LICENSE) 许可证，保留原作者及第三方许可信息，详情见 [NOTICE](NOTICE.md)。基础版本：FlClashX `a9bbb66f6aec3e47359819c93976148a1d270e23`、Mihomo `v1.19.35`。本项目并非上游官方发行版。
