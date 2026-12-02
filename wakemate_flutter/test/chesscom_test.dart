import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wakemate/services/chesscom.dart';

const statsJson =
    '{"chess_rapid":{"last":{"rating":1012,"date":1,"rd":50}},"chess_blitz":{"last":{"rating":940}},"tactics":{"highest":{"rating":1500},"lowest":{"rating":700}}}';

ChessComClient client(int status, String body, [Map<String, String> headers = const {}]) =>
    ChessComClient(client: MockClient((_) async => http.Response(body, status, headers: headers)));

void main() {
  test('stats decode', () async {
    final s = await client(200, statsJson).stats('Someone');
    expect(s.rating(RatingCategory.rapid), 1012);
    expect(s.rating(RatingCategory.bullet), isNull);
    expect(s.tacticsHighest, 1500);
  });

  test('not found', () async {
    expect(client(404, '{}').profile('x'), throwsA(isA<ChessComException>().having((e) => e.error, 'error', ChessComError.notFound)));
  });

  test('rate limited carries retry-after', () async {
    try {
      await client(429, '', {'retry-after': '12'}).profile('x');
      fail('should throw');
    } on ChessComException catch (e) {
      expect(e.error, ChessComError.rateLimited);
      expect(e.retryAfter, 12);
    }
  });

  test('bad JSON is a decoding error', () async {
    expect(client(200, '[]').stats('x'), throwsA(isA<ChessComException>().having((e) => e.error, 'error', ChessComError.decoding)));
  });

  test('seed clamps', () {
    expect(seedRating(3500), 2800);
    expect(seedRating(100), 400);
  });
}
