import Foundation
import Security
import Testing

private final class TestBundleToken {}

struct BuildIdentityTests {
    @Test func appReportsItsBundleIdentifier() {
        #expect(Bundle.main.bundleIdentifier == "dev.adeonir.labs.Solvr")
    }

    @Test func coreReportsItsBundleIdentifier() {
        #expect(Bundle(identifier: "dev.adeonir.labs.Core") != nil)
    }

    @Test func appTestsReportTheirBundleIdentifier() {
        #expect(Bundle(for: TestBundleToken.self).bundleIdentifier == "dev.adeonir.labs.AppTests")
    }

    @Test func appDeclaresMacOS26AsMinimumSystem() {
        let minimum = Bundle.main.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String
        #expect(minimum == "26.0")
    }

    @Test func appSignatureMatchesTheBuildConfiguration() throws {
        var code: SecStaticCode?
        #expect(SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess)
        var info: CFDictionary?
        let status = try SecCodeCopySigningInformation(
            #require(code), SecCSFlags(rawValue: kSecCSSigningInformation), &info
        )
        #expect(status == errSecSuccess)
        let signing = info as? [String: Any]
        if signing?[kSecCodeInfoTeamIdentifier as String] == nil {
            let flags = signing?[kSecCodeInfoFlags as String] as? UInt32 ?? 0
            #expect(flags & SecCodeSignatureFlags.adhoc.rawValue != 0)
        }
    }

    @Test func appConfiguresSparkleUpdates() throws {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
        let publicKey = try #require(Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String)
        #expect(feed == "https://github.com/adeonir/solvr/releases/latest/download/appcast.xml")
        #expect(publicKey == "TQ0gaizvk5snPqMrBfZZkxOS4mBauh2LmBoY6WutrCg=")
        #expect(Data(base64Encoded: publicKey)?.count == 32)
        #expect(Bundle.main.object(forInfoDictionaryKey: "SURequireSignedFeed") as? Bool == true)
        #expect(Bundle.main.object(forInfoDictionaryKey: "SUVerifyUpdateBeforeExtraction") as? Bool == true)
        #expect(Bundle.main.object(forInfoDictionaryKey: "SUEnableAutomaticChecks") as? Bool == true)
        #expect(Bundle.main.object(forInfoDictionaryKey: "SUAutomaticallyUpdate") as? Bool == true)
        #expect(Bundle.main.object(forInfoDictionaryKey: "SUSignedFeedFailureExpirationInterval") as? Int == 0)
    }
}
