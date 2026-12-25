-- HOTEL MANAGEMENT: 8 TABLES THEO ERD
-- MySQL 8.0.16+. This script rebuilds the schema and loads the active project data.
-- Requires CHECK constraint enforcement and generated-column indexes (8.0.16+).
-- WARNING: it drops existing known views/tables in hotel_management_erd; back up first.
-- Support data is merged into KHACH (login), PAY (QR/đối soát thủ công metadata), and
-- QR transfer uses VietQR; payment confirmation is performed manually by Admin.
-- MuaCaoDiem stores phong_id + he_so_gia directly: one row per room/date range.

CREATE DATABASE IF NOT EXISTS hotel_management_erd
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE hotel_management_erd;

SET FOREIGN_KEY_CHECKS = 0;
-- Drop existing views first, regardless of whether legacy object names were
-- previously created as tables or views. This makes the script re-runnable
-- against both the old schema and an earlier 8-table installation.
SELECT GROUP_CONCAT(CONCAT('`', REPLACE(TABLE_NAME, '`', '``'), '`')
                    ORDER BY TABLE_NAME SEPARATOR ', ')
INTO @hotel_existing_views
FROM information_schema.VIEWS
WHERE TABLE_SCHEMA = DATABASE();
SET @hotel_drop_views_sql = IF(@hotel_existing_views IS NULL,
                               'SELECT 1',
                               CONCAT('DROP VIEW ', @hotel_existing_views));
PREPARE hotel_drop_views_stmt FROM @hotel_drop_views_sql;
EXECUTE hotel_drop_views_stmt;
DEALLOCATE PREPARE hotel_drop_views_stmt;

DROP TABLE IF EXISTS users, payment_qr, phong_muacaodiem,
  hoadon, pay, dichvu, booking, muacaodiem, khach, phong, loaiphong;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE loaiphong (
  id INT NOT NULL AUTO_INCREMENT,
  ten VARCHAR(100) NOT NULL,
  gia_co_ban DECIMAL(12,2) NOT NULL,
  suc_chua INT NOT NULL,
  PRIMARY KEY (id), UNIQUE KEY uq_loaiphong_ten (ten),
  CONSTRAINT chk_loaiphong_gia CHECK (gia_co_ban >= 0),
  CONSTRAINT chk_loaiphong_suc_chua CHECK (suc_chua > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE phong (
  id INT NOT NULL AUTO_INCREMENT,
  so_phong VARCHAR(20) NOT NULL,
  loai_phong_id INT NOT NULL,
  trang_thai VARCHAR(30) NOT NULL DEFAULT 'SAN_SANG',
  PRIMARY KEY (id), UNIQUE KEY uq_phong_so_phong (so_phong),
  KEY idx_phong_loaiphong (loai_phong_id),
  CONSTRAINT fk_phong_loaiphong FOREIGN KEY (loai_phong_id)
    REFERENCES loaiphong(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_phong_trang_thai CHECK (trang_thai IN ('SAN_SANG','DANG_SU_DUNG','BAO_TRI'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE khach (
  id INT NOT NULL AUTO_INCREMENT,
  ho_ten VARCHAR(100) NOT NULL,
  cccd VARCHAR(20) DEFAULT NULL,
  sdt VARCHAR(20) DEFAULT NULL,
  auth_id INT DEFAULT NULL,
  username VARCHAR(50) DEFAULT NULL,
  password_hash VARCHAR(255) DEFAULT NULL,
  role ENUM('ADMIN','CUSTOMER') NOT NULL DEFAULT 'CUSTOMER',
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_khach_cccd (cccd), UNIQUE KEY uq_khach_sdt (sdt),
  UNIQUE KEY uq_khach_auth_id (auth_id), UNIQUE KEY uq_khach_username (username),
  CONSTRAINT chk_khach_active CHECK (is_active IN (0,1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE muacaodiem (
  id INT NOT NULL AUTO_INCREMENT,
  tu_ngay DATE NOT NULL,
  den_ngay DATE NOT NULL,
  he_so_gia DECIMAL(4,2) NOT NULL,
  phong_id INT NOT NULL,
  PRIMARY KEY (id),
  KEY idx_muacaodiem_room_dates (phong_id,tu_ngay,den_ngay),
  CONSTRAINT fk_muacaodiem_phong FOREIGN KEY (phong_id)
    REFERENCES phong(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_muacaodiem_dates CHECK (den_ngay >= tu_ngay),
  CONSTRAINT chk_muacaodiem_rate CHECK (he_so_gia IN (0.10,0.20,0.25,0.30,0.35,0.40,0.50,0.60))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE booking (
  id INT NOT NULL AUTO_INCREMENT,
  ngay_dat DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  phong_id INT NOT NULL,
  khach_id INT NOT NULL,
  ngay_nhan DATE NOT NULL,
  ngay_tra DATE NOT NULL,
  ngay_thuc_tra DATETIME DEFAULT NULL,
  trang_thai VARCHAR(30) NOT NULL DEFAULT 'CHO_XAC_NHAN',
  tien_phong_du_kien DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  tien_phu_phi_mua_cao_diem DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  ap_dung_mua_cao_diem TINYINT(1) NOT NULL DEFAULT 0,
  chi_tiet_mua_cao_diem JSON DEFAULT NULL,
  PRIMARY KEY (id),
  KEY idx_booking_room_dates (phong_id,ngay_nhan,ngay_tra),
  KEY idx_booking_customer (khach_id),
  CONSTRAINT fk_booking_phong FOREIGN KEY (phong_id)
    REFERENCES phong(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_booking_khach FOREIGN KEY (khach_id)
    REFERENCES khach(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_booking_dates CHECK (ngay_tra > ngay_nhan),
  CONSTRAINT chk_booking_status CHECK (trang_thai IN ('CHO_XAC_NHAN','DA_XAC_NHAN','DANG_O','DA_HUY','HOAN_THANH')),
  CONSTRAINT chk_booking_room_total CHECK (tien_phong_du_kien >= 0),
  CONSTRAINT chk_booking_peak_total CHECK (tien_phu_phi_mua_cao_diem >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE dichvu (
  id INT NOT NULL AUTO_INCREMENT,
  ten VARCHAR(100) NOT NULL,
  don_gia DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  so_luong INT NOT NULL DEFAULT 1,
  loai_dichvu ENUM('MAC_DINH','TUY_CHON') NOT NULL DEFAULT 'MAC_DINH',
  nhom_dich_vu VARCHAR(50) NOT NULL DEFAULT 'KHAC',
  don_vi_tinh VARCHAR(40) NOT NULL DEFAULT 'lần',
  dang_hoat_dong TINYINT(1) NOT NULL DEFAULT 1,
  phong_id INT DEFAULT NULL,
  booking_id INT DEFAULT NULL,
  PRIMARY KEY (id),
  KEY idx_dichvu_room (phong_id), KEY idx_dichvu_booking (booking_id),
  CONSTRAINT fk_dichvu_phong FOREIGN KEY (phong_id)
    REFERENCES phong(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_dichvu_booking FOREIGN KEY (booking_id)
    REFERENCES booking(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_dichvu_gia CHECK (don_gia >= 0),
  CONSTRAINT chk_dichvu_soluong CHECK (so_luong > 0),
  CONSTRAINT chk_dichvu_active CHECK (dang_hoat_dong IN (0,1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE pay (
  id INT NOT NULL AUTO_INCREMENT,
  booking_id INT NOT NULL,
  khach_id INT NOT NULL,
  ngay_thanh_toan DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  so_tien DECIMAL(12,2) NOT NULL,
  method VARCHAR(30) NOT NULL,
  status VARCHAR(30) NOT NULL DEFAULT 'CHO_THANH_TOAN',
  ngay_hoan_tien DATETIME DEFAULT NULL,
  ly_do_hoan_tien VARCHAR(500) DEFAULT NULL,
  -- At most one pending/successful payment for a Booking; failed/refunded attempts remain in history.
  -- VIRTUAL (khong phai STORED): MySQL khong cho khoa ngoai ON UPDATE CASCADE tren cot goc cua cot sinh STORED (loi 1215).
  active_booking_id INT GENERATED ALWAYS AS
    (CASE WHEN status IN ('CHO_THANH_TOAN','THANH_CONG') THEN booking_id ELSE NULL END) VIRTUAL,
  tien_phong_ap_dung DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  tien_phu_phi_mua_cao_diem DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  ap_dung_mua_cao_diem TINYINT(1) NOT NULL DEFAULT 0,
  chi_tiet_mua_cao_diem JSON DEFAULT NULL,
  payment_code VARCHAR(32) DEFAULT NULL,
  qr_created_at DATETIME DEFAULT NULL,
  received_amount DECIMAL(12,2) DEFAULT NULL,
  received_account_number VARCHAR(64) DEFAULT NULL,
  received_at DATETIME DEFAULT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_pay_payment_code (payment_code),
  UNIQUE KEY uq_pay_one_active_per_booking (active_booking_id),
  KEY idx_pay_booking (booking_id), KEY idx_pay_customer (khach_id),
  KEY idx_pay_payment_date (ngay_thanh_toan),
  KEY idx_pay_refund_date (ngay_hoan_tien),
  CONSTRAINT fk_pay_booking FOREIGN KEY (booking_id)
    REFERENCES booking(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_pay_khach FOREIGN KEY (khach_id)
    REFERENCES khach(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  -- CHUA_CHON chi la marker Pay dang cho; khong duoc xem la da nhan tien.
  CONSTRAINT chk_pay_method CHECK (method IN ('TIEN_MAT','CHUYEN_KHOAN','THE','CHUA_CHON')),
  CONSTRAINT chk_pay_status CHECK (status IN ('CHO_THANH_TOAN','THANH_CONG','THAT_BAI','HOAN_TIEN')),
  CONSTRAINT chk_pay_amount CHECK (so_tien >= 0),
  CONSTRAINT chk_pay_received_amount CHECK (received_amount IS NULL OR received_amount >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE hoadon (
  id INT NOT NULL AUTO_INCREMENT,
  pay_id INT NOT NULL,
  tien_phong DECIMAL(12,2) NOT NULL,
  tien_phu_phi_mua_cao_diem DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  tien_dich_vu DECIMAL(12,2) NOT NULL,
  tong_tien DECIMAL(12,2) NOT NULL,
  ngay_lap DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_hoadon_pay_id (pay_id),
  CONSTRAINT fk_hoadon_pay FOREIGN KEY (pay_id)
    REFERENCES pay(id) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT chk_hoadon_totals CHECK (
    tien_phong >= 0 AND tien_phu_phi_mua_cao_diem >= 0 AND tien_dich_vu >= 0 AND tong_tien >= 0
    AND ABS(tong_tien-(tien_phong+tien_phu_phi_mua_cao_diem+tien_dich_vu)) <= 0.01
  )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @OLD_SQL_MODE = @@SESSION.sql_mode;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',NO_AUTO_VALUE_ON_ZERO');

-- Data: loaiphong (4 rows)
INSERT INTO `loaiphong` (`id`,`ten`,`gia_co_ban`,`suc_chua`) VALUES (1,'Standard',500000,2);
INSERT INTO `loaiphong` (`id`,`ten`,`gia_co_ban`,`suc_chua`) VALUES (2,'Deluxe',800000,4);
INSERT INTO `loaiphong` (`id`,`ten`,`gia_co_ban`,`suc_chua`) VALUES (3,'VIP',1200000,3);
INSERT INTO `loaiphong` (`id`,`ten`,`gia_co_ban`,`suc_chua`) VALUES (4,'Family',1500000,6);

-- Data: phong (12 rows)
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (1,'101',1,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (2,'102',1,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (3,'201',2,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (4,'202',2,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (5,'301',3,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (6,'302',3,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (7,'401',4,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (8,'402',4,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (9,'501',2,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (10,'502',1,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (11,'601',1,'SAN_SANG');
INSERT INTO `phong` (`id`,`so_phong`,`loai_phong_id`,`trang_thai`) VALUES (12,'103',1,'SAN_SANG');

-- Data: khach (13 rows)
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (0,'Quản trị viên',NULL,NULL,1,'admin','d9438c8f7c2a0b5e6d1f932a4b7c8d90$8f0a1af0e5463f1f110d102e74a1ccf3c8d05ddc1bc7c11c54829d8a8a805532','ADMIN',1,'2026-11-17 13:17:39');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (1,'Nguyen Van An','079201000001','0901000001',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (2,'Tran Thi Binh','079201000002','0901000002',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (3,'Le Hoang Nam','079201000003','0901000003',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (4,'Pham Thu Ha','079201000004','0901000004',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (5,'Hoang Minh Duc','079201000005','0901000005',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (6,'Vo Ngoc Anh','079201000006','0901000006',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (7,'Dang Quoc Bao','079201000007','0901000007',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (8,'Bui Thanh Truc','079201000008','0901000008',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (9,'Do Minh Khang','079201000009','0901000009',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (10,'Nguyen Thao Vy','079201000010','0901000010',NULL,NULL,NULL,'CUSTOMER',1,'2026-11-25 10:00:00');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (11,'222','222222222','222222222',2,'222','e0eed9e12c7033d73179ce66b00cc4be$f78535b3cd6e2a039f942e97467dd3f4757644b137c60537990b9e9f0ba6d4f3','CUSTOMER',1,'2026-11-17 13:49:06');
INSERT INTO `khach` (`id`,`ho_ten`,`cccd`,`sdt`,`auth_id`,`username`,`password_hash`,`role`,`is_active`,`created_at`) VALUES (12,'111','111111111','111111111',3,'111','188f24e5d91b978c3d318275e189e378$3936c13aba0d5b41078ae205ea05154c1143643438f1affdf77283117b1adec7','CUSTOMER',1,'2026-11-23 01:39:22');

-- Data: muacaodiem (12 rows)
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (1,'2026-12-20','2026-12-31',0.2,1);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (2,'2026-12-20','2026-12-31',0.2,2);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (3,'2026-12-20','2026-12-31',0.25,3);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (4,'2026-12-20','2026-12-31',0.25,4);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (5,'2026-12-20','2026-12-31',0.3,5);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (6,'2026-12-20','2026-12-31',0.3,6);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (7,'2026-12-20','2026-12-31',0.35,7);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (8,'2026-12-20','2026-12-31',0.35,8);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (9,'2026-12-20','2026-12-31',0.25,9);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (10,'2026-12-20','2026-12-31',0.2,10);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (11,'2026-12-20','2026-12-31',0.2,11);
INSERT INTO `muacaodiem` (`id`,`tu_ngay`,`den_ngay`,`he_so_gia`,`phong_id`) VALUES (12,'2026-12-20','2026-12-31',0.2,12);

-- Data: booking (27 rows)
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (1, 1, 1, '2026-12-10', '2026-12-12', 'DA_XAC_NHAN', 1000000, 0, 0, '[{"ngay":"2026-12-10","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-11","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (2, 2, 2, '2026-12-04', '2026-12-06', 'DA_XAC_NHAN', 1000000, 0, 0, '[{"ngay":"2026-12-04","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-05","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (3, 3, 3, '2026-12-07', '2026-12-10', 'DA_XAC_NHAN', 2400000, 0, 0, '[{"ngay":"2026-12-07","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-08","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-09","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (4, 4, 4, '2026-12-11', '2026-12-13', 'DA_XAC_NHAN', 1600000, 0, 0, '[{"ngay":"2026-12-11","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-12","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (5, 5, 5, '2026-12-14', '2026-12-16', 'DA_XAC_NHAN', 2400000, 0, 0, '[{"ngay":"2026-12-14","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-15","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (6, 6, 6, '2026-12-17', '2026-12-20', 'DA_XAC_NHAN', 3600000, 0, 0, '[{"ngay":"2026-12-17","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-18","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-19","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (7, 7, 7, '2026-12-21', '2026-12-24', 'DA_XAC_NHAN', 4500000, 2700000, 1, '[{"ngay":"2026-12-21","tien_dem":1500000,"he_so_gia":0.6,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":900000,"mua_cao_diem_id_lich_su":4},{"ngay":"2026-12-22","tien_dem":1500000,"he_so_gia":0.6,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":900000,"mua_cao_diem_id_lich_su":4},{"ngay":"2026-12-23","tien_dem":1500000,"he_so_gia":0.6,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":900000,"mua_cao_diem_id_lich_su":4}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (8, 8, 8, '2026-12-25', '2026-12-27', 'DA_XAC_NHAN', 3000000, 0, 0, '[{"ngay":"2026-12-25","tien_dem":1500000,"he_so_gia":0,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-26","tien_dem":1500000,"he_so_gia":0,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (9, 9, 9, '2026-12-28', '2026-12-30', 'DA_XAC_NHAN', 1600000, 0, 0, '[{"ngay":"2026-12-28","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-29","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (10, 10, 10, '2026-12-05', '2026-12-07', 'DA_HUY', 1000000, 0, 0, '[{"ngay":"2026-12-05","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-06","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (11, 2, 3, '2026-12-10', '2026-12-12', 'DA_HUY', 1000000, 0, 0, '[{"ngay":"2026-12-10","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-11","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (12, 1, 1, '2026-12-20', '2026-12-23', 'DA_XAC_NHAN', 1500000, 300000, 1, '[{"ngay":"2026-12-20","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":1,"phi_mua_cao_diem":100000},{"ngay":"2026-12-21","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":1,"phi_mua_cao_diem":100000},{"ngay":"2026-12-22","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":1,"phi_mua_cao_diem":100000}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (13, 4, 1, '2026-12-20', '2026-12-28', 'DA_HUY', 6400000, 0, 0, '[{"ngay":"2026-12-20","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-21","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-22","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-23","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-24","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-25","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-26","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-27","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (14, 11, 2, '2026-12-15', '2026-12-17', 'DA_XAC_NHAN', 1000000, 0, 0, '[{"ngay":"2026-12-15","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-16","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (15, 8, 5, '2026-11-15', '2026-11-18', 'HOAN_THANH', 4500000, 0, 0, '[{"ngay":"2026-11-15","tien_dem":1500000,"he_so_gia":0,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-11-16","tien_dem":1500000,"he_so_gia":0,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-11-17","tien_dem":1500000,"he_so_gia":0,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (16, 9, 6, '2026-11-10', '2026-11-12', 'HOAN_THANH', 1600000, 0, 0, '[{"ngay":"2026-11-10","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-11-11","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (17, 11, 7, '2026-12-22', '2026-12-25', 'CHO_XAC_NHAN', 1500000, 0, 0, '[{"ngay":"2026-12-22","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-23","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-24","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (18, 2, 11, '2026-11-18', '2026-11-19', 'HOAN_THANH', 500000, 0, 0, '[{"ngay":"2026-11-18","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (19, 11, 11, '2026-11-19', '2026-11-20', 'DA_HUY', 500000, 0, 0, '[{"ngay":"2026-11-19","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (20, 1, 11, '2026-11-22', '2026-11-24', 'HOAN_THANH', 1000000, 0, 0, '[{"ngay":"2026-11-22","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-11-23","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (21, 3, 11, '2026-12-20', '2026-12-22', 'DA_XAC_NHAN', 1600000, 480000, 1, '[{"ngay":"2026-12-20","tien_dem":800000,"he_so_gia":0.3,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":240000,"mua_cao_diem_id_lich_su":2},{"ngay":"2026-12-21","tien_dem":800000,"he_so_gia":0.3,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":240000,"mua_cao_diem_id_lich_su":2}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (22,2,12,'2026-12-20','2026-12-23','DA_HUY',0,0,0,NULL);
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (23, 8, 12, '2026-12-20', '2026-12-22', 'DA_XAC_NHAN', 3000000, 1050000, 1, '[{"ngay":"2026-12-20","tien_dem":1500000,"he_so_gia":0.35,"gia_co_ban":1500000,"mua_cao_diem_id":8,"phi_mua_cao_diem":525000},{"ngay":"2026-12-21","tien_dem":1500000,"he_so_gia":0.35,"gia_co_ban":1500000,"mua_cao_diem_id":8,"phi_mua_cao_diem":525000}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (24, 2, 12, '2026-12-20', '2026-12-22', 'CHO_XAC_NHAN', 1000000, 200000, 1, '[{"ngay":"2026-12-20","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":100000,"mua_cao_diem_id_lich_su":1},{"ngay":"2026-12-21","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":100000,"mua_cao_diem_id_lich_su":1}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (25, 10, 12, '2026-12-20', '2026-12-21', 'DA_HUY', 500000, 100000, 1, '[{"ngay":"2026-12-20","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":100000,"mua_cao_diem_id_lich_su":1}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (26, 5, 12, '2026-12-20', '2026-12-21', 'DA_XAC_NHAN', 1200000, 360000, 1, '[{"ngay":"2026-12-20","tien_dem":1200000,"he_so_gia":0.3,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":360000,"mua_cao_diem_id_lich_su":1}]');
INSERT INTO `booking` (`id`,`phong_id`,`khach_id`,`ngay_nhan`,`ngay_tra`,`trang_thai`,`tien_phong_du_kien`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`) VALUES (27, 11, 12, '2026-12-20', '2026-12-21', 'DA_XAC_NHAN', 500000, 100000, 1, '[{"ngay":"2026-12-20","mua_cao_diem_id":null,"he_so_gia":0.2,"gia_co_ban":500000,"tien_dem":500000,"phi_mua_cao_diem":100000,"mua_cao_diem_id_lich_su":1}]');

-- Data: dichvu (184 rows)
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (14,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,1,1);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (15,'Tra va ca phe mien phi',0,2,'MAC_DINH','KHAC','lần',1,1,1);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (16,'An sang',50000,2,'MAC_DINH','KHAC','lần',1,1,1);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (17,'Giat ui',80000,1,'MAC_DINH','KHAC','lần',1,1,1);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (18,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,2,2);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (19,'Thue xe',150000,1,'MAC_DINH','KHAC','lần',1,2,2);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (20,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,3,3);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (21,'Tra va ca phe mien phi',0,2,'MAC_DINH','KHAC','lần',1,3,3);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (22,'An sang',50000,3,'MAC_DINH','KHAC','lần',1,3,3);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (23,'Minibar',100000,2,'MAC_DINH','KHAC','lần',1,3,3);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (24,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,4,4);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (25,'Giat ui',80000,2,'MAC_DINH','KHAC','lần',1,4,4);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (26,'Nuoc suoi mien phi',0,4,'MAC_DINH','KHAC','lần',1,5,5);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (27,'Tra va ca phe mien phi',0,4,'MAC_DINH','KHAC','lần',1,5,5);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (28,'An sang',50000,5,'MAC_DINH','KHAC','lần',1,5,5);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (29,'Spa',300000,1,'MAC_DINH','KHAC','lần',1,5,5);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (30,'Nuoc suoi mien phi',0,4,'MAC_DINH','KHAC','lần',1,6,6);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (31,'Thue xe',150000,1,'MAC_DINH','KHAC','lần',1,6,6);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (32,'Nuoc suoi mien phi',0,4,'MAC_DINH','KHAC','lần',1,7,7);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (33,'Minibar',100000,2,'MAC_DINH','KHAC','lần',1,7,7);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (34,'Nuoc suoi mien phi',0,4,'MAC_DINH','KHAC','lần',1,8,8);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (35,'An sang',50000,2,'MAC_DINH','KHAC','lần',1,8,8);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (36,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,9,9);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (37,'Giat ui',80000,1,'MAC_DINH','KHAC','lần',1,9,9);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (38,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,1,12);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (39,'Tra va ca phe mien phi',0,2,'MAC_DINH','KHAC','lần',1,1,12);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (40,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,11,14);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (41,'Giat ui',80000,2,'MAC_DINH','KHAC','lần',1,11,14);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (42,'Nuoc suoi mien phi',0,4,'MAC_DINH','KHAC','lần',1,8,15);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (43,'Spa',300000,1,'MAC_DINH','KHAC','lần',1,8,15);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (44,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,9,16);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (45,'An sang',50000,2,'MAC_DINH','KHAC','lần',1,9,16);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (46,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,11,17);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (48,'Nuoc suoi mien phi',0,5,'MAC_DINH','KHAC','lần',1,2,18);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (50,'Nuoc suoi mien phi',0,2,'MAC_DINH','KHAC','lần',1,11,19);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (67,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,1,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (68,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,1,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (69,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,1,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (70,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,1,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (71,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,1,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (72,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,2,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (73,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,2,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (74,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,2,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (75,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,2,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (76,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,2,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (77,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,10,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (78,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,10,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (79,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,10,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (80,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,10,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (81,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,10,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (82,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,11,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (83,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,11,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (84,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,11,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (85,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,11,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (86,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,11,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (87,'Nuoc suoi mien phi',0,4,'MAC_DINH','DO_DUNG','chai',1,3,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (88,'Tra va ca phe mien phi',0,4,'MAC_DINH','DO_DUNG','phần',1,3,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (89,'Bộ đồ dùng cá nhân',0,4,'MAC_DINH','KHAC','lần',1,3,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (90,'Khăn tắm',0,4,'MAC_DINH','KHAC','lần',1,3,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (91,'Dép đi trong phòng',0,4,'MAC_DINH','KHAC','lần',1,3,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (92,'Bánh ngọt chào mừng',0,1,'MAC_DINH','KHAC','lần',1,3,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (93,'Nuoc suoi mien phi',0,4,'MAC_DINH','DO_DUNG','chai',1,4,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (94,'Tra va ca phe mien phi',0,4,'MAC_DINH','DO_DUNG','phần',1,4,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (95,'Bộ đồ dùng cá nhân',0,4,'MAC_DINH','KHAC','lần',1,4,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (96,'Khăn tắm',0,4,'MAC_DINH','KHAC','lần',1,4,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (97,'Dép đi trong phòng',0,4,'MAC_DINH','KHAC','lần',1,4,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (98,'Bánh ngọt chào mừng',0,1,'MAC_DINH','KHAC','lần',1,4,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (99,'Nuoc suoi mien phi',0,4,'MAC_DINH','DO_DUNG','chai',1,9,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (100,'Tra va ca phe mien phi',0,4,'MAC_DINH','DO_DUNG','phần',1,9,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (101,'Bộ đồ dùng cá nhân',0,4,'MAC_DINH','KHAC','lần',1,9,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (102,'Khăn tắm',0,4,'MAC_DINH','KHAC','lần',1,9,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (103,'Dép đi trong phòng',0,4,'MAC_DINH','KHAC','lần',1,9,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (104,'Bánh ngọt chào mừng',0,1,'MAC_DINH','KHAC','lần',1,9,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (105,'Nuoc suoi mien phi',0,3,'MAC_DINH','DO_DUNG','chai',1,5,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (106,'Tra va ca phe mien phi',0,3,'MAC_DINH','DO_DUNG','phần',1,5,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (107,'Bộ đồ dùng cá nhân cao cấp',0,3,'MAC_DINH','KHAC','lần',1,5,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (108,'Khăn tắm',0,3,'MAC_DINH','KHAC','lần',1,5,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (109,'Áo choàng tắm',0,3,'MAC_DINH','KHAC','lần',1,5,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (110,'Dép đi trong phòng',0,3,'MAC_DINH','KHAC','lần',1,5,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (111,'Trái cây chào mừng',0,1,'MAC_DINH','KHAC','lần',1,5,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (112,'Nuoc suoi mien phi',0,3,'MAC_DINH','DO_DUNG','chai',1,6,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (113,'Tra va ca phe mien phi',0,3,'MAC_DINH','DO_DUNG','phần',1,6,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (114,'Bộ đồ dùng cá nhân cao cấp',0,3,'MAC_DINH','KHAC','lần',1,6,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (115,'Khăn tắm',0,3,'MAC_DINH','KHAC','lần',1,6,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (116,'Áo choàng tắm',0,3,'MAC_DINH','KHAC','lần',1,6,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (117,'Dép đi trong phòng',0,3,'MAC_DINH','KHAC','lần',1,6,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (118,'Trái cây chào mừng',0,1,'MAC_DINH','KHAC','lần',1,6,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (119,'Nuoc suoi mien phi',0,6,'MAC_DINH','DO_DUNG','chai',1,7,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (120,'Tra va ca phe mien phi',0,6,'MAC_DINH','DO_DUNG','phần',1,7,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (121,'Bộ đồ dùng cá nhân',0,6,'MAC_DINH','KHAC','lần',1,7,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (122,'Khăn tắm',0,6,'MAC_DINH','KHAC','lần',1,7,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (123,'Dép đi trong phòng',0,6,'MAC_DINH','KHAC','lần',1,7,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (124,'Bộ đồ dùng trẻ em',0,1,'MAC_DINH','KHAC','lần',1,7,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (125,'Trái cây chào mừng',0,1,'MAC_DINH','KHAC','lần',1,7,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (126,'Nuoc suoi mien phi',0,6,'MAC_DINH','DO_DUNG','chai',1,8,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (127,'Tra va ca phe mien phi',0,6,'MAC_DINH','DO_DUNG','phần',1,8,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (128,'Bộ đồ dùng cá nhân',0,6,'MAC_DINH','KHAC','lần',1,8,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (129,'Khăn tắm',0,6,'MAC_DINH','KHAC','lần',1,8,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (130,'Dép đi trong phòng',0,6,'MAC_DINH','KHAC','lần',1,8,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (131,'Bộ đồ dùng trẻ em',0,1,'MAC_DINH','KHAC','lần',1,8,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (132,'Trái cây chào mừng',0,1,'MAC_DINH','KHAC','lần',1,8,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (133,'Ăn sáng buffet',100000,1,'TUY_CHON','AN_SANG','suất/buổi',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (134,'Giường phụ',300000,1,'TUY_CHON','GIUONG_PHU','giường/đêm',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (135,'Giặt ủi quần áo thường',25000,1,'TUY_CHON','GIAT_UI','món',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (136,'Giặt ủi áo sơ mi',30000,1,'TUY_CHON','GIAT_UI','áo',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (137,'Giặt ủi vest/đầm',80000,1,'TUY_CHON','GIAT_UI','bộ',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (138,'Minibar - Nước ngọt',25000,1,'TUY_CHON','MINIBAR','lon',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (139,'Minibar - Nước trái cây',35000,1,'TUY_CHON','MINIBAR','chai',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (140,'Minibar - Snack',30000,1,'TUY_CHON','MINIBAR','gói',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (141,'Minibar - Chocolate',45000,1,'TUY_CHON','MINIBAR','thanh',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (142,'Đưa đón sân bay một chiều',650000,1,'TUY_CHON','DUA_DON','chuyến',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (143,'Đưa đón sân bay khứ hồi',1200000,1,'TUY_CHON','DUA_DON','chuyến',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (144,'Trang trí sinh nhật cơ bản',500000,1,'TUY_CHON','TRANG_TRI','gói',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (145,'Trang trí kỷ niệm / Honeymoon',750000,1,'TUY_CHON','TRANG_TRI','gói',1,NULL,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (155,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,1,20);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (156,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,1,20);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (157,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,1,20);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (158,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,1,20);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (159,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,1,20);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (160,'Ăn sáng buffet',100000,2,'TUY_CHON','AN_SANG','suất/buổi',1,1,20);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (161,'Giường phụ',300000,2,'TUY_CHON','GIUONG_PHU','giường/đêm',1,1,20);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (169,'Bánh ngọt chào mừng',0,1,'MAC_DINH','KHAC','lần',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (170,'Bộ đồ dùng cá nhân',0,4,'MAC_DINH','KHAC','lần',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (171,'Dép đi trong phòng',0,4,'MAC_DINH','KHAC','lần',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (172,'Khăn tắm',0,4,'MAC_DINH','KHAC','lần',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (173,'Nuoc suoi mien phi',0,4,'MAC_DINH','DO_DUNG','chai',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (174,'Tra va ca phe mien phi',0,4,'MAC_DINH','DO_DUNG','phần',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (175,'Ăn sáng buffet',100000,1,'TUY_CHON','AN_SANG','suất/buổi',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (176,'Đưa đón sân bay một chiều',650000,1,'TUY_CHON','DUA_DON','chuyến',1,3,21);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (191,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,2,22);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (192,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,2,22);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (193,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,2,22);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (194,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,2,22);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (195,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,2,22);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (196,'Giặt ủi áo sơ mi',30000,1,'TUY_CHON','GIAT_UI','áo',1,2,22);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (197,'Giặt ủi quần áo thường',25000,1,'TUY_CHON','GIAT_UI','món',1,2,22);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (205,'Bộ đồ dùng cá nhân',0,6,'MAC_DINH','KHAC','lần',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (206,'Bộ đồ dùng trẻ em',0,1,'MAC_DINH','KHAC','lần',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (207,'Dép đi trong phòng',0,6,'MAC_DINH','KHAC','lần',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (208,'Khăn tắm',0,6,'MAC_DINH','KHAC','lần',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (209,'Nuoc suoi mien phi',0,6,'MAC_DINH','DO_DUNG','chai',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (210,'Tra va ca phe mien phi',0,6,'MAC_DINH','DO_DUNG','phần',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (211,'Trái cây chào mừng',0,1,'MAC_DINH','KHAC','lần',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (212,'Giặt ủi quần áo thường',25000,1,'TUY_CHON','GIAT_UI','món',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (213,'Giặt ủi vest/đầm',80000,1,'TUY_CHON','GIAT_UI','bộ',1,8,23);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (227,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,2,24);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (228,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,2,24);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (229,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,2,24);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (230,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,2,24);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (231,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,2,24);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (232,'Đưa đón sân bay khứ hồi',1200000,1,'TUY_CHON','DUA_DON','chuyến',1,2,24);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (233,'Giặt ủi vest/đầm',80000,1,'TUY_CHON','GIAT_UI','bộ',1,2,24);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (241,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,10,25);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (242,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,10,25);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (243,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,10,25);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (244,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,10,25);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (245,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,10,25);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (246,'Ăn sáng buffet',100000,1,'TUY_CHON','AN_SANG','suất/buổi',1,10,25);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (247,'Đưa đón sân bay khứ hồi',1200000,1,'TUY_CHON','DUA_DON','chuyến',1,10,25);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (255,'Áo choàng tắm',0,3,'MAC_DINH','KHAC','lần',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (256,'Bộ đồ dùng cá nhân cao cấp',0,3,'MAC_DINH','KHAC','lần',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (257,'Dép đi trong phòng',0,3,'MAC_DINH','KHAC','lần',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (258,'Khăn tắm',0,3,'MAC_DINH','KHAC','lần',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (259,'Nuoc suoi mien phi',0,3,'MAC_DINH','DO_DUNG','chai',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (260,'Tra va ca phe mien phi',0,3,'MAC_DINH','DO_DUNG','phần',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (261,'Trái cây chào mừng',0,1,'MAC_DINH','KHAC','lần',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (262,'Ăn sáng buffet',100000,1,'TUY_CHON','AN_SANG','suất/buổi',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (263,'Đưa đón sân bay khứ hồi',1200000,1,'TUY_CHON','DUA_DON','chuyến',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (264,'Đưa đón sân bay một chiều',650000,1,'TUY_CHON','DUA_DON','chuyến',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (265,'Giặt ủi áo sơ mi',30000,1,'TUY_CHON','GIAT_UI','áo',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (266,'Giường phụ',300000,1,'TUY_CHON','GIUONG_PHU','giường/đêm',1,5,26);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (270,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,12,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (271,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,12,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (272,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,12,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (273,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,12,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (274,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,12,NULL);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (280,'Bộ đồ dùng cá nhân',0,2,'MAC_DINH','KHAC','lần',1,11,27);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (281,'Dép đi trong phòng',0,2,'MAC_DINH','KHAC','lần',1,11,27);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (282,'Khăn tắm',0,2,'MAC_DINH','KHAC','lần',1,11,27);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (283,'Nuoc suoi mien phi',0,2,'MAC_DINH','DO_DUNG','chai',1,11,27);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (284,'Tra va ca phe mien phi',0,2,'MAC_DINH','DO_DUNG','phần',1,11,27);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (285,'Minibar - Snack',30000,1,'TUY_CHON','MINIBAR','gói',1,11,27);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (286,'Trang trí kỷ niệm / Honeymoon',750000,1,'TUY_CHON','TRANG_TRI','gói',1,11,27);
INSERT INTO `dichvu` (`id`,`ten`,`don_gia`,`so_luong`,`loai_dichvu`,`nhom_dich_vu`,`don_vi_tinh`,`dang_hoat_dong`,`phong_id`,`booking_id`) VALUES (287,'Trang trí sinh nhật cơ bản',500000,1,'TUY_CHON','TRANG_TRI','gói',1,11,27);

-- Data: pay (20 rows)
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (1, 1, 1, '2026-11-10 09:00:00', 1180000, 'TIEN_MAT', 'THANH_CONG', 1000000, 0, 0, '[{"ngay":"2026-12-10","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-11","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (2, 2, 2, '2026-11-10 10:00:00', 1150000, 'CHUYEN_KHOAN', 'THANH_CONG', 1000000, 0, 0, '[{"ngay":"2026-12-04","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-05","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (3, 3, 3, '2026-11-11 11:00:00', 2750000, 'THE', 'THANH_CONG', 2400000, 0, 0, '[{"ngay":"2026-12-07","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-08","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-09","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (4, 4, 4, '2026-11-11 12:00:00', 1760000, 'TIEN_MAT', 'THANH_CONG', 1600000, 0, 0, '[{"ngay":"2026-12-11","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-12","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (5, 5, 5, '2026-11-12 13:00:00', 2950000, 'CHUYEN_KHOAN', 'THANH_CONG', 2400000, 0, 0, '[{"ngay":"2026-12-14","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-15","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (6, 6, 6, '2026-11-12 14:00:00', 3750000, 'THE', 'THANH_CONG', 3600000, 0, 0, '[{"ngay":"2026-12-17","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-18","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-19","tien_dem":1200000,"he_so_gia":0,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (7, 7, 7, '2026-11-13 15:00:00', 7400000, 'CHUYEN_KHOAN', 'THANH_CONG', 4500000, 2700000, 1, '[{"ngay":"2026-12-21","tien_dem":1500000,"he_so_gia":0.6,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":900000,"mua_cao_diem_id_lich_su":4},{"ngay":"2026-12-22","tien_dem":1500000,"he_so_gia":0.6,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":900000,"mua_cao_diem_id_lich_su":4},{"ngay":"2026-12-23","tien_dem":1500000,"he_so_gia":0.6,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":900000,"mua_cao_diem_id_lich_su":4}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (8, 8, 8, '2026-11-13 16:00:00', 3100000, 'TIEN_MAT', 'THANH_CONG', 3000000, 0, 0, '[{"ngay":"2026-12-25","tien_dem":1500000,"he_so_gia":0,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-26","tien_dem":1500000,"he_so_gia":0,"gia_co_ban":1500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (9, 9, 9, '2026-11-14 17:00:00', 1680000, 'THE', 'THANH_CONG', 1600000, 0, 0, '[{"ngay":"2026-12-28","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-29","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (10, 10, 10, '2026-11-14 18:00:00', 0, 'TIEN_MAT', 'THAT_BAI', 1000000, 0, 0, '[{"ngay":"2026-12-05","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-06","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (11, 1, 1, '2026-11-09 08:00:00', 1180000, 'TIEN_MAT', 'HOAN_TIEN', 1000000, 0, 0, '[{"ngay":"2026-12-10","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-11","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (12, 12, 1, '2026-11-15 09:30:00', 1800000, 'TIEN_MAT', 'THANH_CONG', 1500000, 300000, 1, '[{"ngay":"2026-12-20","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":1,"phi_mua_cao_diem":100000},{"ngay":"2026-12-21","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":1,"phi_mua_cao_diem":100000},{"ngay":"2026-12-22","tien_dem":500000,"he_so_gia":0.2,"gia_co_ban":500000,"mua_cao_diem_id":1,"phi_mua_cao_diem":100000}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (13, 14, 2, '2026-11-15 10:15:00', 1160000, 'TIEN_MAT', 'THANH_CONG', 1000000, 0, 0, '[{"ngay":"2026-12-15","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-12-16","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (14, 16, 6, '2026-11-12 12:00:00', 1700000, 'CHUYEN_KHOAN', 'THANH_CONG', 1600000, 0, 0, '[{"ngay":"2026-11-10","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-11-11","tien_dem":800000,"he_so_gia":0,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (15, 18, 11, '2026-11-17 20:55:16', 500000, 'CHUYEN_KHOAN', 'CHO_THANH_TOAN', 500000, 0, 0, '[{"ngay":"2026-11-18","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', 'HTL00000015', '2026-11-18 21:32:20', NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (16, 20, 11, '2026-11-22 23:28:15', 1800000, 'TIEN_MAT', 'THANH_CONG', 1000000, 0, 0, '[{"ngay":"2026-11-22","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0},{"ngay":"2026-11-23","tien_dem":500000,"he_so_gia":0,"gia_co_ban":500000,"mua_cao_diem_id":null,"phi_mua_cao_diem":0}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (17, 21, 11, '2026-11-23 08:20:10', 2830000, 'TIEN_MAT', 'THANH_CONG', 1600000, 480000, 1, '[{"ngay":"2026-12-20","tien_dem":800000,"he_so_gia":0.3,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":240000,"mua_cao_diem_id_lich_su":2},{"ngay":"2026-12-21","tien_dem":800000,"he_so_gia":0.3,"gia_co_ban":800000,"mua_cao_diem_id":null,"phi_mua_cao_diem":240000,"mua_cao_diem_id_lich_su":2}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (18, 23, 12, '2026-11-23 15:34:39', 4155000, 'THE', 'THANH_CONG', 3000000, 1050000, 1, '[{"ngay":"2026-12-20","tien_dem":1500000,"he_so_gia":0.35,"gia_co_ban":1500000,"mua_cao_diem_id":8,"phi_mua_cao_diem":525000},{"ngay":"2026-12-21","tien_dem":1500000,"he_so_gia":0.35,"gia_co_ban":1500000,"mua_cao_diem_id":8,"phi_mua_cao_diem":525000}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (19, 26, 12, '2026-11-23 16:06:44', 3840000, 'TIEN_MAT', 'THANH_CONG', 1200000, 360000, 1, '[{"ngay":"2026-12-20","tien_dem":1200000,"he_so_gia":0.3,"gia_co_ban":1200000,"mua_cao_diem_id":null,"phi_mua_cao_diem":360000,"mua_cao_diem_id_lich_su":1}]', NULL, NULL, NULL, NULL, NULL);
INSERT INTO `pay` (`id`,`booking_id`,`khach_id`,`ngay_thanh_toan`,`so_tien`,`method`,`status`,`tien_phong_ap_dung`,`tien_phu_phi_mua_cao_diem`,`ap_dung_mua_cao_diem`,`chi_tiet_mua_cao_diem`,`payment_code`,`qr_created_at`,`received_amount`,`received_account_number`,`received_at`) VALUES (20, 27, 12, '2026-11-24 15:13:46', 1880000, 'CHUYEN_KHOAN', 'THANH_CONG', 500000, 100000, 1, '[{"ngay":"2026-12-20","mua_cao_diem_id":null,"he_so_gia":0.2,"gia_co_ban":500000,"tien_dem":500000,"phi_mua_cao_diem":100000,"mua_cao_diem_id_lich_su":1}]', 'HTL00000020', '2026-11-24 15:13:46', NULL, NULL, NULL);

-- Data: hoadon (18 rows)
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (1,1,1000000,0,180000,1180000,'2026-11-10 08:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (2,2,1000000,0,150000,1150000,'2026-11-10 09:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (3,3,2400000,0,350000,2750000,'2026-11-11 10:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (4,4,1600000,0,160000,1760000,'2026-11-11 11:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (5,5,2400000,0,550000,2950000,'2026-11-12 12:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (6,6,3600000,0,150000,3750000,'2026-11-12 13:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (7,7,4500000,2700000,200000,7400000,'2026-11-13 14:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (8,8,3000000,0,100000,3100000,'2026-11-13 15:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (9,9,1600000,0,80000,1680000,'2026-11-14 16:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (10,12,1500000,300000,0,1800000,'2026-11-15 09:25:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (11,13,1000000,0,160000,1160000,'2026-11-15 10:10:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (12,14,1600000,0,100000,1700000,'2026-11-12 11:55:00');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (13,15,500000,0,0,500000,'2026-11-17 20:55:16');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (14,16,1000000,0,800000,1800000,'2026-11-22 23:28:15');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (15,17,1600000,480000,750000,2830000,'2026-11-23 08:20:10');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (16,18,3000000,1050000,105000,4155000,'2026-11-23 15:34:39');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (17,19,1200000,360000,2280000,3840000,'2026-11-23 16:06:44');
INSERT INTO `hoadon` (`id`,`pay_id`,`tien_phong`,`tien_phu_phi_mua_cao_diem`,`tien_dich_vu`,`tong_tien`,`ngay_lap`) VALUES (18,20,500000,100000,1280000,1880000,'2026-11-24 15:13:46');

SET SESSION sql_mode = @OLD_SQL_MODE;

-- Compatibility/reporting views: all are VIEWS, not physical tables.
CREATE VIEW phong_muacaodiem AS
SELECT phong_id, id AS muacaodiem_id, he_so_gia AS he_so_phu_thu FROM muacaodiem;

CREATE VIEW payment_qr AS
SELECT id AS pay_id, payment_code, qr_created_at AS created_at,
       received_amount,
       received_account_number, received_at
FROM pay WHERE payment_code IS NOT NULL;

CREATE VIEW users AS
SELECT auth_id AS id, username, ho_ten AS full_name, password_hash, role,
       CASE WHEN role='CUSTOMER' THEN khach.id ELSE NULL END AS khach_id,
       is_active, created_at
FROM khach WHERE username IS NOT NULL;

CREATE VIEW v_thong_tin_phong AS
SELECT p.id AS phong_id,p.so_phong,lp.id AS loai_phong_id,lp.ten AS loai_phong,
       lp.gia_co_ban,lp.suc_chua,p.trang_thai,
       EXISTS(SELECT 1 FROM booking b WHERE b.phong_id=p.id AND b.trang_thai='DANG_O') AS co_khach_dang_o
FROM phong p JOIN loaiphong lp ON lp.id=p.loai_phong_id;

CREATE VIEW v_chi_tiet_booking AS
SELECT b.id AS booking_id,b.trang_thai AS trang_thai_booking,b.ngay_dat,b.ngay_nhan,b.ngay_tra,b.ngay_thuc_tra,
       DATEDIFF(b.ngay_tra,b.ngay_nhan) AS so_dem,k.id AS khach_id,k.ho_ten,k.cccd,k.sdt,
       p.id AS phong_id,p.so_phong,lp.ten AS loai_phong,lp.gia_co_ban,
       b.tien_phong_du_kien,b.tien_phu_phi_mua_cao_diem,
       COALESCE((SELECT SUM(d.don_gia*d.so_luong) FROM dichvu d WHERE d.booking_id=b.id),0) AS tong_tien_dich_vu,
       COALESCE((SELECT SUM(h.tong_tien) FROM pay py JOIN hoadon h ON h.pay_id=py.id WHERE py.booking_id=b.id),0) AS tong_tien_hoa_don,
       COALESCE((SELECT SUM(CASE WHEN py.status='THANH_CONG' THEN py.so_tien ELSE 0 END)
                 FROM pay py WHERE py.booking_id=b.id),0) AS tien_thuc_thu
FROM booking b JOIN khach k ON k.id=b.khach_id JOIN phong p ON p.id=b.phong_id
JOIN loaiphong lp ON lp.id=p.loai_phong_id;

CREATE VIEW v_phong_dang_su_dung AS
SELECT p.id AS phong_id,p.so_phong,lp.ten AS loai_phong,b.id AS booking_id,b.ngay_nhan,b.ngay_tra,
       k.id AS khach_id,k.ho_ten,k.sdt
FROM phong p JOIN booking b ON b.phong_id=p.id AND b.trang_thai='DANG_O'
JOIN khach k ON k.id=b.khach_id JOIN loaiphong lp ON lp.id=p.loai_phong_id;

CREATE VIEW v_phong_bao_tri AS
SELECT p.id AS phong_id,p.so_phong,lp.ten AS loai_phong,lp.gia_co_ban,lp.suc_chua,p.trang_thai
FROM phong p JOIN loaiphong lp ON lp.id=p.loai_phong_id WHERE p.trang_thai='BAO_TRI';

CREATE VIEW v_dich_vu_booking AS
SELECT d.id AS dichvu_id,d.booking_id,b.trang_thai AS trang_thai_booking,k.ho_ten,p.so_phong,
       d.ten AS ten_dich_vu,d.don_gia,d.so_luong,d.loai_dichvu,d.nhom_dich_vu,d.don_vi_tinh,
       d.don_gia*d.so_luong AS thanh_tien
FROM dichvu d JOIN booking b ON b.id=d.booking_id JOIN khach k ON k.id=b.khach_id
JOIN phong p ON p.id=b.phong_id;

CREATE VIEW v_chi_tiet_hoa_don AS
SELECT hd.id AS hoadon_id,hd.ngay_lap,hd.tien_phong,hd.tien_phu_phi_mua_cao_diem,hd.tien_dich_vu,
       hd.tong_tien,py.id AS pay_id,py.ngay_thanh_toan,py.method,py.status AS trang_thai_thanh_toan,
       py.so_tien,b.id AS booking_id,b.trang_thai AS trang_thai_booking,k.id AS khach_id,k.ho_ten,p.so_phong
FROM hoadon hd JOIN pay py ON py.id=hd.pay_id JOIN booking b ON b.id=py.booking_id
JOIN khach k ON k.id=b.khach_id JOIN phong p ON p.id=b.phong_id;

CREATE VIEW v_doanh_thu_theo_thang AS
SELECT YEAR(movement_date) AS nam,
       MONTH(movement_date) AS thang,
       SUM(received_amount) AS tong_thanh_toan_thanh_cong,
       SUM(refund_amount) AS tong_tien_hoan,
       SUM(received_amount) - SUM(refund_amount) AS doanh_thu_thuc_thu,
       SUM(receipt_count) AS so_giao_dich_thanh_cong,
       SUM(refund_count) AS so_giao_dich_hoan_tien
FROM (
    SELECT py.ngay_thanh_toan AS movement_date,
           py.so_tien AS received_amount,
           0.00 AS refund_amount,
           1 AS receipt_count,
           0 AS refund_count
    FROM pay py
    WHERE py.status IN ('THANH_CONG','HOAN_TIEN')
    UNION ALL
    SELECT py.ngay_hoan_tien AS movement_date,
           0.00 AS received_amount,
           py.so_tien AS refund_amount,
           0 AS receipt_count,
           1 AS refund_count
    FROM pay py
    WHERE py.status='HOAN_TIEN' AND py.ngay_hoan_tien IS NOT NULL
) AS movements
GROUP BY YEAR(movement_date), MONTH(movement_date);

CREATE VIEW v_thong_ke_trang_thai_booking AS
SELECT trang_thai,COUNT(*) AS so_luong_booking FROM booking GROUP BY trang_thai;

CREATE VIEW v_thong_tin_khach_hang AS
SELECT k.id AS khach_id,k.ho_ten,k.cccd,k.sdt,
       COALESCE(bs.tong_booking,0) AS tong_booking,COALESCE(bs.booking_hoan_thanh,0) AS booking_hoan_thanh,
       COALESCE(bs.booking_da_huy,0) AS booking_da_huy,bs.lan_dat_gan_nhat,COALESCE(ps.doanh_thu_thuc_thu,0) AS doanh_thu_thuc_thu
FROM khach k
LEFT JOIN (SELECT b.khach_id,COUNT(*) AS tong_booking,SUM(b.trang_thai='HOAN_THANH') AS booking_hoan_thanh,
                  SUM(b.trang_thai='DA_HUY') AS booking_da_huy,MAX(b.ngay_nhan) AS lan_dat_gan_nhat
           FROM booking b GROUP BY b.khach_id) bs ON bs.khach_id=k.id
LEFT JOIN (SELECT py.khach_id,SUM(CASE WHEN py.status='THANH_CONG' THEN py.so_tien ELSE 0 END) AS doanh_thu_thuc_thu
           FROM pay py GROUP BY py.khach_id) ps ON ps.khach_id=k.id
WHERE k.role<>'ADMIN';

CREATE VIEW v_thong_ke_mua_cao_diem AS
SELECT m.id AS mua_cao_diem_id,p.id AS phong_id,p.so_phong,lp.ten AS loai_phong,
       m.tu_ngay,m.den_ngay,DATEDIFF(m.den_ngay,m.tu_ngay)+1 AS so_ngay_ap_dung,
       m.he_so_gia,lp.gia_co_ban,ROUND(lp.gia_co_ban*m.he_so_gia,2) AS phu_phi_mua_cao_diem_moi_dem
FROM muacaodiem m JOIN phong p ON p.id=m.phong_id JOIN loaiphong lp ON lp.id=p.loai_phong_id;

DELIMITER $$
-- Trigger: trg_muacaodiem_before_insert
CREATE TRIGGER trg_muacaodiem_before_insert
BEFORE INSERT ON muacaodiem FOR EACH ROW
BEGIN
    DECLARE v_conflict INT DEFAULT 0;
    IF NEW.tu_ngay IS NULL OR NEW.den_ngay IS NULL OR NEW.den_ngay < NEW.tu_ngay THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khoang ngay mua cao diem khong hop le';
    END IF;
    IF NEW.he_so_gia IS NULL OR NEW.he_so_gia NOT IN (0.10,0.20,0.25,0.30,0.35,0.40,0.50,0.60) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'He so gia mua cao diem khong hop le';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM phong WHERE id=NEW.phong_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phong ap dung mua cao diem khong ton tai';
    END IF;
    SELECT COUNT(*) INTO v_conflict
    FROM muacaodiem m
    WHERE m.phong_id=NEW.phong_id
      AND NEW.tu_ngay <= m.den_ngay AND NEW.den_ngay >= m.tu_ngay;
    IF v_conflict > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phong da co mua cao diem trung khoang ngay';
    END IF;
END$$

-- Trigger: trg_muacaodiem_before_update
CREATE TRIGGER trg_muacaodiem_before_update
BEFORE UPDATE ON muacaodiem FOR EACH ROW
BEGIN
    DECLARE v_conflict INT DEFAULT 0;
    IF NEW.tu_ngay IS NULL OR NEW.den_ngay IS NULL OR NEW.den_ngay < NEW.tu_ngay THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khoang ngay mua cao diem khong hop le';
    END IF;
    IF NEW.he_so_gia IS NULL OR NEW.he_so_gia NOT IN (0.10,0.20,0.25,0.30,0.35,0.40,0.50,0.60) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'He so gia mua cao diem khong hop le';
    END IF;
    SELECT COUNT(*) INTO v_conflict
    FROM muacaodiem m
    WHERE m.phong_id=NEW.phong_id AND m.id<>OLD.id
      AND NEW.tu_ngay <= m.den_ngay AND NEW.den_ngay >= m.tu_ngay;
    IF v_conflict > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Mua cao diem bi trung khoang ngay cua phong';
    END IF;
END$$

-- Trigger: trg_booking_before_insert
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

-- Trigger: trg_booking_after_insert
CREATE TRIGGER `trg_booking_after_insert` AFTER INSERT ON `booking` FOR EACH ROW BEGIN
    IF NEW.trang_thai <> 'DA_HUY' THEN
        INSERT INTO dichvu
            (ten,don_gia,so_luong,phong_id,booking_id,loai_dichvu,nhom_dich_vu,don_vi_tinh,dang_hoat_dong)
        SELECT d.ten,d.don_gia,d.so_luong,NEW.phong_id,NEW.id,'MAC_DINH',d.nhom_dich_vu,d.don_vi_tinh,1
        FROM dichvu d
        WHERE d.phong_id=NEW.phong_id AND d.booking_id IS NULL
          AND d.loai_dichvu='MAC_DINH' AND d.dang_hoat_dong=1 AND d.don_gia=0;
    END IF;
    IF NEW.trang_thai='DANG_O' THEN
        UPDATE phong SET trang_thai='DANG_SU_DUNG' WHERE id=NEW.phong_id;
    END IF;
END$$

-- Trigger: trg_booking_before_update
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

-- Trigger: trg_booking_after_update
CREATE TRIGGER `trg_booking_after_update` AFTER UPDATE ON `booking` FOR EACH ROW BEGIN
    DECLARE v_dem INT DEFAULT 0;

    IF NEW.phong_id <> OLD.phong_id THEN
        UPDATE dichvu
        SET phong_id = NEW.phong_id
        WHERE booking_id = NEW.id
          AND phong_id <> NEW.phong_id;
    END IF;

    -- Release the old room on check-out or when an in-house Booking moves rooms.
    IF OLD.trang_thai = 'DANG_O'
       AND (NEW.trang_thai <> 'DANG_O' OR NEW.phong_id <> OLD.phong_id) THEN
        SELECT COUNT(*) INTO v_dem
        FROM booking
        WHERE phong_id = OLD.phong_id
          AND id <> NEW.id
          AND trang_thai = 'DANG_O';

        UPDATE phong
        SET trang_thai = IF(v_dem > 0, 'DANG_SU_DUNG', 'SAN_SANG')
        WHERE id = OLD.phong_id
          AND trang_thai <> 'BAO_TRI';
    END IF;

    -- Occupy the new/current room on check-in or when an in-house Booking moves.
    IF NEW.trang_thai = 'DANG_O'
       AND (OLD.trang_thai <> 'DANG_O' OR NEW.phong_id <> OLD.phong_id) THEN
        UPDATE phong
        SET trang_thai = 'DANG_SU_DUNG'
        WHERE id = NEW.phong_id;
    END IF;
END$$

-- Trigger: trg_dichvu_before_insert
CREATE TRIGGER `trg_dichvu_before_insert` BEFORE INSERT ON `dichvu` FOR EACH ROW BEGIN
    DECLARE v_booking_room_id INT DEFAULT NULL;
    DECLARE v_booking_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_has_booking BOOLEAN DEFAULT TRUE;
    DECLARE v_has_invoice INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_booking=FALSE;
    IF NEW.ten IS NULL OR TRIM(NEW.ten)='' OR NEW.don_gia IS NULL OR NEW.don_gia<0
       OR NEW.so_luong IS NULL OR NEW.so_luong<=0
       OR NEW.nhom_dich_vu IS NULL OR TRIM(NEW.nhom_dich_vu)=''
       OR NEW.don_vi_tinh IS NULL OR TRIM(NEW.don_vi_tinh)='' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Thong tin dich vu khong hop le';
    END IF;
    IF NEW.booking_id IS NULL AND NEW.phong_id IS NULL THEN
        IF NEW.loai_dichvu<>'TUY_CHON' OR NEW.don_gia<=0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Danh muc chung phai la dich vu TUY_CHON co gia lon hon 0';
        END IF;
    ELSEIF NEW.booking_id IS NULL THEN
        IF NEW.loai_dichvu<>'MAC_DINH' OR NEW.don_gia<>0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Dich vu mac dinh cua phong phai co loai MAC_DINH va gia 0';
        END IF;
    ELSE
        SELECT phong_id,trang_thai INTO v_booking_room_id,v_booking_status FROM booking WHERE id=NEW.booking_id;
        IF NOT v_has_booking THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Booking khong ton tai'; END IF;
        IF v_booking_status IN ('DA_HUY','HOAN_THANH') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Khong the them dich vu cho Booking da huy/hoan thanh'; END IF;
        IF (NEW.loai_dichvu='TUY_CHON' AND NEW.don_gia<=0) OR (NEW.loai_dichvu='MAC_DINH' AND NEW.don_gia<>0) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Gia dich vu khong khop loai dich vu';
        END IF;
        IF NEW.phong_id IS NULL THEN SET NEW.phong_id=v_booking_room_id;
        ELSEIF NEW.phong_id<>v_booking_room_id THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Phong cua dich vu khong khop voi phong cua Booking'; END IF;
        SELECT COUNT(*) INTO v_has_invoice FROM pay py JOIN hoadon hd ON hd.pay_id=py.id WHERE py.booking_id=NEW.booking_id;
        IF v_has_invoice>0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Booking da co hoa don, khong the them dich vu'; END IF;
    END IF;
END$$

-- Trigger: trg_dichvu_before_update
CREATE TRIGGER `trg_dichvu_before_update` BEFORE UPDATE ON `dichvu` FOR EACH ROW BEGIN
    DECLARE v_booking_room_id INT DEFAULT NULL;
    DECLARE v_booking_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_has_booking BOOLEAN DEFAULT TRUE;
    DECLARE v_has_invoice INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_booking=FALSE;
    IF NEW.ten IS NULL OR TRIM(NEW.ten)='' OR NEW.don_gia IS NULL OR NEW.don_gia<0
       OR NEW.so_luong IS NULL OR NEW.so_luong<=0
       OR NEW.nhom_dich_vu IS NULL OR TRIM(NEW.nhom_dich_vu)=''
       OR NEW.don_vi_tinh IS NULL OR TRIM(NEW.don_vi_tinh)='' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Thong tin dich vu khong hop le';
    END IF;
    IF OLD.booking_id IS NOT NULL AND NOT (NEW.booking_id <=> OLD.booking_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Khong duoc tach hoac chuyen dich vu da gan Booking';
    END IF;
    IF NEW.booking_id IS NULL AND NEW.phong_id IS NULL THEN
        IF NEW.loai_dichvu<>'TUY_CHON' OR NEW.don_gia<=0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Danh muc chung phai la dich vu TUY_CHON co gia lon hon 0'; END IF;
    ELSEIF NEW.booking_id IS NULL THEN
        IF NEW.loai_dichvu<>'MAC_DINH' OR NEW.don_gia<>0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Dich vu mac dinh cua phong phai co loai MAC_DINH va gia 0'; END IF;
    ELSE
        SELECT phong_id,trang_thai INTO v_booking_room_id,v_booking_status FROM booking WHERE id=NEW.booking_id;
        IF NOT v_has_booking THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Booking khong ton tai'; END IF;
        IF v_booking_status IN ('DA_HUY','HOAN_THANH') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Khong duoc sua dich vu cua Booking da huy/hoan thanh'; END IF;
        IF (NEW.loai_dichvu='TUY_CHON' AND NEW.don_gia<=0) OR (NEW.loai_dichvu='MAC_DINH' AND NEW.don_gia<>0) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Gia dich vu khong khop loai dich vu'; END IF;
        IF NEW.phong_id IS NULL OR NEW.phong_id<>v_booking_room_id THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Phong cua dich vu phai khop voi phong cua Booking'; END IF;
        SELECT COUNT(*) INTO v_has_invoice FROM pay py JOIN hoadon hd ON hd.pay_id=py.id WHERE py.booking_id=NEW.booking_id;
        IF v_has_invoice>0 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Booking da co hoa don, khong duoc sua dich vu'; END IF;
    END IF;
END$$

-- Trigger: trg_dichvu_before_delete
CREATE TRIGGER `trg_dichvu_before_delete` BEFORE DELETE ON `dichvu` FOR EACH ROW BEGIN
    DECLARE v_booking_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_has_booking BOOLEAN DEFAULT TRUE;
    DECLARE v_has_invoice INT DEFAULT 0;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_booking = FALSE;

    IF OLD.booking_id IS NOT NULL THEN
        SELECT trang_thai INTO v_booking_status
        FROM booking
        WHERE id = OLD.booking_id;

        IF NOT v_has_booking THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Booking cua dich vu khong ton tai';
        END IF;

        IF v_booking_status IN ('DA_HUY', 'HOAN_THANH') THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Khong duoc xoa dich vu cua Booking da huy/hoan thanh';
        END IF;

        SELECT COUNT(*) INTO v_has_invoice
        FROM pay py
        JOIN hoadon hd ON hd.pay_id = py.id
        WHERE py.booking_id = OLD.booking_id;

        IF v_has_invoice > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Booking da co hoa don, khong duoc xoa dich vu';
        END IF;
    END IF;
END$$

-- Trigger: trg_pay_before_insert
CREATE TRIGGER `trg_pay_before_insert` BEFORE INSERT ON `pay` FOR EACH ROW BEGIN
    DECLARE v_booking_customer_id INT DEFAULT NULL;
    DECLARE v_booking_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_booking_room_total DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_booking_peak_fee DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_booking_peak_flag TINYINT(1) DEFAULT 0;
    DECLARE v_booking_peak_detail JSON DEFAULT NULL;
    DECLARE v_service_total DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_has_booking BOOLEAN DEFAULT TRUE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_booking = FALSE;

    IF NEW.so_tien IS NULL OR NEW.so_tien < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'So tien thanh toan khong duoc am';
    END IF;
    IF NEW.status <> 'CHO_THANH_TOAN' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giao dich moi phai bat dau o trang thai CHO_THANH_TOAN';
    END IF;
    IF NEW.ngay_hoan_tien IS NOT NULL OR NEW.ly_do_hoan_tien IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giao dich moi khong duoc co thong tin hoan tien';
    END IF;

    SELECT khach_id, trang_thai, tien_phong_du_kien,
           tien_phu_phi_mua_cao_diem, ap_dung_mua_cao_diem, chi_tiet_mua_cao_diem
    INTO v_booking_customer_id, v_booking_status, v_booking_room_total,
         v_booking_peak_fee, v_booking_peak_flag, v_booking_peak_detail
    FROM booking WHERE id = NEW.booking_id;
    IF NOT v_has_booking THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong ton tai';
    END IF;
    IF v_booking_status = 'DA_HUY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khong the tao giao dich cho Booking da huy';
    END IF;
    IF NEW.khach_id <> v_booking_customer_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khach thanh toan khong khop voi khach dat Booking';
    END IF;

    SELECT COALESCE(SUM(don_gia * so_luong), 0)
    INTO v_service_total FROM dichvu WHERE booking_id = NEW.booking_id;
    IF NEW.so_tien <> (v_booking_room_total + v_booking_peak_fee + v_service_total) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'So tien Pay phai bang tien phong + phu phi cao diem + dich vu Booking';
    END IF;

    SET NEW.tien_phong_ap_dung = v_booking_room_total;
    SET NEW.tien_phu_phi_mua_cao_diem = v_booking_peak_fee;
    SET NEW.ap_dung_mua_cao_diem = v_booking_peak_flag;
    SET NEW.chi_tiet_mua_cao_diem = v_booking_peak_detail;
END$$

-- Trigger: trg_pay_before_update
CREATE TRIGGER `trg_pay_before_update` BEFORE UPDATE ON `pay` FOR EACH ROW BEGIN
    DECLARE v_booking_customer_id INT DEFAULT NULL;
    DECLARE v_booking_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_invoice_count INT DEFAULT 0;
    DECLARE v_invoice_total DECIMAL(12,2) DEFAULT NULL;
    DECLARE v_has_booking BOOLEAN DEFAULT TRUE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_booking = FALSE;

    IF NEW.booking_id <> OLD.booking_id
       OR NEW.khach_id <> OLD.khach_id
       OR (NEW.ngay_thanh_toan <> OLD.ngay_thanh_toan AND NOT (
            OLD.status = 'CHO_THANH_TOAN'
            AND NEW.status = 'THANH_CONG'
            AND NEW.ngay_thanh_toan BETWEEN DATE_SUB(CURRENT_TIMESTAMP, INTERVAL 10 SECOND)
                                        AND DATE_ADD(CURRENT_TIMESTAMP, INTERVAL 10 SECOND)
       ))
       OR NEW.so_tien <> OLD.so_tien
       OR (NEW.method <> OLD.method AND NOT (
            OLD.method = 'CHUA_CHON'
            AND NEW.method IN ('TIEN_MAT','CHUYEN_KHOAN','THE')
            AND OLD.status = 'CHO_THANH_TOAN' AND NEW.status = 'CHO_THANH_TOAN'
            AND OLD.payment_code IS NULL AND OLD.qr_created_at IS NULL
            AND OLD.received_amount IS NULL AND OLD.received_account_number IS NULL
            AND OLD.received_at IS NULL
       ))
       OR NEW.tien_phong_ap_dung <> OLD.tien_phong_ap_dung
       OR NEW.tien_phu_phi_mua_cao_diem <> OLD.tien_phu_phi_mua_cao_diem
       OR NEW.ap_dung_mua_cao_diem <> OLD.ap_dung_mua_cao_diem
       OR NOT (NEW.chi_tiet_mua_cao_diem <=> OLD.chi_tiet_mua_cao_diem) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Thong tin co dinh cua giao dich khong duoc thay doi';
    END IF;

    SELECT khach_id, trang_thai
    INTO v_booking_customer_id, v_booking_status
    FROM booking WHERE id = NEW.booking_id;
    IF NOT v_has_booking THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking cua giao dich khong ton tai';
    END IF;
    IF NEW.khach_id <> v_booking_customer_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khach hang cua Pay khong khop voi Booking';
    END IF;

    IF NEW.status <> OLD.status THEN
        IF OLD.status = 'CHO_THANH_TOAN'
           AND NEW.status NOT IN ('THANH_CONG', 'THAT_BAI') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chuyen trang thai thanh toan khong hop le';
        ELSEIF OLD.status = 'THAT_BAI' AND NEW.status <> 'CHO_THANH_TOAN' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giao dich that bai chi duoc thu lai bang trang thai CHO_THANH_TOAN';
        ELSEIF OLD.status = 'THANH_CONG' AND NEW.status <> 'HOAN_TIEN' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giao dich thanh cong chi duoc chuyen sang HOAN_TIEN';
        ELSEIF OLD.status = 'HOAN_TIEN' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giao dich da hoan tien la trang thai cuoi';
        END IF;
    END IF;

    IF NEW.status = 'THANH_CONG' AND OLD.status <> 'THANH_CONG' THEN
        IF NEW.method = 'CHUA_CHON' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phai chon phuong thuc thanh toan truoc khi xac nhan';
        END IF;
        IF v_booking_status = 'DA_HUY' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khong the thanh toan Booking da huy';
        END IF;
        SELECT COUNT(*), MAX(tong_tien) INTO v_invoice_count, v_invoice_total
        FROM hoadon WHERE pay_id = NEW.id;
        IF v_invoice_count = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Can co hoa don truoc khi xac nhan thanh toan';
        END IF;
        IF NEW.so_tien <> v_invoice_total THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'So tien Pay khong khop tong tien hoa don';
        END IF;
    END IF;

    IF NEW.status = 'HOAN_TIEN' AND NEW.status <> OLD.status THEN
        IF OLD.status <> 'THANH_CONG' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chi duoc hoan tien cho giao dich da thanh cong';
        END IF;
        IF NEW.ly_do_hoan_tien IS NOT NULL AND CHAR_LENGTH(NEW.ly_do_hoan_tien) > 500 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ly do hoan tien toi da 500 ky tu';
        END IF;
        -- The refund is a new cash-out event; never overwrite the original receipt date.
        SET NEW.ngay_hoan_tien = CURRENT_TIMESTAMP;
    ELSE
        IF NOT (NEW.ngay_hoan_tien <=> OLD.ngay_hoan_tien) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ngay hoan tien chi duoc he thong ghi khi hoan tien';
        END IF;
        IF OLD.status = 'HOAN_TIEN' AND NOT (NEW.ly_do_hoan_tien <=> OLD.ly_do_hoan_tien) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ly do hoan tien da ghi khong duoc sua';
        END IF;
        IF NEW.status <> 'HOAN_TIEN' AND NEW.ly_do_hoan_tien IS NOT NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chi giao dich hoan tien moi duoc co ly do hoan tien';
        END IF;
    END IF;
END$$

-- Trigger: trg_pay_after_update
CREATE TRIGGER `trg_pay_after_update` AFTER UPDATE ON `pay` FOR EACH ROW BEGIN
    IF NEW.status = 'THANH_CONG' AND OLD.status <> 'THANH_CONG' THEN
        UPDATE booking
        SET trang_thai = 'DA_XAC_NHAN'
        WHERE id = NEW.booking_id
          AND trang_thai = 'CHO_XAC_NHAN';
    END IF;
END$$

-- Trigger: trg_hoadon_before_insert
CREATE TRIGGER `trg_hoadon_before_insert` BEFORE INSERT ON `hoadon` FOR EACH ROW BEGIN
    DECLARE v_pay_amount DECIMAL(12,2) DEFAULT NULL;
    DECLARE v_pay_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_booking_id INT DEFAULT NULL;
    DECLARE v_booking_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_room_id INT DEFAULT NULL;
    DECLARE v_ngay_nhan DATE DEFAULT NULL;
    DECLARE v_ngay_tra DATE DEFAULT NULL;
    DECLARE v_ngay_hien_tai DATE DEFAULT NULL;
    DECLARE v_gia_co_ban DECIMAL(12,2) DEFAULT 0;
    DECLARE v_he_so DECIMAL(6,2) DEFAULT 1;
    DECLARE v_calc_tien_phong DECIMAL(12,2) DEFAULT 0;
    DECLARE v_calc_phu_phi DECIMAL(12,2) DEFAULT 0;
    DECLARE v_calc_tien_dv DECIMAL(12,2) DEFAULT 0;
    DECLARE v_has_pay BOOLEAN DEFAULT TRUE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_pay = FALSE;

    IF NEW.tien_phong IS NULL OR NEW.tien_phu_phi_mua_cao_diem IS NULL
       OR NEW.tien_dich_vu IS NULL OR NEW.tong_tien IS NULL
       OR NEW.tien_phong < 0 OR NEW.tien_phu_phi_mua_cao_diem < 0 OR NEW.tien_dich_vu < 0
       OR NEW.tong_tien <> (NEW.tien_phong + NEW.tien_phu_phi_mua_cao_diem + NEW.tien_dich_vu) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Thanh phan tien hoa don khong hop le';
    END IF;

    SELECT py.so_tien, py.status, py.booking_id,
           b.trang_thai, b.phong_id, b.ngay_nhan, b.ngay_tra,
           lp.gia_co_ban
    INTO v_pay_amount, v_pay_status, v_booking_id,
         v_booking_status, v_room_id, v_ngay_nhan, v_ngay_tra,
         v_gia_co_ban
    FROM pay py
    JOIN booking b ON b.id = py.booking_id
    JOIN phong p ON p.id = b.phong_id
    JOIN loaiphong lp ON lp.id = p.loai_phong_id
    WHERE py.id = NEW.pay_id;

    IF NOT v_has_pay THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Giao dich Pay khong ton tai';
    END IF;

    IF v_pay_status <> 'CHO_THANH_TOAN' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Chi lap hoa don cho giao dich dang CHO_THANH_TOAN';
    END IF;

    IF v_booking_status = 'DA_HUY' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Khong the lap hoa don cho Booking da huy';
    END IF;

    SELECT py.tien_phong_ap_dung, py.tien_phu_phi_mua_cao_diem
    INTO v_calc_tien_phong, v_calc_phu_phi
    FROM pay py WHERE py.id = NEW.pay_id;

    SELECT COALESCE(SUM(d.don_gia * d.so_luong), 0)
    INTO v_calc_tien_dv
    FROM dichvu d
    WHERE d.booking_id = v_booking_id;

    IF NEW.tien_phong <> v_calc_tien_phong THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Tien phong hoa don khong khop snapshot gia Booking/Pay';
    END IF;

    IF NEW.tien_phu_phi_mua_cao_diem <> v_calc_phu_phi THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Phu phi mua cao diem hoa don khong khop snapshot Booking/Pay';
    END IF;

    IF NEW.tien_dich_vu <> v_calc_tien_dv THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Tien dich vu hoa don khong khop dich vu cua Booking';
    END IF;

    IF NEW.tong_tien <> v_pay_amount THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Tong tien hoa don khong khop so tien Pay';
    END IF;
END$$

-- Trigger: trg_hoadon_before_update
CREATE TRIGGER `trg_hoadon_before_update` BEFORE UPDATE ON `hoadon` FOR EACH ROW BEGIN
    DECLARE v_pay_amount DECIMAL(12,2) DEFAULT NULL;
    DECLARE v_pay_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_booking_id INT DEFAULT NULL;
    DECLARE v_room_id INT DEFAULT NULL;
    DECLARE v_ngay_nhan DATE DEFAULT NULL;
    DECLARE v_ngay_tra DATE DEFAULT NULL;
    DECLARE v_ngay_hien_tai DATE DEFAULT NULL;
    DECLARE v_gia_co_ban DECIMAL(12,2) DEFAULT 0;
    DECLARE v_he_so DECIMAL(6,2) DEFAULT 1;
    DECLARE v_calc_tien_phong DECIMAL(12,2) DEFAULT 0;
    DECLARE v_calc_phu_phi DECIMAL(12,2) DEFAULT 0;
    DECLARE v_calc_tien_dv DECIMAL(12,2) DEFAULT 0;
    DECLARE v_has_pay BOOLEAN DEFAULT TRUE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_pay = FALSE;

    IF NEW.pay_id <> OLD.pay_id THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Khong duoc thay doi pay_id cua hoa don';
    END IF;

    IF NEW.tien_phong IS NULL OR NEW.tien_phu_phi_mua_cao_diem IS NULL
       OR NEW.tien_dich_vu IS NULL OR NEW.tong_tien IS NULL
       OR NEW.tien_phong < 0 OR NEW.tien_phu_phi_mua_cao_diem < 0 OR NEW.tien_dich_vu < 0
       OR NEW.tong_tien <> (NEW.tien_phong + NEW.tien_phu_phi_mua_cao_diem + NEW.tien_dich_vu) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Tong tien hoa don khong hop le';
    END IF;

    SELECT py.so_tien, py.status, py.booking_id,
           b.phong_id, b.ngay_nhan, b.ngay_tra, lp.gia_co_ban
    INTO v_pay_amount, v_pay_status, v_booking_id,
         v_room_id, v_ngay_nhan, v_ngay_tra, v_gia_co_ban
    FROM pay py
    JOIN booking b ON b.id = py.booking_id
    JOIN phong p ON p.id = b.phong_id
    JOIN loaiphong lp ON lp.id = p.loai_phong_id
    WHERE py.id = OLD.pay_id;

    IF NOT v_has_pay THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Giao dich Pay cua hoa don khong ton tai';
    END IF;

    IF v_pay_status <> 'CHO_THANH_TOAN' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Chi duoc sua hoa don khi Pay dang CHO_THANH_TOAN';
    END IF;

    SELECT py.tien_phong_ap_dung, py.tien_phu_phi_mua_cao_diem
    INTO v_calc_tien_phong, v_calc_phu_phi
    FROM pay py WHERE py.id = NEW.pay_id;

    SELECT COALESCE(SUM(d.don_gia * d.so_luong), 0)
    INTO v_calc_tien_dv
    FROM dichvu d
    WHERE d.booking_id = v_booking_id;

    IF NEW.tien_phong <> v_calc_tien_phong
       OR NEW.tien_phu_phi_mua_cao_diem <> v_calc_phu_phi
       OR NEW.tien_dich_vu <> v_calc_tien_dv
       OR NEW.tong_tien <> v_pay_amount THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Hoa don khong khop voi tien phong, dich vu hoac Pay';
    END IF;
END$$

-- Trigger: trg_hoadon_before_delete
CREATE TRIGGER `trg_hoadon_before_delete` BEFORE DELETE ON `hoadon` FOR EACH ROW BEGIN
    DECLARE v_pay_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_has_pay BOOLEAN DEFAULT TRUE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_has_pay = FALSE;

    SELECT status INTO v_pay_status
    FROM pay
    WHERE id = OLD.pay_id;

    IF NOT v_has_pay THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Khong tim thay giao dich cua hoa don';
    END IF;

    IF v_pay_status IN ('THANH_CONG', 'HOAN_TIEN') THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Khong duoc xoa hoa don da thanh toan hoac hoan tien';
    END IF;
END$$

-- Stored functions and procedures retained from the supplied SQL.
DROP FUNCTION IF EXISTS `fn_tao_snapshot_mua_cao_diem`$$
DROP FUNCTION IF EXISTS `fn_tinh_tien_dich_vu`$$
DROP FUNCTION IF EXISTS `fn_tinh_tien_phong`$$
DROP PROCEDURE IF EXISTS `sp_cap_nhat_dich_vu`$$
DROP PROCEDURE IF EXISTS `sp_cap_nhat_thong_tin_phong`$$
DROP PROCEDURE IF EXISTS `sp_hoan_tien`$$
DROP PROCEDURE IF EXISTS `sp_huy_booking`$$
DROP PROCEDURE IF EXISTS `sp_kiem_tra_phong_trong`$$
DROP PROCEDURE IF EXISTS `sp_lich_su_booking`$$
DROP PROCEDURE IF EXISTS `sp_nhan_phong`$$
DROP PROCEDURE IF EXISTS `sp_tao_booking`$$
DROP PROCEDURE IF EXISTS `sp_tao_booking_customer`$$
DROP PROCEDURE IF EXISTS `sp_them_dichvu_booking`$$
DROP PROCEDURE IF EXISTS `sp_them_khach_hang`$$
DROP PROCEDURE IF EXISTS `sp_thong_ke_doanh_thu`$$
DROP PROCEDURE IF EXISTS `sp_thong_ke_phong`$$
DROP PROCEDURE IF EXISTS `sp_tinh_tien_va_tao_hoa_don`$$
DROP PROCEDURE IF EXISTS `sp_tra_phong`$$
DROP PROCEDURE IF EXISTS `sp_xac_nhan_booking`$$
DROP PROCEDURE IF EXISTS `sp_xac_nhan_thanh_toan`$$
DROP PROCEDURE IF EXISTS `sp_xem_chi_tiet_booking`$$
-- Function: fn_tao_snapshot_mua_cao_diem
CREATE FUNCTION `fn_tao_snapshot_mua_cao_diem`(
    p_phong_id INT,
    p_ngay_nhan DATE,
    p_ngay_tra DATE
) RETURNS json
    READS SQL DATA
BEGIN
    DECLARE v_gia_co_ban DECIMAL(12,2) DEFAULT NULL;
    DECLARE v_tien_phong DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_tien_phu_phi DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_ngay DATE DEFAULT NULL;
    DECLARE v_he_so DECIMAL(4,2) DEFAULT 0.00;
    DECLARE v_mua_cao_diem_id INT DEFAULT NULL;
    DECLARE v_ap_dung TINYINT(1) DEFAULT 0;
    DECLARE v_chi_tiet JSON DEFAULT NULL;
    DECLARE v_not_found TINYINT(1) DEFAULT 0;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = 1;

    SET v_chi_tiet = JSON_ARRAY();
    IF p_phong_id IS NULL OR p_ngay_nhan IS NULL OR p_ngay_tra IS NULL
       OR p_ngay_tra <= p_ngay_nhan THEN
        RETURN JSON_OBJECT(
            'tien_phong', 0.00,
            'tien_phu_phi_mua_cao_diem', 0.00,
            'ap_dung_mua_cao_diem', 0,
            'chi_tiet_mua_cao_diem', v_chi_tiet
        );
    END IF;

    SELECT lp.gia_co_ban INTO v_gia_co_ban
    FROM phong p
    JOIN loaiphong lp ON lp.id = p.loai_phong_id
    WHERE p.id = p_phong_id
    LIMIT 1;

    IF v_not_found = 1 OR v_gia_co_ban IS NULL THEN
        RETURN JSON_OBJECT(
            'tien_phong', 0.00,
            'tien_phu_phi_mua_cao_diem', 0.00,
            'ap_dung_mua_cao_diem', 0,
            'chi_tiet_mua_cao_diem', v_chi_tiet
        );
    END IF;

    SET v_ngay = p_ngay_nhan;
    WHILE v_ngay < p_ngay_tra DO
        SET v_mua_cao_diem_id = NULL;
        SET v_he_so = 0.00;
        SET v_not_found = 0;

        SELECT m.id, m.he_so_gia
        INTO v_mua_cao_diem_id, v_he_so
        FROM muacaodiem m
        WHERE m.phong_id = p_phong_id
          AND v_ngay BETWEEN m.tu_ngay AND m.den_ngay
        ORDER BY m.he_so_gia DESC, m.id DESC
        LIMIT 1;

        IF v_not_found = 0 AND v_mua_cao_diem_id IS NOT NULL THEN
            SET v_ap_dung = 1;
        ELSE
            SET v_mua_cao_diem_id = NULL;
            SET v_he_so = 0.00;
        END IF;

        SET v_tien_phong = v_tien_phong + v_gia_co_ban;
        SET v_tien_phu_phi = v_tien_phu_phi + ROUND(v_gia_co_ban * v_he_so, 2);

        -- Canonical JSON: tien_dem is BASE room price; surcharge is a separate key.
        -- Append EVERY night so the snapshot can reconcile against the Booking totals.
        SET v_chi_tiet = JSON_ARRAY_APPEND(
            v_chi_tiet,
            '$',
            JSON_OBJECT(
                'ngay', DATE_FORMAT(v_ngay, '%Y-%m-%d'),
                'mua_cao_diem_id', v_mua_cao_diem_id,
                'he_so_gia', v_he_so,
                'gia_co_ban', v_gia_co_ban,
                'tien_dem', v_gia_co_ban,
                'phi_mua_cao_diem', ROUND(v_gia_co_ban * v_he_so, 2)
            )
        );

        SET v_ngay = DATE_ADD(v_ngay, INTERVAL 1 DAY);
    END WHILE;

    RETURN JSON_OBJECT(
        'tien_phong', ROUND(v_tien_phong, 2),
        'tien_phu_phi_mua_cao_diem', ROUND(v_tien_phu_phi, 2),
        'ap_dung_mua_cao_diem', v_ap_dung,
        'chi_tiet_mua_cao_diem', v_chi_tiet
    );
END$$

-- Function: fn_tinh_tien_dich_vu
CREATE FUNCTION `fn_tinh_tien_dich_vu`(p_booking_id INT) RETURNS decimal(12,2)
    READS SQL DATA
BEGIN
    DECLARE v_tong_dv DECIMAL(12,2) DEFAULT 0;

    SELECT COALESCE(SUM(don_gia * so_luong), 0.00)
    INTO v_tong_dv
    FROM dichvu
    WHERE booking_id = p_booking_id;

    RETURN ROUND(v_tong_dv, 2);
END$$

-- Function: fn_tinh_tien_phong
CREATE FUNCTION `fn_tinh_tien_phong`(
    p_booking_id INT
) RETURNS decimal(12,2)
    READS SQL DATA
BEGIN
    DECLARE v_tien_phong DECIMAL(12,2) DEFAULT NULL;
    DECLARE v_not_found TINYINT(1) DEFAULT 0;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_not_found = 1;

    SELECT b.tien_phong_du_kien
      INTO v_tien_phong
    FROM booking b
    WHERE b.id = p_booking_id
    LIMIT 1;

    IF v_not_found = 1 OR v_tien_phong IS NULL THEN
        RETURN 0.00;
    END IF;

    RETURN ROUND(v_tien_phong, 2);
END$$

-- Procedure: sp_cap_nhat_dich_vu
CREATE PROCEDURE `sp_cap_nhat_dich_vu`(
    IN p_dichvu_id INT,
    IN p_ten VARCHAR(100),
    IN p_don_gia DECIMAL(12,2),
    IN p_so_luong INT
)
BEGIN
    IF p_ten IS NULL OR TRIM(p_ten) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ten dich vu khong duoc de trong';
    END IF;

    IF p_don_gia IS NULL OR p_don_gia < 0 OR p_so_luong IS NULL OR p_so_luong <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Don gia hoac so luong dich vu khong hop le';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM dichvu WHERE id = p_dichvu_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Dich vu khong ton tai';
    END IF;

    UPDATE dichvu
    SET ten = TRIM(p_ten),
        don_gia = p_don_gia,
        so_luong = p_so_luong
    WHERE id = p_dichvu_id;

    SELECT id AS dichvu_id, ten, don_gia, so_luong,
           don_gia * so_luong AS thanh_tien
    FROM dichvu
    WHERE id = p_dichvu_id;
END$$

-- Procedure: sp_cap_nhat_thong_tin_phong
CREATE PROCEDURE `sp_cap_nhat_thong_tin_phong`(
    IN p_phong_id INT,
    IN p_so_phong VARCHAR(20),
    IN p_loai_phong_id INT,
    IN p_trang_thai VARCHAR(30)
)
BEGIN
    DECLARE v_dem INT DEFAULT 0;
    DECLARE v_room_id INT DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT id INTO v_room_id
    FROM phong
    WHERE id = p_phong_id
    FOR UPDATE;

    IF v_room_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Phong khong ton tai';
    END IF;

    IF p_so_phong IS NULL OR TRIM(p_so_phong) = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'So phong khong duoc de trong';
    END IF;

    IF p_trang_thai IS NULL OR p_trang_thai NOT IN ('SAN_SANG', 'BAO_TRI') THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Chi duoc cap nhat SAN_SANG hoac BAO_TRI; DANG_SU_DUNG do Booking tu dong quan ly';
    END IF;

    SELECT COUNT(*) INTO v_dem
    FROM booking
    WHERE phong_id = p_phong_id
      AND trang_thai = 'DANG_O';

    IF v_dem > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Phong dang co khach luu tru, khong the thay doi trang thai phong';
    END IF;

    IF p_trang_thai = 'BAO_TRI' THEN
        SELECT COUNT(*) INTO v_dem
        FROM booking
        WHERE phong_id = p_phong_id
          AND trang_thai IN ('CHO_XAC_NHAN', 'DA_XAC_NHAN')
          AND ngay_tra > CURDATE();

        IF v_dem > 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Phong con Booking hien tai/tuong lai, can xu ly Booking truoc khi bao tri';
        END IF;
    END IF;

    UPDATE phong
    SET so_phong = TRIM(p_so_phong),
        loai_phong_id = p_loai_phong_id,
        trang_thai = p_trang_thai
    WHERE id = p_phong_id;

    COMMIT;

    SELECT id AS phong_id, so_phong, loai_phong_id, trang_thai
    FROM phong
    WHERE id = p_phong_id;
END$$

-- Procedure: sp_hoan_tien
CREATE PROCEDURE `sp_hoan_tien`(IN p_pay_id INT, IN p_ly_do_hoan_tien VARCHAR(500))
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
    SELECT status INTO v_status
    FROM pay
    WHERE id = p_pay_id
    FOR UPDATE;

    IF v_not_found THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giao dich thanh toan khong ton tai';
    END IF;
    IF v_status <> 'THANH_CONG' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chi hoan tien cho giao dich da THANH_CONG';
    END IF;

    UPDATE pay
    SET status = 'HOAN_TIEN',
        ly_do_hoan_tien = NULLIF(TRIM(p_ly_do_hoan_tien), '')
    WHERE id = p_pay_id;
    COMMIT;

    SELECT id AS pay_id, booking_id, so_tien, method,
           status AS trang_thai_thanh_toan, ngay_hoan_tien, ly_do_hoan_tien
    FROM pay WHERE id = p_pay_id;
END$$

-- Procedure: sp_huy_booking
CREATE PROCEDURE `sp_huy_booking`(
    IN p_booking_id INT
)
BEGIN
    DECLARE v_dem INT DEFAULT 0;
    DECLARE v_trang_thai VARCHAR(30);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT COUNT(*) INTO v_dem FROM booking WHERE id = p_booking_id;
    IF v_dem = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong ton tai';
    END IF;

    SELECT trang_thai INTO v_trang_thai
    FROM booking
    WHERE id = p_booking_id
    FOR UPDATE;

    IF v_trang_thai = 'DA_HUY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking da duoc huy truoc do';
    END IF;

    IF v_trang_thai IN ('DANG_O', 'HOAN_THANH') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khong the huy booking dang o hoac da hoan thanh';
    END IF;

    SELECT COUNT(*) INTO v_dem
    FROM pay
    WHERE booking_id = p_booking_id
      AND status = 'THANH_CONG';

    IF v_dem > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking da thanh toan thanh cong, can xu ly hoan tien truoc';
    END IF;

    UPDATE booking SET trang_thai = 'DA_HUY' WHERE id = p_booking_id;

    COMMIT;

    SELECT id AS booking_id, trang_thai AS trang_thai_moi
    FROM booking
    WHERE id = p_booking_id;
END$$

-- Procedure: sp_kiem_tra_phong_trong
CREATE PROCEDURE `sp_kiem_tra_phong_trong`(
    IN p_ngay_nhan DATE,
    IN p_ngay_tra DATE
)
BEGIN
    IF p_ngay_nhan IS NULL OR p_ngay_tra IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Ngay nhan va ngay tra khong duoc de trong';
    END IF;

    IF p_ngay_tra <= p_ngay_nhan THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Ngay tra phai sau ngay nhan';
    END IF;

    SELECT
        p.id AS phong_id,
        p.so_phong,
        lp.ten AS loai_phong,
        lp.gia_co_ban,
        lp.suc_chua,
        p.trang_thai
    FROM phong p
    JOIN loaiphong lp ON p.loai_phong_id = lp.id
    WHERE p.trang_thai <> 'BAO_TRI'
      AND NOT EXISTS (
          SELECT 1
          FROM booking b
          WHERE b.phong_id = p.id
            AND b.trang_thai <> 'DA_HUY'
            AND p_ngay_nhan < b.ngay_tra
            AND p_ngay_tra > b.ngay_nhan
      )
    ORDER BY p.so_phong;
END$$

-- Procedure: sp_lich_su_booking
CREATE PROCEDURE `sp_lich_su_booking`(
    IN p_khach_id INT
)
BEGIN
    DECLARE v_dem INT DEFAULT 0;

    SELECT COUNT(*) INTO v_dem FROM khach WHERE id = p_khach_id;
    IF v_dem = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khach hang khong ton tai';
    END IF;

    SELECT
        k.id AS khach_id,
        k.ho_ten,
        k.cccd,
        k.sdt,
        b.id AS booking_id,
        p.so_phong,
        lp.ten AS loai_phong,
        b.ngay_nhan,
        b.ngay_tra,
        DATEDIFF(b.ngay_tra, b.ngay_nhan) AS so_dem,
        b.trang_thai AS trang_thai_booking,
        COALESCE(
            (
                SELECT SUM(h.tong_tien)
                FROM pay py
                JOIN hoadon h ON py.id = h.pay_id
                WHERE py.booking_id = b.id
                  AND py.status IN ('CHO_THANH_TOAN', 'THANH_CONG')
            ), 0
        ) AS tong_tien_hoa_don,
        (
            SELECT GROUP_CONCAT(CONCAT(py.id, ': ', py.status) ORDER BY py.id SEPARATOR '; ')
            FROM pay py
            WHERE py.booking_id = b.id
        ) AS lich_su_thanh_toan
    FROM khach k
    LEFT JOIN booking b ON k.id = b.khach_id
    LEFT JOIN phong p ON b.phong_id = p.id
    LEFT JOIN loaiphong lp ON p.loai_phong_id = lp.id
    WHERE k.id = p_khach_id
    ORDER BY b.ngay_nhan DESC;
END$$

-- Procedure: sp_nhan_phong
CREATE PROCEDURE `sp_nhan_phong`(IN p_booking_id INT)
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

    IF v_status <> 'DA_XAC_NHAN' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chi nhan phong cho booking da xac nhan';
    END IF;

    -- Trigger trg_booking_after_update tự động đổi phong.trang_thai sang DANG_SU_DUNG
    UPDATE booking SET trang_thai = 'DANG_O' WHERE id = p_booking_id;

    COMMIT;

    SELECT p_booking_id AS booking_id, 'DANG_O' AS trang_thai;
END$$

-- Procedure: sp_tao_booking
CREATE PROCEDURE `sp_tao_booking`(
    IN p_phong_id INT,
    IN p_khach_id INT,
    IN p_ngay_nhan DATE,
    IN p_ngay_tra DATE
)
BEGIN
    DECLARE v_dem INT DEFAULT 0;
    DECLARE v_trang_thai_phong VARCHAR(30) DEFAULT NULL;
    DECLARE v_booking_id INT;
    DECLARE v_khach_check INT;
    DECLARE v_not_found BOOLEAN DEFAULT FALSE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    IF p_ngay_nhan IS NULL OR p_ngay_tra IS NULL OR p_ngay_tra <= p_ngay_nhan THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Ngay nhan va ngay tra khong hop le';
    END IF;

    SELECT id INTO v_khach_check FROM khach WHERE id = p_khach_id FOR SHARE;
    IF v_not_found THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khach hang khong ton tai';
    END IF;

    SET v_not_found = FALSE;
    SELECT trang_thai INTO v_trang_thai_phong
    FROM phong
    WHERE id = p_phong_id
    FOR UPDATE;

    IF v_not_found OR v_trang_thai_phong IS NULL OR v_trang_thai_phong = 'BAO_TRI' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Phong khong ton tai hoac dang bao tri';
    END IF;

    SELECT COUNT(*) INTO v_dem
    FROM booking
    WHERE phong_id = p_phong_id
      AND trang_thai <> 'DA_HUY'
      AND p_ngay_nhan < ngay_tra
      AND p_ngay_tra > ngay_nhan;

    IF v_dem > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Phong da duoc dat trong khoang thoi gian nay';
    END IF;

    INSERT INTO booking (phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai)
    VALUES (p_phong_id, p_khach_id, p_ngay_nhan, p_ngay_tra, 'CHO_XAC_NHAN');

    SET v_booking_id = LAST_INSERT_ID();

    COMMIT;

    SELECT v_booking_id AS booking_id,
           p_phong_id AS phong_id,
           p_khach_id AS khach_id,
           p_ngay_nhan AS ngay_nhan,
           p_ngay_tra AS ngay_tra,
           'CHO_XAC_NHAN' AS trang_thai;
END$$

-- Procedure: sp_tao_booking_customer
CREATE PROCEDURE `sp_tao_booking_customer`(
    IN p_phong_id INT,
    IN p_khach_id INT,
    IN p_ngay_nhan DATE,
    IN p_ngay_tra DATE,
    IN p_dich_vu JSON
)
BEGIN
    DECLARE v_dem INT DEFAULT 0;
    DECLARE v_trang_thai_phong VARCHAR(30) DEFAULT NULL;
    DECLARE v_booking_id INT DEFAULT NULL;
    DECLARE v_not_found BOOLEAN DEFAULT FALSE;
    DECLARE v_selected_count INT DEFAULT 0;
    DECLARE v_distinct_count INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
    IF p_ngay_nhan IS NULL OR p_ngay_tra IS NULL OR p_ngay_tra <= p_ngay_nhan THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ngay nhan va ngay tra khong hop le';
    END IF;
    IF p_dich_vu IS NULL OR JSON_TYPE(p_dich_vu) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Danh sach dich vu phai la JSON ARRAY';
    END IF;
    SELECT id INTO v_dem FROM khach WHERE id = p_khach_id FOR SHARE;
    IF v_dem IS NULL OR v_dem = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khach hang khong ton tai';
    END IF;
    SET v_not_found = FALSE;
    SELECT trang_thai INTO v_trang_thai_phong FROM phong WHERE id = p_phong_id FOR UPDATE;
    IF v_not_found OR v_trang_thai_phong IS NULL OR v_trang_thai_phong = 'BAO_TRI' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phong khong ton tai hoac dang bao tri';
    END IF;
    SELECT COUNT(*) INTO v_dem FROM booking
    WHERE phong_id = p_phong_id AND trang_thai <> 'DA_HUY'
      AND p_ngay_nhan < ngay_tra AND p_ngay_tra > ngay_nhan;
    IF v_dem > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phong da duoc dat trong khoang thoi gian nay';
    END IF;

    SELECT COUNT(*), COUNT(DISTINCT x.dichvu_id)
    INTO v_selected_count, v_distinct_count
    FROM JSON_TABLE(p_dich_vu, '$[*]' COLUMNS(
        dichvu_id INT PATH '$.dichvu_id' ERROR ON EMPTY ERROR ON ERROR,
        so_luong INT PATH '$.so_luong' ERROR ON EMPTY ERROR ON ERROR
    )) AS x;
    IF v_selected_count <> v_distinct_count THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khong duoc chon trung dich vu';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM JSON_TABLE(p_dich_vu, '$[*]' COLUMNS(
            dichvu_id INT PATH '$.dichvu_id' ERROR ON EMPTY ERROR ON ERROR,
            so_luong INT PATH '$.so_luong' ERROR ON EMPTY ERROR ON ERROR
        )) AS x
        LEFT JOIN dichvu d ON d.id = x.dichvu_id
          AND d.booking_id IS NULL AND d.dang_hoat_dong = 1
          AND ((d.loai_dichvu = 'MAC_DINH' AND d.phong_id = p_phong_id)
            OR (d.loai_dichvu = 'TUY_CHON' AND d.phong_id IS NULL AND d.don_gia > 0))
        WHERE d.id IS NULL OR x.so_luong <= 0
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Dich vu khong hop le, khong thuoc phong hoac da ngung kinh doanh';
    END IF;

    INSERT INTO booking (phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai)
    VALUES (p_phong_id, p_khach_id, p_ngay_nhan, p_ngay_tra, 'CHO_XAC_NHAN');
    SET v_booking_id = LAST_INSERT_ID();

    -- AFTER INSERT copies default services. Replace them with exactly what the
    -- Customer selected and copy current catalog price/name/unit into Booking.
    DELETE FROM dichvu WHERE booking_id = v_booking_id;
    INSERT INTO dichvu
        (ten, don_gia, so_luong, phong_id, booking_id, loai_dichvu,
         nhom_dich_vu, don_vi_tinh, dang_hoat_dong)
    SELECT d.ten, d.don_gia,
           CASE WHEN d.don_vi_tinh = 'giường/đêm'
                THEN x.so_luong * DATEDIFF(p_ngay_tra, p_ngay_nhan)
                ELSE x.so_luong END,
           p_phong_id, v_booking_id, d.loai_dichvu, d.nhom_dich_vu,
           d.don_vi_tinh, 1
    FROM JSON_TABLE(p_dich_vu, '$[*]' COLUMNS(
        dichvu_id INT PATH '$.dichvu_id' ERROR ON EMPTY ERROR ON ERROR,
        so_luong INT PATH '$.so_luong' ERROR ON EMPTY ERROR ON ERROR
    )) AS x
    JOIN dichvu d ON d.id = x.dichvu_id AND d.booking_id IS NULL
      AND d.dang_hoat_dong = 1
      AND ((d.loai_dichvu = 'MAC_DINH' AND d.phong_id = p_phong_id)
        OR (d.loai_dichvu = 'TUY_CHON' AND d.phong_id IS NULL));

    COMMIT;
    SELECT v_booking_id AS booking_id, p_phong_id AS phong_id,
           p_khach_id AS khach_id, p_ngay_nhan AS ngay_nhan,
           p_ngay_tra AS ngay_tra, 'CHO_XAC_NHAN' AS trang_thai,
           v_selected_count AS so_dich_vu_da_chon;
END$$

-- Procedure: sp_them_dichvu_booking
CREATE PROCEDURE `sp_them_dichvu_booking`(
    IN p_booking_id INT,
    IN p_ten VARCHAR(100),
    IN p_don_gia DECIMAL(12,2),
    IN p_so_luong INT
)
BEGIN
    DECLARE v_phong_id INT DEFAULT NULL;
    DECLARE v_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_not_found BOOLEAN DEFAULT FALSE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    SELECT phong_id, trang_thai INTO v_phong_id, v_status
    FROM booking WHERE id = p_booking_id FOR UPDATE;
    IF v_not_found THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong ton tai'; END IF;
    IF v_status NOT IN ('CHO_XAC_NHAN','DA_XAC_NHAN','DANG_O') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khong the them dich vu cho booking da huy hoac hoan thanh';
    END IF;
    INSERT INTO dichvu
        (ten, don_gia, so_luong, phong_id, booking_id, loai_dichvu,
         nhom_dich_vu, don_vi_tinh, dang_hoat_dong)
    VALUES (p_ten, p_don_gia, p_so_luong, v_phong_id, p_booking_id,
            'TUY_CHON', 'KHAC', 'lần', 1);
    COMMIT;
    SELECT LAST_INSERT_ID() AS dichvu_id, p_booking_id AS booking_id,
           p_ten AS ten_dich_vu, p_don_gia AS don_gia,
           p_so_luong AS so_luong, (p_don_gia*p_so_luong) AS thanh_tien;
END$$

-- Procedure: sp_them_khach_hang
CREATE PROCEDURE `sp_them_khach_hang`(
    IN p_ho_ten VARCHAR(100),
    IN p_cccd VARCHAR(20),
    IN p_sdt VARCHAR(20)
)
BEGIN
    IF p_ho_ten IS NULL OR TRIM(p_ho_ten) = ''
       OR p_cccd IS NULL OR TRIM(p_cccd) = ''
       OR p_sdt IS NULL OR TRIM(p_sdt) = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Ho ten, CCCD va so dien thoai khong duoc de trong';
    END IF;

    INSERT INTO khach (ho_ten, cccd, sdt)
    VALUES (TRIM(p_ho_ten), TRIM(p_cccd), TRIM(p_sdt));

    SELECT LAST_INSERT_ID() AS khach_id,
           TRIM(p_ho_ten) AS ho_ten,
           TRIM(p_cccd) AS cccd,
           TRIM(p_sdt) AS sdt;
END$$

-- Procedure: sp_thong_ke_doanh_thu
CREATE PROCEDURE `sp_thong_ke_doanh_thu`(
    IN p_tu_ngay DATE,
    IN p_den_ngay DATE
)
BEGIN
    IF p_tu_ngay IS NULL OR p_den_ngay IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ngay bat dau va ngay ket thuc khong duoc de trong';
    END IF;
    IF p_den_ngay < p_tu_ngay THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ngay ket thuc phai lon hon hoac bang ngay bat dau';
    END IF;

    -- Cash-in follows the original payment date. Refunds are cash-out on the
    -- actual refund date; legacy refunds without a date are disclosed separately.
    SELECT p_tu_ngay AS tu_ngay,
           p_den_ngay AS den_ngay,
           COALESCE(SUM(m.tien_thu_vao),0) AS tong_tien_thu_vao,
           COALESCE(SUM(m.tien_thu_vao),0) AS tong_tien_thanh_cong,
           COALESCE(SUM(m.tien_hoan),0) AS tong_tien_hoan,
           COALESCE(SUM(m.tien_thu_vao),0)-COALESCE(SUM(m.tien_hoan),0) AS doanh_thu_thuc_thu,
           COALESCE(SUM(m.so_giao_dich_thu),0) AS so_giao_dich_thanh_cong,
           COALESCE(SUM(m.so_giao_dich_hoan),0) AS so_giao_dich_hoan_tien,
           (SELECT COALESCE(SUM(so_tien),0) FROM pay
            WHERE status='HOAN_TIEN' AND ngay_hoan_tien IS NULL) AS tong_tien_hoan_chua_ro_ngay,
           (SELECT COUNT(*) FROM pay
            WHERE status='HOAN_TIEN' AND ngay_hoan_tien IS NULL) AS so_giao_dich_hoan_chua_ro_ngay
    FROM (
        SELECT so_tien AS tien_thu_vao, 0.00 AS tien_hoan,
               1 AS so_giao_dich_thu, 0 AS so_giao_dich_hoan
        FROM pay
        WHERE status IN ('THANH_CONG','HOAN_TIEN')
          AND ngay_thanh_toan >= p_tu_ngay
          AND ngay_thanh_toan < DATE_ADD(p_den_ngay, INTERVAL 1 DAY)
        UNION ALL
        SELECT 0.00, so_tien, 0, 1
        FROM pay
        WHERE status='HOAN_TIEN'
          AND ngay_hoan_tien IS NOT NULL
          AND ngay_hoan_tien >= p_tu_ngay
          AND ngay_hoan_tien < DATE_ADD(p_den_ngay, INTERVAL 1 DAY)
    ) AS m;

    SELECT m.phuong_thuc_thanh_toan,
           SUM(m.tien_thu_vao) AS tong_tien_thu_vao,
           SUM(m.tien_hoan) AS tong_tien_hoan,
           SUM(m.tien_thu_vao)-SUM(m.tien_hoan) AS doanh_thu_thuc_thu,
           SUM(m.so_giao_dich_thu) AS so_giao_dich_thanh_cong,
           SUM(m.so_giao_dich_hoan) AS so_giao_dich_hoan_tien
    FROM (
        SELECT method AS phuong_thuc_thanh_toan, so_tien AS tien_thu_vao,
               0.00 AS tien_hoan, 1 AS so_giao_dich_thu, 0 AS so_giao_dich_hoan
        FROM pay
        WHERE status IN ('THANH_CONG','HOAN_TIEN')
          AND ngay_thanh_toan >= p_tu_ngay
          AND ngay_thanh_toan < DATE_ADD(p_den_ngay, INTERVAL 1 DAY)
        UNION ALL
        SELECT method, 0.00, so_tien, 0, 1
        FROM pay
        WHERE status='HOAN_TIEN'
          AND ngay_hoan_tien IS NOT NULL
          AND ngay_hoan_tien >= p_tu_ngay
          AND ngay_hoan_tien < DATE_ADD(p_den_ngay, INTERVAL 1 DAY)
    ) AS m
    GROUP BY m.phuong_thuc_thanh_toan
    ORDER BY doanh_thu_thuc_thu DESC;

    SELECT COUNT(*) AS so_booking_hoan_thanh
    FROM booking
    WHERE trang_thai = 'HOAN_THANH'
      AND ngay_tra >= p_tu_ngay
      AND ngay_tra < DATE_ADD(p_den_ngay, INTERVAL 1 DAY);
END$$

-- Procedure: sp_thong_ke_phong
CREATE PROCEDURE `sp_thong_ke_phong`()
BEGIN
    SELECT 'SAN_SANG' AS trang_thai, COUNT(*) AS so_luong
    FROM phong WHERE trang_thai = 'SAN_SANG'
    UNION ALL
    SELECT 'DANG_SU_DUNG', COUNT(*)
    FROM phong WHERE trang_thai = 'DANG_SU_DUNG'
    UNION ALL
    SELECT 'BAO_TRI', COUNT(*)
    FROM phong WHERE trang_thai = 'BAO_TRI';
END$$

-- Procedure: sp_tinh_tien_va_tao_hoa_don
CREATE PROCEDURE `sp_tinh_tien_va_tao_hoa_don`(
    IN p_booking_id INT,
    IN p_method VARCHAR(30)
)
BEGIN
    DECLARE v_dem INT DEFAULT 0;
    DECLARE v_khach_id INT;
    DECLARE v_tien_phong DECIMAL(12,2) DEFAULT 0;
    DECLARE v_phu_phi_mua_cao_diem DECIMAL(12,2) DEFAULT 0;
    DECLARE v_tien_dich_vu DECIMAL(12,2) DEFAULT 0;
    DECLARE v_tong_tien DECIMAL(12,2) DEFAULT 0;
    DECLARE v_pay_id INT;
    DECLARE v_booking_status VARCHAR(30);
    DECLARE v_not_found BOOLEAN DEFAULT FALSE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
    SELECT b.khach_id, b.trang_thai, b.tien_phong_du_kien,
           b.tien_phu_phi_mua_cao_diem
    INTO v_khach_id, v_booking_status, v_tien_phong, v_phu_phi_mua_cao_diem
    FROM booking b WHERE b.id = p_booking_id FOR UPDATE;

    IF v_not_found THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong ton tai';
    END IF;
    IF v_booking_status = 'DA_HUY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khong the lap hoa don cho booking da huy';
    END IF;
    IF p_method IS NULL OR p_method NOT IN ('TIEN_MAT', 'CHUYEN_KHOAN', 'THE', 'CHUA_CHON') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phuong thuc thanh toan khong hop le';
    END IF;

    SELECT COUNT(*) INTO v_dem FROM pay
    WHERE booking_id = p_booking_id AND status IN ('CHO_THANH_TOAN', 'THANH_CONG');
    IF v_dem > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking da co giao dich dang cho hoac thanh toan thanh cong';
    END IF;

    SELECT COALESCE(SUM(don_gia * so_luong), 0)
    INTO v_tien_dich_vu FROM dichvu WHERE booking_id = p_booking_id;

    SET v_tong_tien = v_tien_phong + v_phu_phi_mua_cao_diem + v_tien_dich_vu;

    INSERT INTO pay (booking_id, khach_id, so_tien, ngay_thanh_toan, method, status)
    VALUES (p_booking_id, v_khach_id, v_tong_tien, NOW(), p_method, 'CHO_THANH_TOAN');
    SET v_pay_id = LAST_INSERT_ID();

    INSERT INTO hoadon (pay_id, tien_phong, tien_phu_phi_mua_cao_diem, tien_dich_vu, tong_tien)
    VALUES (v_pay_id, v_tien_phong, v_phu_phi_mua_cao_diem, v_tien_dich_vu, v_tong_tien);

    COMMIT;
    SELECT p_booking_id AS booking_id, v_khach_id AS khach_id, v_pay_id AS pay_id,
           v_tien_phong AS tien_phong,
           v_phu_phi_mua_cao_diem AS tien_phu_phi_mua_cao_diem,
           v_tien_dich_vu AS tien_dich_vu, v_tong_tien AS tong_tien,
           p_method AS phuong_thuc, 'CHO_THANH_TOAN' AS trang_thai_thanh_toan;
END$$

-- Procedure: sp_tra_phong
CREATE PROCEDURE `sp_tra_phong`(IN p_booking_id INT)
BEGIN
    DECLARE v_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_khach_id INT DEFAULT NULL;
    DECLARE v_tien_phong DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_phu_phi DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_tien_dich_vu DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_tong_tien DECIMAL(12,2) DEFAULT 0.00;
    DECLARE v_pay_count INT DEFAULT 0;
    DECLARE v_pay_id INT DEFAULT NULL;
    DECLARE v_hoadon_id INT DEFAULT NULL;
    DECLARE v_not_found BOOLEAN DEFAULT FALSE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT trang_thai, khach_id, tien_phong_du_kien, tien_phu_phi_mua_cao_diem
    INTO v_status, v_khach_id, v_tien_phong, v_phu_phi
    FROM booking
    WHERE id = p_booking_id
    FOR UPDATE;

    IF v_not_found THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong ton tai';
    END IF;
    IF v_status <> 'DANG_O' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong o trang thai dang o';
    END IF;

    -- Complete the stay first; the booking trigger releases the physical room.
    UPDATE booking
    SET trang_thai = 'HOAN_THANH', ngay_thuc_tra = CURRENT_TIMESTAMP
    WHERE id = p_booking_id;

    -- A successful/pending Pay already represents this Booking. Do not duplicate it.
    SELECT COUNT(*) INTO v_pay_count
    FROM pay
    WHERE booking_id = p_booking_id AND status IN ('CHO_THANH_TOAN','THANH_CONG');

    IF v_pay_count = 0 THEN
        SELECT COALESCE(SUM(don_gia * so_luong), 0)
        INTO v_tien_dich_vu
        FROM dichvu WHERE booking_id = p_booking_id;

        SET v_tong_tien = v_tien_phong + v_phu_phi + v_tien_dich_vu;

        -- Create an outstanding Pay + invoice with a neutral method. The customer
        -- or Admin selects the real method later; this is NOT marked as paid.
        INSERT INTO pay (
            booking_id, khach_id, so_tien, ngay_thanh_toan, method, status,
            tien_phong_ap_dung, tien_phu_phi_mua_cao_diem,
            ap_dung_mua_cao_diem, chi_tiet_mua_cao_diem
        )
        SELECT p_booking_id, v_khach_id, v_tong_tien, CURRENT_TIMESTAMP, 'CHUA_CHON', 'CHO_THANH_TOAN',
               b.tien_phong_du_kien, b.tien_phu_phi_mua_cao_diem,
               b.ap_dung_mua_cao_diem, b.chi_tiet_mua_cao_diem
        FROM booking b WHERE b.id = p_booking_id;
        SET v_pay_id = LAST_INSERT_ID();

        INSERT INTO hoadon (
            pay_id, tien_phong, tien_phu_phi_mua_cao_diem, tien_dich_vu, tong_tien
        ) VALUES (
            v_pay_id, v_tien_phong, v_phu_phi, v_tien_dich_vu, v_tong_tien
        );
        SET v_hoadon_id = LAST_INSERT_ID();
    ELSE
        SELECT MAX(id) INTO v_pay_id
        FROM pay WHERE booking_id = p_booking_id AND status IN ('CHO_THANH_TOAN','THANH_CONG');
        SELECT MAX(id) INTO v_hoadon_id FROM hoadon WHERE pay_id = v_pay_id;
    END IF;

    COMMIT;

    SELECT p_booking_id AS booking_id, 'HOAN_THANH' AS trang_thai,
           v_pay_id AS pay_id, v_hoadon_id AS hoadon_id,
           CASE WHEN v_pay_count = 0 THEN 'CHO_THANH_TOAN' ELSE 'DA_CO_GIAO_DICH' END AS trang_thai_thanh_toan;
END$$

-- Procedure: sp_xac_nhan_booking
CREATE PROCEDURE `sp_xac_nhan_booking`(IN p_booking_id INT)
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

    IF v_status <> 'CHO_XAC_NHAN' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chi xac nhan Booking dang o trang thai CHO_XAC_NHAN';
    END IF;

    UPDATE booking
    SET trang_thai = 'DA_XAC_NHAN'
    WHERE id = p_booking_id;

    COMMIT;

    SELECT id AS booking_id, trang_thai
    FROM booking
    WHERE id = p_booking_id;
END$$

-- Procedure: sp_xac_nhan_thanh_toan
CREATE PROCEDURE `sp_xac_nhan_thanh_toan`(IN p_pay_id INT)
BEGIN
    DECLARE v_status VARCHAR(30) DEFAULT NULL;
    DECLARE v_method VARCHAR(30) DEFAULT NULL;
    DECLARE v_not_found BOOLEAN DEFAULT FALSE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_not_found = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
    SELECT status, method INTO v_status, v_method
    FROM pay
    WHERE id = p_pay_id
    FOR UPDATE;

    IF v_not_found THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Giao dich thanh toan khong ton tai';
    END IF;
    IF v_status <> 'CHO_THANH_TOAN' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chi xac nhan giao dich dang CHO_THANH_TOAN';
    END IF;
    IF v_method = 'CHUA_CHON' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phai chon phuong thuc thanh toan truoc khi xac nhan';
    END IF;

    -- The cash-in date is the actual Admin confirmation time, not the time
    -- the pending Pay row / provisional invoice was first created.
    UPDATE pay
    SET status = 'THANH_CONG', ngay_thanh_toan = CURRENT_TIMESTAMP
    WHERE id = p_pay_id;
    COMMIT;

    SELECT py.id AS pay_id, py.booking_id, py.so_tien, py.method,
           py.status AS trang_thai_thanh_toan,
           b.trang_thai AS trang_thai_booking,
           hd.id AS hoadon_id, hd.tong_tien
    FROM pay py
    JOIN booking b ON b.id = py.booking_id
    LEFT JOIN hoadon hd ON hd.pay_id = py.id
    WHERE py.id = p_pay_id;
END$$

-- Procedure: sp_xem_chi_tiet_booking
CREATE PROCEDURE `sp_xem_chi_tiet_booking`(IN p_booking_id INT)
BEGIN
    IF NOT EXISTS (SELECT 1 FROM booking WHERE id = p_booking_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking khong ton tai';
    END IF;

    -- Result set 1: Booking and the immutable room/peak-season snapshot.
    SELECT b.id AS booking_id,
           b.trang_thai AS trang_thai_booking,
           b.ngay_nhan,
           b.ngay_tra,
           DATEDIFF(b.ngay_tra, b.ngay_nhan) AS so_dem,
           k.id AS khach_id,
           k.ho_ten,
           k.cccd,
           k.sdt,
           p.id AS phong_id,
           p.so_phong,
           lp.ten AS loai_phong,
           lp.gia_co_ban,
           b.tien_phong_du_kien,
           b.tien_phu_phi_mua_cao_diem,
           b.ap_dung_mua_cao_diem,
           b.chi_tiet_mua_cao_diem
    FROM booking b
    JOIN khach k ON k.id = b.khach_id
    JOIN phong p ON p.id = b.phong_id
    JOIN loaiphong lp ON lp.id = p.loai_phong_id
    WHERE b.id = p_booking_id;

    -- Result set 2: selected services.
    SELECT d.id AS dichvu_id,
           d.ten,
           d.don_gia,
           d.so_luong,
           (d.don_gia * d.so_luong) AS thanh_tien
    FROM dichvu d
    WHERE d.booking_id = p_booking_id
    ORDER BY d.id;

    -- Result set 3: payment and invoice with surcharge kept separate.
    SELECT py.id AS pay_id,
           py.ngay_thanh_toan,
           py.so_tien,
           py.tien_phong_ap_dung,
           py.tien_phu_phi_mua_cao_diem AS pay_tien_phu_phi_mua_cao_diem,
           py.method,
           py.status,
           hd.id AS hoadon_id,
           hd.tien_phong,
           hd.tien_phu_phi_mua_cao_diem AS hoadon_tien_phu_phi_mua_cao_diem,
           hd.tien_dich_vu,
           hd.tong_tien,
           hd.ngay_lap
    FROM pay py
    LEFT JOIN hoadon hd ON hd.pay_id = py.id
    WHERE py.booking_id = p_booking_id
    ORDER BY py.id;
END$$

DELIMITER ;

SET FOREIGN_KEY_CHECKS = 1;
-- Physical table verification: this query must return exactly 8 rows.
SELECT TABLE_NAME
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE'
ORDER BY TABLE_NAME;
