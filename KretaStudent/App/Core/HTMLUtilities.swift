import Foundation

/// Safe HTML entity decoding, tag stripping, and parser helpers for verified KRÉTA HTML responses.
/// Uses pre-compiled static regular expressions and fast-path checks to avoid regex compilation overhead.
public enum HTMLUtilities {
    private static let hexEntityRegex = try? NSRegularExpression(pattern: #"&#x([0-9A-Fa-f]+);"#)
    private static let decEntityRegex = try? NSRegularExpression(pattern: #"&#([0-9]+);"#)
    private static let brTagRegex = try? NSRegularExpression(pattern: #"<br\s*/?>"#, options: [.caseInsensitive])
    private static let htmlTagRegex = try? NSRegularExpression(pattern: #"<[^>]+>"#)
    private static let instituteSelectorRegex = try? NSRegularExpression(
        pattern: #"data-val="([^"]+)"[^>]*>([^<]+)<"#,
        options: [.caseInsensitive]
    )

    private static let namedEntities: [(String, String)] = [
        ("&amp;", "&"),
        ("&lt;", "<"),
        ("&gt;", ">"),
        ("&quot;", "\""),
        ("&#39;", "'"),
        ("&apos;", "'"),
        ("&nbsp;", " "),
        ("&ndash;", "–"),
        ("&mdash;", "—")
    ]

    /// Decodes common named and numeric HTML entities without requiring WebKit on background threads.
    public static func decodeEntities(_ input: String) -> String {
        guard input.contains("&") else { return input }

        var result = input
        for (entity, replacement) in namedEntities where result.contains(entity) {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }

        if result.contains("&#x") || result.contains("&#X"), let regex = hexEntityRegex {
            result = replaceMatches(in: result, regex: regex) { match in
                guard let scalarValue = UInt32(match, radix: 16),
                      let scalar = UnicodeScalar(scalarValue) else { return nil }
                return String(scalar)
            }
        }

        if result.contains("&#"), let regex = decEntityRegex {
            result = replaceMatches(in: result, regex: regex) { match in
                guard let scalarValue = UInt32(match, radix: 10),
                      let scalar = UnicodeScalar(scalarValue) else { return nil }
                return String(scalar)
            }
        }

        return result
    }

    public static func stripHTML(_ html: String?) -> String {
        guard let html = html, !html.isEmpty else { return "" }

        let decoded: String
        if html.contains("<") {
            var working = html
            if let brRegex = brTagRegex {
                let range = NSRange(working.startIndex..., in: working)
                working = brRegex.stringByReplacingMatches(in: working, range: range, withTemplate: "\n")
            }
            if working.contains("</p>") || working.contains("</P>") {
                working = working.replacingOccurrences(of: "</p>", with: "\n", options: .caseInsensitive)
            }
            if let tagRegex = htmlTagRegex {
                let range = NSRange(working.startIndex..., in: working)
                working = tagRegex.stringByReplacingMatches(in: working, range: range, withTemplate: "")
            }
            decoded = decodeEntities(working)
        } else {
            decoded = decodeEntities(html)
        }

        return decoded
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Parses verified `GET intezmenykereso.e-kreta.hu/instituteSelector/{q}?showOnlyLive=true` HTML items.
    public static func parseInstituteSelectorHTML(_ html: String) -> [InstituteItem] {
        guard let regex = instituteSelectorRegex else { return [] }
        let nsRange = NSRange(html.startIndex..., in: html)
        let matches = regex.matches(in: html, options: [], range: nsRange)
        return matches.compactMap { match in
            guard match.numberOfRanges >= 3,
                  let codeRange = Range(match.range(at: 1), in: html),
                  let nameRange = Range(match.range(at: 2), in: html) else {
                return nil
            }
            let code = String(html[codeRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawName = decodeEntities(String(html[nameRange])).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !code.isEmpty, !rawName.isEmpty else { return nil }
            return InstituteItem(code: code, displayName: rawName)
        }
    }

    /// Extracts bootstrap parameters from `GET /TanuloErtekeles/Osztalyzatok` HTML.
    public static func parseGradesBootstrapHTML(_ html: String) -> GradesBootstrapParams? {
        func extract(_ key: String) -> String? {
            let pattern = #"\b\#(key)\s*:\s*"?([A-Za-z0-9]+)"?"#
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
                  let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let range = Range(match.range(at: 1), in: html) else {
                return nil
            }
            return String(html[range])
        }

        guard let tanuloId = extract("tanuloId"),
              let feladatId = extract("oktatasiNevelesiFeladatId"),
              let csoportRaw = extract("tanuloCsoportId"),
              let csoportId = Int(csoportRaw) else {
            return nil
        }
        let showClassAvg = (extract("isOsztalyAtlagMegjelenik") ?? "True").lowercased() == "true"
        return GradesBootstrapParams(
            tanuloId: tanuloId,
            oktatasiNevelesiFeladatId: feladatId,
            tanuloCsoportId: csoportId,
            isOsztalyAtlagMegjelenik: showClassAvg
        )
    }

    private static func replaceMatches(
        in text: String,
        regex: NSRegularExpression,
        transform: (String) -> String?
    ) -> String {
        var output = text
        let matches = regex.matches(in: output, range: NSRange(output.startIndex..., in: output)).reversed()
        for match in matches {
            guard match.numberOfRanges >= 2,
                  let fullRange = Range(match.range(at: 0), in: output),
                  let capRange = Range(match.range(at: 1), in: output),
                  let replacement = transform(String(output[capRange])) else {
                continue
            }
            output.replaceSubrange(fullRange, with: replacement)
        }
        return output
    }
}
