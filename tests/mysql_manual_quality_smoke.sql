-- MySQL 8.0.16+ runtime smoke tests for Hotel Management (No-SePay).
-- Run ONLY after loading hotel_management_8_tables.sql into a disposable test schema.
-- The test procedure rolls back its test rows. It is dropped after execution.
-- The deployment script drops known tables/views, so never load it into production data.

DELIMITER $$
DROP PROCEDURE IF EXISTS sp_quality_smoke_tests$$
CREATE PROCEDURE sp_quality_smoke_tests()
BEGIN
    DECLARE v_room_id INT DEFAULT NULL;
    DECLARE v_customer_id INT DEFAULT NULL;
    DECLARE v_booking_id INT DEFAULT NULL;
    DECLARE v_old_pay_id INT DEFAULT NULL;
    DECLARE v_new_pay_id INT DEFAULT NULL;
    DECLARE v_expected_error INT DEFAULT 0;
    DECLARE v_error_message TEXT DEFAULT '';
    DECLARE v_total DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_invoice_total DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_cash_date DATETIME DEFAULT NULL;

    START TRANSACTION;

    SELECT id INTO v_room_id
    FROM phong
    WHERE trang_thai = 'SAN_SANG'
    ORDER BY id
    LIMIT 1;

    SELECT id INTO v_customer_id
    FROM khach
    WHERE role = 'CUSTOMER' AND is_active = 1
    ORDER BY id
    LIMIT 1;

    IF v_room_id IS NULL OR v_customer_id IS NULL THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Smoke test requires at least one ready room and active customer';
    END IF;

    -- CASE 1: first Booking succeeds; overlapping Booking must be rejected.
    INSERT INTO booking (phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai)
    VALUES (v_room_id, v_customer_id, '2098-01-10', '2098-01-13', 'CHO_XAC_NHAN');
    SET v_booking_id = LAST_INSERT_ID();

    SET v_expected_error = 0;
    SET v_error_message = '';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            SET v_expected_error = 1;
            GET DIAGNOSTICS CONDITION 1 v_error_message = MESSAGE_TEXT;
        END;
        INSERT INTO booking (phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai)
        VALUES (v_room_id, v_customer_id, '2098-01-12', '2098-01-14', 'CHO_XAC_NHAN');
    END;
    IF v_expected_error = 0 OR v_error_message NOT LIKE '%Booking trung khoang thoi gian%' THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FAIL: overlapping Booking was not rejected by trg_booking_before_insert';
    END IF;

    -- Add one controlled paid service row to make the amount checks deterministic.
    INSERT INTO dichvu
        (ten, don_gia, so_luong, loai_dichvu, nhom_dich_vu, don_vi_tinh,
         dang_hoat_dong, phong_id, booking_id)
    VALUES
        ('Smoke test service', 25000.00, 1, 'TUY_CHON', 'KIEM_THU', 'lan', 1, v_room_id, v_booking_id);

    -- CASE 2: Pay whose amount is wrong by 1 VND must be rejected by the trigger.
    SET v_expected_error = 0;
    SET v_error_message = '';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            SET v_expected_error = 1;
            GET DIAGNOSTICS CONDITION 1 v_error_message = MESSAGE_TEXT;
        END;
        INSERT INTO pay (booking_id, khach_id, so_tien, method, status)
        SELECT b.id, b.khach_id,
               b.tien_phong_du_kien + b.tien_phu_phi_mua_cao_diem
                 + (SELECT COALESCE(SUM(d.don_gia*d.so_luong),0) FROM dichvu d WHERE d.booking_id=b.id) + 1,
               'CHUYEN_KHOAN', 'CHO_THANH_TOAN'
        FROM booking b WHERE b.id = v_booking_id;
    END;
    IF v_expected_error = 0 OR v_error_message NOT LIKE '%So tien Pay phai bang%' THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FAIL: incorrect Pay amount was not rejected';
    END IF;

    -- Create a valid pending Pay + provisional invoice.
    INSERT INTO pay (booking_id, khach_id, ngay_thanh_toan, so_tien, method, status)
    SELECT b.id, b.khach_id, '2020-01-01 00:00:00',
           b.tien_phong_du_kien + b.tien_phu_phi_mua_cao_diem
             + (SELECT COALESCE(SUM(d.don_gia*d.so_luong),0) FROM dichvu d WHERE d.booking_id=b.id),
           'CHUYEN_KHOAN', 'CHO_THANH_TOAN'
    FROM booking b WHERE b.id = v_booking_id;
    SET v_old_pay_id = LAST_INSERT_ID();

    INSERT INTO hoadon (pay_id, tien_phong, tien_phu_phi_mua_cao_diem, tien_dich_vu, tong_tien)
    SELECT py.id, b.tien_phong_du_kien, b.tien_phu_phi_mua_cao_diem,
           (SELECT COALESCE(SUM(d.don_gia*d.so_luong),0) FROM dichvu d WHERE d.booking_id=b.id),
           py.so_tien
    FROM pay py JOIN booking b ON b.id=py.booking_id
    WHERE py.id = v_old_pay_id;

    -- Direct service mutation is blocked while its provisional invoice still exists.
    SET v_expected_error = 0;
    SET v_error_message = '';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            SET v_expected_error = 1;
            GET DIAGNOSTICS CONDITION 1 v_error_message = MESSAGE_TEXT;
        END;
        DELETE FROM dichvu WHERE booking_id = v_booking_id LIMIT 1;
    END;
    IF v_expected_error = 0 OR v_error_message NOT LIKE '%Booking da co hoa don%' THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FAIL: direct service delete bypassed provisional invoice guard';
    END IF;

    -- Controlled API-equivalent sequence: remove only the provisional invoice,
    -- preserve the old Pay as failed history, then replace the service snapshot.
    DELETE FROM hoadon WHERE pay_id = v_old_pay_id;
    UPDATE pay SET status = 'THAT_BAI' WHERE id = v_old_pay_id AND status = 'CHO_THANH_TOAN';
    DELETE FROM dichvu WHERE booking_id = v_booking_id;
    INSERT INTO dichvu
        (ten, don_gia, so_luong, loai_dichvu, nhom_dich_vu, don_vi_tinh,
         dang_hoat_dong, phong_id, booking_id)
    VALUES
        ('Smoke test updated service', 39000.00, 2, 'TUY_CHON', 'KIEM_THU', 'lan', 1, v_room_id, v_booking_id);

    -- Create a new Pay and invoice for the updated amount.
    INSERT INTO pay (booking_id, khach_id, ngay_thanh_toan, so_tien, method, status)
    SELECT b.id, b.khach_id, '2020-01-01 00:00:00',
           b.tien_phong_du_kien + b.tien_phu_phi_mua_cao_diem
             + (SELECT COALESCE(SUM(d.don_gia*d.so_luong),0) FROM dichvu d WHERE d.booking_id=b.id),
           'CHUYEN_KHOAN', 'CHO_THANH_TOAN'
    FROM booking b WHERE b.id = v_booking_id;
    SET v_new_pay_id = LAST_INSERT_ID();

    INSERT INTO hoadon (pay_id, tien_phong, tien_phu_phi_mua_cao_diem, tien_dich_vu, tong_tien)
    SELECT py.id, b.tien_phong_du_kien, b.tien_phu_phi_mua_cao_diem,
           (SELECT COALESCE(SUM(d.don_gia*d.so_luong),0) FROM dichvu d WHERE d.booking_id=b.id),
           py.so_tien
    FROM pay py JOIN booking b ON b.id=py.booking_id
    WHERE py.id = v_new_pay_id;

    SELECT so_tien INTO v_total FROM pay WHERE id = v_new_pay_id;
    SELECT tong_tien INTO v_invoice_total FROM hoadon WHERE pay_id = v_new_pay_id;
    IF ABS(v_total - v_invoice_total) > 0.01 THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FAIL: new Pay total differs from invoice total';
    END IF;

    -- CASE 3: on successful receipt, ngay_thanh_toan becomes the actual
    -- confirmation timestamp; refund uses its own ngay_hoan_tien field.
    UPDATE pay
    SET status = 'THANH_CONG', ngay_thanh_toan = CURRENT_TIMESTAMP
    WHERE id = v_new_pay_id;
    SELECT ngay_thanh_toan INTO v_cash_date FROM pay WHERE id = v_new_pay_id;
    IF DATE(v_cash_date) <> CURRENT_DATE() THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FAIL: actual receipt date was not refreshed at confirmation';
    END IF;

    -- Paid invoice must remain immutable.
    SET v_expected_error = 0;
    SET v_error_message = '';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN
            SET v_expected_error = 1;
            GET DIAGNOSTICS CONDITION 1 v_error_message = MESSAGE_TEXT;
        END;
        DELETE FROM hoadon WHERE pay_id = v_new_pay_id;
    END;
    IF v_expected_error = 0 OR v_error_message NOT LIKE '%Khong duoc xoa hoa don da thanh toan%' THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FAIL: paid invoice was not protected';
    END IF;

    ROLLBACK;
    SELECT 'PASS' AS result,
           'overlap rejected; wrong Pay amount rejected; pending invoice invalidated safely; receipt date refreshed; paid invoice immutable' AS checks;
END$$

CALL sp_quality_smoke_tests()$$
DROP PROCEDURE IF EXISTS sp_quality_smoke_tests$$
DELIMITER ;
