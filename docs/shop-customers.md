# My Shop customers

The directory includes shop customers with completed purchases. A profile includes their full online order history. The POS credit contact remains a separate record until an authorized user links it.

## Navigation and permissions

- The app router in `lib/app.dart` and `features/shop/shop_section.dart` gates the directory and profiles with the Orders permission (`ecommerce_orders`). The workspace shell hides the global chat shortcuts inside a conversation.
- `customer_controller.dart`, `shop_customers.dart` and `buyer_profile.dart` use `GET /shop-admin/customers`, `/{key}` and `/{key}/history` under that base. Account and guest keys are encoded as individual path segments. Directory and history keep separate search, filters and scroll state.
- `buyer_actions.dart` uses `PUT /{key}/block` with `ecommerce_process`. Credit contact matching and linking use `GET /{key}/credit-options`, `GET /customers` and `POST /{key}/credit-contact` with customer access and an active subscription. Block and link forms use the shared pinned actions.
- The Chat button opens a registered buyer's thread with `POST /{key}/chat` for staff with processing access or the owner. The shared [conversation screen](shop-chat.md) verifies the thread's customer key before displaying the messages or allowing replies.
- `orders.dart`, `order_detail.dart`, `order_controller.dart`, `order_filters.dart`, `order_documents.dart` and `order_copy.dart` integrate order navigation, filters, device CSV saving and Myanmar labels.

## Verification

Run `flutter test test/shop_menu_test.dart test/shop_customers_test.dart test/shop_orders_test.dart` with `MKPOS_UI_SCREENSHOTS=1` to capture fixture screens. Compare the English and Myanmar layouts with the mobile JSX and the applicable reference screenshots under `mobile/artifacts/shop-buyers-reference`. Keep the approved Flutter compact controls, shared sheets and full-page forms.

Widget tests cover the directory, profile, permission checks, both CSV actions and navigation back from another order to the original order through a customer profile. Use test data for block, credit and chat operations. The Android debug APK is built at `build/app/outputs/flutter-apk/app-debug.apk`. Physical phone interaction, tablet and iOS checks are pending.

The initial implementation passed formatting, Flutter analysis and all 267 tests. Fixture screenshots were reviewed at 393 logical pixels and on a narrow Myanmar dark-mode screen. Android reported successful installation and launch on the connected phone. The lock screen prevented checking the interface on that device.
