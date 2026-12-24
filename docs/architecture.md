# Архитектура Orcinus для iOS

iOS-версия повторяет архитектуру [Android-версии](https://github.com/ArtLoz/-Orcinus/blob/main/docs/architecture.md):
слои UI → domain → data, порты и адаптеры вокруг ядра, по модулю на экран, общий
дизайн Orca в design system. Модули и типы называются так же, как в Android,
поэтому изменения Android переносятся файл в файл: `SliceModelUseCase.kt`
становится `SliceModelUseCase.swift`. Обязанности модулей описаны в документе
Android, здесь — их iOS-соответствия и то, чем iOS отличается.

## Что общее, а что своё

| Часть | Android | iOS | Как попадает в iOS |
| --- | --- | --- | --- |
| Ядро OrcaSlicer (`libslic3r`, 18 зависимостей) | `engine/` под NDK | `engine/` под iOS | Те же рецепты и списки исходников Orca, submodule на том же commit |
| `libvgcode` (просмотр G-code), вариант OpenGL ES | `engine/` + заплатка | то же + заплатка загрузчика GL | Заплатка Android — копией в `upstream/android` |
| Фасад ядра `orca_engine_adapter` (C++, ~46 тыс. строк) и его тесты | `slicing/native/src/main/cpp` | тот же код без изменений | Копией в `upstream/android`, см. «Как iOS догоняет Android» |
| Мост к фасаду | JNI (`native_bridge.cpp`, 6 тыс. строк) + маппинг на Kotlin | Swift C++ interop напрямую + маппинг на Swift | Пишется заново, слой тоньше |
| Процесс ядра | `:slicer` за AIDL (`:slicing:service`) | Процесс приложения, `EngineRuntime` | Пишется заново: второго процесса на iOS нет |
| Use cases, модели, логика из GUI Orca | Kotlin | Swift | Порт 1:1 |
| 3D-вид (`GLCanvas3D`, `Camera`, гизмо) | Kotlin + OpenGL ES 3.0 | Swift + OpenGL ES 3.0 | Порт 1:1, те же шейдеры Orca |
| Экраны | Jetpack Compose | SwiftUI | Заново, тот же облик Orca |
| Хосты печати, поиск принтеров | OkHttp, сокеты | URLSession, Network.framework | Порт |
| Файлы | SAF, `files/` | FileManager, document picker | Заново |

У iOS будет то, чего нет у Android: на платформах Apple `Model::read_from_file`
Orca открывает USD, USDZ, ABC и PLY через ModelIO (`Format/ModelIO.mm`). В
iOS-сборке этот код собран; работу на устройстве ещё предстоит проверить.

## Модули

Каждый модуль Android — модуль (target) Swift в локальном пакете своей группы,
по тем же путям: `:core:model` — модуль `CoreModel` в `core/model` пакета `core`,
`:slicing:api` — `SlicingAPI` в `slicing/api` пакета `slicing`, и так далее.
Приложение — проект Xcode (`project.yml`, его генерирует XcodeGen), который их
собирает. Пакеты: `core` (`CoreModel`, `CoreConcurrency`, `CoreDesignSystem`,
`CoreUI`), `domain`, `data` (`DataPlate`), `slicing` (`SlicingAPI`, `NativeBridge`,
`SlicingNative`), `storage` (`StorageAPI`, `StorageApple`), `render` (`RenderScene`,
`RenderGCode`), `feature` (девять модулей экранов), `network` (`NetworkPrintHost`).
Модули без UIKit и C++ (`CoreModel`, `CoreConcurrency`, `CoreUI`, `Domain`,
`DataPlate`, порты, `StorageApple`, `NetworkPrintHost`) собираются и тестируются и на Mac (`swift test`).

| Android | iOS | Примечание |
| --- | --- | --- |
| `:app` | `OrcinusApp` | Composition root (`AppContainer`), оболочка с вкладками Orca, сцены iPhone и iPad |
| `:feature:home`, `prepare`, `preview`, `device`, `project`, `sidebar`, `settings`, `setup`, `preferences`, `objecttable`, `about` | `Feature<Name>` | По экрану на модуль, фичи не зависят друг от друга |
| `:core:model` | `CoreModel` | Чистые value-типы Swift (`Sendable`), без UIKit и C++ |
| `:core:designsystem` | `CoreDesignSystem` | Цвета, шрифт Inter, иконки и компоненты Orca |
| `:core:ui` | `CoreUI` | Общие куски экранов, вкладки настроек, каталог переводов Orca, поиск настроек |
| `:domain` | `Domain` | Use cases и порт `PlateRepository` |
| `:data:plate`, `:data:notices` | `DataPlate`, `DataNotices` | |
| `:render:scene` | `RenderScene` | 3D-вид стола на OpenGL ES |
| `:render:gcode` | `RenderGCode` | `libvgcode` через C++ interop |
| `:slicing:api` | `SlicingAPI` | Порты ядра: `SlicerEngine`, `PlateInspector`, `PresetManager`, … |
| `:slicing:native` | `NativeBridge`, `SlicingNative` | Как два слоя Android: `NativeBridge` — вызовы фасада со значениями Swift (`NativeBindings.kt` с JNI), единственный модуль с C++ (потом и `RenderGCode`); `SlicingNative` — `NativeSlicerEngine` |
| `:slicing:service` | — | Его работу (одна задача за раз, прогресс, отмена) делает `EngineThread` в `SlicingNative`; фон — `beginBackgroundTask` (M2) и `BGContinuedProcessingTask` (M9) |
| `:storage:api`, `:storage:android` | `StorageAPI`, `StorageApple` | |
| `:network:printhost` | `NetworkPrintHost` | |

```text
OrcinusApp ─┬─> Feature* ─┬─> CoreDesignSystem, CoreUI
            │             ├─> RenderScene, RenderGCode
            │             └─> Domain ─> SlicingAPI, StorageAPI ─> CoreModel
            ├─> DataPlate, DataNotices ─> Domain
            └─> адаптеры: SlicingNative ─> NativeBridge ─> OrcaEngine.xcframework (C++)
                          StorageApple, NetworkPrintHost
```

Правила зависимостей — те же семь, что у Android: domain и модели не знают
UIKit, SwiftUI и C++; фичи вызывают use cases и не зависят друг от друга;
`OrcinusApp` — единственный composition root; адаптеры реализуют порты API- и
domain-модулей; облик — только из design system; исходники Orca не меняются;
между модулями ходят типы `CoreModel`, платформенные типы (`URL` с
security scope и т. п.) переводятся на границе адаптера.

## Ядро в процессе приложения

iOS не даёт приложению запустить свой процесс, а XPC-сервисы сторонним
приложениям iOS недоступны. Поэтому `libslic3r` работает в процессе приложения,
а работу `:slicer` и `SlicerService` делает `EngineRuntime`:

- задачи ядра идут по одной на собственном потоке со стеком 16 МБ — столько
  даёт своим потокам сама Orca (`create_thread`, `Thread.hpp`), а вторичные
  потоки iOS по умолчанию получают 512 КБ;
- отмена идёт в обход очереди (`cancel(job_id)` фасада потокобезопасен), прогресс —
  через `AsyncStream`. `AppConfig::save()` Orca пишет только из потока, который
  считает главным; фасад сам отмечает вызывающий поток (`save_main_thread_id`) под
  своей блокировкой, так что вызовы с потока ядра годятся;
- нарезка, которую начал пользователь, продолжается в фоне через
  `BGContinuedProcessingTask` (iOS 26): система показывает прогресс и кнопку
  отмены, как уведомление foreground-сервиса Android. На iOS 18–25 —
  `beginBackgroundTask`: около 30 секунд, потом задача ждёт возвращения;
- падение ядра закрывает приложение, а не только процесс ядра, как на Android.
  Поэтому обязательно автосохранение с восстановлением, как в Android: каждые
  10 секунд `export_3mf()` пишет резервную копию проекта (во временный файл, потом
  переименование), а при следующем запуске приложение предлагает её открыть. Логи
  Orca пишутся в `os_log` (`engine/adapter/os_log_sink.cpp`);
- память: entitlement `com.apple.developer.kernel.increased-memory-limit`. Для
  ориентира: Android намерил 394 МБ пика на сфере из 638 400 треугольников. На iOS
  (Release, симулятор) сфера из 2 млн треугольников занимает 0,95 ГБ в «Подготовке»,
  до 1,99 ГБ при нарезке и 1,71 ГБ в «Просмотре»; около 400 МБ из них — вторая копия
  сетки для прозрачных оболочек «Просмотра», как у Orca;
- пул потоков TBB: Orca перед первой нарезкой ждёт, пока на перекличку
  (`name_tbb_thread_pool_threads_set_locale()`) придут все потоки пула, а TBB этого
  не обещает, и нарезка изредка вставала на 0 %. Поэтому мост вызывает перекличку
  сам, при запуске ядра, в арене из одного потока (`engine/bridge/thread_pool.cpp`).
  Исходники Orca не меняются.

## Мост Swift ↔ C++

- C++ interop включён только в `NativeBridge`; `RenderGCode` рисует траектории
  через его `NativeToolpaths` (просмотрщик libvgcode во фреймворке ядра). Наружу
  `NativeBridge` отдаёт чистый Swift: `internal import` и library evolution (проверено: без
  обоих C++ просачивается в модули-клиенты). Library evolution не годится для
  модулей, которые экспортируют типы `CoreModel`, поэтому мост, как у Android,
  разделён на два слоя: `NativeBridge` возвращает зеркала структур фасада
  (`NativeSliceResult`, `NativePresetState`), а `SlicingNative` переводит их в
  модель приложения.
- `orca_engine_adapter.hpp` — около 200 функций, 160 структур и 47 enum на STL — Swift
  импортирует напрямую (проверено компиляцией под симулятор). Слоя
  маршалинга, как JNI, не нужно; остаётся перевод в типы `CoreModel`, как в
  `NativeBindings.kt`.
- Ограничения interop: `std::vector<T>` — через `using` в своём заголовке;
  аргументы по умолчанию C++ не импортируются, вызов передаёт все; `std::function`,
  созданная из замыкания Swift, падает (проверено), поэтому колбэки прогресса
  проходят через C++-прослойку с указателем на функцию и контекстом.
- Мост генерирует `scripts/generate-native-bridge.py` по заголовку фасада: C++-обёртки
  с `try/catch` в `engine/bridge` (исключение C++, дошедшее до Swift, закрывает
  приложение) и Swift-зеркала структур с обёртками функций в `NativeBridge` под
  именами `NativeBindings.kt`. Это замена ручным `native_bridge.cpp` и
  `NativeBindings.kt` Android; после синхронизации с Android мост генерируется заново.

## Сборка ядра для Xcode

`engine/` собирает `OrcaEngine.framework` — динамический фреймворк, как
`liborcinus_engine.so` у Android: ядро, зависимости, `libvgcode` и фасад, наружу
только API моста и фасада (около 1050 символов), остальное вырезано при линковке; 52 МБ
с OCCT 8, Assimp и OpenCV, которые пришли с OrcaSlicer 2.5.
`scripts/package-engine.sh` собирает его для симулятора и устройства и делает
`slicing/Frameworks/OrcaEngine.xcframework`, который пакет `slicing` подключает
как `binaryTarget`, а Xcode встраивает в приложение. Xcode не компилирует C++
Orca сам: так сборка ядра остаётся одной для тестов, сравнения с desktop и
приложения.

## Ресурсы и данные

- Ресурсы Orca лежат в бандле приложения папкой, только для чтения (в APK они
  архивом, поэтому Android их распаковывает): профили всех 66 производителей,
  `profiles_template`, `info`, `flush`, `printers`, `handy_models`, `calib`,
  картинки столов, страницы `web`, шейдеры, переводы `.po`. Состав — как у
  задачи `prepareOrcaAssets` Android; копирует их шаг сборки из submodule.
  Проверено: фасад только читает ресурсы — после его тестов submodule чистый.
- Каталог данных Orca (`OrcaSlicer.conf`, `system/`, `user/`) — в Application
  Support/orca/data; `system/` исключён из резервной копии, ядро ставит его заново
  из ресурсов. Тексты Orca (`orca/i18n`, `data/hints.ini`) и шейдеры
  лежат в бандле.
- Файлы приложения — по раскладке Android (`StorageApple`, `AppDirectories`):
  `filesDir` — Application Support/orca-app (импорт, G-code), `noBackupFilesDir` —
  Application Support/orca-app-nobackup без резервной копии (сцена, кэш стола,
  резервная копия проекта, конфиги, держатели документов), `cacheDir` —
  Caches/orca-app («Поделиться», архивы).
- Документы пользователя. Ссылка на документ (`ExternalDocumentReference`) — URL,
  который отдала система; доступ на запуск даёт `AppDocumentAccess.reference(to:)`,
  через перезапуск — закладка security scope, пока документ держит список
  (`keep`/`release`, как сохраняемые разрешения URI у Android). Чтение и запись —
  с `NSFileCoordinator`. Что делает интерфейс:
  - открыть (модели, конфиги, столы, сертификаты, архивы, проекты, «Reload from
    disk») — picker `forOpeningContentTypes`, `asCopy: false`, каждый URL — через
    `reference(to:)`; «Открыть в» — `LSSupportsOpeningDocumentsInPlace` и тот же путь
    для `onOpenURL`. `asCopy: true` нельзя: сломает «Reload from disk» и недавние проекты;
  - сохранить (G-code, «Сохранить как», сетки) — пустой файл с предложенным именем во
    временной папке, picker `forExporting: [файл], asCopy: true`, полученный URL —
    через `reference(to:)`; содержимое пишет use case (`copyTo`, `copyNumberedTo`);
  - папка (сетки по отдельности, замена из папки, экспорт конфигов) — picker
    `[.folder]` и `reference(to:)`; файлы внутри находятся и создаются через доступ папки;
  - «Поделиться» — URL копии в Caches/orca-app/shared для `ShareLink` или
    `UIActivityViewController`.

  Корень композиции даёт фичам замыкание `(URL) -> ExternalDocumentReference`. На
  устройстве ещё проверить: соблюдение security scope песочницей, URL picker в режиме
  экспорта, закладки файлов внутри выбранной папки после перезапуска.

## 3D-вид

- OpenGL ES 3.0 через EAGL на `CAEAGLLayer`, без GLKit: свой поток рисования (как
  поток GL у Android), явный MSAA-буфер до `GL_MAX_SAMPLES`, непрозрачный слой.
  Кадровый буфер по умолчанию на iOS не 0: рисование берёт буфер вида.
  `OpenGLES.framework` помечен устаревшим с iOS 12, но есть в SDK iOS 26.
  Контекст спрятан за своей абстракцией, чтобы при необходимости заменить EAGL на
  ANGLE (тот же API GLES поверх Metal), не трогая код рисования.
- Холсты «Подготовки» и «Просмотра» живут, пока переключаются вкладки (рисование
  на паузе): иначе каждое переключение пересоздаёт контекст и заново грузит сетки.
- `RenderScene` — порт `render/scene` Android (`OrcaCamera`, `PlateView`, гизмо,
  проходы теней, SSAO и FXAA), шейдеры Orca `resources/shaders/140` переводятся в
  GLSL ES 3.00 при сборке, как на Android.
- Что Android выяснил про OpenGL ES 3.0 на устройстве и что действует и здесь:
  - точность `highp` для float, int и `sampler2D`;
  - текстуры глубины читаются только с `NEAREST`;
  - из MSAA и из буфера глубины нельзя `glCopyTexSubImage2D`, поэтому FXAA и SSAO
    рисуются вне экрана через `glBlitFramebuffer`;
  - теням нужен 8-битный трафарет (`DEPTH24_STENCIL8`);
  - зеркальным объектам нужен `glFrontFace(GL_CW)`, наложению покраски —
    `glPolygonOffset`.
- Ядро не рисует, поэтому миниатюры рисует приложение вне экрана: превью для
  G-code (для K2 Plus — 300×300 и 96×96) и картинки столов для 3MF.
- Жесты — распознаватели UIKit; на iPad — Apple Pencil для покраски и указатель.
- Texture Displacement (2.5): рельеф считает ядро (`TextureDisplacementUseCase` →
  порт `TextureDisplacementEditor`), а вид «Fast», «Checker» и «Distortion», швы и
  острова рисует `TextureViewLayer` по файлам, которые отдал фасад, как и Android.
  Маски слоёв рисует обычный инструмент покраски.

## Интерфейс

- Запуск. Экран запуска iOS не умеет анимацию и показывает только фон
  (`UILaunchScreen`), а значок, который «печатается», пока ядро читает профили,
  рисует своё окно поверх рабочего (`SplashScreen.swift`): до ответа ядра, но не
  дольше 2,5 с. Выключается настройкой Orca «Show splash screen».
- Окна iPad. Полоса вкладок отступает от кнопок окна iPadOS 26
  (`containerCornerOffset`); страницы с системной навигацией делают это сами. Файлы,
  перетащенные из другого приложения, принимают 3D-вид (в место касания) и всё окно
  (на вкладку «Подготовка») — `DroppedFiles`.
- Speed Dial (2.5) — порт `ui/SpeedDial.kt`: у Orca это веб-страница, у Android и
  iOS — свой лист. Горячие клавиши приложения идут через `sendEvent` объекта
  приложения, а их список для iPadOS — `buildMenu`.
- Фокус поля. SwiftUI иногда отказывает `focused = true`, поэтому касание рамки
  поля отдаёт клавиатуру самому `UITextField` (`editsFieldOnTap`, `FieldTouch.swift`).

- SwiftUI, iOS 18+, iPhone и iPad. Раскладки Compact и Wide — по ширине окна
  600 pt, как 600 dp у Android, а не по size class: iPhone в альбомной ориентации у
  Android — Wide. В Wide боковая панель Orca закреплена, в Compact выдвигается.
- Тексты приложения — `Localizable.strings` модулей, собранные из `strings.xml`
  Android скриптом `scripts/generate-strings.py` (у Android они переведены на все
  22 языка Orca). Тексты Orca
  приходят от ядра непереведёнными (`UiText`) и переводятся каталогом `.po` самой
  Orca во время работы (порт `OrcaCatalog`), 22 языка.

## Сеть

- Порт `network/printhost` — пакет `network`, модуль `NetworkPrintHost` (тесты —
  `swift test` на Mac). HTTP хостов — URLSession (`UrlConnectionHttpClient`):
  файл уходит с диска с известной длиной и прогрессом, вход digest — пробой с
  пустым телом, CA-файл принтера — свои якоря доверия. WebSocket —
  `URLSessionWebSocketTask`, TCP-консоль — `NWConnection`.
- Загрузка, которая — один простой запрос (файл или форма вокруг него, без
  digest и CA-файла), идёт через фоновый `URLSession` (`BackgroundUploads`):
  система доводит её и при свёрнутом приложении и будит его по окончании.
  Остальное держит `NetworkWork` — фоновая задача `UIApplication` (около
  30 секунд), вместо foreground-сервиса Android; уведомления с прогрессом и
  отменой нет, их показывает очередь загрузок в приложении.
- Вход в облачные хосты — `ASWebAuthenticationSession`. SimplyPrint возвращается
  на `http://localhost:21328/callback`, поэтому для него, как у Android, нужен и
  локальный сервер колбэка (`NWListener` на 127.0.0.1).
- `WKWebView` — в трёх местах, как на Android: вкладка Device (веб-интерфейс
  принтера или `missing_connection.html` Orca, с API-ключом в запросах и мостом
  `window.wx`), страница Elegoo CC2 и вход в Obico.
- Доступ к локальной сети: `NSLocalNetworkUsageDescription`. Bonjour (кнопка
  Browse) ищет через mDNS системы — DNS-SD (`DNSServiceBrowse`, `Resolve`,
  `GetAddrInfo`), без entitlement; искомый тип `_octoprint._tcp` — в
  `NSBonjourServices`. Но Android ищет принтеры и сырыми сокетами, как Orca:
  - Creality K объявляют собственный тип службы (`_Creality-<MAC>._udp`), их
    находят запросом всех типов по multicast;
  - Flashforge ищутся широковещательным UDP.

  Порт оставляет им свои сокеты, но на iOS и multicast, и broadcast требуют
  entitlement `com.apple.developer.networking.multicast`, который Apple выдаёт по
  заявке. Поэтому тот же запрос уходит ещё и на каждый адрес своей сети
  (`NetworkInterface.neighbours`): для этого хватает разрешения на локальную сеть.
  Опрашиваются все адреса подсети, а в сети больше 1024 адресов — соседние 254
  (/24). С Mac так нашёлся настоящий K2 Plus; поиск Flashforge без принтера не
  проверен.

## Генерация при сборке

Android готовит из submodule Orca при сборке Gradle-задачами; iOS делает то же
скриптами сборки:

| Что | Android | iOS |
| --- | --- | --- |
| Ресурсы Orca | `prepareOrcaAssets` → `resources.zip` | Папка ресурсов в бандле |
| Шейдеры: 11 пар из `shaders/140` | `convertOrcaShaders`: `#version 300 es`, точность `highp` | То же преобразование |
| Иконки Orca: 228 SVG, ночные варианты с заменами цветов Orca | `convertOrcaIcons` (Svg2Vector), `generateOrcaIconLookup` | Asset catalog (Xcode берёт SVG сам), варианты для тёмной темы с теми же заменами |
| Переводы Orca: 22 файла `.po`, сжатые как `msgfmt` | `prepareOrcaCatalogues` | То же |
| Подсказки дня (тексты веб-страниц с 2.5.3 — из каталогов `.po`) | `prepareOrcaHints` | То же |
| Шрифт Inter, урезанный до латиницы и кириллицы | `subset-fonts.ps1`, результат в git | Те же файлы |
| Уведомления о лицензиях | `update_notices.py` | То же, плюс компоненты iOS |
| Адрес исходников для AGPL | `checkSourceUrl` не пускает релиз без него | Та же проверка |

Раскладку вкладок настроек Android больше не генерирует: её отдаёт ядро, а тест
сверяет порт с `Tab.cpp` закреплённой Orca. Значит, iOS получает её вместе с фасадом.

## Как iOS догоняет Android

Android ушёл далеко вперёд, и iOS будет переносить его изменения постоянно:

- **Ядро, `libvgcode`, фасад.** Закреплены, как Orca. Код Android лежит копией
  в `upstream/android` по тем же путям, что в Android-репозитории, без файлов
  только для Android (мосты JNI, logcat). `upstream/android.lock.json` хранит
  коммит Android и SHA-256 каждого файла. `scripts/update-android.sh <ref>`
  забирает новый коммит с GitHub или из checkout, `scripts/verify-upstream.sh`
  проверяет, что копию не правили, проверка работы — тесты Orca и фасада в
  симуляторе. Правка общего кода делается в Android-версии.
- **Kotlin → Swift.** Журнал переноса `docs/port-ledger.json`: для каждого файла
  Android (в восьми самых больших — для каждого объявления) — статус, файлы iOS и
  коммит Android, до которого он перенесён. `scripts/port-status.sh` показывает
  коммиты Android после этих меток, новые и удалённые файлы, и ничего не теряется.
  План и статус-таблица — в [`docs/work-plan.md`](work-plan.md).

## Телеметрия

Как в Android-версии (`Telemetry.kt`, 7 октября 2026): отчёты о сбоях уходят в
Firebase Crashlytics, статистика открытых страниц — в Google Analytics for Firebase.

- Конфигурация проекта Firebase — `app/GoogleService-Info.plist`, вне репозитория
  (как `app/google-services.json` у Android). Сборка без неё работает, Firebase в
  ней не запускается.
- Сбор выключен ключами `app/Info.plist` и включается, только когда приложение
  прочитало настройки и Stealth-режим выключен; Stealth-режим выключает его вместе
  с остальными сетевыми запросами.
- Analytics собирается без рекламного идентификатора (`FirebaseAnalyticsCore`) и
  без IDFV; автоматические события экранов выключены, вкладки называет
  `Telemetry.screen`.
- `app/PrivacyInfo.xcprivacy` описывает собираемое для отчёта Xcode о приватности.
- Архив с конфигурацией отправляет символы в Crashlytics (шаг сборки
  «Upload symbols to Crashlytics»).
- Версии удалённых пакетов приложения закреплены в `app/Package.resolved`;
  `xcodegen generate` кладёт их в проект.

## Проверки

- Тесты Orca (`libslic3r_tests`, `fff_print_tests`) и интеграционные тесты фасада
  (`orca_engine_adapter_tests`) — в симуляторе iOS, `scripts/engine-test.sh`.
- Модульные тесты Swift-пакетов — порт JVM-тестов Android и несколько своих
  (domain — 357 тестов, core — 94, render — 87, storage — 87, network — 59,
  slicing — 26, feature — 24).
- Сравнение с desktop — `scripts/golden.sh`: `orca_engine_slice` в симуляторе против
  OrcaSlicer для macOS той версии, что в `upstream/orca.lock.json` (сейчас 2.5.3;
  проверяются версия, коммит и подпись; `/Applications/OrcaSlicer.app` или путь в
  `ORCINUS_DESKTOP_APP`, например копия из образа релиза в `engine/build/tools`), на
  десяти моделях `cases.json` Android, с
  [допусками Android](https://github.com/ArtLoz/-Orcinus/blob/main/docs/golden-comparison.md).
  - Эталон — x86_64-часть универсальной сборки, под Rosetta. Ядро iOS, как и Android,
    собирается без слияния `a*b+c` в FMA (`-ffp-contract=off`) и считает как
    desktop-сборки x86-64.
  - Arm64-часть desktop сливает. На модели V она расходится даже со своей x86_64-частью:
    1,3 % в слое и 0,67 % филамента (концы линий разреженного заполнения).
    `--desktop-arch arm64` сравнивает с ней.
  - 8 октября 2026 прошли все десять моделей. Семь совпадают построчно, кроме даты и
    значений командной строки. Prusa, extruder_idler и frog_legs расходятся не больше
    чем на 0,044 % в слое и 0,0014 % филамента, время печати то же.
  - 23 декабря 2026, на 2.5.3, прошли все десять: филамент и время совпадают, у
    sloping_hole один слой отличается в пределах допуска.

## Решения

- Фасад и остальной общий C++ — копией из Android-версии с lock-файлом и
  скриптом синхронизации (7 октября 2026). Общий репозиторий для обеих версий
  возможен позже, если синхронизация станет обузой.
- Репозиторий открыт: <https://github.com/ArtLoz/Orcinus-iOS> (24 декабря 2026).
- G-code совпадает с Android и desktop-сборками x86-64 (Windows, Linux, Mac на Intel),
  а не с arm64-сборкой для Apple silicon: на части моделей она печатает иначе из-за FMA
  (8 октября 2026).
