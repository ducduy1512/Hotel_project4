# Customer ↔ Admin Booking / Payment Synchronization Fix

**Release build:** `customer-booking-total-admin-actions-20261226-04`

## 1. Admin Booking action buttons

The Admin Booking table now normalizes the API status from `trang_thai` (with compatibility fallbacks) before deciding which action to render:

| Booking status | Admin action |
|---|---|
| `CHO_XAC_NHAN` | **Xác nhận**, Sửa, Dịch vụ, Hủy |
| `DA_XAC_NHAN` | **Nhận phòng**, Sửa, Dịch vụ, Lập thanh toán (when eligible), Hủy |
| `DANG_O` | **Trả phòng**, Dịch vụ, Lập thanh toán (when eligible) |
| `HOAN_THANH` | Lập thanh toán only when no active Pay/refund restriction applies |
| `DA_HUY` | Chi tiết |

`Nhận phòng` is the action that transitions a confirmed Booking to `DANG_O`; `Trả phòng` transitions it to `HOAN_THANH`. The frontend build token was incremented in `index.html`, `app.js`, `api/main.py`, and `app.py` so an older cached bundle is not reused.

## 2. Customer-selected payment method persistence

### Root cause

When a pending Pay + provisional Invoice already existed with `pay.method = 'CHUA_CHON'` (for example, it was pre-created when Admin checked out the guest), Customer Portal updated `pay.method` but returned success without committing the transaction. SQLite uses deferred transactions, so closing the request connection rolled the update back. Admin then continued to see `CHUA_CHON` and appeared to ask the customer/staff to select a method again.

### Fix

For an existing pending Pay with an Invoice, the Customer payment endpoint now:

1. Starts a transaction.
2. Locks the parent Booking and the target Pay (`FOR UPDATE` on MySQL; SQLite adapter serializes the write transaction).
3. Verifies that the Pay is still pending/active and the requested method is valid.
4. Changes `CHUA_CHON` to exactly one real method: `TIEN_MAT`, `THE`, or `CHUYEN_KHOAN`.
5. Commits before returning success.

If no active Pay exists, creation of the Pay + Invoice remains delegated to `sp_tinh_tien_va_tao_hoa_don` on MySQL or its SQLite adapter. This branch keeps its existing transaction ownership and stores the chosen method when the Pay is created.

## 3. Admin payment form behavior

- If Customer or Admin already selected `TIEN_MAT`, `THE`, or `CHUYEN_KHOAN`, Admin sees the persisted method as read-only and only needs to reconcile/confirm the payment status.
- If the Pay still has `CHUA_CHON` and `CHO_THANH_TOAN`, Admin may select a real method once before confirming actual receipt.
- The method is not changed after payment confirmation or after a transfer/receipt reference has been created.
- VietQR remains a transfer instruction only. Admin confirms receipt after manual reconciliation; no SePay/webhook is involved.

## 4. Regression coverage

`tests/test_customer_payment_method_sync.py` covers:

- Existing `CHUA_CHON` Pay + Invoice: Customer selects cash, card, or bank transfer.
- Closing and reopening the database connection still returns the selected method (commit persistence).
- Admin payment list returns the same method and pending status.
- No duplicate Pay or Invoice is created.
- New Customer payment request creates Pay with the selected method.

`tests/test_booking_action_buttons.py` covers the rendered action for all three transitions: confirmation, check-in, and check-out, including the Vietnamese display label `Đã xác nhận`.

## 5. Verification

- `python -m pytest -q`: **70 passed**.
- `python tools/check_data_contract.py`: PASS.
- `python -m compileall -q database.py api pages data_layer tests`: PASS.
- `node --check frontend/app.js`: PASS.

The test suite exercises SQLite/API runtime. This release does not claim a fresh end-to-end execution of the MySQL DDL on a MySQL Server; the MySQL deployment still requires its separate runtime smoke test.

## 6. How to run the updated build

1. Stop the old server with `Ctrl + C`.
2. Extract this release into a new folder (do not merge files into an older folder).
3. Open a terminal in that folder and run `python app.py` (or `py app.py` on Windows).
4. Open `http://127.0.0.1:8000/api-info` and verify `frontend_build` is `customer-booking-total-admin-actions-20261226-04`.
5. Open the site and press `Ctrl + F5` once.
