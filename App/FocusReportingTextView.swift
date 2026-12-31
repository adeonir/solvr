import AppKit

class FocusReportingTextView: NSTextView {
    var onFocusLost: (() -> Void)?

    override func resignFirstResponder() -> Bool {
        let isResigned = super.resignFirstResponder()
        if isResigned {
            onFocusLost?()
        }
        return isResigned
    }
}
