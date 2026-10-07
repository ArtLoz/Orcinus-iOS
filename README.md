# Orcinus для iOS

**Ядро OrcaSlicer на iPhone и iPad.** Нарезка 3D-моделей в G-code на самом
устройстве: без компьютера и без облака.

iOS-версия [Orcinus](https://github.com/ArtLoz/-Orcinus). Как и Android-версия,
она не переписывает слайсер, а собирает **настоящий `libslic3r` из OrcaSlicer**
и его зависимости из неизменённых исходников Orca: обновить Orca — значит
передвинуть submodule и пересобрать, а не переносить код руками. C++-фасад над
ядром у обеих версий общий: iOS берёт его из Android-версии без изменений.

## Состояние

- [x] Ядро OrcaSlicer 2.4.2 и 18 его зависимостей собираются под iOS
      (симулятор и устройство, arm64, iOS 18+) из исходников и рецептов Orca
- [x] Тесты Orca проходят в симуляторе iOS: `fff_print_tests` — 37 сценариев
      (565 проверок), `libslic3r_tests` — 114 сценариев (48 537 проверок),
      как у Android-версии на Pixel 8 Pro
- [x] Фасад ядра Android-версии (`orca_engine_adapter`, копия в `upstream/android`)
      собирается под iOS без изменений; его интеграционные тесты проходят в
      симуляторе: 151 сценарий (5 176 проверок), кроме трёх, которым нужен
      системный шрифт Android
- [ ] Связка фасада со Swift
- [ ] Приложение на SwiftUI для iPhone и iPad

## Устройство репозитория

| Путь | Что там |
| --- | --- |
| [`upstream/`](upstream) | Закреплённый submodule OrcaSlicer (`orca.lock.json`) и общий с Android-версией код (`android/`, `android.lock.json`): фасад ядра, его тесты, формат toolpaths |
| [`engine/`](engine) | Сборка ядра и зависимостей под iOS, см. [`engine/README.md`](engine/README.md) |
| [`scripts/`](scripts) | Сборка, тесты в симуляторе, проверка и обновление Orca и общего с Android кода |
| [`docs/`](docs) | [Архитектура](docs/architecture.md): модули, соответствие Android-версии, отличия iOS |

## Сборка

Нужны Mac на Apple silicon, Xcode 26 и родные arm64-инструменты из Homebrew
в `/opt/homebrew`:

```sh
brew install cmake ninja git autoconf automake libtool texinfo

git clone --recurse-submodules <адрес репозитория>

# Зависимости, ядро и фасад под симулятор, тесты Orca и фасада в симуляторе
scripts/engine.sh --stage all --platform simulator --target libslic3r_tests,fff_print_tests,orca_engine_adapter_tests
scripts/engine-test.sh fff_print_tests
scripts/engine-test.sh libslic3r_tests '~*coFloatsOrPercents*'
scripts/engine-test.sh orca_engine_adapter_tests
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
