import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/sell/product_art.dart';

void main() {
  test('Thumbnail fallback recognizes English and Myanmar product groups', () {
    expect(ProductArt.icon('phone accessories'), MkIcons.deviceMobile);
    expect(ProductArt.icon('အဝတ်အထည်'), MkIcons.shoppingBag);
    expect(ProductArt.icon('စာအုပ်'), MkIcons.bookOpen);
    expect(ProductArt.icon(''), MkIcons.product);
    expect(ProductArt.icon('miscellaneous'), MkIcons.product);
  });

  testWidgets('Haptics emit one platform event per action and respect mute', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final events = <Object?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') events.add(call.arguments);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      MkHaptics.enabled.value = true;
    });
    for (final enabled in [true, false]) {
      MkHaptics.enabled.value = enabled;
      MkHaptics.selection();
      MkHaptics.added();
      MkHaptics.completed();
      MkHaptics.warning();
      await tester.pump();
    }
    expect(events, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.heavyImpact',
    ]);
  });
}
