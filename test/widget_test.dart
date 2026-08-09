import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tchaka/app/app.dart';
import 'package:tchaka/core/supabase/supabase_config.dart';

void main() {
  // AuthGate reads Supabase.instance as soon as it builds, so this test
  // needs a real Supabase.initialize() before pumping TchakaApp() — see
  // the comment on the previous attempt for that half of the story.
  //
  // The part that was actually failing: supabase_flutter persists the
  // auth session through SharedPreferences under the hood. A bare
  // `flutter test` sandbox has no real platform, so SharedPreferences
  // has no channel to talk to and Supabase.initialize() throws before
  // it finishes. setMockInitialValues() is the standard, documented fix
  // for exactly this — it gives SharedPreferences an in-memory backend
  // instead of a platform channel, no native plugin required.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();

    SharedPreferences.setMockInitialValues({});

    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  });

  testWidgets(
    'TCHAKA démarre correctement',
    (WidgetTester tester) async {
      await tester.pumpWidget(const TchakaApp());

      await tester.pump();

      expect(find.byType(TchakaApp), findsOneWidget);
    },
  );
}
