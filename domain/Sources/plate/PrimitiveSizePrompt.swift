import CoreConcurrency
import CoreModel
import SlicingAPI
import Synchronization

/// primitive_size() of GUI_ObjectList.cpp with interactive on: the size a
/// shape is added at, as an object or a part. It starts from the size the
/// user saved for the shape (AppConfig "primitive_size" section) and, while
/// "Show options when adding a primitive" is on, asks for it in
/// PrimitiveSizeDialog ([question]), which can save it as the default or turn
/// itself off.
public final class PrimitiveSizePrompt: Sendable {
    private let preferences: AppPreferences
    private let store: any AppConfigStore
    private let repository: any PlateRepository

    public init(preferences: AppPreferences, store: any AppConfigStore, repository: any PlateRepository) {
        self.preferences = preferences
        self.store = store
        self.repository = repository
    }

    private let state = StateFlow<PrimitiveSizeQuestion?>(nil)
    public var question: StateFlow<PrimitiveSizeQuestion?> { state }

    private let reply = PromptSlot<PrimitiveSizeAnswer?>()
    /// The question asked last, by number.
    private let asked = Mutex(0)

    /// The size of [shape] in primitive_size_fields() order; null when the dialog was cancelled, empty for a shape without one.
    public func size(_ shape: String) async -> [Double]? {
        let defaults = primitiveSizeFields(shape, repository.state.value.primitiveSide())
        if defaults.isEmpty { return [] }
        let saved: String = if case .success(let outcome) = await store.appConfigValues(keys: [shape], section: Self.primitiveSizeSection) {
            outcome.values[shape] ?? ""
        } else {
            ""
        }
        // Kotlin's call throws for a cancelled request.
        if Task.isCancelled { return nil }
        let fields = defaults.withSavedSize(saved)
        // AppConfig's default turns it on.
        let asks = preferences.values.value[AppConfigKeys.enablePrimitiveSizeDialog].map { AppConfigKeys.bool(value: $0) } ?? true
        if !asks { return fields.map(\.value) }
        let number = asked.withLock { number in
            number += 1
            return number
        }
        let answer = await reply.ask { state.update { $0 = PrimitiveSizeQuestion(shape: shape, fields: fields) } }
        // A question asked meanwhile, which cancelled this one, keeps its dialog.
        asked.withLock { latest in if latest == number { state.update { $0 = nil } } }
        guard let chosen = answer ?? nil else { return nil }
        if chosen.dontShowAgain { await preferences.set(AppConfigKeys.enablePrimitiveSizeDialog, "false") }
        if chosen.saveAsDefault {
            _ = await store.setAppConfigValue(key: shape, value: primitiveSizeText(chosen.values), section: Self.primitiveSizeSection)
        }
        return chosen.values
    }

    /// OK.
    public func answer(_ answer: PrimitiveSizeAnswer) {
        reply.answer(answer)
    }

    /// Cancel: the shape is not added.
    public func cancel() {
        reply.answer(nil)
    }

    private static let primitiveSizeSection = "primitive_size"
}
