import SwiftUI

/// The tabs of the Settings window. Every tab takes one shared height, which moves to the height of the content
/// of the selected tab, because the window otherwise changes its size in one step.
struct SettingsTabs: View {
    let access: AccessCoordinator
    let updateModel: UpdateModel
    let telemetry: TelemetryRecorder

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentHeights: [SettingsTab: CGFloat] = [:]
    @State private var height: CGFloat?

    var body: some View {
        TabView(selection: Binding(
            get: { access.selectedSettingsTab },
            set: { access.selectedSettingsTab = $0 }
        )) {
            sized(PrecisionSettingsView(access: access, telemetry: telemetry), for: .general)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            sized(AppearanceSettingsView(telemetry: telemetry), for: .appearance)
                .tabItem { Label("Appearance", systemImage: "circle.lefthalf.filled") }
                .tag(SettingsTab.appearance)
            sized(UpdatesSettingsView(model: updateModel), for: .updates)
                .tabItem {
                    Label("Updates", systemImage: "arrow.down.circle")
                        .accessibilityIdentifier(AccessibilityIdentifiers.updatesTab)
                }
                .tag(SettingsTab.updates)
        }
        .onChange(of: access.selectedSettingsTab) { resize() }
    }

    private func sized(_ content: some View, for tab: SettingsTab) -> some View {
        content
            .scrollDisabled(true)
            .scrollIndicators(.never)
            .scrollEdgeEffectHidden(true, for: .top)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { newHeight in
                contentHeights[tab] = newHeight
                resize()
            }
            .modifier(AnimatedHeight(height: height))
    }

    private func resize() {
        guard let target = contentHeights[access.selectedSettingsTab], target != height else { return }
        withAnimation(height == nil || reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            height = target
        }
    }
}

private struct AnimatedHeight: ViewModifier, @MainActor Animatable {
    var height: CGFloat?

    var animatableData: CGFloat {
        get { height ?? 0 }
        set { if height != nil { height = newValue } }
    }

    func body(content: Content) -> some View {
        content.frame(height: height, alignment: .top)
    }
}
