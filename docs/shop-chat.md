# My Shop Chat

The Flutter inbox and conversation follow `mobile/src/shop/ShopChat.jsx`, `shop-chat-reference.css` and the reference screenshots in `mobile/artifacts/shop-chat-reference`. Keep Flutter's shared app bar, compact controls, product picker sheet, borderless dismiss button, filter drawer and bottom navigation. Compare fixture screenshots with the mobile reference again after layout changes.

## Routes and access

`lib/app.dart` registers the inbox at `/shop/chat`, its `/:uuid` child and the customer shortcut at `/shop/customers/:buyer/chat/:uuid`. Both conversation routes use `ShopConversation`. The shortcut checks the returned customer key. The inbox and message history require the Shop module and order access. Replying, attachments, AI handoff and Telegram retry require processing access. A disabled Chat configuration hides the inbox and composer.

`chat_controller.dart` owns account-scoped config, the loaded inbox and up to 12 unsent drafts in memory. `chat_updates.dart` uses a short-lived channel token from `/shop-admin/chat/auth` for Socket.IO. Polling covers unavailable live connections. Visibility controls subscriptions and polling. Badge requests use `/shop-admin/chat/unread` independently of page loads. The existing Laravel API and realtime server need no changes.

## Controls and checks

| Control | Handler and result | Verification |
| --- | --- | --- |
| My Shop Chat and Shop chat shortcut | Workspace navigation opens the inbox. Back restores the source branch. | Menu, Orders and Chat widget tests. Shortcut and inbox checked on Android. |
| Search, Clear chat search, Filters, Unread, Apply and Reset | The inbox applies the search and filter, closes the drawer and pages by offset. | Widget tests including the second page. Android drawer opened. |
| Conversation row and Back | The thread loads by UUID. Read messages clear the unread badge. Back retains the same inbox element, query and scroll without a new list load. | Widget tests with app-bar and device Back. |
| View customer, Back | The conversation title opens the customer profile. Both Back paths restore the thread, draft and messages without another initial fetch. | Widget tests including a direct thread link. |
| Share product, Search products, Cancel, Attach product and Remove product | The picker uses the thread catalog and an ID cursor. Attach adds a preview. Cancel leaves the draft alone. | Widget tests including pagination, sheet dismissal and removal. |
| Attach image and Remove image | Gallery selection accepts PNG, JPEG or WebP up to 2 MB and 4096 pixels per side. The API client sends multipart form data. | Fixture validation, preview removal and upload tested. Native gallery selection pending. |
| Send message and Retry send | The draft survives errors. The same payload reuses its client ID. | Mock API tests. No live sends. |
| AI replies, Hand over all to AI and Retry delivery | The switch submits the handling version. Bulk handoff updates the inbox. Telegram retry requires a retryable response. | Mock API tests and read-only staff checks. |
| Earlier messages, incoming changes, read status and typing | The controller merges paginated history and newer messages by ID. Presence updates do not reload the list. | Widget tests and a local Socket.IO presence and typing check with test identities. |

Run `flutter test test/shop_chat_test.dart test/shop_customers_test.dart test/shop_menu_test.dart test/shop_orders_test.dart` with `MKPOS_UI_SCREENSHOTS=1` to capture fixture layouts. Reviewed English, Myanmar, enlarged dark mode and tablet screenshots. Landscape was exercised in widget tests. The Android APK is at `build/app/outputs/flutter-apk/app-debug.apk`.

Live two-party delivery, external product links, native gallery selection, image retry, network recovery, production AI and Telegram operations, physical tablet and iOS remain unverified. Use test accounts for operations that change customer data.
