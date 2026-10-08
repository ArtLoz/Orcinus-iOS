// Port of :feature:about NetworkTestScreen.kt of the Android version.

import CoreConcurrency
import CoreDesignSystem
import CoreModel
import CoreUI
import Domain
import Foundation
import Observation
import SwiftUI

public struct NetworkTestUiState: Hashable, Sendable {
    public var version: String
    /// Null while it is read.
    public var system: String?
    /// The latest status of each test, which its line shows; none before it ran ("N/A").
    public var results: LinkedHashMap<NetworkTest, String>
    /// "Log Info": every status with its time.
    public var log: String

    public init(
        version: String = "",
        system: String? = nil,
        results: LinkedHashMap<NetworkTest, String> = [:],
        log: String = ""
    ) {
        self.version = version
        self.system = system
        self.results = results
        self.log = log
    }
}

/// NetworkTestDialog: its buttons start the requests, which go on while the
/// page shows; leaving it ends them, as closing the dialog waits for them.
///
/// iOS: the use case runs a test off the main actor and reports from there;
/// its reports come to the main actor through a stream, in their order, as
/// Kotlin's run on the main thread reports there.
@MainActor
@Observable
public final class NetworkTestViewModel {
    private let networkTest: NetworkTestUseCase
    // LocalDateTime::now in Kotlin: the time the device's time zone tells.
    private let now: () -> Date

    private let viewModelScope = AppScope()

    /// Kotlin's mutableState and the state the screen collects from it.
    public private(set) var state: NetworkTestUiState

    /// m_in_testing: the tests whose request runs.
    private var testing = Set<NetworkTest>()

    public init(networkTest: NetworkTestUseCase, now: @escaping () -> Date = { Date() }) {
        self.networkTest = networkTest
        self.now = now
        state = NetworkTestUiState(version: networkTest.version)
        viewModelScope.launch { @MainActor [weak self, networkTest] in
            let system = await networkTest.systemVersion()
            guard let self, !Task.isCancelled else { return }
            state.system = system
        }
    }

    deinit {
        viewModelScope.cancelAll()
    }

    /// "Start Test Multi-Thread" (start_all_job()): both requests at once.
    public func startAll() {
        start(.orca)
        start(.bing)
    }

    /// "Start Test Single-Thread" (start_all_job_sequence()): Bing, then GitHub.
    public func startSequence() {
        let bing = run(.bing)
        let orca = run(.orca)
        viewModelScope.launch { @MainActor [weak self] in
            self?.report(nil, "start_test_sequence")
            await bing()
            if Task.isCancelled { return }
            await orca()
            if Task.isCancelled { return }
            self?.report(nil, "end_test_sequence")
        }
    }

    /// "Test OrcaSlicer (GitHub)" (start_test_github_thread()), which waits for
    /// a request of GitHub that runs, and "Test bing.com" (start_test_bing_thread()).
    public func start(_ test: NetworkTest) {
        if test == .orca && testing.contains(test) { return }
        viewModelScope.launch(run(test))
    }

    /// iOS: the run of `test`, which holds the view model weakly, so that
    /// leaving the page ends the view model and so the run, as clearing
    /// Kotlin's view model cancels its viewModelScope.
    private func run(_ test: NetworkTest) -> @MainActor @Sendable () async -> Void {
        let networkTest = networkTest
        return { [weak self] in
            self?.testing.insert(test)
            defer { self?.testing.remove(test) }
            let (reports, reporter) = AsyncStream.makeStream(of: NetworkTestReport.self)
            await withDiscardingTaskGroup { group in
                group.addTask {
                    await networkTest.run(test) { @Sendable test, info in reporter.yield(NetworkTestReport(test: test, info: info)) }
                    reporter.finish()
                }
                for await next in reports {
                    self?.report(next.test, next.info)
                }
            }
        }
    }

    /// EVT_UPDATE_RESULT: the test's line shows the status, and the log gets it after the time.
    private func report(_ test: NetworkTest?, _ info: String) {
        let line = Self.time.string(from: now()) + ":" + info + "\n"
        if let test {
            state.results[test] = info
        }
        state.log += line
    }

    // The companion object.

    // std::put_time()'s "%a %b %d %H:%M:%S" in the C locale.
    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE MMM dd HH:mm:ss"
        return formatter
    }()
}

/// iOS: a status the use case reports, on its way to the main actor.
private struct NetworkTestReport: Sendable {
    let test: NetworkTest?
    let info: String
}

/// OrcaSlicer's Network Test (NetworkTestDialog) as a page: its start buttons,
/// the basic information, a line for each test with its own button, and the
/// log. Its "Export Log" and "DNS Server:", which the dialog hides, are left out.
struct NetworkTestRoute: View {
    let viewModel: NetworkTestViewModel
    @Environment(\.orcaCatalog) private var catalog

    var body: some View {
        let state = viewModel.state
        let notAvailable = catalog.translate("N/A")
        AboutPage(title: catalog.translate("Network Test")) {
            FlowRow(horizontalSpacing: 8, verticalSpacing: 8) {
                OrcaButton(catalog.translate("Start Test Multi-Thread"), onClick: { viewModel.startAll() })
                OrcaButton(catalog.translate("Start Test Single-Thread"), onClick: { viewModel.startSequence() }, style: .regular)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .pageContent()
            SectionTitle(catalog.translate("Basic Info"))
            InfoLine(title: catalog.translate("OrcaSlicer Version:"), value: state.version)
            InfoLine(title: catalog.translate("System Version:"), value: state.system ?? notAvailable)
            // The dialog's grid: GitHub first, then Bing.
            TestLine(
                button: catalog.translate("Test OrcaSlicer (GitHub)"),
                title: catalog.translate("Test OrcaSlicer (GitHub):"),
                result: state.results[.orca] ?? notAvailable,
                onTest: { viewModel.start(.orca) }
            )
            TestLine(
                button: catalog.translate("Test bing.com"),
                title: catalog.translate("Test bing.com:"),
                result: state.results[.bing] ?? notAvailable,
                onTest: { viewModel.start(.bing) }
            )
            SectionTitle(catalog.translate("Log Info"))
            LogText(log: state.log)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .pageContent()
        }
    }
}

/// The text control the dialog appends to, scrolled to its end: as tall as
/// the log between its least and greatest heights, past which it scrolls,
/// and scrolling sideways along its lines.
private struct LogText: View {
    let log: String
    @State private var height: CGFloat = 0
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        let colors = theme.colors
        ScrollViewReader { scroll in
            ScrollView([.vertical, .horizontal]) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(log)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(colors.text)
                        .textSelection(.enabled)
                        .padding(8)
                    Color.clear
                        .frame(width: 1, height: 1)
                        .id(logEnd)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .defaultScrollAnchor(.topLeading, for: .alignment)
            .frame(height: min(max(height, logMinHeight), logMaxHeight))
            .frame(maxWidth: .infinity)
            .overlay { theme.shapes.compact.strokeBorder(colors.border, lineWidth: 1) }
            .onChange(of: log) {
                withAnimation { scroll.scrollTo(logEnd, anchor: .bottomLeading) }
            }
        }
    }
}

/// A line of "Basic Info": its title and its value.
private struct InfoLine: View {
    let title: String
    let value: String
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                .font(theme.typography.body14)
                .foregroundStyle(theme.colors.textSide)
            Text(value)
                .font(theme.typography.body14)
                .foregroundStyle(theme.colors.text)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .pageContent()
    }
}

/// A test's line of the grid: its title over the latest status, and its button
/// under them, as the button's text is too long to share a phone's width; a
/// larger window puts the button before them, as the dialog's grid does.
private struct TestLine: View {
    let button: String
    let title: String
    let result: String
    let onTest: () -> Void
    @Environment(\.orcaWindowLayout) private var layout
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        Group {
            if layout == .compact {
                VStack(alignment: .leading, spacing: 0) {
                    texts
                    OrcaButton(button, onClick: onTest, style: .regular)
                        .padding(.top, 8)
                }
            } else {
                HStack(spacing: 0) {
                    OrcaButton(button, onClick: onTest, style: .regular)
                        .orcaButtonFillsWidth()
                        .frame(width: testButtonWidth)
                    VStack(alignment: .leading, spacing: 0) { texts }
                        .padding(.leading, 16)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .pageContent()
    }

    @ViewBuilder private var texts: some View {
        Text(title)
            .font(theme.typography.body15)
            .foregroundStyle(theme.colors.text)
        Text(result)
            .font(theme.typography.body13)
            .foregroundStyle(theme.colors.textSide)
            .padding(.top, 2)
    }
}

/// The tests' buttons are one width, as the column of the dialog's grid.
private let testButtonWidth: CGFloat = 240

private let logMinHeight: CGFloat = 160
private let logMaxHeight: CGFloat = 360

/// iOS: the end of the log, which a new status scrolls to.
private let logEnd = "logEnd"
