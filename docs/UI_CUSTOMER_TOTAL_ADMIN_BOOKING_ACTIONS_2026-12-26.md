# UI update – Customer total and Admin Booking actions

Build: `customer-booking-total-admin-actions-20261226-04`

## Customer Portal
- The estimated total is now a full-width summary row below the four component amounts.
- It uses a larger, bold blue amount with a light-blue panel and accent border.
- The displayed value remains the same calculation: room amount + peak-season surcharge + selected services.

## Admin Booking list
- The wide Booking table has a dedicated horizontal scroll container.
- The action column is sticky on the right, so actions remain visible while browsing other columns.
- Buttons are laid out in a two-column wrapping grid inside a fixed-width action cell to prevent clipping.
- Booking action endpoints and status rules are unchanged.

## Data and SQL
No database schema, dataset, payment logic, API contract, or SQL object was changed in this UI-only release.

## Verification
The release must pass `python -m pytest -q`, `python tools/check_data_contract.py`, `python -m compileall -q database.py api pages data_layer tests`, and `node --check frontend/app.js`.
