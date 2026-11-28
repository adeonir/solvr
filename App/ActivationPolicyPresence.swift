import AppKit

@MainActor
final class ActivationPolicyPresence: AppPresence {
    func showInDock() {
        guard NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
    }

    func showInMenuBar() {
        NSApp.setActivationPolicy(.accessory)
    }
}
