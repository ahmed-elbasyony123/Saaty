import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saaty_journal/services/cloud_sync_service.dart';

/// A table that is not on the project is not an empty table (#130).
///
/// The pull path used to answer `null` to a 404, to a failed request and to a
/// table with no rows, and every caller turned that into a note on a success
/// message. A whole table could be absent for months while the app said the
/// sync was healthy, which is exactly what happened to the sessions table.
void main() {
  const base = 'https://project.supabase.co';
  const path = 'saaty_goals?user_id=eq.u1&select=*';
  const headers = {'apikey': 'k'};

  MockClient respond(int status, String body) =>
      MockClient((request) async => http.Response(body, status));

  test('a 404 with PGRST205 is a missing table, not an empty one', () async {
    final result = await CloudSyncService.fetchAllRows(
      base,
      path,
      headers,
      client: respond(
        404,
        '{"code":"PGRST205","message":"Could not find the table '
        "'public.saaty_goals' in the schema cache\"}",
      ),
    );

    expect(result.missingTable, isTrue);
    expect(result.rows, isNull);
  });

  test('a 42P01 body is a missing table too', () async {
    final result = await CloudSyncService.fetchAllRows(
      base,
      path,
      headers,
      client: respond(400, '{"code":"42P01","message":"relation does not exist"}'),
    );

    expect(result.missingTable, isTrue);
    expect(result.rows, isNull);
  });

  test('an empty 200 is still a success with no rows', () async {
    final result = await CloudSyncService.fetchAllRows(
      base,
      path,
      headers,
      client: respond(200, '[]'),
    );

    expect(result.missingTable, isFalse);
    expect(result.statusCode, isNull);
    expect(result.rows, isEmpty);
  });

  test('a server error is a failure, not an absence', () async {
    final result = await CloudSyncService.fetchAllRows(
      base,
      path,
      headers,
      client: respond(500, 'boom'),
    );

    expect(result.missingTable, isFalse);
    expect(result.statusCode, 500);
    expect(result.rows, isNull);
  });

  test('the gap message names the tables, the SQL, and what did sync',
      () {
    final message = CloudSyncService.syncGapMessage(
      missingTables: const ['saaty_goals', 'saaty_habit_checkins'],
      unreadableTables: const [],
    );

    expect(message, contains('saaty_goals'));
    expect(message, contains('saaty_habit_checkins'));
    expect(message, contains('supabase/migrations'));
    // The red state has to say the rest landed: "nothing was backed up" would
    // be a worse lie than the green one this replaces.
    expect(message, contains('باقي البيانات تمت مزامنتها'));
    expect(message, isNot(contains('جداول تعذّرت قراءتها')));
  });

  test('a table that could not be read is worded apart from a missing one',
      () {
    final message = CloudSyncService.syncGapMessage(
      missingTables: const ['saaty_goals'],
      unreadableTables: const ['saaty_health_logs'],
    );

    expect(message, contains('جداول غير موجودة'));
    expect(message, contains('جداول تعذّرت قراءتها'));
    expect(message, contains('saaty_health_logs'));
  });
}
