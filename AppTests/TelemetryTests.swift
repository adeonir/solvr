import AppKit
@testable import Solvr
import Testing

@MainActor
final class TelemetryTests {
    private let suiteName = "dev.adeonir.labs.AppTests.Telemetry.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory.appending(path: "TelemetryTests-\(UUID().uuidString)")
    private let service = RecordedTelemetry()

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeRecorder() -> TelemetryRecorder {
        TelemetryRecorder(defaults: defaults, service: service, externalFailures: folder)
    }

    @Test func telemetryIsOnWithoutASavedPreference() {
        #expect(makeRecorder().isEnabled)
        #expect(service.isStarted)
    }

    @Test func theSelectedSettingAppliesToTheNextRun() {
        makeRecorder().setEnabled(false)
        #expect(!service.isStarted)
        #expect(!makeRecorder().isEnabled)
        #expect(!service.isStarted)

        makeRecorder().setEnabled(true)
        #expect(makeRecorder().isEnabled)
    }

    @Test func actionsKeepTheirOrder() {
        let recorder = makeRecorder()

        recorder.record(.launch)
        recorder.record(.openSheet)
        recorder.record(.openSheet)

        #expect(service.actionReports == [
            TelemetryActionReport(action: .launch, ordinal: 1),
            TelemetryActionReport(action: .openSheet, ordinal: 2),
            TelemetryActionReport(action: .openSheet, ordinal: 3)
        ])
    }

    @Test func reenablingRecordsOnlyLaterActions() {
        let recorder = makeRecorder()

        recorder.setEnabled(false)
        recorder.record(.launch)
        recorder.record(.openSheet)
        recorder.setEnabled(true)
        recorder.record(.openSheet)

        #expect(service.actionReports == [TelemetryActionReport(action: .openSheet, ordinal: 1)])
    }

    @Test func theAppRecordsOneLaunchPerRun() {
        let recorder = makeRecorder()
        let delegate = SolvrApplicationDelegate(telemetry: recorder)

        delegate.applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))
        recorder.setEnabled(false)
        recorder.setEnabled(true)

        #expect(service.actions == [.launch])
    }

    @Test func aLaunchWithTelemetryOffIsNotRecorded() {
        let recorder = makeRecorder()
        recorder.setEnabled(false)
        let delegate = SolvrApplicationDelegate(telemetry: recorder)

        delegate.applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))
        recorder.setEnabled(true)

        #expect(service.actions.isEmpty)
    }

    @Test func onlyAReleaseBuildWithTheUsersDataReportsToTheProductionProject() {
        let receiver = "http://publickey@127.0.0.1:9/42"
        let folder = [LaunchData.folderVariable: "/tmp/SolvrTests"]
        let override = [TelemetryDestination.dsnVariable: receiver]

        #expect(TelemetryDestination(isDebugBuild: false, environment: override).dsn == TelemetryDestination.productionDSN)
        #expect(TelemetryDestination(isDebugBuild: false, environment: folder).dsn == nil)
        #expect(TelemetryDestination(isDebugBuild: true, environment: [:]).dsn == nil)
        #expect(TelemetryDestination(isDebugBuild: true, environment: override).dsn == receiver)
    }

    @Test(arguments: [
        ("http://publickey@sentry.example/42", false),
        ("https://publickey@sentry.example/42", true)
    ])
    func plainHTTPIsRefusedOutsideThisMac(dsn: String, isAccepted: Bool) {
        let environment = [TelemetryDestination.dsnVariable: dsn]

        #expect(TelemetryDestination(isDebugBuild: true, environment: environment).dsn == (isAccepted ? dsn : nil))
    }
}
