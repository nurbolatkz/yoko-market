import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/services/install_referrer_invite.dart';
import 'package:yokomarket/services/pending_invite.dart';

void main() {
  final now = DateTime(2026, 12, 11, 12);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('codeFrom', () {
    test('plain, encoded, among utm params, lower case', () {
      expect(InstallReferrerInvite.codeFrom('invite_code=RQKYRG'), 'RQKYRG');
      expect(InstallReferrerInvite.codeFrom('invite_code%3DRQKYRG'), 'RQKYRG');
      expect(
        InstallReferrerInvite.codeFrom(
          'utm_source=invite&utm_medium=landing&invite_code=rqkyrg',
        ),
        'RQKYRG',
      );
    });

    test('organic installs and junk → null', () {
      expect(
        InstallReferrerInvite.codeFrom(
          'utm_source=google-play&utm_medium=organic',
        ),
        isNull,
      );
      expect(InstallReferrerInvite.codeFrom(null), isNull);
      expect(InstallReferrerInvite.codeFrom(''), isNull);
      expect(InstallReferrerInvite.codeFrom('invite_code=<script>'), isNull);
      expect(InstallReferrerInvite.codeFrom('%E0%A4%A'), isNull);
    });
  });

  group('captureOnce', () {
    Future<InstallReferrerData> Function() reader(
      String? referrer, {
      Duration ago = const Duration(minutes: 5),
      List<int>? calls,
    }) => () async {
      calls?.add(1);
      return (referrer: referrer, installBegin: now.subtract(ago));
    };

    test('fresh install from the invite page → pending invite', () async {
      final code = await InstallReferrerInvite.captureOnce(
        read: reader('invite_code=RQKYRG'),
        now: () => now,
      );
      expect(code, 'RQKYRG');
      expect(await PendingInvite.peek(), 'RQKYRG');
    });

    test('read once per install', () async {
      final calls = <int>[];
      await InstallReferrerInvite.captureOnce(
        read: reader('invite_code=RQKYRG', calls: calls),
        now: () => now,
      );
      await PendingInvite.clear();
      final again = await InstallReferrerInvite.captureOnce(
        read: reader('invite_code=RQKYRG', calls: calls),
        now: () => now,
      );
      expect(again, isNull);
      expect(calls.length, 1);
      expect(await PendingInvite.peek(), isNull);
    });

    test('an app update long after install shows no old invite', () async {
      final code = await InstallReferrerInvite.captureOnce(
        read: reader('invite_code=RQKYRG', ago: const Duration(days: 40)),
        now: () => now,
      );
      expect(code, isNull);
      expect(await PendingInvite.peek(), isNull);
    });

    test('a link that opened the app wins', () async {
      await PendingInvite.save('LINK42');
      await InstallReferrerInvite.captureOnce(
        read: reader('invite_code=RQKYRG'),
        now: () => now,
      );
      expect(await PendingInvite.peek(), 'LINK42');
    });

    test('no Play services → nothing, never throws', () async {
      final code = await InstallReferrerInvite.captureOnce(
        read: () async => throw Exception('SERVICE_UNAVAILABLE'),
        now: () => now,
      );
      expect(code, isNull);
    });
  });
}
