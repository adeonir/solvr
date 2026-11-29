import Foundation
@testable import Solvr
import Testing

@MainActor
final class TestSheetWindow: SheetWindow {
    let name: String
    var isMiniaturized = false
    private(set) var isInFrontOfOtherApps = false
    private unowned let presentation: TestSheetWindowPresentation

    init(name: String, presentation: TestSheetWindowPresentation) {
        self.name = name
        self.presentation = presentation
    }

    func deminiaturize(_: Any?) {
        isMiniaturized = false
    }

    func makeKeyAndOrderFront(_: Any?) {
        presentation.moveToFront(self)
    }

    func orderFrontRegardless() {
        isInFrontOfOtherApps = true
        presentation.moveToFront(self)
    }
}

@MainActor
final class TestSettingsWindow: AppWindow {
    var isInFrontOfOtherApps = true

    func makeKeyAndOrderFront(_: Any?) {}

    func orderFrontRegardless() {
        isInFrontOfOtherApps = true
    }
}

@MainActor
final class TestSheetWindowPresentation: SheetWindowPresentation {
    private(set) var frontToBack: [TestSheetWindow] = []
    private(set) var isAppActive = false
    var frontWindow: (any AppWindow)?

    @discardableResult
    func addWindow(named name: String) -> TestSheetWindow {
        let window = TestSheetWindow(name: name, presentation: self)
        frontToBack.insert(window, at: 0)
        return window
    }

    func closeWindow(_ window: TestSheetWindow) {
        frontToBack.removeAll { $0 === window }
    }

    func moveToFront(_ window: TestSheetWindow) {
        frontToBack.removeAll { $0 === window }
        frontToBack.insert(window, at: 0)
    }

    func createSheetWindow() {
        addWindow(named: "created")
    }

    func activateApp() {
        isAppActive = true
    }
}

@MainActor
final class TestAppPresence: AppPresence {
    enum Place {
        case dock
        case menuBar
    }

    private(set) var place: Place?
    var afterMove: () -> Void = {}

    func showInDock() {
        place = .dock
        afterMove()
    }

    func showInMenuBar() {
        place = .menuBar
        afterMove()
    }
}

struct TestLoginItemError: Error {}

@MainActor
final class TestLoginItem: LoginItem {
    var isAvailable = true
    var status: LoginItemStatus = .notRegistered
    var registrationOutcome: Result<LoginItemStatus, TestLoginItemError> = .success(.enabled)
    var removalOutcome: Result<LoginItemStatus, TestLoginItemError> = .success(.notRegistered)
    private(set) var registrationCount = 0
    private(set) var removalCount = 0
    private(set) var didOpenLoginItemsSettings = false

    func register() throws {
        registrationCount += 1
        status = try registrationOutcome.get()
    }

    func unregister() throws {
        removalCount += 1
        status = try removalOutcome.get()
    }

    func openLoginItemsSettings() {
        didOpenLoginItemsSettings = true
    }
}

@MainActor
@Suite(.serialized)
struct AccessCoordinatorTests {
    private static let suiteName = "dev.adeonir.labs.AppTests.AccessCoordinator"
    private let presentation = TestSheetWindowPresentation()
    private let presence = TestAppPresence()
    private let loginItem = TestLoginItem()
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private func makeCoordinator() -> AccessCoordinator {
        AccessCoordinator(
            presentation: presentation,
            presence: presence,
            hotkeys: TestHotkeyRegistration(),
            loginItem: loginItem,
            defaults: defaults
        )
    }

    private func finishPendingMainQueueWork() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    @Test func applyingWithNoStoredChoiceShowsTheAppInTheDock() {
        let coordinator = makeCoordinator()

        coordinator.applyStoredPresence()

        #expect(presence.place == .dock)
    }

    @Test func applyingAStoredShowInMenuBarChoiceMovesTheAppToTheMenuBar() {
        defaults.set(true, forKey: PrecisionSettingsView.showInMenuBarKey)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()

        coordinator.applyStoredPresence()

        #expect(presence.place == .menuBar)
    }

    @Test func turningShowInMenuBarOffReturnsTheAppToTheDockWithItsWindowsOpen() {
        defaults.set(true, forKey: PrecisionSettingsView.showInMenuBarKey)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.sheetWindowOpened(presentation.addWindow(named: "first"))
        coordinator.sheetWindowOpened(presentation.addWindow(named: "second"))
        coordinator.applyStoredPresence()
        defaults.set(false, forKey: PrecisionSettingsView.showInMenuBarKey)

        coordinator.showInMenuBarChanged()

        #expect(presence.place == .dock)
        #expect(presentation.frontToBack.map(\.name) == ["second", "first"])
    }

    @Test func changingShowInMenuBarKeepsTheSettingsWindowInFront() async {
        defaults.set(true, forKey: PrecisionSettingsView.showInMenuBarKey)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let settings = TestSettingsWindow()
        presentation.frontWindow = settings
        presence.afterMove = { [presentation] in
            settings.isInFrontOfOtherApps = false
            presentation.frontWindow = nil
        }
        let coordinator = makeCoordinator()

        coordinator.showInMenuBarChanged()
        await finishPendingMainQueueWork()

        #expect(settings.isInFrontOfOtherApps)
        #expect(presentation.isAppActive)
    }

    @Test func reopeningInMenuBarModeKeepsTheAppOutOfTheDockAndShowsTheSheetWindow() {
        defaults.set(true, forKey: PrecisionSettingsView.showInMenuBarKey)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        let window = presentation.addWindow(named: "open")
        coordinator.sheetWindowOpened(window)
        presence.showInDock()

        coordinator.openSheetWindowOnLaunchOrReopen()

        #expect(presence.place == .menuBar)
        #expect(window.isInFrontOfOtherApps)
        #expect(presentation.frontToBack.count == 1)
        #expect(presentation.isAppActive)
    }

    @Test func reopeningInDockModeKeepsTheAppInTheDock() {
        let coordinator = makeCoordinator()
        coordinator.applyStoredPresence()
        let window = presentation.addWindow(named: "open")
        coordinator.sheetWindowOpened(window)

        coordinator.openSheetWindowOnLaunchOrReopen()

        #expect(presence.place == .dock)
        #expect(presentation.frontToBack.map(\.name) == ["open"])
        #expect(presentation.isAppActive)
    }

    @Test func aSheetWindowCreatedOnLaunchInMenuBarModeComesInFrontOfOtherApps() async throws {
        defaults.set(true, forKey: PrecisionSettingsView.showInMenuBarKey)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.openSheetWindowOnLaunchOrReopen()
        let created = try #require(presentation.frontToBack.first)

        coordinator.sheetWindowOpened(created)
        await finishPendingMainQueueWork()

        #expect(created.isInFrontOfOtherApps)
    }

    @Test func openingSettingsActivatesTheAppBeforeShowingTheWindow() {
        let coordinator = makeCoordinator()
        var wasActiveWhenShown: Bool?

        coordinator.openSettingsWindow {
            wasActiveWhenShown = presentation.isAppActive
        }

        #expect(wasActiveWhenShown == true)
    }

    @Test func openingWithNoSheetWindowCreatesOneAndActivatesTheApp() {
        let coordinator = makeCoordinator()

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.count == 1)
        #expect(presentation.isAppActive)
    }

    @Test func openingWithAMinimizedSheetWindowRestoresItWithoutCreatingASecond() {
        let coordinator = makeCoordinator()
        let window = presentation.addWindow(named: "minimized")
        coordinator.sheetWindowOpened(window)
        window.isMiniaturized = true

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.count == 1)
        #expect(!window.isMiniaturized)
        #expect(presentation.isAppActive)
    }

    @Test func openingBringsOnlyTheMostRecentlyActiveSheetWindowForward() {
        let coordinator = makeCoordinator()
        let first = presentation.addWindow(named: "first")
        let second = presentation.addWindow(named: "second")
        let third = presentation.addWindow(named: "third")
        for window in [first, second, third] {
            coordinator.sheetWindowOpened(window)
        }
        for window in [first, third, second] {
            coordinator.sheetWindowActivated(window)
        }

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.map(\.name) == ["second", "third", "first"])
        #expect(presentation.isAppActive)
    }

    @Test func openingAfterTheLastSheetWindowClosesCreatesOne() {
        let coordinator = makeCoordinator()
        let window = presentation.addWindow(named: "closed")
        coordinator.sheetWindowOpened(window)
        coordinator.sheetWindowActivated(window)
        presentation.closeWindow(window)
        coordinator.sheetWindowClosed(window)

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.map(\.name) == ["created"])
    }

    @Test func openingSkipsAClosedSheetWindowForTheOneStillOpen() {
        let coordinator = makeCoordinator()
        let remaining = presentation.addWindow(named: "remaining")
        let closed = presentation.addWindow(named: "closed")
        for window in [remaining, closed] {
            coordinator.sheetWindowOpened(window)
            coordinator.sheetWindowActivated(window)
        }
        presentation.closeWindow(closed)
        coordinator.sheetWindowClosed(closed)

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.map(\.name) == ["remaining"])
    }

    @Test(arguments: [
        (LoginItemStatus.notRegistered, false),
        (.enabled, true),
        (.requiresApproval, false),
        (.notFound, false)
    ])
    func theLaunchAtLoginToggleShowsTheStatusMacOSReports(status: LoginItemStatus, isOn: Bool) {
        loginItem.status = status
        let coordinator = makeCoordinator()

        #expect(coordinator.isLaunchAtLoginOn == isOn)
    }

    @Test func aLoginItemWaitingForApprovalShowsTheApprovalState() {
        loginItem.status = .requiresApproval
        let coordinator = makeCoordinator()

        #expect(coordinator.needsLaunchAtLoginApproval)
    }

    @Test func readingTheStatusAgainShowsAChangeMadeInSystemSettings() {
        loginItem.status = .enabled
        let coordinator = makeCoordinator()
        #expect(coordinator.isLaunchAtLoginOn)

        loginItem.status = .notRegistered
        coordinator.readLaunchAtLoginStatus()

        #expect(!coordinator.isLaunchAtLoginOn)
    }

    @Test func turningLaunchAtLoginOnRegistersTheItem() {
        loginItem.registrationOutcome = .success(.enabled)
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(true)

        #expect(loginItem.registrationCount == 1)
        #expect(coordinator.isLaunchAtLoginOn)
    }

    @Test func turningLaunchAtLoginOnCanShowTheApprovalState() {
        loginItem.registrationOutcome = .success(.requiresApproval)
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(true)

        #expect(coordinator.needsLaunchAtLoginApproval)
    }

    @Test func turningLaunchAtLoginOffRemovesTheItem() {
        loginItem.status = .enabled
        loginItem.removalOutcome = .success(.notRegistered)
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(false)

        #expect(loginItem.removalCount == 1)
        #expect(!coordinator.isLaunchAtLoginOn)
    }

    @Test func aRegistrationThatThrowsLeavesLaunchAtLoginOffWithAMessage() {
        loginItem.registrationOutcome = .failure(TestLoginItemError())
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(true)

        #expect(!coordinator.isLaunchAtLoginOn)
        #expect(coordinator.launchAtLoginFailure != nil)
    }

    @Test func aRegistrationThatReportsNotFoundLeavesLaunchAtLoginOffWithAMessage() {
        loginItem.registrationOutcome = .success(.notFound)
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(true)

        #expect(!coordinator.isLaunchAtLoginOn)
        #expect(coordinator.launchAtLoginFailure != nil)
    }

    @Test func aRemovalThatThrowsShowsTheStatusMacOSReportsAndAMessage() {
        loginItem.status = .enabled
        loginItem.removalOutcome = .failure(TestLoginItemError())
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(false)

        #expect(coordinator.launchAtLoginStatus == .enabled)
        #expect(coordinator.launchAtLoginFailure != nil)
    }

    @Test func openingLoginItemsAsksMacOSToOpenIt() {
        loginItem.status = .requiresApproval
        let coordinator = makeCoordinator()

        coordinator.openLoginItemsSettings()

        #expect(loginItem.didOpenLoginItemsSettings)
    }

    @Test func launchAtLoginIsAvailableWhereMacOSAcceptsTheItem() {
        let coordinator = makeCoordinator()

        #expect(coordinator.isLaunchAtLoginAvailable)
    }

    @Test func launchAtLoginIsUnavailableOutsideApplications() {
        loginItem.isAvailable = false
        let coordinator = makeCoordinator()

        #expect(!coordinator.isLaunchAtLoginAvailable)
    }
}
