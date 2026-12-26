# Empty list verification

The widget tests in `test/empty_state_test.dart` use fixture data and Flutter's system Back event. No live records are created or changed. All 21 cases passed.

| Accessible control | Handler and expected behavior | Observed in widget tests |
| --- | --- | --- |
| Clear search and filters | Clear the query and reapply the module defaults. Sell uses `clearProductSearch`, Products calls `filters`, and the other screens apply their own list query. | The search field cleared and one unfiltered placeholder remained on Sell, Products, Purchases, Sales, Customers, Suppliers, Expenses, Transactions, Product sales, Orders, Chat, Shop customers, Reviews, Publication and Promotions. |
| Add product, New purchase, New customer, New supplier, New expense | Push the corresponding full-page creation form. Back should preserve the empty source list. | Each opened its own `/new` route. Back restored `/products`, `/purchases`, `/customers`, `/suppliers` and `/expenses` respectively. Each retained its original placeholder element and list request count. |
| New role, Staff, New staff | Open the role form through `open('new')`. Staff should explain the role prerequisite. | Back returned from `/access/roles/new` to `/access`. Switching to Staff showed the empty staff list without a New staff action when no roles existed. |
| Add contact, Add promotion | Use the existing catalog `add` handler for a contact form or a choice of promotion types. | Back returned from `/shop/contacts/new` to `/shop/contacts`. Read-only staff had no Add action. The promotion menu offered New coupon and New flash sale and closed back to `/shop/promotions`. |
| New price type | Open the settings price form through `open('prices/new')`. | Back returned from `/settings/prices/new` to the empty `/settings/prices` list. |
| Change dates, Suppliers | Open the product sales filter through `filter` or switch transaction parties. | The filter showed Apply and dismissed back to `/reports/product-sales`. Suppliers showed the empty payment list. |
| Retry inventory | Call `ensureLoaded` after an initial metadata and product request failure. | One error placeholder appeared. Retrying restored the empty product list. |
| Retry reviews | Retry the failed list request through the shop list footer. | One additional request restored the empty review list. |
| Retry report | Call `load` for an initial or subsequent failure. | `test/shop_insights_test.dart` covered first-load recovery and retention of the previous report after a failed refresh. |

The fixture screenshots cover Products, Expenses, Reviews, Contacts, Promotions, filtered Orders, a failed Reviews request and read-only Myanmar Contacts in dark mode at 320 logical pixels. Route-only checks do not measure remounts or request counts. Individual picker actions, additional retry paths, keyboard activation, alternative Back controls and live-device coverage across every page remain unverified by this focused suite.
