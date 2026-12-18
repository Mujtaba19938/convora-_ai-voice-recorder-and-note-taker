import Foundation

/// Telling whether a transcript is Urdu, to offer translating it into
/// English; the Android app's `looksUrdu` in lib/features/library/
/// urdu_text.dart. Speech recognition writes spoken Urdu in Urdu script,
/// in Hindi (Devanagari) script, or, once rewritten, in Roman Urdu.
enum UrduText {
    /// Common Urdu words as people write them in Latin letters.
    static let romanWords: Set<String> = [
        "hai", "hain", "hay", "nahi", "nahin", "nai", "kya", "kia", "kyun",
        "kyunki", "mein", "mai", "main", "aur", "ke", "ki", "ka", "ko", "se",
        "tha", "thi", "thay", "the", "ho", "hum", "tum", "aap", "ap", "yeh",
        "ye", "woh", "wo", "bhi", "kar", "karna", "karo", "karen", "karein",
        "raha", "rahi", "rahe", "liye", "lie", "gaya", "gayi", "diya", "kuch",
        "sab", "abhi", "phir", "bhai", "yaar", "acha", "achha", "theek", "thik",
        "jab", "tab", "agar", "lekin", "magar", "baat", "kal", "aaj", "baje",
        "wala", "wali", "hoga", "hogi", "chahiye", "mujhe", "humein", "unko",
        "isko", "usko", "yahan", "wahan", "kaise", "kitna", "bohat", "bahut",
    ]

    /// Words English has too: they count only beside surely Urdu ones.
    static let alsoEnglish: Set<String> = ["the", "main", "ho", "se", "ye", "tab", "sab", "kal"]

    /// Whether [text] is mostly Urdu in Urdu or Hindi script, or Roman Urdu.
    static func looksUrdu(_ text: String) -> Bool {
        var letters = 0
        var urduScript = 0
        for u in text.unicodeScalars {
            let v = u.value
            let arabic = (0x0600...0x06FF).contains(v) || (0x0750...0x077F).contains(v)
                || (0xFB50...0xFDFF).contains(v) || (0xFE70...0xFEFF).contains(v)
            let devanagari = (0x0900...0x097F).contains(v)
            let latin = (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v)
            if arabic || devanagari { urduScript += 1 }
            if arabic || devanagari || latin { letters += 1 }
        }
        guard letters > 0 else { return false }
        if Double(urduScript) / Double(letters) >= 0.3 { return true }
        return isRomanUrdu(text)
    }

    /// Whether [text] reads as Roman Urdu: enough of its words are Urdu.
    static func isRomanUrdu(_ text: String) -> Bool {
        let words = text.lowercased()
            .split { !($0.isASCII && ($0.isLetter || $0 == "'")) }
            .map(String.init)
        guard words.count >= 3 else { return false }
        let urdu = words.filter { romanWords.contains($0) }
        let sure = urdu.filter { !alsoEnglish.contains($0) }
        return sure.count >= 2 && Double(urdu.count) / Double(words.count) >= 0.2
    }
}
