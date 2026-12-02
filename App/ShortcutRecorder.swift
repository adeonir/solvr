import AppKit
import Core
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
    let title: String
    let coordinator: AccessCoordinator

    func makeNSView(context _: Context) -> ShortcutRecorderButton {
        ShortcutRecorderButton(coordinator: coordinator)
    }

    func updateNSView(_ button: ShortcutRecorderButton, context: Context) {
        button.title = title
        button.isBordered = !context.environment.settingsFieldDrawsBorder
        button.setAccessibilityValue(title)
    }
}

final class ShortcutRecorderButton: NSButton {
    private let coordinator: AccessCoordinator
    private var keyMonitor: Any?

    init(coordinator: AccessCoordinator) {
        self.coordinator = coordinator
        super.init(frame: .zero)
        bezelStyle = .push
        setAccessibilityIdentifier(AccessibilityIdentifiers.globalHotkeyField)
        target = self
        action = #selector(startRecording)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignKey(_:)),
            name: NSWindow.didResignKeyNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override func resignFirstResponder() -> Bool {
        endRecording()
        return super.resignFirstResponder()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            endRecording()
        }
    }

    override func keyDown(with event: NSEvent) {
        if !coordinator.handleHotkeyFieldKey(Shortcut(event)) {
            super.keyDown(with: event)
        }
    }

    @objc private func startRecording() {
        guard keyMonitor == nil else { return }
        window?.makeFirstResponder(self)
        coordinator.startRecordingHotkey()
        // A monitor takes the key before a menu or the window can act on it as a key equivalent.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            coordinator.handleHotkeyFieldKey(Shortcut(event))
            stopListening()
            return nil
        }
    }

    @objc private func windowDidResignKey(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        endRecording()
    }

    private func endRecording() {
        guard keyMonitor != nil else { return }
        stopListening()
        coordinator.cancelRecordingHotkey()
    }

    private func stopListening() {
        guard let keyMonitor else { return }
        NSEvent.removeMonitor(keyMonitor)
        self.keyMonitor = nil
    }
}

private extension Shortcut {
    init(_ event: NSEvent) {
        let flags: [(NSEvent.ModifierFlags, Modifiers)] = [
            (.control, .control), (.option, .option), (.shift, .shift), (.command, .command)
        ]
        let held = flags.filter { event.modifierFlags.contains($0.0) }.map(\.1)
        self.init(keyCode: event.keyCode, modifiers: Modifiers(held))
    }
}
