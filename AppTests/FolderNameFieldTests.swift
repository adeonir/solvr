import AppKit
@testable import Solvr
import SwiftUI
import Testing

@MainActor
struct FolderNameFieldTests {
    @Test(arguments: [NSWindow.willCloseNotification, NSApplication.willTerminateNotification])
    func closingTheWindowOrQuittingDuringARenameKeepsTheTypedName(notification: Notification.Name) throws {
        let notifications = NotificationCenter()
        var names: [String?] = []
        let colors = FolderNameField.Colors(text: .black, background: .white, border: .gray)
        let hosted = HostedView(FolderNameField(name: "Budgets", colors: colors, notifications: notifications) { names.append($0) })
        let field = try #require(hosted.first(NSTextField.self))
        field.stringValue = "Home"

        notifications.post(name: notification, object: hosted.window)

        #expect(names == ["Home"])
    }
}
