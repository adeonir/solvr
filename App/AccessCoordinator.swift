import AppKit

@MainActor
protocol SheetWindow: AnyObject {
    var isMiniaturized: Bool { get }
    func deminiaturize(_ sender: Any?)
    func makeKeyAndOrderFront(_ sender: Any?)
}

extension NSWindow: SheetWindow {}

@MainActor
protocol SheetWindowPresentation: AnyObject {
    func createSheetWindow()
    func activateApp()
}

@MainActor
final class AccessCoordinator {
    private let presentation: SheetWindowPresentation
    private var sheetWindows: [any SheetWindow] = []

    init(presentation: SheetWindowPresentation) {
        self.presentation = presentation
    }

    func sheetWindowOpened(_ window: any SheetWindow) {
        sheetWindows.append(window)
    }

    func sheetWindowActivated(_ window: any SheetWindow) {
        remove(window)
        sheetWindows.insert(window, at: 0)
    }

    func sheetWindowClosed(_ window: any SheetWindow) {
        remove(window)
    }

    func openSheetWindow() {
        if let window = sheetWindows.first {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        } else {
            presentation.createSheetWindow()
        }
        presentation.activateApp()
    }

    private func remove(_ window: any SheetWindow) {
        sheetWindows.removeAll { $0 === window }
    }
}
