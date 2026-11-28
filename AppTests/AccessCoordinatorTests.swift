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
struct AccessCoordinatorTests {
    private let presentation = TestSheetWindowPresentation()

    @Test func openingWithNoSheetWindowCreatesOneAndActivatesTheApp() {
        let coordinator = AccessCoordinator(presentation: presentation)

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.count == 1)
        #expect(presentation.isAppActive)
    }

    @Test func openingWithAMinimizedSheetWindowRestoresItWithoutCreatingASecond() {
        let coordinator = AccessCoordinator(presentation: presentation)
        let window = presentation.addWindow(named: "minimized")
        coordinator.sheetWindowOpened(window)
        window.isMiniaturized = true

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.count == 1)
        #expect(!window.isMiniaturized)
        #expect(presentation.isAppActive)
    }

    @Test func openingBringsOnlyTheMostRecentlyActiveSheetWindowForward() {
        let coordinator = AccessCoordinator(presentation: presentation)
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
        let coordinator = AccessCoordinator(presentation: presentation)
        let window = presentation.addWindow(named: "closed")
        coordinator.sheetWindowOpened(window)
        coordinator.sheetWindowActivated(window)
        presentation.closeWindow(window)
        coordinator.sheetWindowClosed(window)

        coordinator.openSheetWindow()

        #expect(presentation.frontToBack.map(\.name) == ["created"])
    }

    @Test func openingSkipsAClosedSheetWindowForTheOneStillOpen() {
        let coordinator = AccessCoordinator(presentation: presentation)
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
}
