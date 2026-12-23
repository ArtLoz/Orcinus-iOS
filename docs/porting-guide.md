# Перенос Kotlin → Swift

Правила, по которым код Android-версии переносится в iOS-версию. Цель — чтобы
файл Swift читался рядом с файлом Kotlin строка к строке: те же имена, тот же
порядок, те же комментарии. Тогда следующие изменения Android переносятся
сравнением, а не разбором заново.

## Общее

- Один файл Kotlin — один файл Swift с тем же именем, в модуле с тем же
  назначением (`core/model/.../SlicingModels.kt` → `core/model/Sources/SlicingModels.swift`).
- Порядок объявлений, полей, параметров и случаев enum — как в Kotlin.
- Имена типов, свойств, функций и параметров — как в Kotlin. Случаи enum и
  константы (`const val`, поля companion) из `UPPER_SNAKE` — в `lowerCamel`:
  `CALIBRATION_CUBE_20_MM` → `calibrationCube20Mm`, `ENGINE_BUSY` → `engineBusy`,
  `MAX_COUNT` → `maxCount`.
- Константы `object` в стиле Compose, с заглавной буквы (`OrcaPageWidth.Settings`,
  `OrcaDialogWidth.Small`), — тоже в `lowerCamel`: `OrcaPageWidth.settings`,
  `OrcaDialogWidth.small`.
- `ordinal` у enum и стабильные сортировки (`stableSorted`) уже есть в
  `core/model/Sources/KotlinSupport.swift`; свои версии не пишутся.
- Комментарии KDoc (`/** … */`) становятся `///` с тем же текстом, по-английски.
  Ссылки на функции Orca (`Plater::priv::load_model_objects()`) сохраняются.
- Видимость та же: `internal`/`private` остаются, остальное — `public`.
- Логика не «улучшается» при переносе. Если в Kotlin есть ошибка, она переносится
  как есть и записывается в журнал переноса, чтобы её исправили в Android.

## Типы

| Kotlin | Swift |
| --- | --- |
| `data class X(val a: A = d)` | `public struct X: Hashable, Sendable { public var a: A; public init(a: A = d) }` — свойства `var` (копия с правкой — `var y = x; y.a = …` вместо `copy`), инициализатор с метками в порядке полей и с теми же значениями по умолчанию |
| `@JvmInline value class X(val value: T)` | `public struct X: Hashable, Sendable { public var value: T; public init(_ value: T) }`; проверки из `init {}` — `precondition` |
| `class X` (не data) | `public final class X: @unchecked Sendable` с `let`-свойствами; сравнение по ссылке, как в Kotlin |
| `enum class E { A, B }` | `public enum E: Hashable, Sendable, CaseIterable { case a, b }` — порядок случаев тот же: на него опираются `ordinal` и мосты к ядру |
| `enum class E(val x: Int)` | enum, `x` — вычисляемое свойство через `switch` |
| `sealed interface S` с `data class A(…) : S` и `data object B : S` | `public enum S: Hashable, Sendable { case a(A); case b }`; классы-варианты — вложенные структуры `S.A`. Общие свойства интерфейса (`val jobId`) — вычисляемые свойства через `switch` |
| `object X` | `public enum X` со `static`-членами |
| `companion object { const val C = 1 }` | `public static let C = 1` у типа |
| Функции верхнего уровня, extension-функции | `public func` / `extension` в том же файле |
| `operator fun plus` | `static func +` |
| `List<T>` | `[T]` |
| `Map<K, V>`, `MutableMap<K, V>` | `LinkedHashMap<K, V>` из `CoreModel/KotlinCollections.swift`: обходится в порядке вставки, как `Map` Kotlin, а сравнивается и хешируется без учёта порядка, тоже как в Kotlin. `OrderedDictionary` сравнивает и порядок, поэтому в моделях и логике не используется |
| `Set<T>`, `MutableSet<T>` | `LinkedHashSet<T>` оттуда же; `Set<T>` Swift — если порядок обхода нигде не виден |
| `Int` | `Int` |
| `Long` | `Int64` |
| `Float`, `Double`, `Boolean`, `String` | `Float`, `Double`, `Bool`, `String` |
| `FloatArray`, `DoubleArray`, `IntArray` | `[Float]`, `[Double]`, `[Int]` (в Swift сравниваются по значению, в Kotlin — по ссылке; это отличие допустимо) |
| `T?` | `T?` |
| `Any` | `AnyHashable` или конкретный протокол — по месту |
| `fun interface L { fun on(x: X) }` | `public typealias L = @Sendable (X) -> Void` |
| `interface` порта с `suspend fun` | `public protocol P: Sendable` с `async`-методами; методы с телом по умолчанию — расширение протокола |
| `Flow<T>` | `AsyncStream<T>` |
| `StateFlow<T>` | `StateFlow<T>` из `CoreConcurrency` |

## Выражения

| Kotlin | Swift |
| --- | --- |
| `require(c) { "m" }`, `check(c) { "m" }` | `precondition(c, "m")` |
| `x.copy(a = 1)` | `var y = x; y.a = 1` |
| `E.entries` | `E.allCases` |
| `e.ordinal` | индекс в `allCases`; если нужен — свойство `ordinal` у enum |
| `0f`, `1L`, `2.0` | `0`, `1`, `2.0` с типом из контекста |
| `String.format(Locale.ROOT, "%.Nf", x)` | `formatFixed(x, N)` из `KotlinSupport.swift`: Java округляет кратчайшую десятичную запись половиной вверх (262.5 → «263»), printf — двоичное значение к чётному («262») |
| `String.format(Locale.ROOT, …)` с другими спецификаторами | `String(format: …, locale: Locale(identifier: "en_US_POSIX"))`; дробные числа — проверить округление по строке выше |
| `String.format(…)` без локали | `String(format: …, locale: .current)` — Kotlin берёт локаль устройства |
| `Regex("…")` | `Regex` Swift (или `NSRegularExpression`), с тем же шаблоном |
| `sortedBy`, `sortedWith` | стабильная сортировка (`stableSorted`): сортировки Kotlin стабильны, `sort` Swift — не гарантированно |
| `mapOf(a to 1)`, `setOf(x)` | литералы `["a": 1]`, `[x]` с типом `LinkedHashMap`/`LinkedHashSet`; повторный ключ, как в Kotlin, оставляет последнее значение на первом месте |
| `toMap()`, `associate { }` | `LinkedHashMap(pairs)` |
| `groupBy { }` | `LinkedHashMap(grouping: list, by: { })` |
| `map + other`, `map - key` | `map.merging(other)`; `var m = map; m.removeValue(forKey: key)` |
| `set + other`, `set - other` | `set.union(other)`, `set.subtracting(other)` |
| `===` | сравнение `ObjectIdentifier` или явный id |
| `kotlin.math.*` | `Foundation`: `sqrt`, `atan2`, `abs`… |

Осторожно:
- `Int` Kotlin 32-битный и переполняется молча, `Int` Swift 64-битный и при
  переполнении падает. Где Kotlin рассчитывает на переполнение (хеши), нужны `&+`, `&*`.
- Перевод `NaN` или бесконечности в `Int` в Swift — падение, в Kotlin — 0 или
  предел. Проверять там, где значение может быть таким.
- Индексы строк в Kotlin — UTF-16. Где код считает позиции символов (поиск,
  подсветка), использовать `utf16`.
- `equals` data-класса Kotlin сравнивает `Double` и `Float` через `compare`: `NaN`
  равно `NaN`, а `0.0` не равно `-0.0`. Синтезированный `==` Swift — наоборот. Где
  такое значение может попасть в состояние, которое сравнивается (пропуск
  неизменённого состояния), это отличие записывается в журнал.
- `"abc".contains("")` в Kotlin — `true`, в Swift с Foundation — `false`: пустую
  строку проверять явно.
- `\d`, `\s` и `\w` в регулярных выражениях на Android всегда Unicode, как и в
  `Regex` Swift: там `java.util.regex` работает на ICU (на настольной JVM эти классы —
  только ASCII, поэтому модульные тесты Kotlin разницы не покажут). Для текста,
  который вводит человек, ничего ограничивать не нужно: пробел японской раскладки
  (U+3000) тоже делит слова. `.asciiOnlyDigits()` оставляем там, где число дальше
  разбирает `Int(_:)`, который цифр Unicode не понимает.

## Корутины, use case и их тесты

| Kotlin | Swift |
| --- | --- |
| `class XUseCase(private val a: A) { operator fun invoke(…) }` | `public final class XUseCase: Sendable` с `let`-полями и `public func callAsFunction(…)`; изменяемые поля — в `Mutex` (Synchronization) |
| `suspend fun` | `async`; вызов порта ядра или хранилища — `await` |
| `CoroutineScope` в конструкторе, `scope.launch { }` | `AppScope`, `scope.launch { }` |
| `Job`, `job.cancel()`, `job.join()` | `Task<Void, Never>`, `task.cancel()`, `await task.value` |
| `Mutex` (kotlinx), `withLock` | `AsyncLock` (`await lock.withLock { }`); actor не годится — он реентерабелен на `await` |
| `CompletableDeferred` для ответа пользователя | `PromptSlot`: `await slot.ask { <выставить вопрос в состояние> }` — слот слушает до того, как вопрос показан, как Kotlin заводит `CompletableDeferred` до `update`, и ответ, данный сразу, не теряется. Где Kotlin завершает `CompletableDeferred` до `await` (сигнал «началось»), в тесте нужен свой одноразовый `Deferred` |
| `Deferred<T>`, который возвращает use case | `Task<T, Never>`, в тесте — `await task.value` |
| `synchronized`, `@Volatile`, атомики | `Mutex` / `Atomic` (Synchronization); не держать через `await` |
| `state.first { }` | `try await state.first { }` (`StateFlow.first(where:)`) |
| `state.map { }.distinctUntilChanged().collect { }` | `for await x in state.changes(of: { … })` |
| `combine(a, b) { x, y -> … }.distinctUntilChanged().collect { }` двух или трёх `StateFlow` | `for await r in combine(a, b) { x, y in … }` |
| `withTimeoutOrNull(ms) { }` | `await withTimeoutOrNull(.milliseconds(ms)) { }` |
| `delay(ms)` | `do { try await Task.sleep(for: .milliseconds(ms)) } catch { return }` |
| `withContext(Dispatchers.IO) { }` | убирается: порты асинхронны, тяжёлое делает поток ядра |

Отмена. В Kotlin приостановка (`withContext`, `delay`, `first`) бросает
`CancellationException`, если задачу отменили, и код после неё не выполняется. В
Swift `await` порта возвращается как обычно. Поэтому там, где задачу может отменить
другой вызов (поле `Job`, которое следующий запрос отменяет), после каждого `await`
до записи результата стоит `if Task.isCancelled { return }`. `catch (e:
CancellationException) { throw e }` Kotlin — то же правило.

Тесты use case:
- `CoroutineScope(Dispatchers.Unconfined)` — `AppScope(immediate: true)`: запущенная
  работа идёт сразу и, пока ничего не ждёт по-настоящему, заканчивается до возврата
  `launch` (`Task.immediate`, macOS 26 и iOS 26);
- фейки портов — `final class …: @unchecked Sendable`, не actor: вызов actor — это
  ожидание, и немедленная задача остановилась бы на нём;
- где задача всё же ждёт (подписчик `StateFlow`, `first`, `PromptSlot`), перед
  проверкой — `await scope.idle()`;
- `runBlocking { }` — тест `async`; `assertEquals` — `#expect`, `checkNotNull` —
  `try #require`; тестов столько же и с теми же именами (в lowerCamel).

## Compose → SwiftUI

Облик — OrcaSlicer (цвета, шрифт, значки, компоненты дизайн-системы), показ —
как в iOS: листы, меню, алерты, навигация. Диалог — ViewModifier с именем
composable и расширение `View` с тем же именем со строчной буквы; он показан,
пока задано значение (`value:`, `nil` скрывает) или `isPresented: true`.
Закрытие пользователем (смахивание, касание рядом) — `onDismissRequest`; после
него диалог не показывается снова, пока значение не изменится. Содержимое
`orcaSheet`, `orcaFullScreenDialog` и `orcaPickerSheet` не задаёт своих
`presentationDetents`, `presentationSizing` и `presentationBackground`: их
задаёт модификатор.

| Compose | SwiftUI |
| --- | --- |
| `AlertDialog` с заголовком, текстом и кнопками | `.alert`: `dialogAlert(_:value:actions:message:)` (`core/ui/Sources/compose/Dialogs.swift`) |
| `AlertDialog` с формой, `Dialog` | `DialogSheet` (заголовок и кнопки в панели навигации) в `dialogSheet(value:onDismissRequest:content:)` |
| `ModalBottomSheet` | `BottomSheet(detents:)` в `dialogSheet(…)`; `skipPartiallyExpanded = true` — `detents: [.large]` |
| `OrcaSheet(onDismissRequest, dialogWidth, skipPartiallyExpanded) { … }` | `.orcaSheet(value:onDismissRequest:dialogWidth:skipPartiallyExpanded:) { … }` (или `isPresented:`), в замыкании — дети колонки Kotlin. Телефон: лист с detents `[.medium, .large]` (`[.large]` при `skipPartiallyExpanded`) и индикатором; широкое окно: лист шириной `dialogWidth` посреди окна, по высоте содержимого (iPhone в альбомной ориентации iOS всё равно показывает на весь экран). Диалог, который Kotlin перевёл с `ModalBottomSheet` на `OrcaSheet`: `dialogSheet(…) { BottomSheet(detents:) { … } }` → `orcaSheet(…, dialogWidth:, skipPartiallyExpanded:) { … }` без `BottomSheet` |
| `OrcaFullScreenDialog(onDismissRequest, width, height) { … }` | `.orcaFullScreenDialog(value:onDismissRequest:width:height:) { … }` (или `isPresented:`): телефон — `fullScreenCover`, широкое окно — лист `width × height` посреди окна. Диалог, который Kotlin перевёл с `Dialog` на `OrcaFullScreenDialog`: `dialogSheet(…) { FullScreenDialog { … } }` → `orcaFullScreenDialog(…, width:, height:) { FullScreenDialog { … } }`, и `FullScreenDialog` оставляет себе `NavigationStack` и панель, без своих `presentation…` |
| `OrcaPickerSheet(anchor, onDismissRequest, title, skipPartiallyExpanded, minPopupWidth) { … }`, `rememberOrcaPickerAnchor()`, `Modifier.orcaPickerAnchor(anchor)` | `@State private var anchor = rememberOrcaPickerAnchor()`; у поля `.orcaPickerAnchor(anchor)`; у вида того же окна или листа — `.orcaPickerSheet(value:anchor:onDismissRequest:title:skipPartiallyExpanded:minPopupWidth:) { … }` (или `isPresented:`). Телефон или нет поля — лист `OrcaSheet` с заголовком; широкое окно — popover iOS у поля, не уже поля и `minPopupWidth`. Заголовок — параметр `title`, а не текст в содержимом |
| `currentOrcaWindowLayout()`, `currentOrcaWindowTall()`, `currentOrcaSidebarDocked()` | `@Environment(\.orcaWindowLayout)`, `\.orcaWindowTall`, `\.orcaSidebarDocked`; их задаёт `orcaWindowLayout()` у корня |
| `DropdownMenu` | данные `OrcaMenuElement` из `@OrcaMenuBuilder`, открытые как меню iOS |
| `remember(value) { mutableStateOf(…) }` | состояние хранит и значение, для которого оно создано: `@State var edited: (shown: String, text: String)?`, а `body` берёт его, только пока `shown` совпадает (`PositionField` в `PrepareScreen.swift`). Не `onChange(of: value) { text = value }`, см. ниже |

**`onChange(of:)` срабатывает не чаще раза за кадр.** Второе изменение в том же кадре
SwiftUI теряет, в журнале остаётся «onChange(of:) action tried to update multiple times
per frame». Поле, которое так копирует значение к себе, показывает старое число, пока
значение не изменится снова: так отставали поля окон «Масштаб» и «Перемещение». Всё, что
выводится из входных значений, считается в `body`; `onChange` остаётся для действий,
которым пропуск не вредит.

**Касание рамки поля — `.editsFieldOnTap($focused)`**, а не `.onTapGesture { focused = true }`
(`core/designsystem/Sources/component/FieldTouch.swift`). SwiftUI может молча отказать в
фокусе: после двух заходов в «Просмотр» с окном фигуры между ними `focused = true`
оставалось `false`, и касание рамки рядом с текстом не открывало клавиатуру. Модификатор
отдаёт фокус самому полю через UIKit, как касание текста. Проверяет это
`SettingsScenarios/testParts`.

**Большие состояния.** `data class` Kotlin держит ссылки, а `struct` Swift — сами поля.
Состояние из сотни полей занимает килобайты, и отладочная сборка копирует его на стек при
каждом вызове и замыкании; стек кооперативного потока — 544 КБ, и приложение падало при
запуске. Тяжёлые поля таких состояний — `@Boxed` (`core/model/Sources/Boxed.swift`).

## Модули и зависимости

- `CoreModel` — только `Foundation` и `OrderedCollections`; ни UIKit, ни SwiftUI,
  ни C++.
- Порты (`SlicingAPI`, `StorageAPI`) зависят только от `CoreModel`.
- Чистые модули (`CoreModel`, `CoreConcurrency`, `Domain`, порты, `NetworkPrintHost`)
  собираются и тестируются на Mac (`swift test`).

## Проверка переноса

- Модуль собирается; тесты Kotlin перенесены и проходят, их столько же.
- Сценарий UI снимает экран через `XCUIScreen.main.drawnScreenshot()`: он ждёт, пока холст
  дорисует кадр (`canvas.drawing` → `canvas`). OpenGL ES в симуляторе программный, и первый
  кадр с кубом на весь экран занял 2,75 с; обычный `screenshot()` показал бы прошлый кадр.
  Обычный снимок — только в обработчике отказа `record(_:)`.
- Журнал `docs/port-ledger.json`: файл — `done`, путь Swift, коммит Android, число тестов.
- В восьми больших файлах журнал ведёт объявления по отдельности.
