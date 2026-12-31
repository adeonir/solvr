import Foundation

struct TelemetryCrashReport: Codable, Equatable, Sendable {
    struct Frame: Codable, Equatable, Sendable {
        let module: String
        let offset: UInt64
    }

    enum Failure: String, Codable, Sendable {
        case abort = "SIGABRT"
        case busError = "SIGBUS"
        case arithmeticError = "SIGFPE"
        case illegalInstruction = "SIGILL"
        case invalidMemoryAccess = "SIGSEGV"
        case trap = "SIGTRAP"
    }

    let solvrVersion: String
    let macOSVersion: String
    let failure: Failure
    /// From the crash outward.
    let frames: [Frame]

    /// Keeps only the approved values of a crash record and drops every other line.
    init?(record: String, modules: [String]) {
        let lines = record.split(separator: "\n", omittingEmptySubsequences: false)
        let version = /[0-9]{1,4}(\.[0-9]{1,4}){0,3}/
        guard lines.count >= 3,
              lines[0].wholeMatch(of: version) != nil,
              lines[1].wholeMatch(of: version) != nil,
              let failure = Failure(rawValue: String(lines[2]))
        else { return nil }
        solvrVersion = String(lines[0])
        macOSVersion = String(lines[1])
        self.failure = failure
        frames = lines[3...].compactMap { line in
            let fields = line.split(separator: " ", omittingEmptySubsequences: false)
            guard fields.count == 2,
                  let module = modules.first(where: { $0 == fields[0] }),
                  let offset = UInt64(fields[1])
            else { return nil }
            return Frame(module: module, offset: offset)
        }
    }
}

/// Records a crash of this run on the Mac and reads the crashes of previous runs.
@MainActor
final class CrashDiagnostics {
    /// A Debug build keeps the code of the app in a separate library.
    static let solvrModules = ["Solvr", "Solvr.debug.dylib", "Core"]

    struct Record {
        let url: URL
        let report: TelemetryCrashReport
    }

    private let folder: URL
    private let solvrVersion: String
    private let modules: [String]
    private let currentRecord: URL

    init(folder: URL, solvrVersion: String, modules: [String] = solvrModules) {
        self.folder = folder
        self.solvrVersion = solvrVersion
        self.modules = modules
        currentRecord = folder.appending(path: "\(UUID().uuidString).crash")
    }

    func startCapture() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let macOSVersion = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
        for module in modules {
            crash_signals_add_module(module)
        }
        crash_signals_start(currentRecord.path(percentEncoded: false), "\(solvrVersion)\n\(macOSVersion)\n")
    }

    func stopCapture() {
        crash_signals_stop()
    }

    /// Deletes a record that holds no usable report.
    func records() -> [Record] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "crash" }.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            guard let report = TelemetryCrashReport(record: String(decoding: data, as: UTF8.self), modules: modules) else {
                delete(url)
                return nil
            }
            return Record(url: url, report: report)
        }
    }

    func delete(_ record: Record) {
        delete(record.url)
    }

    private func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
