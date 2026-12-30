import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hand_gesture_ai/main.dart';

void main() {
  testWidgets('Recognition screen renders app controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const HandGestureAiApp());
    await tester.pump();

    expect(find.text('HandGesture AI'), findsOneWidget);
    expect(find.text('Fingerspell or type here'), findsOneWidget);
    expect(find.byTooltip('Start camera'), findsOneWidget);
    expect(find.byTooltip('Delete letter'), findsOneWidget);
    expect(find.byTooltip('Clear text'), findsOneWidget);
    expect(find.byTooltip('Share text'), findsOneWidget);
    expect(find.text('Speak'), findsOneWidget);
  });

  testWidgets('Recognition text field supports editing', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const HandGestureAiApp());
    await tester.pump();

    await tester.enterText(
      find.byType(EditableText),
      'HELLO',
    );
    await tester.pump();

    expect(find.text('HELLO'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear text'));
    await tester.pump();

    expect(find.text('HELLO'), findsNothing);
  });
}
