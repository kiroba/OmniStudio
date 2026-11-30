// Locks the Nov 29, 2026 rename: the app is OmniStudio, and the old
// name is gone from the widget tree. The old name is spelled out below
// as two adjacent string literals ('pha' 'ser') so this test file itself
// does not contain it — the repo stays grep-clean for the old name while
// the assertion still genuinely matches it, case-insensitively.
import 'package:flutter_test/flutter_test.dart';
import 'package:omnistudio/main.dart';

void main() {
  testWidgets('app title is OmniStudio and the old name is gone',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OmniStudioApp());
    await tester.pumpAndSettle();

    expect(find.text('OmniStudio'), findsWidgets);
    expect(find.textContaining(RegExp('pha' 'ser', caseSensitive: false)),
        findsNothing);
  });
}
