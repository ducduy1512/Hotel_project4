-- HOTEL MANAGEMENT - READ-ONLY FINANCE / DATA QUALITY AUDIT (SQLite)
-- Run against a COPY of data/hotel_management.db after the additive PAY refund-column migration.
-- This file contains SELECT / PRAGMA diagnostics only; it does not update or delete rows.

-- 1) Physical table list (must return exactly the 8 ERD tables).
SELECT name AS physical_table
FROM sqlite_master
WHERE type = 'table' AND name NOT LIKE 'sqlite_%'
ORDER BY name;

-- 2) Database integrity / referential integrity.
PRAGMA integrity_check;
PRAGMA foreign_key_check;

-- 3) Booking marked completed while check-out is still in the future.
-- Review these rows; do not bulk-update historical states without confirming the stay.
SELECT id, phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai,
       tien_phong_du_kien, tien_phu_phi_mua_cao_diem
FROM booking
WHERE UPPER(trang_thai) IN ('HOAN_THANH', 'DA_TRA_PHONG', 'TRA_PHONG')
  AND date(ngay_tra) > date('now', 'localtime')
ORDER BY ngay_tra, id;

-- 4) Non-cancelled bookings with zero room estimate despite a positive room rate.
-- These rows may be undercharged; price history / seasonal snapshots must be checked.
SELECT b.id AS booking_id, p.so_phong, lp.ten AS loai_phong,
       lp.gia_co_ban, b.ngay_nhan, b.ngay_tra,
       b.tien_phong_du_kien, b.tien_phu_phi_mua_cao_diem,
       b.trang_thai
FROM booking b
JOIN phong p ON p.id = b.phong_id
JOIN loaiphong lp ON lp.id = p.loai_phong_id
WHERE UPPER(b.trang_thai) NOT IN ('HUY', 'DA_HUY')
  AND COALESCE(b.tien_phong_du_kien, 0) = 0
  AND COALESCE(lp.gia_co_ban, 0) > 0
  AND date(b.ngay_tra) > date(b.ngay_nhan)
ORDER BY b.id;

-- 5) Successful/refunded payments without an invoice directly linked by pay_id.
-- A refunded first attempt may legitimately have no invoice; each result needs review.
SELECT py.id AS pay_id, py.booking_id, py.khach_id, py.so_tien,
       py.status, py.ngay_thanh_toan, py.ngay_hoan_tien,
       py.ly_do_hoan_tien
FROM pay py
LEFT JOIN hoadon h ON h.pay_id = py.id
WHERE UPPER(py.status) IN ('THANH_CONG', 'HOAN_TIEN')
  AND h.id IS NULL
ORDER BY py.id;

-- 6) Invoice / payment amount mismatch (successful payments).
SELECT h.id AS invoice_id, h.pay_id, py.booking_id,
       h.tong_tien AS invoice_total, py.so_tien AS payment_amount,
       py.status
FROM hoadon h
JOIN pay py ON py.id = h.pay_id
WHERE UPPER(py.status) = 'THANH_CONG'
  AND ABS(COALESCE(h.tong_tien, 0) - COALESCE(py.so_tien, 0)) > 0.5
ORDER BY h.id;

-- 7) Refunds whose actual refund date or reason is unknown.
-- Do not infer a refund date from the original payment date.
SELECT id AS pay_id, booking_id, so_tien,
       ngay_thanh_toan, ngay_hoan_tien, ly_do_hoan_tien
FROM pay
WHERE UPPER(status) = 'HOAN_TIEN'
  AND (ngay_hoan_tien IS NULL OR TRIM(COALESCE(ly_do_hoan_tien, '')) = '')
ORDER BY id;

-- 8) More than one active payment attempt per booking is not allowed.
SELECT booking_id, COUNT(*) AS active_payment_count,
       GROUP_CONCAT(id) AS pay_ids
FROM pay
WHERE UPPER(status) IN ('CHO_THANH_TOAN', 'THANH_CONG')
GROUP BY booking_id
HAVING COUNT(*) > 1;

-- 9) Invoice component totals should equal invoice total.
SELECT id AS invoice_id, pay_id, tien_phong,
       tien_phu_phi_mua_cao_diem, tien_dich_vu, tong_tien,
       (COALESCE(tien_phong, 0)
        + COALESCE(tien_phu_phi_mua_cao_diem, 0)
        + COALESCE(tien_dich_vu, 0)) AS calculated_total
FROM hoadon
WHERE ABS(COALESCE(tong_tien, 0) -
          (COALESCE(tien_phong, 0)
           + COALESCE(tien_phu_phi_mua_cao_diem, 0)
           + COALESCE(tien_dich_vu, 0))) > 0.5
ORDER BY id;

-- 10) Booking-level room + peak + services vs linked invoice total.
-- Flags internal inconsistencies; it cannot infer a missing historical room price.
WITH service_totals AS (
    SELECT booking_id, SUM(COALESCE(don_gia, 0) * COALESCE(so_luong, 0)) AS service_total
    FROM dichvu
    WHERE booking_id IS NOT NULL
    GROUP BY booking_id
), invoice_totals AS (
    SELECT py.booking_id, SUM(COALESCE(h.tong_tien, 0)) AS invoice_total
    FROM pay py
    JOIN hoadon h ON h.pay_id = py.id
    GROUP BY py.booking_id
)
SELECT b.id AS booking_id,
       COALESCE(b.tien_phong_du_kien, 0) AS room_total,
       COALESCE(b.tien_phu_phi_mua_cao_diem, 0) AS peak_fee,
       COALESCE(st.service_total, 0) AS service_total,
       COALESCE(it.invoice_total, 0) AS invoice_total,
       COALESCE(b.tien_phong_du_kien, 0)
       + COALESCE(b.tien_phu_phi_mua_cao_diem, 0)
       + COALESCE(st.service_total, 0) AS computed_booking_total
FROM booking b
LEFT JOIN service_totals st ON st.booking_id = b.id
LEFT JOIN invoice_totals it ON it.booking_id = b.id
WHERE it.booking_id IS NOT NULL
  AND ABS(COALESCE(it.invoice_total, 0) -
          (COALESCE(b.tien_phong_du_kien, 0)
           + COALESCE(b.tien_phu_phi_mua_cao_diem, 0)
           + COALESCE(st.service_total, 0))) > 0.5
ORDER BY b.id;

-- 11) Legacy bookings without a booking-created timestamp.
-- Preserve NULL unless the original timestamp can be established from source evidence.
SELECT id AS booking_id, phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai
FROM booking
WHERE ngay_dat IS NULL
ORDER BY id;
