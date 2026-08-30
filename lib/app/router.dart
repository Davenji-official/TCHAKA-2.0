import 'package:go_router/go_router.dart';

import '../features/ai/presentation/ai_project_copilot_screen.dart';
import '../features/auth/presentation/auth_gate.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/collaboration/presentation/collaboration_screen.dart';
import '../features/explore/presentation/explore_screen.dart';
import '../features/funding/presentation/funding_screen.dart';
import '../features/messaging/presentation/chat_screen.dart';
import '../features/messaging/presentation/messages_screen.dart';
import '../features/maps/presentation/tchaka_maps_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/reputation/presentation/project_reviews_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/safety/presentation/admin_moderation_screen.dart';
import '../features/safety/presentation/my_reports_screen.dart';
import '../features/projects/presentation/create_project_screen.dart';
import '../features/projects/presentation/project_applications_screen.dart';
import '../features/projects/presentation/project_detail_screen.dart';
import '../features/projects/presentation/project_discovery_screen.dart';
import '../features/search/presentation/global_search_screen.dart';
import '../features/status/presentation/short_detail_screen.dart';
import '../features/status/presentation/create_status_screen.dart';

final GoRouter tchakaRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const AuthGate(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/safety/reports',
      builder: (context, state) => const MyReportsScreen(),
    ),
    GoRoute(
      path: '/admin/moderation',
      builder: (context, state) => const AdminModerationScreen(),
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/messages',
      builder: (context, state) => const MessagesScreen(),
    ),
    GoRoute(
      path: '/messages/:conversationId',
      builder: (context, state) {
        final conversationId = state.pathParameters['conversationId'];
        if (conversationId == null || conversationId.isEmpty) {
          return const MessagesScreen();
        }
        return ChatScreen(conversationId: conversationId);
      },
    ),
    GoRoute(
      path: '/ai/project',
      builder: (context, state) => const AiProjectCopilotScreen(),
    ),
    GoRoute(
      path: '/maps',
      builder: (context, state) => const TchakaMapsScreen(),
    ),
    GoRoute(
      path: '/explore',
      builder: (context, state) => const ExploreScreen(),
    ),
    GoRoute(
      path: '/search',
      builder: (context, state) => const GlobalSearchScreen(),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const PublicProfileScreen(),
    ),
    GoRoute(
      path: '/profile/:userId',
      builder: (context, state) {
        final userId = state.pathParameters['userId'];
        if (userId == null || userId.isEmpty) {
          return const PublicProfileScreen();
        }
        return PublicProfileScreen(userId: userId);
      },
    ),
    GoRoute(
      path: '/projects',
      builder: (context, state) => const ProjectDiscoveryScreen(),
    ),
    GoRoute(
      path: '/projects/create',
      builder: (context, state) => const CreateProjectScreen(),
    ),
    GoRoute(
      path: '/projects/:projectId/funding',
      builder: (context, state) {
        final projectId = state.pathParameters['projectId'];
        if (projectId == null || projectId.isEmpty) {
          return const ProjectDiscoveryScreen();
        }
        return FundingScreen(projectId: projectId);
      },
    ),
    GoRoute(
      path: '/projects/:projectId/applications',
      builder: (context, state) {
        final projectId = state.pathParameters['projectId'];
        if (projectId == null || projectId.isEmpty) {
          return const ProjectDiscoveryScreen();
        }
        return ProjectApplicationsScreen(projectId: projectId);
      },
    ),
    GoRoute(
      path: '/projects/:projectId/reviews',
      builder: (context, state) {
        final projectId = state.pathParameters['projectId'];
        final title = state.uri.queryParameters['title'] ?? 'Projet';
        if (projectId == null || projectId.isEmpty) {
          return const ProjectDiscoveryScreen();
        }
        return ProjectReviewsScreen(
          projectId: projectId,
          projectTitle: title,
        );
      },
    ),
    GoRoute(
      path: '/projects/:projectId/collaboration',
      builder: (context, state) {
        final projectId = state.pathParameters['projectId'];
        if (projectId == null || projectId.isEmpty) {
          return const ProjectDiscoveryScreen();
        }
        return CollaborationScreen(projectId: projectId);
      },
    ),
    GoRoute(
      path: '/projects/:projectId',
      builder: (context, state) {
        final projectId = state.pathParameters['projectId'];
        if (projectId == null || projectId.isEmpty) {
          return const ProjectDiscoveryScreen();
        }
        return ProjectDetailScreen(projectId: projectId);
      },
    ),
    GoRoute(
      path: '/shorts/create',
      builder: (context, state) => const CreateStatusScreen(isShort: true),
    ),
    GoRoute(
      path: '/shorts/:shortId',
      builder: (context, state) {
        final shortId = state.pathParameters['shortId'];
        if (shortId == null || shortId.isEmpty) {
          return const ExploreScreen();
        }
        return ShortDetailScreen(shortId: shortId);
      },
    ),
  ],
);
