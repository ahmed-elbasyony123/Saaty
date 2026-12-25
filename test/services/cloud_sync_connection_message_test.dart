import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:saaty_journal/services/cloud_sync_service.dart';

/// A transport failure has to read as a failure with a cause, not as a stack
/// trace in the Arabic sync message. The Windows build of v1.7.0 showed the
/// user `ClientException with SocketException: Failed host lookup: ... errno =
/// 11001` verbatim.
void main() {
  test('an unresolved host says the host name could not be found', () {
    final error = http.ClientException(
      "Failed host lookup: 'pwmbpzgxhddyupknfzue.supabase.co' "
      '(OS Error: No such host is known, errno = 11001)',
      Uri.parse('https://pwmbpzgxhddyupknfzue.supabase.co/rest/v1/saaty_entries'),
    );

    final message = CloudSyncService.connectionFailureMessage(error);

    expect(message, contains('اسم المضيف'));
    expect(message, contains('الرابط'));
    // The user does not need the exception's own text, and the log already has
    // it: the caller writes it with the stack before returning this message.
    expect(message, isNot(contains('ClientException')));
    expect(message, isNot(contains('errno')));
    expect(message, isNot(contains('11001')));
  });

  test('a plain socket failure is a connection problem, not a DNS one', () {
    final message = CloudSyncService.connectionFailureMessage(
      const SocketException('Connection refused'),
    );

    expect(message, contains('تعذر الاتصال بالسحابة'));
    expect(message, isNot(contains('اسم المضيف')));
    expect(message, isNot(contains('SocketException')));
  });

  test('anything that is not a transport failure still carries its detail', () {
    final message = CloudSyncService.connectionFailureMessage(
      StateError('something else entirely'),
    );

    expect(message, contains('something else entirely'));
  });
}
