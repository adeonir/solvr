import Core

/// What the results column shows beside one line of the sheet.
enum SheetLineResult: Equatable {
    case none
    case value(String)
    case error(String)
    case dependsOnError

    init(_ result: ExpressionResult) {
        if result.diagnostic == .dependsOnError {
            self = .dependsOnError
        } else if let diagnostic = result.diagnostic {
            self = .error(diagnostic.message)
        } else if let display = result.display, !display.isEmpty {
            self = .value(display)
        } else {
            self = .none
        }
    }
}
