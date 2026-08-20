import 'package:flutter_test/flutter_test.dart';
import 'package:tchaka/features/projects/data/project_matching_service.dart';

void main() {
  group('ProjectMatchingService.calculateMatchScore', () {
    test('returns 0 when user has no skills and follows nobody', () {
      final score = ProjectMatchingService.calculateMatchScore(
        project: {
          'required_skill_ids': <String>['skill-a'],
        },
        userSkills: [],
      );

      expect(score, 0);
    });

    test('calculates partial skill coverage correctly', () {
      final score = ProjectMatchingService.calculateMatchScore(
        project: {
          'creator_id': 'creator-1',
          'required_skill_ids': <String>['skill-a', 'skill-b'],
          'feed_score': 50,
          'impact_score': 20,
        },
        userSkills: [
          {
            'skill_id': 'skill-a',
            'proficiency': 5,
          },
          {
            'skill_id': 'skill-unrelated',
            'proficiency': 5,
          },
        ],
      );

      // Coverage: 1/2 * 55 = 27.5
      // Proficiency: 5/5 * 15 = 15
      // Engagement: 50/100 * 10 = 5
      // Impact: 20/100 * 10 = 2
      // Follow: 0
      // Total = 49.5
      expect(score, closeTo(49.5, 0.001));
    });

    test('adds exactly 10 points for a followed creator', () {
      final project = {
        'creator_id': 'creator-1',
        'required_skill_ids': <String>['skill-a', 'skill-b'],
        'feed_score': 50,
        'impact_score': 20,
      };

      final userSkills = [
        {
          'skill_id': 'skill-a',
          'proficiency': 5,
        },
      ];

      final withoutFollow =
          ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: userSkills,
      );

      final withFollow =
          ProjectMatchingService.calculateMatchScore(
        project: project,
        userSkills: userSkills,
        followedCreatorIds: {'creator-1'},
      );

      expect(
        withFollow - withoutFollow,
        closeTo(10, 0.001),
      );
    });

    test('does not add follow bonus for another creator', () {
      final score =
          ProjectMatchingService.calculateMatchScore(
        project: {
          'creator_id': 'creator-1',
          'required_skill_ids': <String>[],
        },
        userSkills: [],
        followedCreatorIds: {'someone-else'},
      );

      expect(score, 0);
    });

    test('uses engagement and impact when no skills are required', () {
      final score =
          ProjectMatchingService.calculateMatchScore(
        project: {
          'creator_id': 'creator-1',
          'required_skill_ids': <String>[],
          'feed_score': 80,
          'impact_score': 40,
        },
        userSkills: [
          {
            'skill_id': 'skill-x',
            'proficiency': 3,
          },
        ],
      );

      // (0.8 * 0.5 + 0.4 * 0.5) * 100 = 60
      expect(score, closeTo(60, 0.001));
    });

    test('uses skill_ids when required_skill_ids is absent', () {
      final score =
          ProjectMatchingService.calculateMatchScore(
        project: {
          'creator_id': 'creator-1',
          'skill_ids': <String>['skill-a'],
          'feed_score': 0,
          'impact_score': 0,
        },
        userSkills: [
          {
            'skill_id': 'skill-a',
            'proficiency': 5,
          },
        ],
      );

      // Full coverage = 55
      // Full proficiency = 15
      // Engagement = 0
      // Impact = 0
      // Follow = 0
      // Total = 70
      expect(score, closeTo(70, 0.001));
    });

    test('clamps score between 0 and 100', () {
      final score =
          ProjectMatchingService.calculateMatchScore(
        project: {
          'creator_id': 'creator-1',
          'required_skill_ids': <String>['skill-a'],
          'feed_score': 1000000,
          'impact_score': 1000000,
        },
        userSkills: [
          {
            'skill_id': 'skill-a',
            'proficiency': 5,
          },
        ],
        followedCreatorIds: {'creator-1'},
      );

      expect(score, lessThanOrEqualTo(100));
      expect(score, greaterThanOrEqualTo(0));
    });

    test('clamps proficiency to the 1-5 range', () {
      final score =
          ProjectMatchingService.calculateMatchScore(
        project: {
          'required_skill_ids': <String>['skill-a'],
          'feed_score': 0,
          'impact_score': 0,
        },
        userSkills: [
          {
            'skill_id': 'skill-a',
            'proficiency': 100,
          },
        ],
      );

      expect(score, closeTo(70, 0.001));
    });

    test('ignores invalid skill entries', () {
      final score =
          ProjectMatchingService.calculateMatchScore(
        project: {
          'required_skill_ids': <String>['skill-a'],
          'feed_score': 0,
          'impact_score': 0,
        },
        userSkills: [
          {
            'skill_id': '',
            'proficiency': 5,
          },
          {
            'proficiency': 5,
          },
        ],
      );

      expect(score, 0);
    });
  });

  group('ProjectMatchingService.rankProjects', () {
    test('sorts projects from most to least relevant', () {
      final userSkills = [
        {
          'skill_id': 'skill-a',
          'proficiency': 5,
        },
      ];

      final projects = [
        {
          'id': 'low',
          'creator_id': 'c1',
          'required_skill_ids': <String>[
            'skill-a',
            'skill-b',
            'skill-c',
          ],
        },
        {
          'id': 'high',
          'creator_id': 'c2',
          'required_skill_ids': <String>[
            'skill-a',
          ],
        },
      ];

      final ranked = ProjectMatchingService.rankProjects(
        projects: projects,
        userSkills: userSkills,
      );

      expect(ranked.first['id'], 'high');
      expect(ranked.last['id'], 'low');
    });

    test('adds match_score to every project', () {
      final projects = [
        {
          'id': 'p1',
          'creator_id': 'c1',
          'required_skill_ids': <String>['skill-a'],
        },
        {
          'id': 'p2',
          'creator_id': 'c2',
          'required_skill_ids': <String>['skill-b'],
        },
      ];

      final ranked = ProjectMatchingService.rankProjects(
        projects: projects,
        userSkills: [
          {
            'skill_id': 'skill-a',
            'proficiency': 5,
          },
        ],
      );

      expect(ranked.length, 2);
      expect(ranked[0].containsKey('match_score'), true);
      expect(ranked[1].containsKey('match_score'), true);
    });

    test('flags followed creators correctly', () {
      final projects = [
        {
          'id': 'p1',
          'creator_id': 'followed',
        },
        {
          'id': 'p2',
          'creator_id': 'not-followed',
        },
      ];

      final ranked = ProjectMatchingService.rankProjects(
        projects: projects,
        userSkills: [],
        followedCreatorIds: {'followed'},
      );

      final byId = <String, Map<String, dynamic>>{
        for (final project in ranked)
          project['id'].toString(): project,
      };

      expect(
        byId['p1']?['from_followed_creator'],
        true,
      );

      expect(
        byId['p2']?['from_followed_creator'],
        false,
      );
    });
  });

  group('ProjectMatchingService.getRelevantProjects', () {
    test('excludes projects below minimum score', () {
      final userSkills = [
        {
          'skill_id': 'skill-a',
          'proficiency': 5,
        },
      ];

      final projects = [
        {
          'id': 'relevant',
          'creator_id': 'c1',
          'required_skill_ids': <String>['skill-a'],
        },
        {
          'id': 'irrelevant',
          'creator_id': 'c2',
          'required_skill_ids': <String>['skill-z'],
        },
      ];

      final relevant =
          ProjectMatchingService.getRelevantProjects(
        projects: projects,
        userSkills: userSkills,
        minimumScore: 25,
      );

      expect(
        relevant.map((project) => project['id']),
        contains('relevant'),
      );

      expect(
        relevant.map((project) => project['id']),
        isNot(contains('irrelevant')),
      );
    });

    test('uses the default minimum score of 25', () {
      final projects = [
        {
          'id': 'good',
          'creator_id': 'c1',
          'required_skill_ids': <String>['skill-a'],
        },
        {
          'id': 'bad',
          'creator_id': 'c2',
          'required_skill_ids': <String>['skill-z'],
        },
      ];

      final relevant =
          ProjectMatchingService.getRelevantProjects(
        projects: projects,
        userSkills: [
          {
            'skill_id': 'skill-a',
            'proficiency': 5,
          },
        ],
      );

      expect(
        relevant.map((project) => project['id']),
        contains('good'),
      );

      expect(
        relevant.map((project) => project['id']),
        isNot(contains('bad')),
      );
    });
  });
}
