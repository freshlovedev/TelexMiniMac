import Foundation

/// Safe replacement plan for committed (unmarked) macOS IMK text.
/// Reject changes to any selection or text outside the exact word that
/// TelexMini inserted. The caller must verify the document substring.
enum DirectCommitPlan {
    static func range(
        rendered: String, expectedCaret: Int?,
        selection: NSRange, previousText: String?
    ) -> NSRange? {
        guard selection.location != NSNotFound, selection.length == 0 else { return nil }
        if rendered.isEmpty {
            return NSRange(location: selection.location, length: 0)
        }
        let units=(rendered as NSString).length
        guard let caret=expectedCaret,
              selection.location == caret,
              caret >= units,
              previousText == rendered else { return nil }
        return NSRange(location: caret-units, length: units)
    }

    struct Mutation {
        let range: NSRange
        let inserted: String
    }

    static func mutation(old: String, new: String, replacement: NSRange, selection: NSRange) -> Mutation {
        // Prefer inserting only the literal suffix on ordinary keystrokes.
        // Some clients ignore document replacement ranges, but all of them
        // can insert at the active selection. Full replacement is required
        // only when Telex actually changes an earlier character.
        if new.hasPrefix(old), new != old {
            return Mutation(
                range: NSRange(location: selection.location, length: 0),
                inserted: String(new.dropFirst(old.count)))
        }
        return Mutation(range: replacement, inserted: new)
    }

    static func precedingRange(rendered: String, selection: NSRange, expectedCaret: Int?) -> NSRange? {
        let units=(rendered as NSString).length
        guard units>0, let expectedCaret,
              selection.length==0,
              selection.location==expectedCaret,
              expectedCaret>=units else { return nil }
        return NSRange(location: expectedCaret-units, length: units)
    }
}
