import 'package:convora/core/config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Whether the AI service can be reached right now.
abstract interface class Connection {
  Future<bool> online();
}

/// Asks the backend itself, so Wi-Fi without internet (a hotel's sign-in
/// page, a router with no line) counts as offline. The question is an empty
/// `OPTIONS` call, which uses nothing of the user's plan.
class HttpConnection implements Connection {
  new({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _timeout = Duration(seconds: 8);

  @override
  Future<bool> online() async {
    try {
      final response = await _client
          .send(
            http.Request(
              'OPTIONS',
              Uri.parse(
                '${AppConfig.supabaseUrl}/functions/v1/convora-ai/plan',
              ),
            ),
          )
          .then(http.Response.fromStream)
          .timeout(_timeout);
      return response.statusCode == 200;
    } on Object catch (e) {
      // No signal, no DNS, a timeout: all the same here.
      debugPrint('Offline: $e');
      return false;
    }
  }
}

class FakeConnection implements Connection {
  bool isOnline = true;

  /// How many times it was asked.
  int asked = 0;

  @override
  Future<bool> online() async {
    asked++;
    return isOnline;
  }
}

final connectionProvider = Provider<Connection>((ref) => HttpConnection());
