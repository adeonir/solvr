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
        delegate?.updaterDidStartCheck()
    }

    func findNoNewerVersion() {
        delegate?.updaterDidFindNoNewerVersion()
    }

    func needNewerMacOS(version: String) {
        delegate?.updaterNeedsNewerMacOS(version: version)
    }

    func fail(message: String) {
        delegate?.updaterDidFail(message: message)
    }

    func showUpdateWindow() {
        delegate?.updaterDidShowUpdateWindow()
    }

    func becomeReadyToInstall(version: String) {
        delegate?.updaterIsReadyToInstall(version: version)
    }

    func finishCheck() {
        delegate?.updaterDidFinishCheck()
    }

    func changeAutomaticUpdatesInSparkleWindow(isOn: Bool) {
        isAutomaticUpdatesOn = isOn
        delegate?.updaterDidChangeAutomaticUpdates(isOn: isOn)
    }

    func restartToUpdate() {
        restartCount += 1
        delegate?.updaterDidStartCheck()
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

    private func shownTexts(_ view: HostedView) -> [String] {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        return view.texts
    }

    private func isEnabled(_ element: NSObject?) -> Bool {
        (element?.value(forKey: "accessibilityEnabled") as? NSNumber)?.boolValue ?? false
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

    @Test func updatesTabSeparatesTheVersionFromTheOption() throws {
        let model = UpdateModel(updater: makeUpdater())
        let texts = HostedView(UpdatesSettingsView(model: model)).texts

        let versionTitle = try #require(texts.firstIndex(of: "Version"))
        let version = try #require(texts.firstIndex(of: "Solvr 0.2.0"))
        let button = try #require(texts.firstIndex(of: "Check for Updates…"))
        let behaviorTitle = try #require(texts.firstIndex(of: "Behavior"))
        let option = try #require(texts.firstIndex(of: "Automatic Updates"))
        #expect(versionTitle < version)
        #expect(version < button)
        #expect(button < behaviorTitle)
        #expect(behaviorTitle < option)
    }

    @Test func updatesTabExplainsTheOptionBelowIt() throws {
        let model = UpdateModel(updater: makeUpdater())
        let texts = HostedView(UpdatesSettingsView(model: model)).texts

        let option = try #require(texts.firstIndex(of: "Automatic Updates"))
        let note = try #require(texts.firstIndex(
            of: "Checks for a new version once a day, downloads it in the background, and installs it when you quit Solvr."
        ))
        #expect(option < note)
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

    @Test func automaticUpdatesStartsOnAndShownOnInTheTab() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        _ = shownTexts(view)
        let toggle = accessibilityElement(identifier: AccessibilityIdentifiers.updatesAutomaticUpdatesToggle, in: view)

        #expect(model.isAutomaticUpdatesOn)
        #expect((toggle?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue == true)
        #expect(updater.automaticUpdatesValues.isEmpty)
    }

    @Test func aModelUsesTheAutomaticUpdatesValueStoredByTheUpdater() {
        let updater = makeUpdater(available: true)
        updater.isAutomaticUpdatesOn = false
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        _ = shownTexts(view)
        let toggle = accessibilityElement(identifier: AccessibilityIdentifiers.updatesAutomaticUpdatesToggle, in: view)

        #expect(!model.isAutomaticUpdatesOn)
        #expect((toggle?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue == false)
    }

    @Test func turningAutomaticUpdatesOffAndOnCallsTheUpdaterAndUpdatesTheTab() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        model.setAutomaticUpdates(false)
        _ = shownTexts(view)
        var toggle = accessibilityElement(identifier: AccessibilityIdentifiers.updatesAutomaticUpdatesToggle, in: view)
        #expect(updater.automaticUpdatesValues == [false])
        #expect(!model.isAutomaticUpdatesOn)
        #expect((toggle?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue == false)

        model.setAutomaticUpdates(true)
        _ = shownTexts(view)
        toggle = accessibilityElement(identifier: AccessibilityIdentifiers.updatesAutomaticUpdatesToggle, in: view)
        #expect(updater.automaticUpdatesValues == [false, true])
        #expect(model.isAutomaticUpdatesOn)
        #expect((toggle?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue == true)
    }

    @Test func withAutomaticUpdatesOffTheButtonAndTheMenuStillCheck() throws {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let probe = try UpdateModelProbe()
        let commands = MainWindowCommands(access: probe.coordinator, updateModel: model)
        let view = HostedView(UpdatesSettingsView(model: model))

        model.setAutomaticUpdates(false)
        let button = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(isEnabled(button))

        model.checkForUpdates()
        updater.findNoNewerVersion()
        updater.finishCheck()
        #expect(updater.checkCount == 1)
        #expect(model.state == .upToDate)

        commands.checkForUpdates()
        #expect(probe.coordinator.selectedSettingsTab == .updates)
        #expect(probe.didOpenSettings)
        #expect(updater.checkCount == 2)
        #expect(model.state == .checking)
    }

    @Test func turningAutomaticUpdatesOffKeepsAVersionReadyToInstall() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        updater.becomeReadyToInstall(version: "0.3.0")
        model.setAutomaticUpdates(false)

        #expect(!model.isAutomaticUpdatesOn)
        #expect(model.state == .ready(version: "0.3.0"))
        #expect(shownTexts(view).contains("Solvr 0.3.0 is ready to install."))
    }

    @Test func clearingTheSparkleCheckboxTurnsAutomaticUpdatesOffInTheTab() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        _ = shownTexts(view)
        #expect(model.isAutomaticUpdatesOn)

        updater.changeAutomaticUpdatesInSparkleWindow(isOn: false)
        _ = shownTexts(view)
        let toggle = accessibilityElement(identifier: AccessibilityIdentifiers.updatesAutomaticUpdatesToggle, in: view)

        #expect(!model.isAutomaticUpdatesOn)
        #expect((toggle?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue == false)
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

        updater.finishCheck()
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

    @Test func clickingCheckShowsCheckingAndDisablesTheButtonUntilTheCheckEnds() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        model.checkForUpdates()

        #expect(model.state == .checking)
        #expect(shownTexts(view).contains("Checking for updates…"))
        let checkingButton = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(!isEnabled(checkingButton))

        updater.findNoNewerVersion()

        #expect(model.state == .upToDate)
        #expect(shownTexts(view).contains("Solvr is up to date."))
        let resultButton = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(!isEnabled(resultButton))

        updater.finishCheck()

        #expect(model.state == .upToDate)
        let finishedButton = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(isEnabled(finishedButton))
    }

    @Test func aFailedCheckShowsTheReasonAndEnablesTheButtonAgain() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        let reason = "The Internet connection appears to be offline."

        model.checkForUpdates()
        updater.fail(message: reason)
        updater.finishCheck()

        #expect(model.state == .failed(message: reason))
        let texts = shownTexts(view)
        let heading = texts.firstIndex(of: "Could not check for updates.")
        let detail = texts.firstIndex(of: reason)
        #expect(heading != nil)
        #expect(detail != nil)
        if let heading, let detail {
            #expect(heading < detail)
        }
        #expect(!texts.contains("Solvr 0.3.0 is ready to install."))
        let button = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(isEnabled(button))
    }

    @Test func aNewerMacOSNeededShowsTheVersionInsteadOfUpToDate() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        model.checkForUpdates()
        updater.needNewerMacOS(version: "0.3.0")
        updater.finishCheck()

        #expect(model.state == .needsNewerMacOS(version: "0.3.0"))
        let texts = shownTexts(view)
        #expect(texts.contains("Solvr 0.3.0 needs a newer version of macOS."))
        #expect(!texts.contains("Solvr is up to date."))
    }

    @Test func anUpdateWindowLeavesTheTabWithoutStateWhenItCloses() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        model.checkForUpdates()
        updater.showUpdateWindow()

        #expect(model.state == .idle)
        let textsWhileShown = shownTexts(view)
        #expect(!textsWhileShown.contains("Checking for updates…"))
        #expect(!textsWhileShown.contains("Solvr is up to date."))

        updater.finishCheck()

        #expect(model.state == .idle)
        let textsAfterClose = shownTexts(view)
        #expect(!textsAfterClose.contains("Checking for updates…"))
        #expect(!textsAfterClose.contains("Solvr is up to date."))
        #expect(!textsAfterClose.contains("Could not check for updates."))
    }

    @Test func aDownloadedVersionShowsReadyToInstall() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        updater.becomeReadyToInstall(version: "0.3.0")

        #expect(model.state == .ready(version: "0.3.0"))
        #expect(shownTexts(view).contains("Solvr 0.3.0 is ready to install."))
    }

    @Test func aFailedCheckLeavesAReadyVersionInTheTab() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        updater.becomeReadyToInstall(version: "0.3.0")
        updater.fail(message: "The Internet connection appears to be offline.")
        updater.finishCheck()

        #expect(model.state == .ready(version: "0.3.0"))
        let texts = shownTexts(view)
        #expect(texts.contains("Solvr 0.3.0 is ready to install."))
        #expect(!texts.contains("Could not check for updates."))
    }

    @Test func aReadyVersionStaysUntilANewerOneIsReady() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        updater.becomeReadyToInstall(version: "0.3.0")

        updater.findNoNewerVersion()
        #expect(model.state == .ready(version: "0.3.0"))

        updater.needNewerMacOS(version: "0.4.0")
        #expect(model.state == .ready(version: "0.3.0"))

        updater.showUpdateWindow()
        #expect(model.state == .ready(version: "0.3.0"))

        updater.becomeReadyToInstall(version: "0.4.0")
        #expect(model.state == .ready(version: "0.4.0"))
    }

    @Test func theMenuCommandOpensAReadyVersionWithoutStartingACheck() throws {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let probe = try UpdateModelProbe()
        let commands = MainWindowCommands(access: probe.coordinator, updateModel: model)
        let view = HostedView(UpdatesSettingsView(model: model))
        updater.becomeReadyToInstall(version: "0.3.0")

        commands.checkForUpdates()

        #expect(probe.coordinator.selectedSettingsTab == .updates)
        #expect(probe.didOpenSettings)
        #expect(updater.checkCount == 0)
        #expect(model.state == .ready(version: "0.3.0"))
        #expect(shownTexts(view).contains("Solvr 0.3.0 is ready to install."))
    }

    @Test func clickingCheckDuringABackgroundCheckDefersTheManualCheck() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        updater.canCheck = false

        #expect(model.canCheckForUpdates)
        model.checkForUpdates()

        #expect(model.state == .checking)
        #expect(shownTexts(view).contains("Checking for updates…"))
        #expect(updater.checkCount == 0)
        let checkingButton = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(!isEnabled(checkingButton))

        updater.canCheck = true
        updater.finishCheck()

        #expect(updater.checkCount == 1)
        #expect(model.state == .checking)

        updater.findNoNewerVersion()
        updater.finishCheck()

        #expect(model.state == .upToDate)
        let finishedButton = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(isEnabled(finishedButton))
    }

    @Test func aBackgroundCheckThatLeavesAVersionReadyShowsReadyInsteadOfRunningTheManualCheck() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        updater.canCheck = false

        model.checkForUpdates()
        updater.becomeReadyToInstall(version: "0.3.0")
        updater.canCheck = true
        updater.finishCheck()

        #expect(updater.checkCount == 0)
        #expect(model.state == .ready(version: "0.3.0"))
        #expect(shownTexts(view).contains("Solvr 0.3.0 is ready to install."))
    }

    @Test func aDownloadedVersionShowsRestartToUpdateInPlaceOfCheckForUpdates() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        updater.becomeReadyToInstall(version: "0.3.0")

        let texts = shownTexts(view)
        #expect(texts.contains("Restart to Update"))
        #expect(!texts.contains("Check for Updates…"))
        let button = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(button?.value(forKey: "accessibilityLabel") as? String == "Restart to Update")
        #expect(isEnabled(button))
    }

    @Test func clickingRestartToUpdateCallsTheUpdaterAndKeepsTheReadyState() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        updater.becomeReadyToInstall(version: "0.3.0")

        model.restartToUpdate()

        #expect(updater.restartCount == 1)
        #expect(updater.checkCount == 0)
        #expect(model.state == .ready(version: "0.3.0"))
        let texts = shownTexts(view)
        #expect(texts.contains("Solvr 0.3.0 is ready to install."))
        #expect(texts.contains("Restart to Update"))
        #expect(!texts.contains("Checking for updates…"))
    }

    @Test func restartToUpdateNeedsAVersionReady() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)

        model.restartToUpdate()

        #expect(updater.restartCount == 0)
    }

    @Test func anInstallFailureBeforeQuittingShowsTheMessageAndKeepsRestartToUpdate() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        let reason = "An error occurred while running the updater. Please try again later."
        updater.becomeReadyToInstall(version: "0.3.0")

        model.restartToUpdate()
        updater.fail(message: reason)
        updater.finishCheck()

        #expect(model.state == .installFailed(version: "0.3.0", message: reason))
        let texts = shownTexts(view)
        let heading = texts.firstIndex(of: "Could not install the update.")
        let detail = texts.firstIndex(of: reason)
        #expect(heading != nil)
        #expect(detail != nil)
        if let heading, let detail {
            #expect(heading < detail)
        }
        #expect(!texts.contains("Solvr 0.3.0 is ready to install."))
        #expect(!texts.contains("Could not check for updates."))
        #expect(texts.contains("Restart to Update"))
        #expect(!texts.contains("Check for Updates…"))
        let button = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        #expect(button?.value(forKey: "accessibilityLabel") as? String == "Restart to Update")
        #expect(isEnabled(button))
    }

    @Test func afterAFailedInstallRestartToUpdateTriesAgain() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        updater.becomeReadyToInstall(version: "0.3.0")
        model.restartToUpdate()
        updater.fail(message: "First failure.")
        updater.finishCheck()

        model.restartToUpdate()

        #expect(updater.restartCount == 2)
        #expect(model.state == .installFailed(version: "0.3.0", message: "First failure."))

        updater.fail(message: "Second failure.")
        updater.finishCheck()

        #expect(model.state == .installFailed(version: "0.3.0", message: "Second failure."))
    }

    @Test func anUpdateWindowShownFromRestartKeepsTheVersionReady() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        updater.becomeReadyToInstall(version: "0.3.0")

        model.restartToUpdate()
        updater.showUpdateWindow()
        updater.finishCheck()

        #expect(model.state == .ready(version: "0.3.0"))
        let texts = shownTexts(view)
        #expect(texts.contains("Solvr 0.3.0 is ready to install."))
        #expect(texts.contains("Restart to Update"))
    }

    @Test func anUpdateWindowShownAfterAFailedInstallReturnsTheVersionToReady() {
        let updater = makeUpdater(available: true)
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))
        updater.becomeReadyToInstall(version: "0.3.0")
        model.restartToUpdate()
        updater.fail(message: "Could not install.")
        updater.finishCheck()

        model.restartToUpdate()
        updater.showUpdateWindow()
        updater.finishCheck()

        #expect(model.state == .ready(version: "0.3.0"))
        let texts = shownTexts(view)
        #expect(texts.contains("Solvr 0.3.0 is ready to install."))
        #expect(!texts.contains("Could not install the update."))
        #expect(texts.contains("Restart to Update"))
    }

    @Test func aStartConfigurationErrorDisablesTheButtonAndTheOption() {
        let updater = makeUpdater(available: true)
        updater.startError = UpdaterTestError()
        let model = UpdateModel(updater: updater)
        let view = HostedView(UpdatesSettingsView(model: model))

        #expect(!model.isEnabled)
        #expect(!model.canCheckForUpdates)
        #expect(!model.canSetAutomaticUpdates)
        #expect(updater.startCount == 1)
        let button = accessibilityElement(identifier: AccessibilityIdentifiers.updatesCheckForUpdatesButton, in: view)
        let toggle = accessibilityElement(identifier: AccessibilityIdentifiers.updatesAutomaticUpdatesToggle, in: view)
        #expect(!isEnabled(button))
        #expect(!isEnabled(toggle))

        model.checkForUpdates()
        model.setAutomaticUpdates(true)

        #expect(updater.checkCount == 0)
        #expect(updater.automaticUpdatesValues.isEmpty)
    }
}
