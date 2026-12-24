<div align="center">

<img src="store/graphics/banner.png" alt="Orcinus — слайсер для 3D-печати на iPhone и iPad" width="100%">

### Полное ядро OrcaSlicer, которое работает прямо на iPhone и iPad.

Готовьте, нарезайте и отправляйте 3D-печать с телефона или планшета.<br>
Без компьютера, без облака и с тем же G-code, что у настольного OrcaSlicer.

[![Лицензия: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)
[![OrcaSlicer 2.5.3](https://img.shields.io/badge/OrcaSlicer-2.5.3-009688)](https://github.com/OrcaSlicer/OrcaSlicer/releases/tag/v2.5.3)
![Версия 0.1.5](https://img.shields.io/badge/version-0.1.5-informational)
![iOS и iPadOS 18+](https://img.shields.io/badge/iOS_%7C_iPadOS-18%2B-000000?logo=apple&logoColor=white)
![arm64](https://img.shields.io/badge/arch-arm64-555)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?logo=swift&logoColor=white)

[English](README.md) · **Русский**

[Скриншоты](#скриншоты) · [Возможности](#возможности) · [Как устроено](#как-устроено) · [Проверка](#сверка-с-настольным-orcaslicer) · [Сборка](#сборка-из-исходников) · [Участие](#участие)

**Нужна версия для Android?** [Orcinus для Android](https://github.com/ArtLoz/-Orcinus)

</div>

---

## О проекте

Orcinus — полноценный слайсер для 3D-печати на iPhone и iPad. Он не
переписывает слайсер заново и не отправляет модели на сервер. Он собирает под
iOS **собственное C++-ядро OrcaSlicer** (`libslic3r`, его 18 зависимостей и
системные профили всех 71 производителя принтеров) и управляет им через
интерфейс, сделанный для пальцев.

Каждое решение при нарезке принимает код OrcaSlicer. Модель, нарезанная в
Orcinus, даёт тот же G-code, что настольный OrcaSlicer 2.5.3 с теми же
профилями, и это проверяет
[автоматическое сравнение](#сверка-с-настольным-orcaslicer).

> [!NOTE]
> **Статус: предварительная версия (0.1.5).** Порядок работы OrcaSlicer 2.5.3
> для FFF-печати перенесён и проверен в симуляторах iPhone и iPad и на
> настоящем iPad. На настоящем iPhone и в реальной печати, отправленной из
> приложения, он ещё не проверен. В App Store приложения пока нет; как собрать
> его самому — [ниже](#сборка-из-исходников).

## Скриншоты

<p align="center">
  <img src="store/screenshots/ru/ipad-1-prepare.png" alt="Подготовка на iPad: боковая панель с принтером, материалом и процессом рядом с 3D-видом" width="49%">
  <img src="store/screenshots/ru/ipad-3-layers.png" alt="Просмотр на iPad: нарезанные слои и легенда типов линий" width="49%">
</p>
<p align="center">
  <img src="store/screenshots/ru/iphone-1-prepare.png" alt="Подготовка на iPhone" width="24%">
  <img src="store/screenshots/ru/iphone-3-layers.png" alt="Нарезанные слои и окно G-code на iPhone" width="24%">
  <img src="store/screenshots/ru/iphone-4-legend.png" alt="Легенда со временем и расходом по типам линий" width="24%">
  <img src="store/screenshots/ru/iphone-5-sidebar.png" alt="Боковая панель с принтером, материалом и процессом" width="24%">
</p>

## Возможности

### Подготовка
- **Рабочее пространство с несколькими столами** и 3D-видом OrcaSlicer:
  реалистичное освещение с тенями и затенением, куб видов, подписи объектов,
  подсветка нависаний и зазоры при печати по очереди.
- **Открывает почти всё:** STL, OBJ, проекты 3MF, STEP, AMF, glTF и GLB, FBX,
  DRC, SVG и архивы ZIP — из «Файлов», из других приложений или
  перетаскиванием. Встроены «удобные» и тестовые модели OrcaSlicer.
- **Цвета из текстур:** текстура модели OBJ (с её файлом MTL и картинками или
  в ZIP), glTF, GLB или FBX превращается в раскраску материалами, с
  просмотром исходника и результата.
- **Смешанные цвета:** новые цвета и градиенты, напечатанные теми материалами,
  что у вас есть, с редактором кривой градиента, разложением цвета и
  автоматическим смешиванием CMYW и RYBW.
- **Инструменты:** перемещение, поворот, масштаб, укладка на грань,
  автоориентация, расстановка и заполнение стола, разрез с соединителями,
  булевы операции, текст и SVG на модели, измерение, уши каймы, вид сборки,
  упрощение и починка сетки, модификаторы точного шва, центр масс, рентген и
  сечение.
- **Рисование:** поддержки, шов, нечёткая поверхность и цвета для
  многоцветной печати.
- **Рельефная текстура:** рельеф, нарисованный на поверхности слоями, у
  каждого слоя своё наложение — от плоского до развёртки, которую можно править
  по островам в UV-редакторе; быстрый просмотр, шахматка и искажения; запекание
  в сетку.
- **Точная настройка объектов:** список с деталями, модификаторами,
  диапазонами высот и копиями; свои настройки у объекта и стола; переменная
  высота слоя; таблица параметров OrcaSlicer с главными настройками всех
  объектов сразу.

### Нарезка и просмотр
- **Нарезка в фоне:** в iOS и iPadOS 26 и новее нарезка продолжается, когда вы
  вышли из приложения, а система показывает её ход и кнопку отмены. В более
  ранних версиях на это есть около 30 секунд.
- **Просмотр G-code** на собственном `libvgcode` из OrcaSlicer: ползунки слоёв
  и перемещений, 16 видов легенды (тип линии, скорость, расход, время слоя,
  температура, pressure advance и другие), окно G-code и положение сопла.
- **Понятные предупреждения:** предупреждения и ошибки нарезки OrcaSlicer, у
  каждой — «Перейти к» нужному объекту или настройке.
- **Результат:** сохранить G-code или нарезанный `.gcode.3mf`, выгрузить
  траектории в OBJ, отправить через «Поделиться» или открыть готовый `.gcode` и
  `.gcode.3mf`.

### Принтеры, материалы и настройки
- **Мастер настройки OrcaSlicer** с профилями всех 71 производителя и
  обновлением профилей по сети (можно выключить).
- **Другие виды принтеров:** IDEX и IQEX с режимами копии и зеркала, ленточные
  принтеры с наклонным видом и бесконечной длиной, сменщики инструмента с
  объёмами столкновений и принтеры с двумя соплами вроде Bambu Lab H2D — с
  карточкой для каждого сопла.
- **Полные вкладки настроек** принтера, материала и процесса: все страницы и
  параметры, с проверками OrcaSlicer, поиском, сравнением пресетов и
  вопросами перед тем, как отбросить или перенести изменения.
- **Многоцветная печать:** слоты материалов, объёмы промывки, башня очистки и
  рамминг; выбор цвета OrcaSlicer с градиентами, палитрами, официальными
  цветами Bambu Lab и пипеткой.
- **Калибровка:** температура, поток, pressure advance, ретракт, максимальный
  расход, VFA, input shaping и прохождение углов, в том числе на ленточных
  принтерах.

### Печать
- **Отправка на 16 видов хостов принтеров:** OctoPrint/Klipper, Moonraker,
  PrusaLink, PrusaConnect, Duet, FlashAir, AstroBox, Repetier, MKS, ESP3D,
  CrealityPrint (с раскладкой материалов CFS), Flashforge, Elegoo Link, Obico,
  SimplyPrint и 3DPrinterOS.
- **Поиск принтеров** в локальной сети и очередь загрузок, которая работает,
  даже когда вы ушли с экрана.

### Везде
- **Полностью переведено на 22 языка OrcaSlicer**, светлая и тёмная темы.
- **Быстрые действия:** любая команда или настройка находится по названию.
- **iPhone и iPad:** управление под пальцы на iPhone; раскладка настольного
  OrcaSlicer на iPad, с его горячими клавишами и управлением мышью или
  трекпадом, в том числе в Split View и в окнах любого размера.
- **Проекты:** автосохранение и восстановление после сбоя, недавние проекты и
  сведения о проекте как в OrcaSlicer.
- **Конфиденциальность:** нет учётных записей и рекламы. Выпускаемые сборки
  отправляют в Firebase анонимную статистику использования и отчёты о сбоях;
  «Режим конфиденциальности» отключает их вместе со всеми сетевыми запросами, а
  сборки из исходников без настроек Firebase не отправляют ничего. Кроме этого,
  Orcinus выходит в сеть только за обновлениями профилей, к добавленным вами
  принтерам и для проверки сети, когда вы её запускаете. Подробно — в
  [политике конфиденциальности](docs/privacy-policy.md).

## Как устроено

```mermaid
flowchart LR
    subgraph app["Приложение · Swift + SwiftUI"]
        direction TB
        ui["Экраны<br/>Главная · Подготовка · Просмотр · Принтер · Проект"]
        render["3D-вид · OpenGL ES<br/>траектории libvgcode"]
        domain["Use case'ы домена"]
        port["Порт SlicerEngine"]
        ui --> domain
        ui --> render
        domain --> port
    end
    subgraph engine["OrcaEngine.xcframework · свой поток"]
        direction TB
        bridge["Генерируемый мост Swift–C++"] --> facade["C++-фасад ядра<br/>общий с Android"]
        facade --> orca["libslic3r OrcaSlicer 2.5.3<br/>PresetBundle · Model · Print · GCode"]
    end
    port --> bridge
    upstream[("upstream/OrcaSlicer<br/>закреплённый submodule")] -. "собирает engine/" .-> orca
```

- **Исходники Orca не правятся.** OrcaSlicer подключён закреплённым Git
  submodule. Сборка `engine/` читает его списки исходников и рецепты
  зависимостей, поэтому обновить OrcaSlicer — значит сдвинуть submodule и
  пересобрать, а не переносить код. Несколько небольших
  [заплаток](engine/patches) — для OpenGL ES, памяти и двух ошибок —
  накладываются на копии в папке сборки.
- **Одно ядро у обеих версий.** C++-фасад над `libslic3r` взят из
  Android-версии и закреплён в `upstream/android` вместе с его тестами, а мост
  для Swift генерируется по его заголовку.
- **Точный перенос.** Поведение настольного приложения (окна, меню, проверки,
  крайние случаи) перенесено функция за функцией из кода интерфейса OrcaSlicer
  через Android-версию. Модули и типы в Swift называются так же, и меняется
  только представление: под iOS.
- **Чистая архитектура.** Экраны — независимые feature-модули поверх use
  case'ов домена; к ядру обращаются только через порт. Отдельного процесса для
  ядра iOS не даёт, поэтому проект сохраняется по ходу работы, а после сбоя
  приложение предлагает его открыть. Подробнее —
  [`docs/architecture.md`](docs/architecture.md).

<details>
<summary><b>Структура репозитория</b></summary>

| Путь | Что там |
| --- | --- |
| [`app/`](app) | Оболочка приложения: связывание зависимостей, навигация, работа в фоне, сценарии интерфейса |
| [`feature/`](feature) | Экраны: `home`, `prepare`, `preview`, `device`, `project`, `sidebar`, `settings`, `setup`, `preferences`, `objecttable`, `about` |
| [`core/`](core) | `model` (состояние на чистом Swift), `designsystem` (тема, иконки и компоненты OrcaSlicer на SwiftUI), `ui` (общие окна и меню), `concurrency` |
| [`domain/`](domain) | Use case'ы: логика приложения, перенесённая из интерфейса OrcaSlicer |
| [`data/`](data) | Хранилище состояния стола и уведомления о лицензиях |
| [`render/`](render) | `scene`: 3D-вид; `gcode`: `libvgcode` из OrcaSlicer |
| [`slicing/`](slicing) | `api`: порт ядра; `native`: мост к C++-фасаду и поток ядра |
| [`network/`](network) | Клиенты хостов принтеров и поиск принтеров |
| [`storage/`](storage) | Проекты, документы и файлы сцены на устройстве |
| [`engine/`](engine) | CMake-сборка OrcaSlicer и его зависимостей под iOS arm64 |
| [`upstream/`](upstream) | OrcaSlicer, закреплённый в [`orca.lock.json`](upstream/orca.lock.json), и общий с Android код, закреплённый в [`android.lock.json`](upstream/android.lock.json) |
| [`scripts/`](scripts) | Сборка ядра, тесты в симуляторе, сравнение с desktop, генерируемый код, лицензии |
| [`strings-ios/`](strings-ios) | Свои тексты iOS вместо тех немногих, где назван Android |
| [`docs/`](docs) | Архитектура, рабочий план, выпуск, тексты для App Store, политика конфиденциальности |
| [`store/`](store) | Баннер и скриншоты |

</details>

## Сверка с настольным OrcaSlicer

Каждую возможность мы оцениваем по одному из трёх уровней: **C** —
собирается; **R** — работает и проходит проверки; **G** — результат совпадает
с настольным OrcaSlicer. Для ядра требуется G.

| Проверка | Последний результат в симуляторе iOS |
| --- | --- |
| Собственные тесты OrcaSlicer `fff_print_tests` | 675 тестовых случаев, 646 336 проверок |
| Собственные тесты OrcaSlicer `libslic3r_tests` | 1 390 тестовых случаев, 106 337 проверок |
| Связка приложения и ядра (`orca_engine_adapter_tests`) | 181 тестовый случай, 9 258 проверок |
| G-code против официальной сборки OrcaSlicer 2.5.3 | 10 эталонных моделей: те же расход материала и время печати; у одной модели отличается один слой, в пределах допуска |

Сравнение нарезает одни и те же модели с теми же профилями в официальной
настольной сборке для macOS (в её части x86-64) и в симуляторе и сверяет G-code
по перемещениям, с
[моделями и допусками Android-версии](https://github.com/ArtLoz/-Orcinus/blob/main/docs/golden-comparison.md).

## Сборка из исходников

### Что понадобится

- Mac на Apple silicon и Xcode 26 или новее
- Родные arm64-инструменты из Homebrew в `/opt/homebrew`:
  `brew install cmake ninja git autoconf automake libtool texinfo xcodegen`
- iPhone или iPad с iOS или iPadOS 18 и новее или симулятор

### Сборка и установка

```sh
git clone --recurse-submodules https://github.com/ArtLoz/Orcinus-iOS.git
cd Orcinus-iOS

# Зависимости OrcaSlicer: один раз, около 10 минут каждая команда на M3 Pro
scripts/engine.sh --stage deps --platform simulator
scripts/engine.sh --stage deps --platform device

# Ядро, упакованное в slicing/Frameworks/OrcaEngine.xcframework
scripts/package-engine.sh

# Проект Xcode
xcodegen generate
open Orcinus.xcodeproj
```

Выберите схему `Orcinus` и симулятор и запустите. Для настоящего устройства
укажите в *Signing & Capabilities* свою команду и свой идентификатор
приложения.

<details>
<summary><b>Тесты</b></summary>

```sh
# Тесты OrcaSlicer и связки с ядром в симуляторе
scripts/engine.sh --stage engine --target libslic3r_tests,fff_print_tests,orca_engine_adapter_tests
scripts/engine-test.sh fff_print_tests
scripts/engine-test.sh libslic3r_tests
scripts/engine-test.sh orca_engine_adapter_tests

# Модульные тесты пакета Swift: domain, storage, network, slicing и другие
(cd slicing && xcodebuild test -scheme slicing-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro')

# Сценарии интерфейса в симуляторах iPhone и iPad, светлая и тёмная темы
scripts/ui-scenarios.sh

# Сравнение G-code с настольным OrcaSlicer 2.5.3 из /Applications
scripts/golden.sh
```

Подробнее — [`engine/README.md`](engine/README.md).
</details>

<details>
<summary><b>Обновление OrcaSlicer и общего с Android кода</b></summary>

```sh
scripts/update-orca.sh v2.5.4
scripts/update-android.sh main
scripts/verify-upstream.sh
```

Затем пересоберите зависимости и ядро, прогоните тесты и сравнение с настольной
версией. `scripts/port-status.sh` показывает, что изменилось в Android-версии и
ещё не перенесено.
</details>

<details>
<summary><b>Релизная сборка</b></summary>

```sh
xcodebuild archive -project Orcinus.xcodeproj -scheme Orcinus \
  -destination 'generic/platform=iOS' -archivePath build/Orcinus.xcarchive \
  -allowProvisioningUpdates DEVELOPMENT_TEAM=<ваша команда>
```

Подпись, символы и выгрузка описаны в [`docs/release.md`](docs/release.md).
</details>

## Что не входит

Часть возможностей OrcaSlicer зависит от закрытых сервисов или от компьютера и
не переносится: облако, монитор устройств и синхронизация AMS Bambu Lab (нужен
закрытый сетевой модуль Bambu), учётные записи Orca Cloud, скачивание моделей
и плагины, вкладка Design, настройки окон и мыши, скрипты постобработки, импорт
USD, ABC и PLY. Число сопел у Bambu Lab H2C пока не перенесено.

## Участие

Задачи и pull request'ы приветствуются, на русском или английском. Начните с
[`CONTRIBUTING.md`](CONTRIBUTING.md) и напишите в pull request'е, что проверено
на устройстве, что в симуляторе, а что только собирается.

## Лицензия

Orcinus — свободная программа под [GNU Affero General Public License v3.0](LICENSE),
лицензией OrcaSlicer, чьи ядро, профили и иконки входят в приложение.

У встроенных библиотек свои лицензии; страница «О программе» в приложении
показывает каждый компонент с полным текстом лицензии. Шрифт интерфейса —
[Inter](https://rsms.me/inter/) (SIL Open Font License 1.1).

## Благодарности

Orcinus опирается на [OrcaSlicer](https://github.com/OrcaSlicer/OrcaSlicer) от
SoftFever и участников, который основан на
[Bambu Studio](https://github.com/bambulab/BambuStudio) от Bambu Lab,
[PrusaSlicer](https://github.com/prusa3d/PrusaSlicer) от Prusa Research и
Slic3r Алессандро Ранеллуччи и сообщества RepRap.

<sub>Orcinus — независимый проект. Он не связан с разработчиками OrcaSlicer, Bambu Studio и PrusaSlicer и не одобрен ими. iPhone, iPad и App Store — товарные знаки Apple Inc.</sub>
