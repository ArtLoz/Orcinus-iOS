# Orcinus для iOS

**Ядро OrcaSlicer на iPhone и iPad.** Нарезка 3D-моделей в G-code на самом
устройстве: без компьютера и без облака.

iOS-версия [Orcinus](https://github.com/ArtLoz/-Orcinus). Как и Android-версия,
она не переписывает слайсер, а собирает **настоящий `libslic3r` из OrcaSlicer**
и его зависимости из неизменённых исходников Orca: обновить Orca — значит
передвинуть submodule и пересобрать, а не переносить код руками. C++-фасад над
ядром у обеих версий общий: iOS берёт его из Android-версии без изменений.

## Состояние

- [x] Ядро OrcaSlicer 2.5.3 и 18 его зависимостей собираются под iOS
      (симулятор и устройство, arm64, iOS 18+) из исходников и рецептов Orca
- [x] Тесты Orca проходят в симуляторе iOS: `fff_print_tests` — 675 сценариев
      (646 336 проверок), `libslic3r_tests` — 1 390 сценариев (106 337 проверок)
- [x] Фасад ядра Android-версии (`orca_engine_adapter`, копия в `upstream/android`)
      собирается под iOS без изменений; его интеграционные тесты проходят в
      симуляторе: 155 сценариев (5 510 проверок), кроме трёх, которым нужен
      системный шрифт Android
- [x] Ядро упаковано в `OrcaEngine.xcframework`, мост Swift ↔ фасад работает:
      в симуляторе первый запуск ставит принтер Orca по умолчанию и режет
      встроенный кубик 20 мм с прогрессом и отменой (тесты Swift и временный
      экран проверки в приложении); приложение собирается и для iPhone
- [x] Функции Android-версии 0.1.5 перенесены на SwiftUI для iPhone и iPad
      ([рабочий план](docs/work-plan.md)), проверены в симуляторах iPhone и iPad
- [x] Проверено на настоящем iPad (10-го поколения, iPadOS 27)
- [ ] Проверка на настоящем iPhone и печать, отправленная с iPhone или iPad
- [ ] TestFlight и App Store: [карточка](docs/app-store/README.md), [выпуск](docs/release.md)

[Политика конфиденциальности](docs/privacy-policy.md) · [Ошибки и предложения](https://github.com/ArtLoz/Orcinus-iOS/issues)

## Устройство репозитория

| Путь | Что там |
| --- | --- |
| [`upstream/`](upstream) | Закреплённый submodule OrcaSlicer (`orca.lock.json`) и общий с Android-версией код (`android/`, `android.lock.json`): фасад ядра, его тесты, формат toolpaths |
| [`engine/`](engine) | Сборка ядра, зависимостей и `OrcaEngine.framework` под iOS, см. [`engine/README.md`](engine/README.md) |
| [`core/`](core), [`slicing/`](slicing) | Swift-пакеты с модулями Android-версии: `core/model` — `CoreModel`; `slicing/api` — `SlicingAPI`; `slicing/native` — `NativeBridge` (единственный модуль с C++) и `SlicingNative` |
| [`app/`](app), [`project.yml`](project.yml) | Приложение; проект Xcode генерирует XcodeGen |
| [`scripts/`](scripts) | Сборка, тесты в симуляторе, проверка и обновление Orca и общего с Android кода |
| [`docs/`](docs) | [Рабочий план](docs/work-plan.md) со статус-таблицей переноса, [архитектура](docs/architecture.md), журнал переноса `port-ledger.json` |

## Сборка

Нужны Mac на Apple silicon, Xcode 26 и родные arm64-инструменты из Homebrew
в `/opt/homebrew`:

```sh
brew install cmake ninja git autoconf automake libtool texinfo

git clone --recurse-submodules https://github.com/ArtLoz/Orcinus-iOS.git

# Зависимости, ядро и фасад под симулятор, тесты Orca и фасада в симуляторе
scripts/engine.sh --stage all --platform simulator --target libslic3r_tests,fff_print_tests,orca_engine_adapter_tests
scripts/engine-test.sh fff_print_tests
scripts/engine-test.sh libslic3r_tests
scripts/engine-test.sh orca_engine_adapter_tests
```

Приложение:

```sh
brew install xcodegen

# Ядро обеих платформ в slicing/Frameworks/OrcaEngine.xcframework
# (нужны зависимости и для устройства: scripts/engine.sh --stage deps --platform device)
scripts/package-engine.sh

# Тесты Swift-моста в симуляторе
(cd slicing && xcodebuild test -scheme slicing-Package -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.1')

# Проект Xcode, затем сборка в Xcode или так
xcodegen generate
xcodebuild -project Orcinus.xcodeproj -scheme Orcinus -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.1' build
```

Общий с Android-версией код обновляется скриптом `scripts/update-android.sh`,
подробнее — в [`engine/README.md`](engine/README.md#общий-с-android-код).

## Лицензия

Orcinus — свободная программа под [GNU Affero General Public License v3.0](LICENSE),
лицензией OrcaSlicer, чьё ядро она включает. Встроенные библиотеки сохраняют
свои лицензии.

Orcinus опирается на [OrcaSlicer](https://github.com/OrcaSlicer/OrcaSlicer) от
SoftFever и участников, который основан на Bambu Studio, PrusaSlicer и Slic3r.
Orcinus — независимый проект, не связанный с разработчиками OrcaSlicer,
Bambu Studio и PrusaSlicer.
