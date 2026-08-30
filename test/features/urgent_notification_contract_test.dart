import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Sprint 11 emergency notification migration exists and uses safe event deduplication', () {
    final file = File('supabase/migrations/078_urgent_notification_events.sql');
    expect(file.existsSync(), isTrue);

    final sql = file.readAsStringSync();
    expect(sql, contains('notifications_urgent_event_unique_idx'));
    expect(sql, contains('notify_urgent_resolution'));
    expect(sql, contains('notify_urgent_response_status'));
    expect(sql, contains('on conflict do nothing'));
  });
}
