/// Telling whether a transcript is Urdu, to offer translating it into
/// English. Speech recognition writes spoken Urdu three ways: in Urdu
/// script, in Hindi (Devanagari) script, or, once rewritten, in Roman Urdu.
library;

/// Common Urdu words as people write them in Latin letters. Kept to words
/// that are rare in English, so an English transcript isn't mistaken.
const _romanUrduWords = {
  'hai',
  'hain',
  'hay',
  'nahi',
  'nahin',
  'nai',
  'kya',
  'kia',
  'kyun',
  'kyunki',
  'mein',
  'mai',
  'main',
  'aur',
  'ke',
  'ki',
  'ka',
  'ko',
  'se',
  'tha',
  'thi',
  'thay',
  'the',
  'ho',
  'hum',
  'tum',
  'aap',
  'ap',
  'yeh',
  'ye',
  'woh',
  'wo',
  'bhi',
  'kar',
  'karna',
  'karo',
  'karen',
  'karein',
  'raha',
  'rahi',
  'rahe',
  'liye',
  'lie',
  'gaya',
  'gayi',
  'diya',
  'kuch',
  'sab',
  'abhi',
  'phir',
  'bhai',
  'yaar',
  'acha',
  'achha',
  'theek',
  'thik',
  'jab',
  'tab',
  'agar',
  'lekin',
  'magar',
  'baat',
  'kal',
  'aaj',
  'baje',
  'wala',
  'wali',
  'hoga',
  'hogi',
  'chahiye',
  'mujhe',
  'humein',
  'unko',
  'isko',
  'usko',
  'yahan',
  'wahan',
  'kaise',
  'kitna',
  'bohat',
  'bahut',
};

/// Words like "the", "main" and "ho" are English too: they count only
/// beside surely Urdu ones.
const _alsoEnglish = {'the', 'main', 'ho', 'se', 'ye', 'tab', 'sab', 'kal'};

final _word = RegExp("[a-zA-Z']+");

/// Whether [text] is mostly Urdu in Urdu or Hindi script, or Roman Urdu:
/// then offering an English translation makes sense.
bool looksUrdu(String text) {
  var letters = 0;
  var urduScript = 0;
  for (final rune in text.runes) {
    // Arabic script (Urdu) and its extensions.
    final arabic =
        (rune >= 0x0600 && rune <= 0x06FF) ||
        (rune >= 0x0750 && rune <= 0x077F) ||
        (rune >= 0xFB50 && rune <= 0xFDFF) ||
        (rune >= 0xFE70 && rune <= 0xFEFF);
    final devanagari = rune >= 0x0900 && rune <= 0x097F;
    final latin =
        (rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A);
    if (arabic || devanagari) urduScript++;
    if (arabic || devanagari || latin) letters++;
  }
  if (letters == 0) return false;
  if (urduScript / letters >= 0.3) return true;
  return isRomanUrdu(text);
}

/// Whether [text] reads as Roman Urdu: enough of its words are Urdu ones.
bool isRomanUrdu(String text) {
  final words = [
    for (final m in _word.allMatches(text)) m.group(0)!.toLowerCase(),
  ];
  if (words.length < 3) return false;
  var urdu = 0;
  var sure = 0;
  for (final w in words) {
    if (!_romanUrduWords.contains(w)) continue;
    urdu++;
    if (!_alsoEnglish.contains(w)) sure++;
  }
  return sure >= 2 && urdu / words.length >= 0.2;
}
