import 'package:aa_shat/features/setup/presentation/setup_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('setup screen explains required Supabase configuration', (
    tester,
  ) async {
    await tester.pumpWidget(const SetupApp());

    expect(find.text('إعداد Supabase مطلوب'), findsOneWidget);
    expect(find.textContaining('--dart-define=SUPABASE_URL'), findsOneWidget);
  });
}
