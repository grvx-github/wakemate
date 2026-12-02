import 'dart:convert';
import 'package:http/http.dart' as http;

enum RatingCategory { rapid, blitz, bullet }

enum ChessComError { notFound, rateLimited, unavailable, decoding }

class ChessComException implements Exception {
  final ChessComError error;
  final double? retryAfter;
  const ChessComException(this.error, [this.retryAfter]);
  @override
  String toString() => 'ChessComException($error)';
}

class ChessComProfile {
  final String username;
  final String? name;
  final String? avatar;
  final String? country;
  const ChessComProfile({required this.username, this.name, this.avatar, this.country});
  factory ChessComProfile.fromJson(Map<String, dynamic> j) => ChessComProfile(
        username: j['username'] as String,
        name: j['name'] as String?,
        avatar: j['avatar'] as String?,
        country: j['country'] as String?,
      );
}

class ChessComStats {
  final Map<RatingCategory, int> ratings;
  final int? tacticsHighest;
  const ChessComStats(this.ratings, this.tacticsHighest);

  int? rating(RatingCategory c) => ratings[c];

  factory ChessComStats.fromJson(Map<String, dynamic> j) {
    final r = <RatingCategory, int>{};
    for (final c in RatingCategory.values) {
      final last = (j['chess_${c.name}'] as Map?)?['last'] as Map?;
      final v = last?['rating'];
      if (v is num) r[c] = v.toInt();
    }
    final t = ((j['tactics'] as Map?)?['highest'] as Map?)?['rating'];
    return ChessComStats(r, t is num ? t.toInt() : null);
  }
}

/// Chess.com Published-Data API. No auth. Usernames must be lowercase in the URL.
/// Limits: unauthenticated and rate-limited (HTTP 429); keep requests serial and cache.
class ChessComClient {
  final http.Client _client;
  final String userAgent;
  ChessComClient({http.Client? client, this.userAgent = 'WakeMate/1.0 (set a contact email here)'})
      : _client = client ?? http.Client();

  Future<ChessComProfile> profile(String username) => _get(username, '', ChessComProfile.fromJson);
  Future<ChessComStats> stats(String username) => _get(username, '/stats', ChessComStats.fromJson);

  Future<T> _get<T>(String username, String path, T Function(Map<String, dynamic>) parse) async {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) throw const ChessComException(ChessComError.notFound);
    final uri = Uri.parse('https://api.chess.com/pub/player/${Uri.encodeComponent(name)}$path');
    http.Response r;
    try {
      r = await _client.get(uri, headers: {'User-Agent': userAgent}).timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const ChessComException(ChessComError.unavailable);
    }
    switch (r.statusCode) {
      case 200:
        try {
          return parse(jsonDecode(r.body) as Map<String, dynamic>);
        } catch (_) {
          throw const ChessComException(ChessComError.decoding);
        }
      case 404:
        throw const ChessComException(ChessComError.notFound);
      case 429:
        throw ChessComException(ChessComError.rateLimited, double.tryParse(r.headers['retry-after'] ?? ''));
      default:
        throw const ChessComException(ChessComError.unavailable);
    }
  }
}

/// Game rating is NOT puzzle strength, so we seed with high uncertainty and let the first
/// few puzzles correct it quickly.
double seedRating(int rating) => rating.clamp(400, 2800).toDouble();
