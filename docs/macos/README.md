# Nur Connect для macOS

[План развития](../windows/roadmap.md#macos) · [Скачать DMG](https://nurconnect.app/#download) · [Как открыть на macOS 15](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.12)

В [выпуске 1.0.12](https://github.com/Nurullaev/nur-connect-windows/releases/tag/v1.0.12)
доступен один Universal 2 DMG для Intel и Apple Silicon. Требуется **macOS 13 Ventura
или новее**. Рядом с DMG опубликована контрольная сумма SHA-256.

Версия 1.0.12 имеет локальную подпись ad hoc. Подпись Developer ID и нотарификация
Apple ещё в планах. Перед установкой сверьте контрольную сумму с файлом из выпуска.

| Назначение | Stable | Pre |
|---|---|---|
| Приложение | Nur Connect.app | Nur Connect Pre.app |
| Bundle ID / настройки | org.nurconnect.macos | org.nurconnect.macos.pre |
| Схема импорта | nurconnect-mac | nurconnect-mac-pre |
| Данные | ~/Library/Application Support/org.nurconnect.macos | ~/Library/Application Support/org.nurconnect.macos.pre |
| Привилегированное ядро | /Library/Application Support/org.nurconnect.macos/NurConnectCore | /Library/Application Support/org.nurconnect.macos.pre/NurConnectCore |

Ядро внутри пакета — `Contents/MacOS/NurConnectCore`. Его копия для TUN
устанавливается с запросом администратора; служба Windows на Mac не используется.
Приложение не требует установки FlClashX и не импортирует его данные автоматически.
Исходные авторы и GPL-3.0 сохранены в сведениях о программе и лицензиях.

Выбор приложения в исключениях читает `CFBundleExecutable` из выбранного `.app`.
Автоматические торрент-исключения используют имена процессов macOS, включая
uTorrent Neo, qBittorrent и Transmission. Правила Windows остаются отдельными.

Системный прокси перед включением запоминает исключения каждой сетевой службы и
возвращает их при выключении; если запомнить было нечего (например, после сбоя),
ставится системный список по умолчанию `*.local`, `169.254/16`.

## Сборка

Нужны Xcode с принятыми условиями, Go и Rust, а также Flutter, совпадающий с
Windows-сборкой: commit `5fc346839b5d0eef006ed8404392afb4dfae428d` (3.47.6).
Rust закреплён проектом на 1.99.0; нужны `aarch64-apple-darwin` и
`x86_64-apple-darwin`. Инструменты держите в постоянной папке вне iCloud и вне
`/tmp` (macOS периодически чистит временные каталоги). Сборку и тесты лучше
запускать в отдельных копиях исходников, чтобы не помещать SDK-кэши и гигабайты
промежуточных файлов в iCloud.

```sh
flutter pub get
dart run intl_utils:generate
dart run build_runner build
dart run setup.dart macos --env stable
```

`setup.dart` оставляет продукт Flutter на месте, а для пакета создаёт отдельную
копию с именем канала. Ядро собирается в двух архитектурах и объединяется через
`lipo`. Перед упаковкой каждый Mach-O в приложении проверяется на наличие обеих
архитектур, включая Rust, SQLite и вспомогательную программу автозапуска.
DMG создаёт системный `hdiutil`; глобальные npm-пакеты не требуются.

Результат: `dist/NurConnect-macos-universal.dmg` и `.dmg.sha256`.
Обычная локальная подпись ad-hoc нужна для запуска; она не является Developer ID
и не заменяет нотариализацию Apple: скачанный из интернета DMG с такой подписью
Gatekeeper откроет только через «Системные настройки → Конфиденциальность и
безопасность → Всё равно открыть».

## Обновления

Обновления ищут `NurConnect-macos-universal.dmg` и `.dmg.sha256` в релизах этого
репозитория; пакеты Windows и upstream не подставляются вместо него. Релизы общие
для Windows, macOS и Android. Если в новейшем релизе нет файла своей платформы, проверка
берёт самый новый релиз, где он есть, или не предлагает ничего. Проверка подписи
и идентификатора устанавливаемого обновления сохранена: запущенная копия без
Team ID сверяет bundle id и SHA-256, подписанная — тот же Team ID и
нотариализацию, так что переход с ad-hoc на Developer ID проходит обновлением.

## Проверки и планы

На Intel и Apple Silicon проверили обновление с 1.0.9, сохранение профиля,
TUN и системный прокси. На Intel также проверили чистую установку.
Подробности и следующие проверки собраны в [общем плане](../windows/roadmap.md#macos).

Для выпуска с Developer ID предстоит настроить Hardened Runtime, нотарификацию
и прикрепление билета Apple к пакету. После этого нужно проверить запуск через
Gatekeeper на чистом Mac и обновление с версии 1.0.12.
