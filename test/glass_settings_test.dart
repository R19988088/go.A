// The appearance sheet's dials can be dragged sideways, so the plate can be
// tuned with a thumb instead of twenty taps on the step arrows.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/appearance.dart';
import 'package:mygo_flutter/widgets/app_menu.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('dragging a dial sideways moves it', (tester) async {
    // Tall enough that every dial is laid out, so the drag lands on the row
    // instead of whatever the sheet happens to be scrolled to.
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await GlassSettings.load();
    GlassSettings.rim = 0.5;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showSettings(context, account: null, onSignOut: () {}),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('轮廓光'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);

    // Start inside the rim row's pill and pull left: the row takes horizontal
    // drags, a vertical drag stays with the sheet's scroll view.
    final label = tester.getCenter(find.text('轮廓光'));
    await tester.dragFrom(label + const Offset(120, 0), const Offset(-60, 0));
    await tester.pumpAndSettle();

    expect(GlassSettings.rim, lessThan(0.5));
    expect(GlassSettings.rim, greaterThan(0.0));
  });
}
