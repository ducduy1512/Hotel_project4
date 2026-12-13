# Admin Revenue Report – Search by Booking Number

## Added feature
- Added a magnifying-glass search field in Admin > Báo cáo doanh thu.
- The search filters the invoice/payment detail table immediately while typing.
- Supported inputs include `28`, `#28`, and `Booking #28`.
- A partial number is accepted; for example `2` matches Booking 2, 20, 21, etc.
- The matching transaction count and the sum of visible invoice totals are recalculated.
- The four summary cards continue to show totals for the selected payment-date range and are not affected by the detail-table search.
- The API payload shown in the expandable JSON section remains the unfiltered response for the selected date range.

## Files changed
- `frontend/app.js`
- `frontend/styles.css`

## Database/API impact
No database schema, SQL script, API endpoint, or business rule changes are required. Search is performed client-side against the details already returned by `/api/reports/revenue`.

## Verification
- Python test suite: 18 passed.
- `node --check frontend/app.js`: passed.
