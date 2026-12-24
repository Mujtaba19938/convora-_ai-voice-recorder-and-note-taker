import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the licences of the bundled fonts and of ported code to the app's
/// licence page, which lists the packages' licences on its own.
void registerLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (name, asset) in const [
      ('Outfit', 'assets/fonts/OFL.txt'),
      ('Noto Naskh Arabic', 'assets/fonts/NotoNaskhArabic-OFL.txt'),
      ('Voice (Libraries.dev)', 'assets/licenses/VoiceGlow.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString(asset));
    }
  });
}
