import 'package:flutter_test/flutter_test.dart';
import 'package:tchaka/features/urgent/domain/urgent_need.dart';

void main() {
  group('UrgentNeed production contract', () {
    test('parses targeting and severity from Supabase rows', () {
      final need = UrgentNeed.fromMap({
        'id': 'u1',
        'title': 'Aide sanitaire',
        'description': 'Besoin urgent',
        'category': 'sante',
        'severity': 'critical',
        'status': 'mobilizing',
        'author_id': 'a1',
        'location': 'Port-au-Prince',
        'latitude': 18.54,
        'longitude': -72.34,
        'required_skill_ids': ['medical'],
        'resource_types': ['water', 'medicine'],
        'target_types': ['expert', 'organization', 'nearby'],
        'created_at': '2026-08-29T12:00:00Z',
      });

      expect(need.isCritical, isTrue);
      expect(need.status, UrgentStatus.mobilizing);
      expect(need.requiredSkillIds, contains('medical'));
      expect(need.resourceTypes, contains('medicine'));
      expect(need.targetTypes, contains(UrgentTargetType.nearby));
      expect(need.latitude, 18.54);
    });

    test('expired urgency is never considered active', () {
      final need = UrgentNeed.fromMap({
        'id': 'u2',
        'title': 'Besoin',
        'description': 'Besoin',
        'severity': 'high',
        'status': 'active',
        'created_at': '2026-08-29T12:00:00Z',
        'expires_at': '2020-01-01T00:00:00Z',
      });

      expect(need.isActive, isFalse);
    });
  });
}
