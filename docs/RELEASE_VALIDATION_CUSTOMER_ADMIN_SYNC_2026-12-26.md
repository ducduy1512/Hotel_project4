# Release validation – Customer/Admin Booking & Payment sync

Build: `customer-booking-total-admin-actions-20261226-04`

## Automated validation

| Check | Result |
|---|---:|
| Pytest files | 15 |
| Pytest cases | 70 passed |
| Data Contract Checker | PASS |
| Python compileall | PASS |
| JavaScript `node --check` | PASS |
| Booking action renderer (CHO_XAC_NHAN / DA_XAC_NHAN / DANG_O) | PASS |
| Customer-selected method persisted after connection close/reopen | PASS |
| Admin payment list reads same selected method | PASS |

## MySQL validation boundary

The automated runtime suite in this release uses the embedded SQLite/API runtime. It does not claim a fresh execution of the full MySQL deployment script on a separate MySQL Server. Use the existing `tests/mysql_manual_quality_smoke.sql` and `docs/MYSQL_RUNTIME_VALIDATION_GUIDE.md` for that separate runtime acceptance.

## Data model impact

No table, column, FK, Trigger, View, Stored Function, or Stored Procedure was added or removed for these fixes. The fixes are in the API transaction for selecting a method on an existing pending Pay, the Admin payment form, and frontend status-action rendering/cache version.
