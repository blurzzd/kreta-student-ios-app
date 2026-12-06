import Foundation

/// Safe HTML entity decoding, tag stripping, and parser helpers for verified KRÉTA HTML responses.
public enum HTMLUtilities {
    /// Decodes common named and numeric HTML entities without requiring WebKit on background threads.
    public static func decodeEntities(_ input: String) -> String {
        var result = input
        let named: [(String, String)] = [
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
        for (entity, replacement) in named {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }

        // Hex numeric entities: &#xF3;
        result = replaceMatches(in: result, pattern: #"&#x([0-9A-Fa-f]+);"#) { match in
            guard let scalarValue = UInt32(match, radix: 16),
                  let scalar = UnicodeScalar(scalarValue) else { return nil }
            return String(scalar)
        }

        // Decimal numeric entities: &#233;
        result = replaceMatches(in: result, pattern: #"&#([0-9]+);"#) { match in
            guard let scalarValue = UInt32(match, radix: 10),
                  let scalar = UnicodeScalar(scalarValue) else { return nil }
            return String(scalar)
        }

        return result
    }

    public static func stripHTML(_ html: String?) -> String {
        guard let html = html, !html.isEmpty else { return "" }
        let withNewlines = html
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "</p>", with: "\n", options: .caseInsensitive)
        let stripped = withNewlines.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let decoded = decodeEntities(stripped)
        return decoded
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Parses verified `GET intezmenykereso.e-kreta.hu/instituteSelector/{q}?showOnlyLive=true` HTML items.
    public static func parseInstituteSelectorHTML(_ html: String) -> [InstituteItem] {
        let pattern = #"data-val="([^"]+)"[^>]*>([^<]+)<"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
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

    private static func replaceMatches(in text: String, pattern: String, transform: (String) -> String?) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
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
