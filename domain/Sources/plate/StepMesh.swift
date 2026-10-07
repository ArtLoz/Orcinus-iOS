import CoreConcurrency
import CoreModel
import Foundation
import SlicingAPI

/// StepMeshDialog: a load or a replacement that reads a STEP file asks how to
/// mesh it before it goes on, while the Preferences' "Show options when
/// importing STEP file" is on; the dialog counts the triangles the file makes
/// with its values. The question waits on the plate for its answer, as the
/// desktop app's modal dialog waits. OK writes the values into the app
/// configuration, as the dialog's OK does, and "Don't show again" turns the
/// preference off.
public final class StepMeshPrompt: Sendable {
    private let inspector: PlateInspector
    private let preferences: AppPreferences
    private let repository: PlateRepository

    public init(inspector: PlateInspector, preferences: AppPreferences, repository: PlateRepository) {
        self.inspector = inspector
        self.preferences = preferences
        self.repository = repository
    }

    private let reply = PromptSlot<StepMeshChoice>()

    /// The options the user chose for [source], which the dialog opens with [options]; null for Cancel.
    public func ask(_ source: ModelPath, _ options: StepMeshOptions) async -> StepMeshOptions? {
        repository.update { $0.stepMesh = StepMeshQuestion(source: source, options: options) }
        let choice = await reply.ask()
        repository.update { $0.stepMesh = nil }
        // Kotlin's await() throws for a cancelled load, past its finally.
        if Task.isCancelled { return nil }
        guard let choice else {
            // StepMeshDialog::stop_task(), and its file goes with it.
            await inspector.releaseStepFile()
            return nil
        }
        if choice.dontShowAgain { _ = await preferences.set(AppConfigKeys.enableStepMeshSetting, "false") }
        _ = await preferences.set(AppConfigKeys.isSplitCompound, choice.options.splitCompound ? "true" : "false")
        _ = await preferences.set(
            AppConfigKeys.linearDefletion,
            String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), choice.options.linearDeflection)
        )
        _ = await preferences.set(
            AppConfigKeys.angleDefletion,
            String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), choice.options.angleDeflection)
        )
        return choice.options
    }

    /// The dialog's OK with [choice], or Cancel with null.
    public func answer(_ choice: StepMeshChoice?) {
        reply.answer(choice)
    }

    /// StepMeshDialog::update_mesh_number_text(): the triangles the file makes
    /// at these deflections; a new count stops the one before, which then
    /// gives 0.
    public func triangleCount(_ linearDeflection: Double, _ angleDeflection: Double) async -> Int64 {
        guard let source = repository.state.value.stepMesh?.source else { return 0 }
        await inspector.stopStepTriangleCount()
        return await inspector.stepTriangleCount(source: source, linearDeflection: linearDeflection, angleDeflection: angleDeflection)
    }
}
