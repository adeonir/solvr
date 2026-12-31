import Foundation

/// Crashes on request, or sends the crash of an earlier run, so a test can observe both without ending its own process.
///
/// Arguments: the folder for telemetry data, the defaults suite, the DSN, `send` or the kind of crash, and then any
/// of `off` and `on` to switch telemetry in that order and `background` to crash outside the main thread.
let arguments = CommandLine.arguments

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
    case "exception": NSException(name: NSExceptionName(sheetText), reason: sheetText, userInfo: ["sheet": sheetText]).raise()
    case "exceptionNamedLikeASignal": NSException(name: NSExceptionName("EXC_PRIVATE_SALARY"), reason: sheetText).raise()
    default: break
    }
}

let folder = URL(filePath: arguments[1], directoryHint: .isDirectory)
let kind = arguments[4]
let telemetry = TelemetryRecorder(
    defaults: UserDefaults(suiteName: arguments[2])!,
    service: SentryTelemetry(
        dsn: arguments[3],
        folder: folder.appending(path: "Sentry"),
        solvrVersion: kind == "send" ? "0.0.8" : "0.0.7",
        modules: ["CrashHelper"]
    ),
    externalFailures: folder.appending(path: "Telemetry")
)
for argument in arguments.dropFirst(5) where argument == "off" || argument == "on" {
    telemetry.setEnabled(argument == "on")
}

if kind == "send" {
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
} else if arguments.contains("background") {
    Thread { crash(kind) }.start()
    sleep(10)
} else {
    crash(kind)
}
