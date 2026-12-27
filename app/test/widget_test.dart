import 'package:flutter_test/flutter_test.dart';
import 'package:scout_inbox/main.dart';

void main() {
  testWidgets('Shows friendly config screen when dart-define keys are missing',
      (tester) async {
    await tester.pumpWidget(
      const ScoutInboxApp(
        missingConfigKeys: ['SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY'],
      ),
    );

    expect(find.text('Missing App Configuration'), findsOneWidget);
    expect(find.text('• SUPABASE_URL'), findsOneWidget);
    expect(find.text('• SUPABASE_PUBLISHABLE_KEY'), findsOneWidget);
  });
}
