import Core
import Foundation
@testable import Solvr
import Testing

struct SheetLineResultTests {
    @Test func onlyTheLineThatCausedAnErrorShowsItsMessage() {
        let context = EvaluationContext(
            localeIdentifier: "en_US", timeZone: .gmt, now: Date(timeIntervalSince1970: 1_700_000_000), displayPrecision: 2
        )

        let results = evaluate(sheetText: "ratio = 1 / 0\nratio * 2\n2 + 3\n2 +", context: context).map(SheetLineResult.init)

        #expect(results == [.error("Division by zero"), .dependsOnError, .value("5"), .none])
    }
}
