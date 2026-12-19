PRAGMA foreign_keys = ON;

-- 8 TABLES THEO ERD. Cac cot auth tren KHACH va QR tren PAY la cot ho tro
-- de giu dang nhap / thanh toan ma khong phat sinh bang thu 9, 10, 11.

CREATE TABLE IF NOT EXISTS loaiphong (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ten TEXT NOT NULL UNIQUE,
    gia_co_ban NUMERIC NOT NULL CHECK (gia_co_ban >= 0),
    suc_chua INTEGER NOT NULL CHECK (suc_chua > 0)
);

CREATE TABLE IF NOT EXISTS phong (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    so_phong TEXT NOT NULL UNIQUE,
    loai_phong_id INTEGER NOT NULL,
    trang_thai TEXT NOT NULL DEFAULT 'SAN_SANG'
        CHECK (trang_thai IN ('SAN_SANG','DANG_SU_DUNG','BAO_TRI')),
    FOREIGN KEY (loai_phong_id) REFERENCES loaiphong(id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS khach (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ho_ten TEXT NOT NULL,
    cccd TEXT UNIQUE,
    sdt TEXT UNIQUE,
    -- Tai khoan dang nhap duoc tich hop trong KHACH de giu dung 8 bang.
    auth_id INTEGER UNIQUE,
    username TEXT UNIQUE,
    password_hash TEXT,
    role TEXT NOT NULL DEFAULT 'CUSTOMER' CHECK (role IN ('ADMIN','CUSTOMER')),
    is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS muacaodiem (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    tu_ngay TEXT NOT NULL,
    den_ngay TEXT NOT NULL,
    he_so_gia NUMERIC NOT NULL CHECK (he_so_gia IN (0.10,0.20,0.25,0.30,0.35,0.40,0.50,0.60)),
    phong_id INTEGER NOT NULL,
    CHECK (den_ngay >= tu_ngay),
    FOREIGN KEY (phong_id) REFERENCES phong(id)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS booking (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    -- NULL = Booking lịch sử không rõ thời điểm tạo (DB nâng cấp từ bản cũ). Bản MySQL dùng NOT NULL DEFAULT CURRENT_TIMESTAMP.
    ngay_dat TEXT DEFAULT CURRENT_TIMESTAMP,
    phong_id INTEGER NOT NULL,
    khach_id INTEGER NOT NULL,
    ngay_nhan TEXT NOT NULL,
    ngay_tra TEXT NOT NULL,
    -- NULL = chưa trả phòng, hoặc Booking HOAN_THANH lịch sử không rõ giờ trả thực tế (không suy đoán).
    ngay_thuc_tra TEXT DEFAULT NULL,
    trang_thai TEXT NOT NULL DEFAULT 'CHO_XAC_NHAN'
        CHECK (trang_thai IN ('CHO_XAC_NHAN','DA_XAC_NHAN','DANG_O','DA_HUY','HOAN_THANH')),
    tien_phong_du_kien NUMERIC NOT NULL DEFAULT 0.00 CHECK (tien_phong_du_kien >= 0),
    tien_phu_phi_mua_cao_diem NUMERIC NOT NULL DEFAULT 0.00 CHECK (tien_phu_phi_mua_cao_diem >= 0),
    ap_dung_mua_cao_diem INTEGER NOT NULL DEFAULT 0 CHECK (ap_dung_mua_cao_diem IN (0,1)),
    chi_tiet_mua_cao_diem TEXT DEFAULT NULL,
    CHECK (ngay_tra > ngay_nhan),
    FOREIGN KEY (phong_id) REFERENCES phong(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (khach_id) REFERENCES khach(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS dichvu (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ten TEXT NOT NULL,
    don_gia NUMERIC NOT NULL DEFAULT 0.00 CHECK (don_gia >= 0),
    so_luong INTEGER NOT NULL DEFAULT 1 CHECK (so_luong > 0),
    loai_dichvu TEXT NOT NULL DEFAULT 'MAC_DINH' CHECK (loai_dichvu IN ('MAC_DINH','TUY_CHON')),
    nhom_dich_vu TEXT NOT NULL DEFAULT 'KHAC',
    don_vi_tinh TEXT NOT NULL DEFAULT 'lần',
    dang_hoat_dong INTEGER NOT NULL DEFAULT 1 CHECK (dang_hoat_dong IN (0,1)),
    phong_id INTEGER DEFAULT NULL,
    booking_id INTEGER DEFAULT NULL,
    FOREIGN KEY (phong_id) REFERENCES phong(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (booking_id) REFERENCES booking(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS pay (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    booking_id INTEGER NOT NULL,
    khach_id INTEGER NOT NULL,
    ngay_thanh_toan TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    so_tien NUMERIC NOT NULL CHECK (so_tien >= 0),
    method TEXT NOT NULL CHECK (method IN ('TIEN_MAT','CHUYEN_KHOAN','THE')),
    status TEXT NOT NULL DEFAULT 'CHO_THANH_TOAN'
        CHECK (status IN ('CHO_THANH_TOAN','THANH_CONG','THAT_BAI','HOAN_TIEN')),
    -- NULL for legacy refunds whose actual refund date/reason were never stored.
    ngay_hoan_tien TEXT DEFAULT NULL,
    ly_do_hoan_tien TEXT DEFAULT NULL CHECK (ly_do_hoan_tien IS NULL OR length(ly_do_hoan_tien) <= 500),
    tien_phong_ap_dung NUMERIC NOT NULL DEFAULT 0.00,
    tien_phu_phi_mua_cao_diem NUMERIC NOT NULL DEFAULT 0.00,
    ap_dung_mua_cao_diem INTEGER NOT NULL DEFAULT 0,
    chi_tiet_mua_cao_diem TEXT DEFAULT NULL,
    -- Thong tin VietQR / SePay duoc luu tren PAY thay cho bang payment_qr rieng.
    payment_code TEXT UNIQUE,
    qr_created_at TEXT,
    sepay_transaction_id TEXT UNIQUE,
    sepay_reference_code TEXT,
    received_amount NUMERIC,
    received_account_number TEXT,
    received_at TEXT,
    FOREIGN KEY (booking_id) REFERENCES booking(id) ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (khach_id) REFERENCES khach(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS hoadon (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    pay_id INTEGER NOT NULL UNIQUE,
    tien_phong NUMERIC NOT NULL,
    tien_phu_phi_mua_cao_diem NUMERIC NOT NULL DEFAULT 0.00,
    tien_dich_vu NUMERIC NOT NULL,
    tong_tien NUMERIC NOT NULL,
    ngay_lap TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (tien_phong >= 0 AND tien_phu_phi_mua_cao_diem >= 0 AND tien_dich_vu >= 0
           AND tong_tien >= 0 AND abs(tong_tien-(tien_phong+tien_phu_phi_mua_cao_diem+tien_dich_vu)) <= 0.01),
    FOREIGN KEY (pay_id) REFERENCES pay(id) ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_phong_loaiphong ON phong(loai_phong_id);
CREATE INDEX IF NOT EXISTS idx_muacaodiem_room_dates ON muacaodiem(phong_id, tu_ngay, den_ngay);
CREATE INDEX IF NOT EXISTS idx_booking_room_dates ON booking(phong_id, ngay_nhan, ngay_tra);
CREATE INDEX IF NOT EXISTS idx_booking_customer ON booking(khach_id);
CREATE INDEX IF NOT EXISTS idx_dichvu_room ON dichvu(phong_id);
CREATE INDEX IF NOT EXISTS idx_dichvu_booking ON dichvu(booking_id);
CREATE INDEX IF NOT EXISTS idx_pay_booking ON pay(booking_id);
CREATE INDEX IF NOT EXISTS idx_pay_customer ON pay(khach_id);
CREATE INDEX IF NOT EXISTS idx_pay_payment_date ON pay(ngay_thanh_toan);
CREATE INDEX IF NOT EXISTS idx_pay_refund_date ON pay(ngay_hoan_tien);
-- Chống thu trùng: mỗi Booking chỉ có tối đa 1 Pay đang chờ hoặc đã thành công.
-- Tương đương khóa uq_pay_one_active_per_booking (cột sinh active_booking_id) ở bản MySQL.
CREATE UNIQUE INDEX IF NOT EXISTS uq_pay_one_active_per_booking
    ON pay(booking_id) WHERE status IN ('CHO_THANH_TOAN','THANH_CONG');

-- Cac VIEW tuong thich la VIEW, khong phai bang vat ly.
-- Ung dung cu co the tiep tuc doc cac ten cu trong khi du lieu chi nam trong 8 bang.
CREATE VIEW IF NOT EXISTS phong_muacaodiem AS
SELECT phong_id, id AS muacaodiem_id, he_so_gia AS he_so_phu_thu
FROM muacaodiem;

CREATE VIEW IF NOT EXISTS users AS
SELECT auth_id AS id, username, ho_ten AS full_name, password_hash, role,
       CASE WHEN role='CUSTOMER' THEN id ELSE NULL END AS khach_id,
       is_active, created_at
FROM khach
WHERE username IS NOT NULL;

CREATE TRIGGER IF NOT EXISTS trg_users_insert
INSTEAD OF INSERT ON users
BEGIN
    UPDATE khach
       SET auth_id = COALESCE(NEW.id, (SELECT COALESCE(MAX(auth_id),0)+1 FROM khach)),
           username = NEW.username,
           ho_ten = COALESCE(NEW.full_name, ho_ten),
           password_hash = NEW.password_hash,
           role = COALESCE(NEW.role,'CUSTOMER'),
           is_active = COALESCE(NEW.is_active,1),
           created_at = COALESCE(NEW.created_at,CURRENT_TIMESTAMP)
     WHERE id = NEW.khach_id;
END;

CREATE VIEW IF NOT EXISTS payment_qr AS
SELECT id AS pay_id, payment_code, qr_created_at AS created_at,
       sepay_transaction_id, sepay_reference_code, received_amount,
       received_account_number, received_at
FROM pay
WHERE payment_code IS NOT NULL;

CREATE TRIGGER IF NOT EXISTS trg_payment_qr_insert
INSTEAD OF INSERT ON payment_qr
BEGIN
    UPDATE pay
       SET payment_code = NEW.payment_code,
           qr_created_at = COALESCE(NEW.created_at,CURRENT_TIMESTAMP)
     WHERE id = NEW.pay_id;
END;

CREATE TRIGGER IF NOT EXISTS trg_payment_qr_update
INSTEAD OF UPDATE ON payment_qr
BEGIN
    UPDATE pay
       SET payment_code = NEW.payment_code,
           qr_created_at = NEW.created_at,
           sepay_transaction_id = NEW.sepay_transaction_id,
           sepay_reference_code = NEW.sepay_reference_code,
           received_amount = NEW.received_amount,
           received_account_number = NEW.received_account_number,
           received_at = NEW.received_at
     WHERE id = OLD.pay_id;
END;

CREATE TRIGGER IF NOT EXISTS trg_payment_qr_delete
INSTEAD OF DELETE ON payment_qr
BEGIN
    UPDATE pay SET payment_code=NULL, qr_created_at=NULL,
        sepay_transaction_id=NULL, sepay_reference_code=NULL,
        received_amount=NULL, received_account_number=NULL, received_at=NULL
    WHERE id = OLD.pay_id;
END;
