import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
struct TelemetryFailureTests {
    private let service = RecordedTelemetry()

    private func makeRecorder(data: TestData) -> TelemetryRecorder {
        TelemetryRecorder(
            defaults: data.defaults,
            service: service,
            externalFailures: data.root.appending(path: "Telemetry", directoryHint: .isDirectory)
        )
    }

    private func removeFiles(in folder: URL) throws {
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            try FileManager.default.removeItem(at: file)
        }
    }

    @Test func aFailedSheetSaveReportsOnlyItsOperationAndFailureCategory() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Private budgets")
        try data.sheet("Salary of Ana", in: budgets)
        let recorder = makeRecorder(data: data)
        let (window, _) = data.launch(telemetry: recorder)
        try removeFiles(in: data.sheets.folder)

        window.edit("salary = 5000")
        window.saveText()

        #expect(service.failures == [TelemetryFailureReport(operation: .saveSheet, category: .missingFile)])
    }

    @Test func aFailedSheetMoveToRecentlyDeletedReportsDeleteSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let rent = try data.sheet("Rent")
        let recorder = makeRecorder(data: data)
        let (window, _) = data.launch(telemetry: recorder)
        try removeFiles(in: data.sheets.folder)

        window.delete(rent)

        #expect(service.failures == [TelemetryFailureReport(operation: .deleteSheet, category: .missingFile)])
    }

    @Test func aFailedPermanentDeletionReportsDeleteSheetPermanently() throws {
        let data = try TestData()
        defer { data.remove() }
        let deleted = try data.deletedSheet("Draft", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let recorder = makeRecorder(data: data)
        let (window, _) = data.launch(telemetry: recorder)
        try removeFiles(in: data.sheets.deletedFolder)

        try window.deletePermanently(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(service.failures == [TelemetryFailureReport(operation: .deleteSheetPermanently, category: .missingFile)])
    }

    @Test func aFailedRecoveryReportsRecoverSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let deleted = try data.deletedSheet("Draft", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let recorder = makeRecorder(data: data)
        let (window, _) = data.launch(telemetry: recorder)
        try removeFiles(in: data.sheets.deletedFolder)

        try window.recover(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(service.failures == [TelemetryFailureReport(operation: .recoverSheet, category: .missingFile)])
    }

    @Test func anUnreadableDeletedFileReportsAnUnreadableSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        try data.writeUnreadableDeletedFile()
        let recorder = makeRecorder(data: data)

        _ = data.launch(telemetry: recorder)

        #expect(service.failures == [TelemetryFailureReport(operation: .readSheet, category: .unreadableFile)])
    }

    @Test func aFailedFolderRenameReportsItsOperation() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let recorder = makeRecorder(data: data)
        let (_, folderList) = data.launch(telemetry: recorder)
        try removeFiles(in: data.folders.folder)

        folderList.rename(budgets.id, to: "Home")

        #expect(service.failures == [TelemetryFailureReport(operation: .renameFolder, category: .missingFile)])
    }

    @Test(arguments: [Result<LoginItemStatus, TestLoginItemError>.failure(TestLoginItemError()), .success(.notFound)])
    func aFailedLaunchAtLoginRegistrationReportsItsOperation(outcome: Result<LoginItemStatus, TestLoginItemError>) throws {
        let data = try TestData()
        defer { data.remove() }
        let loginItem = TestLoginItem()
        loginItem.registrationOutcome = outcome
        let access = AccessCoordinator(
            presentation: TestMainWindowPresentation(),
            hotkeys: TestHotkeyRegistration(),
            loginItem: loginItem,
            menuBarIcon: TestMenuBarIcon(),
            defaults: data.defaults,
            telemetry: makeRecorder(data: data)
        )

        access.setLaunchAtLogin(true)

        #expect(service.failures == [TelemetryFailureReport(operation: .setLaunchAtLogin, category: .systemRefused)])
    }

    @Test func aRefusedBlankNameReportsNothing() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        try data.sheet("Rent")
        let recorder = makeRecorder(data: data)
        let (window, folderList) = data.launch(telemetry: recorder)

        folderList.rename(budgets.id, to: "   ")
        folderList.create(name: " ")
        window.typedTitle = " "
        window.renameOpenSheet()

        #expect(service.failures.isEmpty)
    }

    @Test(arguments: ["1 / 0", "2 +", "(3", "total = missing * 2"])
    func anInvalidOrIncompleteExpressionReportsNothing(expression: String) throws {
        let data = try TestData()
        defer { data.remove() }
        try data.sheet("Rent")
        let recorder = makeRecorder(data: data)
        let (window, _) = data.launch(telemetry: recorder)
        let coordinator = SheetRefreshCoordinator(applicationEvents: TestApplicationEventSource())
        coordinator.openSheet(
            "",
            in: EvaluationContext(localeIdentifier: "en_US", timeZone: .current, now: Date(), displayPrecision: 2)
        )

        window.edit(expression)
        coordinator.sheetTextEdited(expression)
        window.saveText()

        let result = try #require(coordinator.results.first)
        #expect(result.display == nil)
        #expect(service.failures.isEmpty)
        #expect(service.actions == [.editSheet])
    }

    @Test func aFailureWhileDisabledReportsNothing() throws {
        let data = try TestData()
        defer { data.remove() }
        try data.sheet("Rent")
        let recorder = makeRecorder(data: data)
        let (window, _) = data.launch(telemetry: recorder)
        recorder.setEnabled(false)
        try removeFiles(in: data.sheets.folder)

        window.edit("2 + 3")
        window.saveText()

        #expect(service.failures.isEmpty)
    }
}
