import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
final class TestSheetWindow: SheetWindow {
    let name: String
    var isMiniaturized = false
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
}

@MainActor
final class TestSheetWindowPresentation: SheetWindowPresentation {
    private(set) var frontToBack: [TestSheetWindow] = []
    private(set) var isAppActive = false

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
final class TestMenuBarIcon: MenuBarIcon {
    private(set) var insertCount = 0
    private(set) var removeCount = 0
    var onRemovalByUser: (@MainActor () -> Void)?

    func insert() {
        insertCount += 1
    }

    func remove() {
        removeCount += 1
    }
}

struct TestLoginItemError: Error {}

@MainActor
final class TestLoginItem: LoginItem {
    var isInApprovedLocation = true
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
    private static let controlOptionS = Shortcut(keyCode: 1, modifiers: [.control, .option])
    private let presentation = TestSheetWindowPresentation()
    private let hotkeys = TestHotkeyRegistration()
    private let loginItem = TestLoginItem()
    private let menuBarIcon = TestMenuBarIcon()
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private func makeCoordinator() -> AccessCoordinator {
        AccessCoordinator(
            presentation: presentation,
            hotkeys: hotkeys,
            loginItem: loginItem,
            menuBarIcon: menuBarIcon,
            defaults: defaults
        )
    }

    @Test func openingSettingsActivatesTheAppBeforeShowingTheWindow() {
        let coordinator = makeCoordinator()
        var wasActiveWhenShown: Bool?
        coordinator.openSettings = {
            wasActiveWhenShown = presentation.isAppActive
        }

        coordinator.openSettingsWindow()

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

    @Test func aLoginLaunchRegistersTheStoredShortcutAndOpensNoWindow() {
        defaults.set(Self.controlOptionS.rawValue, forKey: PrecisionSettingsView.globalHotkeyKey)
        let coordinator = makeCoordinator()

        coordinator.launch(isLoginLaunch: true)

        #expect(hotkeys.registered == Self.controlOptionS)
        #expect(presentation.frontToBack.isEmpty)
        #expect(!presentation.isAppActive)
    }

    @Test func aDefaultLaunchOpensOneWindow() {
        let coordinator = makeCoordinator()

        coordinator.launch(isLoginLaunch: false)

        #expect(presentation.frontToBack.count == 1)
        #expect(presentation.isAppActive)
    }

    @Test func openingAfterALoginLaunchCreatesOneWindow() {
        let coordinator = makeCoordinator()
        coordinator.launch(isLoginLaunch: true)

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.count == 1)
        #expect(presentation.isAppActive)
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
        #expect(coordinator.launchAtLoginFailure == .registrationFailed)
    }

    @Test func aRegistrationThatReportsNotFoundLeavesLaunchAtLoginOffWithAMessage() {
        loginItem.registrationOutcome = .success(.notFound)
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(true)

        #expect(!coordinator.isLaunchAtLoginOn)
        #expect(coordinator.launchAtLoginFailure == .registrationFailed)
    }

    @Test func aRemovalThatThrowsShowsTheStatusMacOSReportsAndAMessage() {
        loginItem.status = .enabled
        loginItem.removalOutcome = .failure(TestLoginItemError())
        let coordinator = makeCoordinator()

        coordinator.setLaunchAtLogin(false)

        #expect(coordinator.launchAtLoginStatus == .enabled)
        #expect(coordinator.launchAtLoginFailure == .removalFailed(.enabled))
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
        loginItem.isInApprovedLocation = false
        let coordinator = makeCoordinator()

        #expect(!coordinator.isLaunchAtLoginAvailable)
    }
}
