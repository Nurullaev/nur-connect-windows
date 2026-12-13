<p align="center"><img src="docs/assets/banner.svg" alt="Nur Connect · Windows · macOS · Android" width="100%"></p>

<p align="center">
  <a href="https://nurconnect.app">Сайт</a> ·
  <a href="https://github.com/Nurullaev/nur-connect-windows/releases">Выпуски</a> ·
  <a href="docs/windows/roadmap.md">План развития</a> ·
  <a href="README_EN.md">English</a> ·
  <a href="README_ZH.md">简体中文</a>
</p>

# Nur Connect для Windows, macOS и Android

Добавьте подписку, выберите сервер и подключитесь одной кнопкой. На Android приложение называется **Nur Connect M**.
Самостоятельный проект на базе [FlClashX](https://github.com/pluralplay/FlClashX),
[FlClash](https://github.com/chen08209/FlClash) и ядра [Mihomo](https://github.com/MetaCubeX/mihomo).

## Скачать

| Платформа | Требования | Файл |
| --- | --- | --- |
| Windows | 10 и 11 · x64 | [Установщик EXE](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-windows-amd64-setup.exe) · [Переносимая версия ZIP](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-windows-amd64.zip) |
| macOS | 13 и новее · Intel и Apple Silicon | [Универсальный DMG](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-macos-universal.dmg) |
| Android · Nur Connect M | 7 и новее · ARM64 | [APK](https://github.com/Nurullaev/nur-connect-windows/releases/latest/download/NurConnect-M-android-arm64-v8a.apk) |

[Последний выпуск и SHA-256](https://github.com/Nurullaev/nur-connect-windows/releases/latest) · [Что нового в 1.0.12](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.12)

- **Windows.** Установщик пока без цифровой подписи. Возможно предупреждение SmartScreen.
- **macOS.** Версия 1.0.12 без подписи Developer ID и нотарификации Apple. См. [инструкцию для первого запуска](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.12).
- **Android.** При установке APK система может запросить разрешение на установку из выбранного источника.

Для подключения нужна ссылка на подписку с поддержкой Mihomo. В 1.0.12 статус «Работает только прокси» означает, что через локальный прокси идут только программы, настроенные на него. В Windows приложение учитывает масштаб экрана и возвращает прежние настройки системного прокси после отключения.

<p align="center">
  <img src="docs/assets/screenshots/home-wide-ru.png" alt="Главный экран Nur Connect: подключено" width="100%">
</p>
<p align="center">
  <img src="docs/assets/screenshots/home-narrow-ru.png" alt="Главный экран в узком окне" width="45%">
  &nbsp;
  <img src="docs/assets/screenshots/servers-ru.png" alt="Страница серверов" width="45%">
</p>

<sub>Скриншоты сделаны на демонстрационной подписке.</sub>

## Возможности Windows-версии

- **Одна кнопка.** Большая кнопка питания: пунктирное кольцо — отключено, бегущая
  золотая дуга — подключение, светящееся кольцо с таймером и скоростью — подключено.
- **VPN или прокси.** Переключатель VPN (TUN) / Прокси под кнопкой; по умолчанию VPN.
- **Подписка на виду.** Срок, остаток трафика, обновление и объявление провайдера сверху;
  за 3 дня до конца и после него — «Подписка истекает…» с кнопкой «Продлить».
- **Ссылки провайдера.** «Сайт → Бот → Подписка → Поддержка» из заголовков подписки;
  понимает и ключи Happ: название бренда, промо, ссылку продления, запасной домен,
  скрытие настроек и ссылки подписки.
- **Понятные отказы.** «Подписка закончилась» с кнопкой «Продлить» и окно лимита
  устройств с пояснением провайдера и поддержкой.
- **Серверы.** Весь список на главной: флаги, задержка, описания из панели, поиск и
  сортировка; выбранный сервер отмечен золотом.
- **Раздельное туннелирование.** Только выбранные программы через VPN или все, кроме
  выбранных.
- **Торренты и местные сервисы мимо VPN.** Торрент-клиенты и сайты из списка подписки
  (банки, госуслуги, маркетплейсы) идут напрямую; обе опции включены по умолчанию и
  выключаются в настройках.
- **Трей.** Значок показывает, подключено ли; при закрытии окна приложение может
  сворачиваться в трей.
- **Импорт подписки** по ссылке с понятными ошибками и повтором без потери введённого.
- **Обновления.** Приложение само предлагает новую версию: «Обновить» или «Позже».
- **Старые видеокарты.** Работает и на картах уровня DirectX 10, например GeForce 9800 GT.
- **Логи для поддержки.** В «Логи и диагностика»: включить захват, повторить проблему и
  «Поделиться логами» — архив откроется в Проводнике.
- **Отдельная установка.** Свои процессы, служба, каталоги данных и URI-схемы —
  ставится рядом с FlClashX и не мешает ему.
- Переведено на русский, английский, испанский, французский, японский, корейский и китайский.

Если у вас осталась предварительная версия **Nur Connect Pre**, установите актуальную версию для Windows отдельно и добавьте подписку заново. После проверки подключения старую версию можно удалить.

## Сборка для Windows из исходников

Нужна Windows с Flutter/Dart, Go, Rust MSVC, Visual Studio Build Tools (Desktop
C++, CMake, Windows SDK и ATL), а для установщика — Inno Setup 6.
Закреплённая версия Rust для native API: `1.99.0`.

```powershell
git clone --recurse-submodules https://github.com/Nurullaev/nur-connect-windows.git
cd nur-connect-windows
flutter config --enable-windows-desktop
flutter pub get
flutter analyze
flutter test
dart setup.dart windows --env stable --arch amd64
```

`--env pre` собирает отдельную предварительную копию «Nur Connect Pre».
Для одного переносимого архива добавьте `--targets zip`. Пакеты находятся в
`dist/`. Подробности среды и фактических проверок — в документе первой сборки.
Для собственных подписанных обновлений нужны свои ключи, которые нельзя хранить
в публичном репозитории.

## Документация

| Документ | Содержание |
| --- | --- |
| [План развития](docs/windows/roadmap.md) | Windows, macOS и Android · возможности, проверки и планы |
| [История Windows](docs/windows/history.md) | Изменения по версиям |
| [Nur Connect для macOS](docs/macos/README.md) | Установка, сборка и обновления на Mac |
| [Идентификаторы Windows](docs/windows/identity.md) | EXE, служба, AppData, схемы импорта и User-Agent |
| [Первая сборка](docs/windows/first-build.md) | Проверки, toolchain и ограничения |
| [Обновления](docs/windows/updates.md) | Автопроверка, каналы и выпуск новых версий |
| [NOTICE](NOTICE.md) | Происхождение и наши изменения |

Внутреннее имя Dart-пакета `fl_clash` и совместимые заголовки подписки
`flclashx-*` сохранены. Выпуски для Windows, macOS и Android (Nur Connect M) собираются из этого репозитория.

## Открытый код и авторы

Лицензия — [GNU GPL v3](LICENSE). Исходный код, сведения об авторах и лицензии
компонентов сохранены. Изменения Nur Connect начаты 20 ноября 2026 года.
При распространении изменённых сборок нужно предоставлять соответствующие
исходники и соблюдать условия лицензий.

База: FlClashX `0.5.8+2026111801`, коммит
`a9bbb66f6aec3e47359819c93976148a1d270e23`; Mihomo `v1.19.35`.
Nur Connect не является официальным выпуском FlClashX, FlClash или Mihomo.
