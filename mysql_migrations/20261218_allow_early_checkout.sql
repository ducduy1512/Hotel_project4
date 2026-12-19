-- Migration for an EXISTING MySQL 8 hotel_management_erd database.
-- This is data-preserving: it does NOT drop tables or reload demo data.
-- Run once while connected to the database used by the project.
USE hotel_management_erd;

-- Add actual checkout timestamp only when the column is not already present.
SET @has_ngay_thuc_tra = (
    SELECT COUNT(*)
    FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'booking'
      AND COLUMN_NAME = 'ngay_thuc_tra'
);
SET @add_ngay_thuc_tra_sql = IF(
    @has_ngay_thuc_tra = 0,
    'ALTER TABLE booking ADD COLUMN ngay_thuc_tra DATETIME DEFAULT NULL AFTER ngay_tra',
    'SELECT 1'
);
PREPARE add_ngay_thuc_tra_stmt FROM @add_ngay_thuc_tra_sql;
EXECUTE add_ngay_thuc_tra_stmt;
DEALLOCATE PREPARE add_ngay_thuc_tra_stmt;

-- Recreate the Booking validation triggers without the scheduled-date block.
DROP TRIGGER IF EXISTS trg_booking_before_insert;
DROP TRIGGER IF EXISTS trg_booking_before_update;

-- Recreate the check-out procedure so it records the actual checkout timestamp.
DROP PROCEDURE IF EXISTS sp_tra_phong;

DELIMITER $$
CREATE TRIGGER `trg_booking_before_insert` BEFORE INSERT ON `booking` FOR EACH ROW BEGIN
    DECLARE v_room_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_dem INT DEFAULT 0;
    DECLARE v_gia_co_ban DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_ngay DATE;
    DECLARE v_he_so DECIMAL(4,2) DEFAULT 0.00;
    DECLARE v_mua_id INT DEFAULT NULL;
    DECLARE v_tien_phong DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_phu_phi_mua_cao_diem DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_co_mua_cao_diem TINYINT(1) DEFAULT 0;
    DECLARE v_chi_tiet JSON;

    IF NEW.ngay_nhan IS NULL OR NEW.ngay_tra IS NULL
       OR NEW.ngay_tra <= NEW.ngay_nhan THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Ngay nhan va ngay tra khong hop le';
    END IF;

    IF NEW.trang_thai NOT IN ('CHO_XAC_NHAN', 'DA_XAC_NHAN', 'DANG_O', 'DA_HUY', 'HOAN_THANH') THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Trang thai Booking khong hop le';
    END IF;

    -- Lock the room row so concurrent booking requests for the same room serialize.
    SELECT trang_thai INTO v_room_status
    FROM phong
    WHERE id = NEW.phong_id
    FOR UPDATE;

    IF v_room_status IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Phong khong ton tai';
    END IF;

    IF NEW.trang_thai <> 'DA_HUY' AND v_room_status = 'BAO_TRI' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Phong dang bao tri, khong the dat';
    END IF;

    IF NEW.trang_thai <> 'DA_HUY' THEN
        SELECT COUNT(*) INTO v_dem
        FROM booking b
        WHERE b.phong_id = NEW.phong_id
          AND b.trang_thai <> 'DA_HUY'
          AND NEW.ngay_nhan < b.ngay_tra
          AND NEW.ngay_tra > b.ngay_nhan;

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Phong da co Booking trung khoang thoi gian';
        END IF;
    END IF;

    -- Lock in the nightly room-price breakdown at Booking creation.
    SELECT lp.gia_co_ban INTO v_gia_co_ban
    FROM phong p JOIN loaiphong lp ON lp.id = p.loai_phong_id
    WHERE p.id = NEW.phong_id;
    SET v_ngay = NEW.ngay_nhan;
    SET v_chi_tiet = JSON_ARRAY();
    WHILE v_ngay < NEW.ngay_tra DO
        SET v_mua_id = NULL;
        SET v_he_so = 0.00;
        SELECT MAX(m.id), COALESCE(MAX(m.he_so_gia), 0.00)
        INTO v_mua_id, v_he_so
        FROM muacaodiem m
        WHERE m.phong_id = NEW.phong_id
          AND v_ngay BETWEEN m.tu_ngay AND m.den_ngay;
        IF v_mua_id IS NOT NULL THEN SET v_co_mua_cao_diem = 1; END IF;
        SET v_tien_phong = v_tien_phong + v_gia_co_ban;
        SET v_phu_phi_mua_cao_diem = v_phu_phi_mua_cao_diem + ROUND(v_gia_co_ban * v_he_so, 2);
        SET v_chi_tiet = JSON_ARRAY_APPEND(
            v_chi_tiet, '$',
            JSON_OBJECT('ngay', DATE_FORMAT(v_ngay, '%Y-%m-%d'),
                        'mua_cao_diem_id', v_mua_id,
                        'he_so_gia', v_he_so,
                        'gia_co_ban', v_gia_co_ban,
                        'tien_dem', v_gia_co_ban,
                        'phi_mua_cao_diem', ROUND(v_gia_co_ban * v_he_so, 2))
        );
        SET v_ngay = DATE_ADD(v_ngay, INTERVAL 1 DAY);
    END WHILE;
    SET NEW.tien_phong_du_kien = v_tien_phong;
    SET NEW.tien_phu_phi_mua_cao_diem = v_phu_phi_mua_cao_diem;
    SET NEW.ap_dung_mua_cao_diem = v_co_mua_cao_diem;
    SET NEW.chi_tiet_mua_cao_diem = v_chi_tiet;

    IF NEW.trang_thai = 'DANG_O' THEN
        IF v_room_status = 'DANG_SU_DUNG' THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Phong dang co khach su dung';
        END IF;

        SELECT COUNT(*) INTO v_dem
        FROM booking b
        WHERE b.phong_id = NEW.phong_id
          AND b.trang_thai = 'DANG_O';

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Phong da co Booking dang luu tru';
        END IF;
    END IF;
END$$

CREATE TRIGGER `trg_booking_before_update` BEFORE UPDATE ON `booking` FOR EACH ROW BEGIN
    DECLARE v_room_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_dem INT DEFAULT 0;
    DECLARE v_changed_room_or_dates BOOLEAN DEFAULT FALSE;
    DECLARE v_gia_co_ban DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_ngay DATE;
    DECLARE v_he_so DECIMAL(4,2) DEFAULT 0.00;
    DECLARE v_mua_id INT DEFAULT NULL;
    DECLARE v_tien_phong DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_phu_phi_mua_cao_diem DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_co_mua_cao_diem TINYINT(1) DEFAULT 0;
    DECLARE v_chi_tiet JSON;

    IF NEW.ngay_nhan IS NULL OR NEW.ngay_tra IS NULL
       OR NEW.ngay_tra <= NEW.ngay_nhan THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Ngay nhan va ngay tra khong hop le';
    END IF;

    -- Admin may check out before the scheduled end date; record the real checkout time.
    IF OLD.trang_thai = 'DANG_O' AND NEW.trang_thai = 'HOAN_THANH' THEN
        SET NEW.ngay_thuc_tra = COALESCE(NEW.ngay_thuc_tra, CURRENT_TIMESTAMP);
    END IF;

    SET v_changed_room_or_dates =
        (NEW.phong_id <> OLD.phong_id)
        OR (NEW.ngay_nhan <> OLD.ngay_nhan)
        OR (NEW.ngay_tra <> OLD.ngay_tra);

    IF NOT v_changed_room_or_dates AND (
        NEW.tien_phong_du_kien <> OLD.tien_phong_du_kien
        OR NEW.tien_phu_phi_mua_cao_diem <> OLD.tien_phu_phi_mua_cao_diem
        OR NEW.ap_dung_mua_cao_diem <> OLD.ap_dung_mua_cao_diem
        OR NOT (NEW.chi_tiet_mua_cao_diem <=> OLD.chi_tiet_mua_cao_diem)
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Snapshot gia Booking khong duoc sua truc tiep';
    END IF;

    -- Cancelled and completed Bookings are historical records and cannot be altered.
    IF OLD.trang_thai IN ('DA_HUY', 'HOAN_THANH')
       AND (NEW.phong_id <> OLD.phong_id
            OR NEW.khach_id <> OLD.khach_id
            OR NEW.ngay_nhan <> OLD.ngay_nhan
            OR NEW.ngay_tra <> OLD.ngay_tra
            OR NEW.trang_thai <> OLD.trang_thai
            OR NOT (NEW.ngay_thuc_tra <=> OLD.ngay_thuc_tra)) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Booking da huy/hoan thanh khong duoc thay doi';
    END IF;

    -- Legal Booking status transitions.
    IF NEW.trang_thai <> OLD.trang_thai THEN
        IF OLD.trang_thai = 'CHO_XAC_NHAN'
           AND NEW.trang_thai NOT IN ('DA_XAC_NHAN', 'DA_HUY') THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Chuyen trang thai Booking khong hop le';
        ELSEIF OLD.trang_thai = 'DA_XAC_NHAN'
           AND NEW.trang_thai NOT IN ('DANG_O', 'DA_HUY') THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Chuyen trang thai Booking khong hop le';
        ELSEIF OLD.trang_thai = 'DANG_O'
           AND NEW.trang_thai <> 'HOAN_THANH' THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Booking dang o chi duoc chuyen sang HOAN_THANH';
        ELSEIF OLD.trang_thai IN ('DA_HUY', 'HOAN_THANH') THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Booking da ket thuc, khong the mo lai';
        END IF;
    END IF;

    -- Room/date changes after issuing an invoice would invalidate the bill.
    IF v_changed_room_or_dates THEN
        SELECT COUNT(*) INTO v_dem
        FROM pay py
        WHERE py.booking_id = OLD.id;

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Booking da co giao dich Pay, khong duoc doi phong hoac ngay';
        END IF;
    END IF;

    -- A customer cannot be replaced after a payment record has been created.
    IF NEW.khach_id <> OLD.khach_id THEN
        SELECT COUNT(*) INTO v_dem
        FROM pay
        WHERE booking_id = OLD.id;

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Booking da co giao dich, khong duoc doi khach hang';
        END IF;
    END IF;

    -- Cancellation is blocked while a payment is pending or successful.
    IF NEW.trang_thai = 'DA_HUY' AND OLD.trang_thai <> 'DA_HUY' THEN
        SELECT COUNT(*) INTO v_dem
        FROM pay
        WHERE booking_id = OLD.id
          AND status IN ('CHO_THANH_TOAN', 'THANH_CONG');

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Can xu ly giao dich dang cho/thanh cong truoc khi huy Booking';
        END IF;
    END IF;

    -- Lock the affected room on room/date changes to serialize overlap checks.
    IF v_changed_room_or_dates
       OR (NEW.trang_thai = 'DANG_O' AND OLD.trang_thai <> 'DANG_O') THEN
        SELECT trang_thai INTO v_room_status
        FROM phong
        WHERE id = NEW.phong_id
        FOR UPDATE;

        IF v_room_status IS NULL OR v_room_status = 'BAO_TRI' THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Phong moi khong ton tai hoac dang bao tri';
        END IF;
    END IF;

    IF NEW.trang_thai = 'DANG_O'
       AND (OLD.trang_thai <> 'DANG_O' OR NEW.phong_id <> OLD.phong_id) THEN
        IF v_room_status = 'DANG_SU_DUNG' THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Phong dang duoc su dung boi khach khac';
        END IF;

        SELECT COUNT(*) INTO v_dem
        FROM booking b
        WHERE b.phong_id = NEW.phong_id
          AND b.id <> OLD.id
          AND b.trang_thai = 'DANG_O';

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Phong da co Booking khac dang luu tru';
        END IF;
    END IF;

    -- Keep the non-overlap rule when dates or room are changed.
    IF NEW.trang_thai <> 'DA_HUY' THEN
        SELECT COUNT(*) INTO v_dem
        FROM booking b
        WHERE b.phong_id = NEW.phong_id
          AND b.id <> OLD.id
          AND b.trang_thai <> 'DA_HUY'
          AND NEW.ngay_nhan < b.ngay_tra
          AND NEW.ngay_tra > b.ngay_nhan;

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cap nhat that bai: phong da co Booking trung lich';
        END IF;
    END IF;

    -- Recalculate snapshot only when the Booking dates/room are changed.
    IF v_changed_room_or_dates THEN
        SELECT lp.gia_co_ban INTO v_gia_co_ban
        FROM phong p JOIN loaiphong lp ON lp.id = p.loai_phong_id
        WHERE p.id = NEW.phong_id;
        SET v_ngay = NEW.ngay_nhan;
        SET v_chi_tiet = JSON_ARRAY();
        WHILE v_ngay < NEW.ngay_tra DO
            SET v_mua_id = NULL;
            SET v_he_so = 0.00;
            SELECT MAX(m.id), COALESCE(MAX(m.he_so_gia), 0.00)
            INTO v_mua_id, v_he_so
            FROM muacaodiem m
            WHERE m.phong_id = NEW.phong_id
              AND v_ngay BETWEEN m.tu_ngay AND m.den_ngay;
            IF v_mua_id IS NOT NULL THEN SET v_co_mua_cao_diem = 1; END IF;
            SET v_tien_phong = v_tien_phong + v_gia_co_ban;
            SET v_phu_phi_mua_cao_diem = v_phu_phi_mua_cao_diem + ROUND(v_gia_co_ban * v_he_so, 2);
            SET v_chi_tiet = JSON_ARRAY_APPEND(
                v_chi_tiet, '$',
                JSON_OBJECT('ngay', DATE_FORMAT(v_ngay, '%Y-%m-%d'),
                            'mua_cao_diem_id', v_mua_id,
                            'he_so_gia', v_he_so,
                            'gia_co_ban', v_gia_co_ban,
                            'tien_dem', v_gia_co_ban,
                            'phi_mua_cao_diem', ROUND(v_gia_co_ban * v_he_so, 2))
            );
            SET v_ngay = DATE_ADD(v_ngay, INTERVAL 1 DAY);
        END WHILE;
        SET NEW.tien_phong_du_kien = v_tien_phong;
        SET NEW.tien_phu_phi_mua_cao_diem = v_phu_phi_mua_cao_diem;
        SET NEW.ap_dung_mua_cao_diem = v_co_mua_cao_diem;
        SET NEW.chi_tiet_mua_cao_diem = v_chi_tiet;
    END IF;
END$$

CREATE PROCEDURE `sp_tra_phong`(IN p_booking_id INT)
BEGIN
    DECLARE v_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_not_found BOOLEAN DEFAULT FALSE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT trang_thai INTO v_status
    FROM booking
    WHERE id = p_booking_id
    FOR UPDATE;

    IF v_not_found THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong ton tai';
    END IF;

    IF v_status <> 'DANG_O' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong o trang thai dang o';
    END IF;

    -- Trigger trg_booking_after_update tự động giải phóng phong.trang_thai về SAN_SANG
    UPDATE booking SET trang_thai = 'HOAN_THANH', ngay_thuc_tra = CURRENT_TIMESTAMP WHERE id = p_booking_id;

    COMMIT;

    SELECT p_booking_id AS booking_id, 'HOAN_THANH' AS trang_thai;
END$$
DELIMITER ;

-- Verification: future scheduled date is allowed; actual checkout is now recorded.
SELECT id, ngay_nhan, ngay_tra, ngay_thuc_tra, trang_thai
FROM booking
ORDER BY id DESC
LIMIT 10;
