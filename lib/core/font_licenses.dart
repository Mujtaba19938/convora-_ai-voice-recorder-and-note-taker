import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled fonts' licences to the app's licence page, which lists
/// the packages' licences on its own.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (font, asset) in const [
      ('Outfit', 'assets/fonts/OFL.txt'),
      ('Noto Naskh Arabic', 'assets/fonts/NotoNaskhArabic-OFL.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString(asset));
    }
  });
}
