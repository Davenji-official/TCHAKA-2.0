import 'package:flutter_test/flutter_test.dart';
import 'package:tchaka/features/projects/data/project_matching_service.dart';

/// These tests never touch Supabase — calculateMatchScore, rankProjects
/// and getRelevantProjects are pure functions over the maps they're
/// given. No setUpAll, no mocking: real logic, real assertions, exactly
/// what a unit test should be.
void main() {
  group('ProjectMatchingService.calculateMatchScore', () {
    test('returns 0 when the user has no skills and follows nobody', () {
      final score = ProjectMatchingService.calculateMatchScore(
        project: {'required_skill_ids': []},
        userSkills: [],
      );

      expect(score, 0);
    });

    test('scores partial skill coverage with the documented weights', () {
      // Requires 2 skills; the user only has one of them, at max
      // proficiency. Also has an unrelated skill, which must not count.
      final project = {
        'creator_id': 'creator-1',
        'required_skill_ids': ['skill-a', 'skill-b'],
        'feed_score': 50,
        'impact_score': 20,
      };

      final userSkills = [
        {'skill_id': 'skill-a', 'proficiency': 5},
        {'skill_id': 'skill-unrelated', 'proficiency': 5},
      ];

      final score = ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: userSkills,
      );

      // coverage 1/2 * 55  = 27.5
      // proficiency 5/5 * 15 = 15
      // engagement 50/100 * 10 = 5
      // impact 20/100 * 10 = 2
      // follow bonus (not followed) = 0
      expect(score, closeTo(49.5, 0.001));
    });

    test('adds exactly a 10-point bonus for a followed creator', () {
      final project = {
        'creator_id': 'creator-1',
        'required_skill_ids': ['skill-a', 'skill-b'],
        'feed_score': 50,
        'impact_score': 20,
      };

      final userSkills = [
        {'skill_id': 'skill-a', 'proficiency': 5},
      ];

      final withoutFollow = ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: userSkills,
      );

      final withFollow = ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: userSkills,
        followedCreatorIds: {'creator-1'},
      );

      expect(withFollow - withoutFollow, closeTo(10, 0.001));
    });

    test('does not give the follow bonus for a different creator', () {
      final project = {
        'creator_id': 'creator-1',
        'required_skill_ids': <String>[],
      };

      final score = ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: [],
        followedCreatorIds: {'someone-else'},
      );

      expect(score, 0);
    });

    test(
      'falls back to engagement/impact when the project has no '
      'required skills listed',
      () {
        final project = {
          'creator_id': 'creator-1',
          'required_skill_ids': <String>[],
          'feed_score': 80,
          'impact_score': 40,
        };

        final score = ProjectMatchingService.calculateMatchScore(
          project: project,
          userSkills: [
            {'skill_id': 'skill-x', 'proficiency': 3},
          ],
        );

        // (0.8 * 0.5 + 0.4 * 0.5) * 100 = 60
        expect(score, closeTo(60, 0.001));
      },
    );

    test('reads required skills from skill_ids when required_skill_ids '
        'is absent', () {
      final project = {
        'creator_id': 'creator-1',
        'skill_ids': ['skill-a'],
        'feed_score': 0,
        'impact_score': 0,
      };

      final full = ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: [
          {'skill_id': 'skill-a', 'proficiency': 5},
        ],
      );

      // Full coverage + full proficiency, zero engagement/impact/follow.
      expect(full, closeTo(70, 0.001));
    });

    test('clamps the score into the 0-100 range', () {
      final project = {
        'creator_id': 'creator-1',
        'required_skill_ids': ['skill-a'],
        'feed_score': 1000000,
        'impact_score': 1000000,
      };

      final score = ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: [
          {'skill_id': 'skill-a', 'proficiency': 5},
        ],
        followedCreatorIds: {'creator-1'},
      );

      expect(score, lessThanOrEqualTo(100));
      expect(score, greaterThanOrEqualTo(0));
    });
  });

  group('ProjectMatchingService.rankProjects', () {
    test('sorts projects from most to least relevant', () {
      final userSkills = [
        {'skill_id': 'skill-a', 'proficiency': 5},
      ];

      final projects = [
        {
          'id': 'low',
          'creator_id': 'c1',
          'required_skill_ids': ['skill-a', 'skill-b', 'skill-c'],
        },
        {
          'id': 'high',
          'creator_id': 'c2',
          'required_skill_ids': ['skill-a'],
        },
      ];

      final ranked = ProjectMatchingService.rankProjects(
        projects: projects,
        userSkills: userSkills,
      );

      expect(ranked.first['id'], 'high');
      expect(ranked.last['id'], 'low');
    });

    test('flags from_followed_creator correctly per project', () {
      final projects = [
        {'id': 'p1', 'creator_id': 'followed'},
        {'id': 'p2', 'creator_id': 'not-followed'},
      ];

      final ranked = ProjectMatchingService.rankProjects(
        projects: projects,
        userSkills: [],
        followedCreatorIds: {'followed'},
      );

      final byId = {for (final p in ranked) p['id']: p};

      expect(byId['p1']!['from_followed_creator'], true);
      expect(byId['p2']!['from_followed_creator'], false);
    });
  });

  group('ProjectMatchingService.getRelevantProjects', () {
    test('excludes projects below the minimum score', () {
      final userSkills = [
        {'skill_id': 'skill-a', 'proficiency': 5},
      ];

      final projects = [
        {
          // Fully matched — well above any reasonable threshold.
          'id': 'relevant',
          'creator_id': 'c1',
          'required_skill_ids': ['skill-a'],
        },
        {
          // No overlap at all with the user's skills.
          'id': 'irrelevant',
          'creator_id': 'c2',
          'required_skill_ids': ['skill-z'],
        },
      ];

      final relevant = ProjectMatchingService.getRelevantProjects(
        projects: projects,
        userSkills: userSkills,
        minimumScore: 25,
      );

      expect(relevant.map((p) => p['id']), contains('relevant'));
      expect(relevant.map((p) => p['id']), isNot(contains('irrelevant')));
    });
  });
}
