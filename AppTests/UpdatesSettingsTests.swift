import AppKit
@testable import Solvr
import SwiftUI
import Testing

struct UpdaterTestError: Error {}

@MainActor
final class TestUpdater: Updater {
    var installedVersion = "0.2.0"
    var isAvailable = false
    var canCheck = true
    var isAutomaticUpdatesOn = true
    weak var delegate: (any UpdaterDelegate)?
    var startError: Error?
    private(set) var startCount = 0
    private(set) var checkCount = 0
    private(set) var restartCount = 0
    private(set) var automaticUpdatesValues: [Bool] = []

    func start() throws {
        startCount += 1
        if let startError {
            throw startError
        }
    }

    func check() {
        checkCount += 1
    }

    func restartToUpdate() {
        restartCount += 1
    }

    func setAutomaticUpdates(_ isOn: Bool) {
        automaticUpdatesValues.append(isOn)
        isAutomaticUpdatesOn = isOn
    }
}

@MainActor
final class UpdateModelProbe {
    let coordinator: AccessCoordinator
    private(set) var didOpenSettings = false

    init(defaultsSuite: String = "dev.adeonir.labs.AppTests.UpdateModelProbe") throws {
        let defaults = try #require(UserDefaults(suiteName: defaultsSuite))
        defaults.removePersistentDomain(forName: defaultsSuite)
        coordinator = AccessCoordinator(
            presentation: TestMainWindowPresentation(),
            hotkeys: TestHotkeyRegistration(),
            loginItem: TestLoginItem(),
            menuBarIcon: TestMenuBarIcon(),
            defaults: defaults
        )
        coordinator.openSettings = { [weak self] in self?.didOpenSettings = true }
    }
}

@MainActor
@Suite(.serialized)
struct UpdatesSettingsTests {
    private func accessibilityElement(identifier: String, in view: HostedView) -> NSObject? {
        let setAttribute = Selector(("accessibilitySetValue:forAttribute:"))
        NSApp.perform(setAttribute, with: true as NSNumber, with: "AXEnhancedUserInterface")
        defer { NSApp.perform(setAttribute, with: false as NSNumber, with: "AXEnhancedUserInterface") }
        view.window.contentView?.layoutSubtreeIfNeeded()
        func collect(_ element: NSObject) -> [NSObject] {
            let children = element.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
            return [element] + children.flatMap(collect)
        }
        return view.window.contentView
            .map { collect($0).first { $0.value(forKey: "accessibilityIdentifier") as? String == identifier } } ?? nil
    }

    private func makeUpdater(available: Bool = false) -> TestUpdater {
        let updater = TestUpdater()
        updater.isAvailable = available
        return updater
    }

    @Test func updatesTabShowsTheInstalledVersionTheCheckButtonAndTheOption() {
        let model = UpdateModel(updater: makeUpdater())
        let view = HostedView(UpdatesSettingsView(model: model))

        #expect(model.installedVersion == "0.2.0")
        #expect(view.texts.contains("Solvr 0.2.0"))
        #expect(view.texts.contains("Check for Updates…"))
        #expect(view.texts.contains("Automatic Updates"))
    }

    @Test func updatesTabShowsNoUpdateState() {
        let model = UpdateModel(updater: makeUpdater())
        let view = HostedView(UpdatesSettingsView(model: model))

        #expect(model.state == .idle)
        let stateTexts = [
            "Checking for updates…",
            "Solvr is up to date.",
            "Could not check for updates.",
            "Solvr 0.3.0 needs a newer version of macOS.",
            "Solvr 0.3.0 is ready to install."
        ]
        for text in stateTexts {
            #expect(!view.texts.contains(text))
        }
    }

    @Test func anUnavailableUpdaterLeavesTheButtonAndTheOptionDisabled() {
        let updater = makeUpdater()
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        let checkButton = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        let automaticUpdatesToggle = accessibilityElement(identifier: AccessibilityIdentifiers.updatesAutomaticUpdatesToggle, in: view)

        #expect(!model.canCheckForUpdates)
        #expect(!model.canSetAutomaticUpdates)
        #expect(model.isAutomaticUpdatesOn)
        #expect(checkButton?.value(forKey: "accessibilityLabel") as? String == "Check for Updates…")
        #expect((checkButton?.value(forKey: "accessibilityEnabled") as? NSNumber)?.boolValue == false)
        #expect(automaticUpdatesToggle?.value(forKey: "accessibilityRole") as? String == "AXCheckBox")
        #expect((automaticUpdatesToggle?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue == true)
        #expect((automaticUpdatesToggle?.value(forKey: "accessibilityEnabled") as? NSNumber)?.boolValue == false)
    }

    @Test func anUnavailableUpdaterRunsNoOperation() {
        let updater = makeUpdater()
        let model = UpdateModel(updater: updater)

        model.checkForUpdates()
        model.setAutomaticUpdates(true)

        #expect(updater.startCount == 0)
        #expect(updater.checkCount == 0)
        #expect(updater.automaticUpdatesValues.isEmpty)
    }

    @Test func theMenuCommandOpensSettingsOnUpdatesAndRunsTheSameCheckAsTheButton() throws {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let probe = try UpdateModelProbe()
        let commands = MainWindowCommands(access: probe.coordinator, updateModel: model)

        commands.checkForUpdates()

        #expect(probe.coordinator.selectedSettingsTab == .updates)
        #expect(probe.didOpenSettings)
        #expect(updater.checkCount == 1)

        model.checkForUpdates()

        #expect(updater.checkCount == 2)
    }

    @Test func theMenuCommandStartsNoCheckWhenUpdatingIsUnavailable() throws {
        let updater = makeUpdater()
        let model = UpdateModel(updater: updater)
        let probe = try UpdateModelProbe()
        let commands = MainWindowCommands(access: probe.coordinator, updateModel: model)

        commands.checkForUpdates()

        #expect(probe.coordinator.selectedSettingsTab == .updates)
        #expect(probe.didOpenSettings)
        #expect(updater.checkCount == 0)
    }

    @Test func everyBuildUsesTheUnavailableUpdater() {
        let delegate = SolvrApplicationDelegate()

        #expect(!delegate.updateModel.canCheckForUpdates)
        #expect(!delegate.updateModel.canSetAutomaticUpdates)
        #expect(delegate.updateModel.isAutomaticUpdatesOn)
    }
}
