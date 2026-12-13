from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query

from api.database import get_db


router = APIRouter(
    prefix="/api/reports",
    tags=["Reports"]
)


# =====================================================
# HELPER: GỌI STORED PROCEDURE
# =====================================================

def execute_procedure(db, procedure_name, params):
    cursor = db.cursor(dictionary=True)

    try:
        cursor.callproc(procedure_name, params)

        result_sets = []

        for result_cursor in cursor.stored_results():
            try:
                rows = result_cursor.fetchall()
                result_sets.append(rows)
            finally:
                result_cursor.close()

        return result_sets

    finally:
        cursor.close()


# =====================================================
# 1. LỊCH SỬ BOOKING THEO KHÁCH HÀNG
# =====================================================

@router.get("/booking-history/{khach_id}")
def get_booking_history(
    khach_id: int,
    db=Depends(get_db)
):
    if khach_id <= 0:
        raise HTTPException(
            status_code=400,
            detail="ID khách hàng phải lớn hơn 0"
        )

    try:
        result_sets = execute_procedure(
            db,
            "sp_lich_su_booking",
            [khach_id]
        )

        data = result_sets[0] if result_sets else []

        return {
            "message": "Lấy lịch sử booking thành công",
            "khach_id": khach_id,
            "total": len(data),
            "data": data
        }

    except Exception as e:
        raise HTTPException(
            status_code=400,
            detail=f"Không thể lấy lịch sử booking. Database trả về: {str(e)}"
        )


# =====================================================
# 2. CHI TIẾT BOOKING THEO KHOẢNG THỜI GIAN
# =====================================================

def get_revenue_details(db, tu_ngay, den_ngay):
    """Return one auditable detail row per Pay, with the linked invoice amounts."""
    cursor = db.cursor(dictionary=True)

    try:
        cursor.execute("""
            SELECT
                py.id AS pay_id,
                h.id AS hoa_don_id,
                b.id AS booking_id,
                ph.so_phong,
                kh.ho_ten AS ten_khach_hang,
                b.ngay_dat,
                b.ngay_nhan,
                py.ngay_thanh_toan,
                b.ngay_tra,
                py.method AS phuong_thuc_thanh_toan,
                py.status AS trang_thai_thanh_toan,
                COALESCE(h.tien_phong, py.tien_phong_ap_dung, b.tien_phong_du_kien, 0)
                    AS tien_phong,
                COALESCE(h.tien_phu_phi_mua_cao_diem, py.tien_phu_phi_mua_cao_diem, 0)
                    AS tien_phu_phi_mua_cao_diem,
                COALESCE(
                    h.tien_dich_vu,
                    (SELECT SUM(d.don_gia * d.so_luong)
                     FROM dichvu d WHERE d.booking_id = b.id),
                    0
                ) AS tien_dich_vu,
                COALESCE(h.tong_tien, py.so_tien, 0) AS tong_tien
            FROM pay py
            INNER JOIN booking b ON py.booking_id = b.id
            INNER JOIN phong ph ON b.phong_id = ph.id
            INNER JOIN khach kh ON b.khach_id = kh.id
            LEFT JOIN hoadon h ON py.id = h.pay_id
            WHERE py.ngay_thanh_toan >= %s
              AND py.ngay_thanh_toan < DATE_ADD(%s, INTERVAL 1 DAY)
            ORDER BY py.ngay_thanh_toan DESC, py.id DESC
        """, (tu_ngay, den_ngay))

        return cursor.fetchall()

    finally:
        cursor.close()


# =====================================================
# 3. THỐNG KÊ DOANH THU
# =====================================================

@router.get("/revenue")
def get_revenue_statistics(
    tu_ngay: date = Query(
        ...,
        description="Ngày bắt đầu (YYYY-MM-DD)"
    ),
    den_ngay: date = Query(
        ...,
        description="Ngày kết thúc (YYYY-MM-DD)"
    ),
    db=Depends(get_db)
):
    if den_ngay < tu_ngay:
        raise HTTPException(
            status_code=400,
            detail="Ngày kết thúc phải lớn hơn hoặc bằng ngày bắt đầu"
        )

    try:
        # Lấy số liệu thống kê từ lớp nghiệp vụ SQLite
        result_sets = execute_procedure(
            db,
            "sp_thong_ke_doanh_thu",
            [tu_ngay, den_ngay]
        )

        data = result_sets[0] if result_sets else []

        # Lấy danh sách booking chi tiết
        details = get_revenue_details(
            db,
            tu_ngay,
            den_ngay
        )

        return {
            "message": "Thống kê doanh thu thành công",
            "tu_ngay": tu_ngay,
            "den_ngay": den_ngay,

            # Dữ liệu tổng hợp từ stored procedure
            "total": len(data),
            "data": data,

            # Dữ liệu chi tiết cho GUI
            "total_details": len(details),
            "details": details
        }

    except Exception as e:
        raise HTTPException(
            status_code=400,
            detail=f"Không thể thống kê doanh thu. Database trả về: {str(e)}"
        )