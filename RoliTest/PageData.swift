import Foundation

/// Reads JSON data embedded in Rolimons web pages as `var name = ...;`.
enum PageData {
    /// The JSON literal assigned to `var <name> =` in the page, found by bracket matching.
    static func jsonVariable(_ name: String, in html: String) -> Data? {
        // Find `var name` followed by spaces or `=` (so `var trade_ads` skips `var trade_ads_note`).
        var searchStart = html.startIndex
        var found: Range<String.Index>?
        while let r = html.range(of: "var \(name)", range: searchStart..<html.endIndex) {
            let next = html[r.upperBound...].first
            if next == " " || next == "=" { found = r; break }
            searchStart = r.upperBound
        }
        guard let marker = found else { return nil }
        let bytes = Array(html.utf8[marker.upperBound...].prefix(20_000_000))
        var i = 0
        while i < bytes.count, bytes[i] == UInt8(ascii: " ") || bytes[i] == UInt8(ascii: "=") { i += 1 }
        guard i < bytes.count, bytes[i] == UInt8(ascii: "{") || bytes[i] == UInt8(ascii: "[") else { return nil }

        let start = i
        var depth = 0
        var inString = false
        var escaped = false
        while i < bytes.count {
            let c = bytes[i]
            if inString {
                if escaped { escaped = false }
                else if c == UInt8(ascii: "\\") { escaped = true }
                else if c == UInt8(ascii: "\"") { inString = false }
            } else if c == UInt8(ascii: "\"") {
                inString = true
            } else if c == UInt8(ascii: "{") || c == UInt8(ascii: "[") {
                depth += 1
            } else if c == UInt8(ascii: "}") || c == UInt8(ascii: "]") {
                depth -= 1
                if depth == 0 { return Data(bytes[start...i]) }
            }
            i += 1
        }
        return nil
    }
}
