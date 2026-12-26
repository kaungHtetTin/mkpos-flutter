# My Shop Reviews and Report

Use `mobile/src/shop/ShopReviews.jsx`, `ShopReport.jsx`, `ShopReportCharts.jsx`, their CSS and the mobile reference screenshots for visual comparisons. Keep the shared compact Flutter layout, search, filter drawer, pinned editor actions and native file saving.

The two pages use the existing Shop order access checks and Laravel endpoints. Public replies require `ecommerce_process`. The Report route uses `/shop-admin/report?analytics=1` with the business's default period and currency on first load. It is separate from the main Reports tab.

| Controls | Expected behavior and test coverage |
| --- | --- |
| Reviews, search, clear and filters | `/shop/reviews` lists shop and product ratings. Apply and Reset dismiss the drawer. Tests cover search, paging, empty results, filter choices and both filter shortcuts. |
| Reply, Edit reply, Cancel and Back | `/shop/reviews/:reviewId/edit` loads the review. Cancel and Back preserve the search, loaded rows and scroll position. Read-only staff cannot edit through a direct link. |
| Save reply | A failed save preserves the draft. Saving a blank existing reply removes it. Mock requests verify retry, updates and removal. |
| Report, date range, currency, Apply, Reset and retry | `/shop/report` compares equal periods. Tests cover currency, dates, invalid ranges and retaining results on a failed change. |
| Metric information, chart, daily table, product expansion and breakdowns | Tests exercise the information sheet, display switches, section links and returning from an inactive buyer's profile with the original report state. |
| Export in either app bar | The system file picker saves CSV. Tests substitute a picker and verify filtered review pagination, report units, escaping and cancellation. |

Run `flutter test test/shop_insights_test.dart test/shop_menu_test.dart` with `MKPOS_UI_SCREENSHOTS=1` to capture the fixture layouts. The Android device showed the Reviews empty state, report overview and filter drawer. Widget tests cover Back navigation and the report's 48-pixel daily table action. Use test accounts for public replies. Live posting, removal, native saves and iOS verification remain pending.
