# OrcaSlicer engine for iOS

Сборка ядра OrcaSlicer (`libslic3r`) под iOS (arm64: iPhone/iPad и симулятор)
тем же способом, что и в Android-версии Orcinus, и так, как его собирает сама
Orca: зависимости — по её рецептам, исходники — по её списку, проверка — её
собственными тестами в симуляторе iOS. Вместе с ядром собираются `libvgcode`
(просмотр G-code из Orca) и фасад ядра, общий с Android-версией, со своими
тестами. Xcode здесь не участвует.

Исходники OrcaSlicer в `upstream/OrcaSlicer` (закреплённый submodule) и общий с
Android-версией код в `upstream/android` (копия на коммите из
`upstream/android.lock.json`) не изменяются. Всё, что нужно iOS, лежит здесь.

## Состав

| Путь | Что делает |
| --- | --- |
| `cmake/ios.toolchain.cmake` | Единая цель для ядра и всех зависимостей: iOS, arm64, iOS 18.0, `-ffp-contract=off`, поиск библиотек только в SDK и префиксе зависимостей. |
| `cmake/ios-simulator.toolchain.cmake`, `cmake/ios-device.toolchain.cmake` | Выбирают SDK: симулятор или устройство. |
| `deps/CMakeLists.txt` | Суперсборка зависимостей. Подключает рецепты `upstream/OrcaSlicer/deps/<Name>/<Name>.cmake` без изменений, подменяя только драйвер `orcaslicer_add_cmake_project`. |
| `deps/cmake/AppleAutotools.cmake` | Сборка autotools-зависимостей (GMP, MPFR) clang'ом из Xcode под iOS. Архив, хеш и заплатки берутся из рецептов Orca. |
| `deps/recipes/` | iOS-рецепты там, где desktop-рецепт написан под macOS: GMP/MPFR и OpenSSL. |
| `CMakeLists.txt` | Аналог верхнего `CMakeLists.txt` Orca: флаги, поиск пакетов, `deps_src`, `libslic3r`, тесты. |
| `cmake/OrcaSourceLists.cmake` | Читает списки исходников из CMake самой Orca. |
| `CMakePresets.json` | Пресеты `ios-simulator` и `ios-device`. |
| `compat/ios/libproc.h` | Единственная несовместимость `libslic3r` с iOS, см. ниже. |
| `compat/ios/EGL/egl.h`, `patches/libvgcode-*.patch` | Сборка `libvgcode`, просмотрщика G-code из Orca, под OpenGL ES на iOS, см. ниже. |
| `patches/libslic3r-*.patch`, `patches/adapter-*.patch` | Свои заплатки на Orca и на фасад Android, см. ниже. |
| `bridge/` | `OrcaEngine.framework` — то, что линкует приложение, как `liborcinus_engine.so` у Android: ядро, зависимости и фасад в одном динамическом фреймворке; наружу видны только фасад и вызовы моста (`OrcaEngine.exports`), остальное вырезается при линковке. `bridge/generated` пишет `scripts/generate-native-bridge.py` по заголовку фасада: вызов на каждую функцию фасада, который ловит вылетевшие из него исключения C++ (у Android их переживает отдельный процесс ядра), колбэки функцией C с контекстом (`std::function` из замыкания Swift падает), псевдонимы и помощники для типов, которые Swift сам не строит. `memory.cpp` после нарезки возвращает системе память, которую держит распределитель TBB. `module.modulemap` даёт Swift модуль `OrcaEngine`. |
| `adapter/os_log_sink.cpp` | Фасад ядра (`orca_engine_adapter`, ~40 тыс. строк C++) общий с Android-версией: исходники и их список сборка берёт из `upstream/android/slicing/native/src/main/cpp`; два из них компилируются из копий с заплатками, см. ниже. JNI-мост в копию не входит, а вывод логов Orca в logcat заменён этим файлом — вывод в `os_log`. |
| `adapter/release_memory.cpp` | Отдаёт системе память, которую придержали аллокаторы: каждый поток TBB чистит свои блоки. Зовётся в нарезке и после неё. |
| `adapter/toolpaths_moves.hpp` | Файл toolpaths. Приложение просит движок писать в него готовые вершины просмотра (`mapped_files`), и просмотр отображает файл в память, не читая его. Файл прежнего вида, который читают тесты Android-версии, пишется большими частями, а не по одному полю, и тот же байт в байт. |

Результаты сборки лежат в `engine/build/` (не в git): `deps-ios-<platform>/prefix`
(зависимости), `engine-ios-<platform>` (ядро и тесты), `downloads` (архивы).

## Команды

Нужны Xcode, а также **родные arm64** `cmake`, `ninja`, `git`, `autoconf`,
`automake`, `libtool`, `texinfo` (`brew install cmake ninja git autoconf automake libtool texinfo`
из Homebrew в `/opt/homebrew`). Скрипты не запускаются под Rosetta: x86_64-`cmake`
запускает компилятор тоже как x86_64.

```sh
# Зависимости под симулятор и ядро с тестами Orca. С нуля на M3 Pro — около
# 15 минут: зависимости ~10, ядро ~4; дальше сборка инкрементальная.
scripts/engine.sh --stage all --platform simulator --target libslic3r_tests,fff_print_tests

# Тесты Orca в симуляторе iOS
scripts/engine-test.sh fff_print_tests
scripts/engine-test.sh libslic3r_tests

# Тесты фасада в симуляторе iOS
scripts/engine.sh --stage engine --target orca_engine_adapter_tests
scripts/engine-test.sh orca_engine_adapter_tests

# То же для устройства (тесты запускаются только в симуляторе)
scripts/engine.sh --stage all --platform device --target libslic3r,libvgcode,orca_engine_adapter

# OrcaEngine.framework обеих платформ в slicing/Frameworks/OrcaEngine.xcframework для приложения
scripts/package-engine.sh

# Проверка закреплённых Orca и общего с Android кода, обновление Orca
scripts/verify-upstream.sh
scripts/update-orca.sh v2.4.3

# Общий с Android код: попробовать новый коммит из checkout Android,
# затем забрать его в upstream/android (с GitHub или из checkout)
scripts/engine.sh --stage engine --android-dir <checkout Android-версии> --target orca_engine_adapter_tests
scripts/update-android.sh main
scripts/update-android.sh --from <checkout Android-версии> <коммит>
```

## Отличия от desktop-сборки Orca

| Что | Почему |
| --- | --- |
| zlib из iOS SDK | Как системный zlib у Orca на Linux и macOS. |
| GMP и MPFR собираются своим autotools-хелпером | Рецепты Orca для Apple написаны под macOS (`-mmacosx-version-min`, `--host` под архитектуру Mac). Архив, хеш и заплатка — из рецептов Orca, флаги компилятора — те же. `--host=aarch64-apple-darwin` и `--build` от `config.guess` делают сборку кросс-компиляцией, а ассемблер GMP для arm64 остаётся включённым, как на macOS. |
| OpenSSL 1.1.1w — тот же архив и те же опции, но цели OpenSSL для iOS (`ios64-xcrun`, `iossimulator-xcrun`) | Apple-ветка рецепта Orca собирает под macOS (`darwin64-*-cc`). `libslic3r` использует из OpenSSL только MD5. CMake-файлы пакета OpenSSL из рецепта (для MSVC) не копируются: движок находит OpenSSL модулем CMake. |
| Не собирается `SLA/Hollowing.cpp` (OpenVDB) | Как в Android-версии: SLA-hollowing не входит в FFF-слайсинг. OpenCV собирается по рецепту Orca (`deps/OpenCV`), как и в Android-версии: его k-means нужен `ObjColorUtils.cpp`, окну цветов OBJ. |
| `libvgcode` в варианте OpenGL ES, с пятью заплатками на копии в папке сборки | Orca этот вариант не собирает; с 2.5.3 он компилируется. Первая заплатка — Android-версии (`upstream/android/engine/patches/libvgcode-opengl-es.patch`: `highp`-сэмплеры, отрезки порциями, каждый n-й отрезок, пока камера движется). `patches/libvgcode-ios-gles-loader.patch` — загрузка функций OpenGL ES на iOS: в iOS нет EGL и `libGLESv2.dylib`, которые ищет загрузчик glad, функции экспортирует `OpenGLES.framework`, их находит `dlsym`. Заголовку загрузчика нужен `EGL/egl.h`, его даёт `compat/ios`. `patches/libvgcode-ios-light-segments.patch` — пока камера движется, печать не редеет, как на Android: пропускается то, чего снаружи не видно, а куски одной линии рисуются одним отрезком. `patches/libvgcode-ios-memory.patch` — вершины печати лежат во временном файле, а не в памяти приложения (`FileVector.hpp`). `patches/libvgcode-ios-large-prints.patch` — у печати из миллионов линий, пока она движется, до четырёх слоёв рисуются как один, а её подготовка идёт в несколько потоков; вершины могут быть страницами файла toolpaths, поэтому просмотр в них не пишет. `GCodeInputData` просмотра лежит в `inline namespace files`: движок собран с заголовком Orca, где у этого типа другой вектор, а фреймворк один. |
| Заплатка `patches/libslic3r-ios-bambu-printer-without-bundle.patch` на копии `PresetBundle.cpp` | Проект для принтера Bambu Lab не нарезался, если его профили не установлены (ошибка 43 в `docs/android-bugs.md`). Накладывается так же, как заплатки `libslic3r` из Android-версии. |
| Заплатки `patches/adapter-*.patch` на копии исходников фасада | `adapter-ios-project-presets.patch` — открытый проект не теряет свой профиль печати (ошибка 45). `adapter-ios-slice-memory.patch` — большая печать помещается в память iPad: печать освобождается до записи toolpaths, а они пишутся по частям; файл получается тот же байт в байт. `upstream/android` не меняется. |
| `SLIC3R_CAD` выключен | Как в Android-версии: CAD-ядро Orca 2.5.3 (OCCT 8 с модулями моделирования) нужно только вкладке Design, которой в приложении нет; импорт STEP работает без него. |
| Assimp без своей zlib | Так его собирает рецепт Orca на Apple (`ASSIMP_BUILD_ZLIB=OFF`): берёт zlib из SDK, как остальные зависимости. |
| `-ffp-contract=off` | Как в Android-версии: без него clang на AArch64 объединяет `a*b+c` в FMA, и последние знаки координат расходятся с desktop x86-64. |
| `compat/ios/libproc.h` | `utils.cpp` подключает `<libproc.h>` на всех платформах Apple ради `get_process_name()`, а в iOS SDK этого заголовка нет. Заголовок даёт `proc_pidpath()` для собственного процесса — единственный случай, о котором Orca спрашивает на iOS (приложение — один процесс). Исходник Orca не меняется. |
| `MacUtils.mm` и `Format/ModelIO.mm` собираются, как у Orca на macOS | Они используют только Foundation и ModelIO, которые есть на iOS. ModelIO даёт импорт USD/USDZ/ABC/PLY. Список читается из CMake Orca, файлы `.mm` компилируются без PCH. |
| PCH через `target_precompile_headers` | Тот же `pchheader.hpp`, стандартный механизм CMake вместо модуля Orca. |
| `IN_GIT_REPO` в драйвере зависимостей | Внутри git-репозитория `git apply` читает пути git-патча от корня репозитория и молча пропускает файлы («Skipped patch») — так пропускалась заплатка Orca для OCCT. Драйвер, как и upstream, передаёт рецептам положение папки сборки в репозитории. |
| Тесты запускаются в симуляторе через `xcrun simctl spawn` | Процесс симулятора читает файловую систему Mac, поэтому тестовые данные берутся прямо из submodule. |

Если при обновлении Orca исчезнет исключённый файл, изменится формат списка
или перестанет накладываться заплатка, конфигурация остановится с сообщением.

## Общий с Android код

`upstream/android` хранит то, что iOS берёт из Android-версии без изменений, по
тем же путям, что в её репозитории:

- `slicing/native/src/main/cpp` — фасад ядра и его список исходников
  (`CMakeLists.txt`, из которого сборка читает список, как список `libslic3r` из
  CMake Orca);
- `slicing/native/src/test/cpp` — тесты фасада и `orca_engine_slice` для
  сравнения с desktop;
- `render/gcode/src/main/cpp` — формат файла toolpaths;
- `engine/patches/libvgcode-opengl-es.patch`;
- строки модулей на всех языках (`*/src/main/res/values*/strings.xml`), из
  которых `scripts/generate-strings.py` делает строки модулей iOS;
- `scripts/golden` — сравнение G-code с desktop OrcaSlicer (уровень G, с M2).

В копию не входят файлы только для Android: мосты JNI (`native_bridge.cpp`,
`toolpaths_bridge.cpp`), вывод в logcat (`android_log_sink.cpp`) и сборка
JNI-библиотеки просмотрщика. `upstream/android.lock.json` хранит коммит Android,
пути, исключения и SHA-256 каждого файла, а для исключённых — их SHA-256 в
`excludedFiles`: iOS переносит их вручную и по хешу видит, что они изменились.
`scripts/verify-upstream.sh` проверяет, что копию не правили, а мост и строки не
отстали от неё. Правка общего кода делается в Android-версии и приходит
сюда скриптом `scripts/update-android.sh`.

## Тесты фасада на iOS

`orca_engine_adapter_tests` — интеграционные тесты фасада из Android-версии, без
изменений. `scripts/engine-test.sh` раскладывает для них каталог так же, как
Android-скрипт на телефоне: ресурсы Orca (ссылками в submodule), тестовые данные
Orca, пустой каталог данных и временный каталог. Сначала отдельным процессом
идут сценарии первого запуска (`[FirstRun]`), потом остальные.

Три сценария инструмента «Текст» (`[Emboss]`) режут текст системным шрифтом
Android `/system/fonts/Roboto-Regular.ttf`, которого в iOS нет, и скрипт их
пропускает. Результат в симуляторе iOS 26 (22 декабря 2026, Android `d32c5168`,
OrcaSlicer 2.5.3): первый запуск — 1 сценарий, 18 проверок; остальные — 155
сценариев, 5 510 проверок, всё проходит.

Catch2 v3 запускает сценарии в случайном порядке, с новым сидом в каждом прогоне
(`Randomness seeded to:` в выводе). Один тест Android от порядка зависит
(ошибка 22 в `docs/android-bugs.md`): при сиде 515357363 он падает. Повторить
прогон с тем же порядком: `scripts/engine-test.sh orca_engine_adapter_tests --order rand --rng-seed <сид>`.

## Тесты Orca

На OrcaSlicer 2.5.3 (22 декабря 2026, симулятор iOS 26): `fff_print_tests` —
675 сценариев, 646 336 проверок; `libslic3r_tests` — 1 390 сценариев, 106 337
проверок; всё проходит.

В 2.4.2 сценарий `Placeholder parser coFloatsOrPercents vector access`
(`tests/libslic3r/test_placeholder_parser.cpp:244`) обращался к
`small_perimeter_speed` как к вектору, а опция была скалярной, и тест падал на
любой платформе; его исключал фильтр `~*coFloatsOrPercents*`. В 2.5.3 он
проходит, фильтр не нужен (Android-версия в своих командах его пока оставляет).
