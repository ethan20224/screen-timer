import AppKit

/// The one prompt the copy button puts on the clipboard. Ethan's own words, spelling fixed.
enum PromptText {
    static let operatingRules = """
        I am anti AI slop. Before coding, always think. Understand what the user wants, and then understand what you have to do. Be disciplined, meticulous, precise and surgical. Understand the entire codebase and the architecture of it. Never spit out code without thinking and knowing what you are doing, whatever you have been asked to do. Before writing any code, never make assumptions. Always understand every aspect of what you have to do and what you will do clearly before writing any code. Always understand what you are going to do and never make assumptions. Always make it so good that it would genuinely impress me.
        """
}

struct PromptCopier {
    var pasteboard: NSPasteboard = .general

    /// Replaces whatever is on the pasteboard. Returns whether the system accepted the string.
    @discardableResult
    func copy() -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(PromptText.operatingRules, forType: .string)
    }
}
