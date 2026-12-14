import Foundation
import Observation
import SwiftUI

/// Convora's texts in English, Urdu and Arabic.
///
/// The texts are the Android app's own ARB files (`lib/l10n/app_*.arb`),
/// bundled as `strings_<lang>.json`, so both apps say the same thing. This
/// reads them and fills in `{placeholders}` and the ICU plural and select
/// forms the ARB files use.
@Observable
final class Localizer {
    static let shared = Localizer()

    /// The languages Convora is written in.
    static let supported = ["en", "ur", "ar"]

    /// "en", "ur" or "ar": the app language the person picked, or the
    /// phone's when they picked none.
    private(set) var language: String

    /// What the person picked in Settings; nil follows the phone.
    var choice: String? {
        didSet {
            UserDefaults.standard.set(choice, forKey: "appLanguage")
            language = Self.resolve(choice)
        }
    }

    private var tables: [String: [String: String]] = [:]

    init(bundle: Bundle = .main) {
        let saved = UserDefaults.standard.string(forKey: "appLanguage")
        choice = saved
        language = Self.resolve(saved)
        for lang in Self.supported {
            guard
                let url = bundle.url(forResource: "strings_\(lang)", withExtension: "json"),
                let data = try? Data(contentsOf: url),
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }
            tables[lang] = json.compactMapValues { $0 as? String }
        }
    }

    /// Text tables given directly, for tests.
    init(tables: [String: [String: String]], language: String) {
        self.tables = tables
        self.language = language
    }

    private static func resolve(_ choice: String?) -> String {
        if let choice, supported.contains(choice) { return choice }
        for preferred in Locale.preferredLanguages {
            let code = String(preferred.prefix(2))
            if supported.contains(code) { return code }
        }
        return "en"
    }

    var isRightToLeft: Bool { language == "ur" || language == "ar" }

    var layoutDirection: LayoutDirection { isRightToLeft ? .rightToLeft : .leftToRight }

    var locale: Locale { Locale(identifier: language) }

    /// The text for [key] in the current language (English when missing),
    /// with [args] filled in.
    func text(_ key: String, _ args: [String: Any] = [:]) -> String {
        let pattern = tables[language]?[key] ?? tables["en"]?[key] ?? key
        return ICUMessage.format(pattern, args, language: language)
    }
}

/// [key]'s text in the app's language. Views that call this redraw when the
/// language changes.
func tr(_ key: String, _ args: [String: Any] = [:]) -> String {
    Localizer.shared.text(key, args)
}

/// The small part of ICU message format the ARB files use: `{name}`,
/// `{n, plural, =0{…} =1{…} one{…} other{…}}` and
/// `{x, select, a{…} other{…}}`, nested.
enum ICUMessage {
    static func format(_ pattern: String, _ args: [String: Any], language: String) -> String {
        var out = ""
        var i = pattern.startIndex
        while i < pattern.endIndex {
            let c = pattern[i]
            if c == "{", let close = matchingBrace(in: pattern, from: i) {
                let inner = String(pattern[pattern.index(after: i)..<close])
                out += argument(inner, args, language: language)
                i = pattern.index(after: close)
            } else {
                out.append(c)
                i = pattern.index(after: i)
            }
        }
        return out
    }

    /// The index of the `}` closing the `{` at [open].
    private static func matchingBrace(in s: String, from open: String.Index) -> String.Index? {
        var depth = 0
        var i = open
        while i < s.endIndex {
            if s[i] == "{" { depth += 1 }
            if s[i] == "}" {
                depth -= 1
                if depth == 0 { return i }
            }
            i = s.index(after: i)
        }
        return nil
    }

    private static func argument(_ inner: String, _ args: [String: Any], language: String) -> String {
        let parts = inner.split(separator: ",", maxSplits: 2, omittingEmptySubsequences: false)
        let name = parts[0].trimmingCharacters(in: .whitespaces)
        guard parts.count == 3 else { return describe(args[name]) ?? "{\(name)}" }
        let kind = parts[1].trimmingCharacters(in: .whitespaces)
        let cases = options(String(parts[2]))
        let chosen: String?
        switch kind {
        case "plural":
            let n = number(args[name]) ?? 0
            chosen = cases["=\(n)"] ?? cases[pluralCategory(n, language: language)] ?? cases["other"]
        case "select":
            chosen = cases[describe(args[name]) ?? ""] ?? cases["other"]
        default:
            chosen = nil
        }
        return format(chosen ?? "", args, language: language)
    }

    /// `=1{a} other{b}` as ["=1": "a", "other": "b"].
    private static func options(_ s: String) -> [String: String] {
        var result: [String: String] = [:]
        var i = s.startIndex
        while i < s.endIndex {
            while i < s.endIndex, s[i].isWhitespace { i = s.index(after: i) }
            guard let open = s[i...].firstIndex(of: "{") else { break }
            let key = s[i..<open].trimmingCharacters(in: .whitespaces)
            guard let close = matchingBrace(in: s, from: open) else { break }
            result[key] = String(s[s.index(after: open)..<close])
            i = s.index(after: close)
        }
        return result
    }

    /// CLDR plural categories for the app's languages.
    static func pluralCategory(_ n: Int, language: String) -> String {
        switch language {
        case "ar":
            if n == 0 { return "zero" }
            if n == 1 { return "one" }
            if n == 2 { return "two" }
            let rest = n % 100
            if (3...10).contains(rest) { return "few" }
            if (11...99).contains(rest) { return "many" }
            return "other"
        default:
            return n == 1 ? "one" : "other"
        }
    }

    private static func number(_ value: Any?) -> Int? {
        switch value {
        case let n as Int: n
        case let d as Double: Int(d)
        case let s as String: Int(s)
        default: nil
        }
    }

    private static func describe(_ value: Any?) -> String? {
        guard let value else { return nil }
        return "\(value)"
    }
}
