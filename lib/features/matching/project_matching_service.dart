// lib/features/matching/project_matching_service.dart

import 'dart:math';

class ProjectMatchingService {
  /// Compute a match score between a user profile and a project description.
  /// This is a client-side helper for fast predictions; authoritative scoring
  /// should run server-side (RPC) for production.
  static Map<String, dynamic> computeMatchScore({
    required List<String> userSkills,
    required List<String> userDomains,
    required int userExperienceYears,
    required bool userAvailable,
    required String userCountry,
    required List<Map<String, dynamic>> projectNeeds,
    required List<String> projectDomains,
    required String projectCountry,
  }) {
    // parameters / weights (configurable)
    double wSkills = 0.40;
    double wDomain = 0.20;
    double wExperience = 0.15;
    double wAvailability = 0.10;
    double wLocation = 0.05;
    double wActivity = 0.10; // placeholder for activity/engagement

    // skill matching: count how many required skills the user has
    int totalNeeded = projectNeeds.length;
    int matchedSkills = 0;
    int matchedPriority = 0;
    for (final need in projectNeeds) {
      final String skill = (need['skill'] ?? '').toString().toLowerCase();
      final int priority = (need['priority'] ?? 2) as int; // 1 high,2 med,3 low
      if (skill.isEmpty) continue;
      if (userSkills.map((s) => s.toLowerCase()).contains(skill)) {
        matchedSkills += 1;
        matchedPriority += (4 - priority); // give more weight to higher priority
      }
    }

    double skillsScore = totalNeeded > 0 ? (matchedSkills / totalNeeded) : 0.0;

    // domain matching
    int domainMatches = projectDomains.where((d) => userDomains.map((u) => u.toLowerCase()).contains(d.toLowerCase())).length;
    double domainScore = projectDomains.isNotEmpty ? (domainMatches / projectDomains.length) : 0.0;

    // experience: check if userExperienceYears meets average requirement from projectNeeds
    int minExpReq = 0;
    int countExpConstraints = 0;
    for (final need in projectNeeds) {
      if (need.containsKey('experience_required') && need['experience_required'] is int) {
        minExpReq += need['experience_required'] as int;
        countExpConstraints += 1;
      }
    }
    double experienceScore = 0.0;
    if (countExpConstraints > 0) {
      double avgReq = minExpReq / countExpConstraints;
      experienceScore = (userExperienceYears >= avgReq) ? 1.0 : (userExperienceYears / (avgReq + 1));
      experienceScore = experienceScore.clamp(0.0, 1.0);
    } else {
      experienceScore = 0.5; // neutral
    }

    // availability
    double availScore = userAvailable ? 1.0 : 0.0;

    // location: simple check (same country)
    double locationScore = (userCountry.trim().toLowerCase() == projectCountry.trim().toLowerCase()) ? 1.0 : 0.0;

    // activity placeholder (should be derived from engagement history)
    double activityScore = 0.5;

    double finalScore = (skillsScore * wSkills) + (domainScore * wDomain) + (experienceScore * wExperience) + (availScore * wAvailability) + (locationScore * wLocation) + (activityScore * wActivity);
    finalScore = (finalScore * 100).clamp(0, 100);

    return {
      'score': finalScore.round(),
      'breakdown': {
        'skills': (skillsScore * 100).round(),
        'domain': (domainScore * 100).round(),
        'experience': (experienceScore * 100).round(),
        'availability': (availScore * 100).round(),
        'location': (locationScore * 100).round(),
        'activity': (activityScore * 100).round(),
      }
    };
  }
}
