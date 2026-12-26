import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
final class TestMainWindow: MainWindow {
    let name: String
    var isMiniaturized = false
    private unowned let presentation: TestMainWindowPresentation

    init(name: String, presentation: TestMainWindowPresentation) {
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
final class TestMainWindowPresentation: MainWindowPresentation {
    private(set) var frontToBack: [TestMainWindow] = []
    private(set) var isAppActive = false

    @discardableResult
    func addWindow(named name: String) -> TestMainWindow {
        let window = TestMainWindow(name: name, presentation: self)
        frontToBack.insert(window, at: 0)
        return window
    }

    func closeWindow(_ window: TestMainWindow) {
        frontToBack.removeAll { $0 === window }
    }

    func moveToFront(_ window: TestMainWindow) {
        frontToBack.removeAll { $0 === window }
        frontToBack.insert(window, at: 0)
    }

    func createMainWindow() {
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
    private let presentation = TestMainWindowPresentation()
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

    @Test func openingWithNoMainWindowCreatesOneAndActivatesTheApp() {
        let coordinator = makeCoordinator()

        coordinator.openMainWindow()

        #expect(presentation.frontToBack.count == 1)
        #expect(presentation.isAppActive)
    }

    @Test func openingWithAMinimizedMainWindowRestoresItWithoutCreatingASecond() {
        let coordinator = makeCoordinator()
        let window = presentation.addWindow(named: "minimized")
        coordinator.mainWindowOpened(window)
        window.isMiniaturized = true

        coordinator.openMainWindow()

        #expect(presentation.frontToBack.count == 1)
        #expect(!window.isMiniaturized)
        #expect(presentation.isAppActive)
    }

    @Test func openingAfterTheLastMainWindowClosesCreatesOne() {
        let coordinator = makeCoordinator()
        let window = presentation.addWindow(named: "closed")
        coordinator.mainWindowOpened(window)
        presentation.closeWindow(window)
        coordinator.mainWindowClosed(window)

        coordinator.openMainWindow()

        #expect(presentation.frontToBack.map(\.name) == ["created"])
    }

    @Test func aNewSheetWithTheMainWindowOpenBringsItForwardAndCreatesOneSheet() {
        let coordinator = makeCoordinator()
        let window = presentation.addWindow(named: "main")
        coordinator.mainWindowOpened(window)
        var created = 0
        coordinator.mainWindowContentAppeared { created += 1 }
        presentation.addWindow(named: "settings")

        coordinator.openNewSheet()

        #expect(created == 1)
        #expect(presentation.frontToBack.map(\.name) == ["main", "settings"])
    }

    @Test func aNewSheetWithTheMainWindowClosedOpensItAndCreatesOneSheet() {
        let coordinator = makeCoordinator()
        let window = presentation.addWindow(named: "closed")
        coordinator.mainWindowOpened(window)
        coordinator.mainWindowContentAppeared {}
        presentation.closeWindow(window)
        coordinator.mainWindowClosed(window)
        coordinator.mainWindowContentDisappeared()
        var created = 0

        coordinator.openNewSheet()
        #expect(presentation.frontToBack.map(\.name) == ["created"])
        coordinator.mainWindowContentAppeared { created += 1 }
        coordinator.mainWindowContentDisappeared()
        coordinator.mainWindowContentAppeared { created += 1 }

        #expect(created == 1)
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

        coordinator.openMainWindow()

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

    @Test func launchAtLoginExplainsWhyItIsUnavailable() {
        let coordinator = makeCoordinator()
        #expect(coordinator.launchAtLoginExplanation == nil)

        loginItem.isInApprovedLocation = false

        #expect(coordinator.launchAtLoginExplanation == "Solvr must run from /Applications to open at login.")
    }

    @Test func aBuildOutsideApplicationsIsNotInTheApprovedLocation() {
        #expect(!SystemLoginItem().isInApprovedLocation)
    }

    @Test func aFreshInstallHasTheAccessOptionsOff() {
        let coordinator = makeCoordinator()

        #expect(!coordinator.isShowInMenuBarOn)
        #expect(coordinator.hotkeyDisplayText == "Record Shortcut")
        #expect(!coordinator.isLaunchAtLoginOn)
    }

    @Test func settingsShowsTheHotkeyNoteBeforeAndDuringARecording() {
        let note = "Another app or macOS may already hold the combination. Solvr does not check."
        let coordinator = makeCoordinator()
        #expect(HostedView(HotkeySettingsRow(access: coordinator)).texts.contains(note))

        coordinator.startRecordingHotkey()

        let recording = HostedView(HotkeySettingsRow(access: coordinator))
        #expect(recording.first(ShortcutRecorderButton.self)?.title == "Type Shortcut")
        #expect(recording.texts.contains(note))
    }

    @Test func showInMenuBarStaysOnAfterARelaunch() {
        makeCoordinator().setShowInMenuBar(true)
        #expect(menuBarIcon.insertCount == 1)

        let relaunch = makeCoordinator()
        relaunch.launch(isLoginLaunch: false)

        #expect(relaunch.isShowInMenuBarOn)
        #expect(menuBarIcon.insertCount == 2)
    }

    @Test func removingTheMenuBarIconKeepsShowInMenuBarOffAfterARelaunch() {
        let coordinator = makeCoordinator()
        coordinator.setShowInMenuBar(true)

        menuBarIcon.onRemovalByUser?()

        #expect(!coordinator.isShowInMenuBarOn)
        let relaunch = makeCoordinator()
        relaunch.launch(isLoginLaunch: false)
        #expect(!relaunch.isShowInMenuBarOn)
        #expect(menuBarIcon.insertCount == 1)
    }
}
