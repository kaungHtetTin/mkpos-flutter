# Sell UI review

The View cart action now aligns with the right content inset instead of the start of a loose flex slot. Checkout amounts share a consistent right edge. The discount input uses two thirds of the row, a 48px minimum height, larger padding and an inline currency suffix; narrow/enlarged-text layouts place the label above a full-width input.

The review also corrected customer/Pay full button wrapping with enlarged Myanmar text, aligned Change to the right, made field/button font families explicit in the central Sell theme, and restored the original Capacitor price/payment option translations where question marks had appeared.

## Reproducible visual checks

`test/sell_visual_test.dart` renders the app with fixture data and bundled fonts. Its five scenarios cover 320, 360, 393, 768 and 1366 logical pixels, English/Myanmar, light/dark and normal/2x text. It checks the actual right-edge position of View cart and minimum discount field dimensions, catches layout exceptions, and visits Products, filters, Cart, customer picker, Checkout/discount, long numeric discount, payment, both parts of New customer, and completion.

Set `MKPOS_UI_SCREENSHOTS=1` when running this file to save review images under the ignored `artifacts/flutter-device-setup/ui-review/` directory. Material icon fonts are loaded explicitly for screenshots. These are fixture screenshots; they do not prove physical iOS rendering or hardware behavior. Screenshots were inspected for text hierarchy, field padding, button placement, card spacing, aligned monetary values, wrapping and clipping. User functional acceptance remains separate.

The full suite passes 104 tests; analysis and formatting pass. Android and web builds succeed. The Android APK is installed for the user to review. No production sale or customer was created during this UI work.
