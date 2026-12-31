import Foundation

/// Crashes on request, so a test can observe the capture without ending its own process.
///
/// Arguments: the folder for crash records, the defaults suite, the kind of crash, and then any of
/// `off` and `on` to switch telemetry in that order and `background` to crash outside the main thread.
let arguments = CommandLine.arguments

private struct SilentTransport: TelemetryTransport {
    func send(_: TelemetryActionReport) async throws {}
    func send(_: TelemetryCrashReport) async throws {}
    func send(_: TelemetryFailureReport) async throws {}
    func send(_: TelemetryExternalFailureReport) async throws {}
}

@inline(never)
func overflow(_ depth: Int) -> Int {
    overflow(depth + 1) + depth
}

@inline(never)
func crash(_ kind: String) {
    let sheetText = "salary = 1234"
    switch kind {
    case "trap": fatalError(sheetText)
    case "abort": abort()
    case "memory": UnsafeMutablePointer<Int>(bitPattern: 8)?.pointee = sheetText.count
    case "sent": kill(getpid(), SIGSEGV)
    case "overflow": print(overflow(0))
    default: break
    }
}

let telemetry = TelemetryRecorder(
    defaults: UserDefaults(suiteName: arguments[2])!,
    transport: SilentTransport(),
    pendingReports: URL(filePath: arguments[1] + "-Pending", directoryHint: .isDirectory),
    crashes: CrashDiagnostics(
        folder: URL(filePath: arguments[1], directoryHint: .isDirectory),
        solvrVersion: "0.0.7",
        modules: ["CrashHelper"]
    )
)
telemetry.startCrashReporting()
for argument in arguments.dropFirst(4) where argument == "off" || argument == "on" {
    telemetry.setEnabled(argument == "on")
}

let kind = arguments[3]
if arguments.contains("background") {
    Thread { crash(kind) }.start()
    sleep(10)
} else {
    crash(kind)
}
