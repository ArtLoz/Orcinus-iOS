import SwiftUI

/// The Android version's component previews (ComponentPreviews.kt) with the same
/// texts, light and dark, for the app's gallery screen and Xcode's previews:
/// the pairs of screenshots compare them with the Android previews.
public struct OrcaComponentPreviews: View {
    private let dark: Bool

    public init(dark: Bool) {
        self.dark = dark
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ChromeAndButtonsPreview()
                    .frame(width: 420)
            }
        }
        .orcinusTheme(darkTheme: dark)
    }
}

private struct ChromeAndButtonsPreview: View {
    @Environment(\.orcaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrcaTabBar(
                tabs: [OrcaTab("Подготовка", icon: .tab3dActive), OrcaTab("Просмотр нарезки", icon: .tabPreviewActive)],
                selectedIndex: 0,
                onSelect: { _ in }
            ) {
                OrcaButton("Нарезать", onClick: {})
            }
            HStack(spacing: 8) {
                OrcaButton("Нарезать", onClick: {})
                OrcaButton("Отмена", onClick: {}, style: .regular)
                OrcaButton("Удалить", onClick: {}, style: .alert, size: .compact)
                OrcaIconButton(.cog, contentDescription: "", onClick: {})
            }
            .padding(12)
            HStack(spacing: 8) {
                OrcaButton("Выбор", onClick: {}, style: .regular, size: .choice)
                OrcaOutlinedButton("0.20mm Standard", onClick: {})
                OrcaButton("Недоступно", onClick: {}, enabled: false)
            }
            .padding(12)
        }
        .background(theme.colors.window)
    }
}

#Preview("Light") { OrcaComponentPreviews(dark: false) }
#Preview("Dark") { OrcaComponentPreviews(dark: true) }
