const UI_BUILD = 'customer-booking-total-admin-actions-row-20261226-05';
console.info('[Hotel Management] Frontend build:', UI_BUILD);
const $ = (s, r=document) => r.querySelector(s);
const $$ = (s, r=document) => [...r.querySelectorAll(s)];
const state = {token:localStorage.getItem('hotel_token')||'', user:JSON.parse(localStorage.getItem('hotel_user')||'null'), page:'dashboard', rows:[], cache:{}, currentEdit:null};
const navItems = [
 ['dashboard','Tổng quan','⌂'],['customers','Khách hàng','♙'],['room-types','Loại phòng','▦'],['rooms','Phòng','▣'],['bookings','Booking','▤'],['peak-seasons','Mùa cao điểm','◷'],['services','Dịch vụ','✧'],['payments','Thanh toán','₫'],['invoices','Hóa đơn','▧'],['reports','Báo cáo doanh thu','▥']
];
const cfg = {
 customers:{title:'Quản lý khách hàng',endpoint:'/api/customers/',singular:'khách hàng',id:'id',columns:[['id','Mã'],['ho_ten','Họ tên'],['cccd','CCCD'],['sdt','Số điện thoại']],fields:[['ho_ten','Họ tên','text',true],['cccd','CCCD','text',true],['sdt','Số điện thoại','text',true]]},
 'room-types':{title:'Quản lý loại phòng',endpoint:'/api/room-types/',singular:'loại phòng',id:'id',columns:[['id','Mã'],['ten','Tên loại'],['gia_co_ban','Giá cơ bản'],['suc_chua','Sức chứa']],fields:[['ten','Tên loại phòng','text',true],['gia_co_ban','Giá cơ bản (VNĐ)','number',true],['suc_chua','Sức chứa','number',true]]},
 rooms:{title:'Quản lý phòng',endpoint:'/api/rooms/',singular:'phòng',id:'id',columns:[['id','Mã'],['so_phong','Số phòng'],['ten_loai_phong','Loại phòng'],['trang_thai','Trạng thái']],fields:[['so_phong','Số phòng','text',true],['loai_phong_id','Loại phòng','select:roomtypes',true],['trang_thai','Trạng thái','select:roomstatus',true]]},
 bookings:{title:'Quản lý Booking',endpoint:'/api/bookings/',singular:'booking',id:'id',columns:[['id','Booking'],['so_phong','Phòng'],['ho_ten','Khách hàng'],['ngay_nhan','Ngày nhận'],['ngay_tra','Ngày trả dự kiến'],['ngay_thuc_tra','Ngày trả thực tế'],['trang_thai','Trạng thái'],['tien_phong_du_kien','Tiền phòng'],['tien_phu_phi_mua_cao_diem','Phụ phí'],['tong_tien_dich_vu','Dịch vụ'],['tong_tien_du_kien','Tổng dự kiến']],fields:[['phong_id','Phòng','select:rooms',true],['khach_id','Khách hàng','select:customers',true],['ngay_nhan','Ngày nhận','date',true],['ngay_tra','Ngày trả','date',true]]},
 'peak-seasons':{title:'Quản lý mùa cao điểm',endpoint:'/api/peak-seasons/',singular:'mùa cao điểm',id:'id',columns:[['id','Mã'],['so_phong','Phòng'],['tu_ngay','Từ ngày'],['den_ngay','Đến ngày'],['he_so_gia','Phụ thu']],fields:[['phong_id','Phòng','select:rooms',true],['tu_ngay','Từ ngày','date',true],['den_ngay','Đến ngày','date',true],['he_so_gia','Tỷ lệ phụ thu','select:rates',true]]},
 services:{title:'Quản lý dịch vụ',endpoint:'/api/services/',singular:'dịch vụ',id:'id',columns:[['id','Mã'],['ten','Dịch vụ'],['loai_dichvu','Loại'],['nhom_dich_vu','Nhóm'],['don_gia','Đơn giá'],['don_vi_tinh','Đơn vị'],['so_luong','SL mặc định'],['dang_hoat_dong','Kinh doanh'],['pham_vi','Phạm vi'],['so_phong','Phòng']],fields:[['loai_dichvu','Loại dịch vụ','select:servicetypes',true],['nhom_dich_vu','Nhóm dịch vụ','select:servicegroups',true],['ten','Tên dịch vụ','text',true],['don_gia','Đơn giá (VNĐ)','number',true],['don_vi_tinh','Đơn vị tính','text',true],['so_luong','Số lượng mặc định','number',true],['dang_hoat_dong','Trạng thái danh mục','select:active',true],['phong_id','Phòng (chỉ dùng cho dịch vụ mặc định)','select:rooms',false],['booking_id','Booking (dịch vụ phát sinh)','number',false]]},
 payments:{title:'Quản lý thanh toán',endpoint:'/api/payments/',singular:'thanh toán',id:'id',columns:[['id','Pay'],['booking_id','Booking'],['ngay_thanh_toan','Ngày thanh toán'],['tien_phong_ap_dung','Tiền phòng'],['tien_dich_vu','Tiền dịch vụ'],['tien_phu_phi_mua_cao_diem','Phụ phí mùa cao điểm'],['so_tien','Tổng Pay'],['method','Phương thức'],['status','Trạng thái']],fields:[['ngay_thanh_toan','Ngày thanh toán','datetime-local',false],['method','Phương thức','select:methods',false],['status','Trạng thái','select:paystatus',true]]},
 invoices:{title:'Quản lý hóa đơn',endpoint:'/api/invoices/',singular:'hóa đơn',id:'id',columns:[['id','Invoice'],['pay_id','Pay'],['booking_id','Booking'],['ho_ten','Khách hàng'],['so_phong','Phòng'],['tien_phong','Tiền phòng'],['tien_dich_vu','Dịch vụ'],['tien_phu_phi_mua_cao_diem','Phụ phí'],['tong_tien','Tổng tiền'],['ngay_lap','Ngày lập']],fields:[]}
};
const opts={servicetypes:[['TUY_CHON','Dịch vụ bổ sung tính phí'],['MAC_DINH','Dịch vụ mặc định miễn phí']],servicegroups:[['AN_SANG','Ăn sáng'],['GIUONG_PHU','Giường phụ'],['GIAT_UI','Giặt ủi'],['MINIBAR','Minibar'],['DUA_DON','Đưa đón'],['TRANG_TRI','Trang trí'],['DO_DUNG','Đồ dùng phòng'],['KHAC','Khác']],active:[['1','Đang kinh doanh'],['0','Ngừng cung cấp']],roomstatus:[['SAN_SANG','Sẵn sàng'],['BAO_TRI','Bảo trì']],rates:[['0.10','10%'],['0.20','20%'],['0.25','25%'],['0.30','30%'],['0.35','35%'],['0.40','40%'],['0.50','50%'],['0.60','60%']],methods:[['CHUA_CHON','Chưa chọn phương thức'],['TIEN_MAT','Tiền mặt'],['CHUYEN_KHOAN','Chuyển khoản'],['THE','Thẻ']],paystatus:[['CHO_THANH_TOAN','Chờ thanh toán'],['THANH_CONG','Thành công'],['THAT_BAI','Thất bại'],['HOAN_TIEN','Hoàn tiền']]};
async function api(path, options={}){const headers={'Content-Type':'application/json',...(options.headers||{})};if(state.token)headers.Authorization=`Bearer ${state.token}`;const method=String(options.method||'GET').toUpperCase();const res=await fetch(path,{...options,headers,cache:method==='GET'?'no-store':options.cache});const type=res.headers.get('content-type')||'';let body=type.includes('json')?await res.json():await res.text();if(!res.ok){const msg=body?.detail||body?.message||`Lỗi HTTP ${res.status}`;throw new Error(typeof msg==='string'?msg:JSON.stringify(msg));}return body;}
function toast(msg,type='success'){const el=document.createElement('div');el.className=`toast ${type}`;el.textContent=msg;$('#toast-root').append(el);setTimeout(()=>el.remove(),4300)}
function money(v){if(v===null||v===undefined||v==='')return '—';return new Intl.NumberFormat('vi-VN',{style:'currency',currency:'VND',maximumFractionDigits:0}).format(Number(v));}
function dateText(v){if(!v)return '—';return String(v).replace('T',' ').replace('Z','').slice(0,16)}
function esc(v){return String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));}
const statusLabel = {SAN_SANG:'Sẵn sàng',DANG_SU_DUNG:'Đang sử dụng',BAO_TRI:'Bảo trì',CHO_XAC_NHAN:'Chờ xác nhận',DA_XAC_NHAN:'Đã xác nhận',DANG_O:'Đang lưu trú',HOAN_THANH:'Hoàn thành',DA_HUY:'Đã hủy',CHO_THANH_TOAN:'Chờ thanh toán',THANH_CONG:'Thành công',THAT_BAI:'Thất bại',HOAN_TIEN:'Hoàn tiền'};
function badge(v){const s=String(v??'');let c='';if(['THANH_CONG','DA_XAC_NHAN','HOAN_THANH','SAN_SANG'].includes(s))c='green';else if(['CHO_THANH_TOAN','CHO_XAC_NHAN','DANG_O','DANG_SU_DUNG'].includes(s))c='orange';else if(['DA_HUY','THAT_BAI','BAO_TRI'].includes(s))c='red';else c='blue';return `<span class="badge ${c}">${esc(statusLabel[s]||s.replaceAll('_',' '))}</span>`;}
function authScreen(mode='login'){const reg=mode==='register';$('#app').innerHTML=`<div class="auth-wrap"><section class="auth-visual"><div class="brand"><span class="brand-mark">⌂</span><div>HOTEL<br><small>MANAGEMENT SYSTEM</small></div></div><div class="hero-copy"><div class="eyebrow">Hospitality, thoughtfully managed</div><h1>Không gian nghỉ dưỡng, trải nghiệm trọn vẹn.</h1><p>Nền tảng quản lý khách sạn tích hợp đặt phòng, dịch vụ, thanh toán và báo cáo trên một hệ thống thống nhất.</p></div><div class="hero-foot">HOTEL MANAGEMENT SYSTEM · Database Project</div></section><section class="auth-panel"><form id="auth-form" class="auth-card"><div class="eyebrow">WELCOME ${reg?'NEW MEMBER':'BACK'}</div><h2>${reg?'Tạo tài khoản':'Đăng nhập'}</h2><p class="sub">${reg?'Đăng ký tài khoản khách hàng để đặt phòng trực tuyến.':'Đăng nhập để tiếp tục sử dụng hệ thống.'}</p>${reg?`<div class="field"><label>Họ và tên</label><input name="full_name" required minlength="2"></div><div class="field"><label>CCCD</label><input name="cccd" required minlength="9"></div><div class="field"><label>Số điện thoại</label><input name="sdt" required minlength="9"></div>`:''}<div class="field"><label>Tên đăng nhập</label><input name="username" autocomplete="username" required minlength="${reg?3:1}"></div><div class="field"><label>Mật khẩu</label><input name="password" type="password" autocomplete="${reg?'new-password':'current-password'}" required minlength="${reg?6:1}"></div><button class="btn btn-primary" type="submit">${reg?'Đăng ký tài khoản':'Đăng nhập'} <span>→</span></button><div class="auth-switch">${reg?'Đã có tài khoản?':'Chưa có tài khoản?'} <button class="link-btn" type="button" id="auth-switch">${reg?'Đăng nhập':'Đăng ký khách hàng'}</button></div></form></section></div>`;$('#auth-switch').onclick=()=>authScreen(reg?'login':'register');$('#auth-form').onsubmit=async e=>{e.preventDefault();const d=Object.fromEntries(new FormData(e.currentTarget));try{const r=await api(reg?'/api/auth/register':'/api/auth/login',{method:'POST',body:JSON.stringify(d)});if(reg){toast('Đăng ký thành công. Hãy đăng nhập.');authScreen('login');return;}state.token=r.access_token;state.user=r.user;localStorage.setItem('hotel_token',state.token);localStorage.setItem('hotel_user',JSON.stringify(state.user));renderShell();}catch(err){toast(err.message,'error');}};}
function renderShell(){
 if(!state.token||!state.user){authScreen();return;}
 const admin=state.user.role==='ADMIN';
 if(!admin&&!['customer-home','my-bookings','my-invoices'].includes(state.page))state.page='customer-home';
 if(admin&&['customer-home','my-bookings','my-invoices'].includes(state.page))state.page='dashboard';
 const adminGroups=[
  {label:'TỔNG QUAN',items:[navItems[0]]},
  {label:'VẬN HÀNH',items:[navItems[1],navItems[2],navItems[3],navItems[4]]},
  {label:'DANH MỤC',items:[navItems[5],navItems[6]]},
  {label:'TÀI CHÍNH',items:[navItems[7],navItems[8],navItems[9]]}
 ];
 const customerGroups=[{label:'KHÔNG GIAN CỦA BẠN',items:[['customer-home','Tổng quan & đặt phòng','⌂'],['my-bookings','Booking của tôi','▤'],['my-invoices','Hóa đơn của tôi','▧']]}];
 const groups=admin?adminGroups:customerGroups;
 const displayName=state.user.full_name||state.user.username||'Người dùng';
 const todayLabel=new Intl.DateTimeFormat('vi-VN',{weekday:'long',day:'2-digit',month:'long',year:'numeric'}).format(new Date());
 $('#app').innerHTML=`<div class="layout">
  <aside class="sidebar" id="sidebar">
   <div class="side-brand"><span class="brand-mark">⌂</span><div><strong>HOTEL</strong><small>MANAGEMENT SYSTEM</small></div></div>
   <div class="side-workspace"><span class="workspace-dot"></span><div><b>${admin?'Khu vực quản trị':'Cổng khách hàng'}</b><small>${admin?'Quản lý vận hành':'Đặt phòng & theo dõi lưu trú'}</small></div></div>
   ${groups.map(group=>`<div class="nav-group"><div class="nav-label">${group.label}</div><nav class="nav">${group.items.map(([k,t,i])=>`<button data-page="${k}" class="${state.page===k?'active':''}"><span class="nav-icon">${i}</span><span>${t}</span>${state.page===k?'<span class="nav-current">●</span>':''}</button>`).join('')}</nav></div>`).join('')}
   <div class="side-bottom"><span class="side-bottom-mark">●</span><div><b>HOTEL MANAGEMENT</b><small>REST API · HTML5 Interface</small></div></div>
  </aside>
  <button class="sidebar-backdrop" id="sidebar-backdrop" aria-label="Đóng menu"></button>
  <section class="main">
   <header class="topbar">
    <div class="topbar-left"><button class="btn btn-secondary menu-toggle" id="menu-toggle" aria-label="Mở menu">☰</button><div><div class="top-title">${admin?'Hotel Management':'Customer Portal'}</div><div class="top-date">${todayLabel}</div></div></div>
    <div class="top-right"><div class="user-chip"><div class="avatar">${esc(displayName.trim().charAt(0).toUpperCase())}</div><span class="user-meta"><b class="name">${esc(displayName)}</b><small>${admin?'Quản trị viên':'Tài khoản khách hàng'}</small></span><span class="badge ${admin?'blue':'green'}">${admin?'ADMIN':'CUSTOMER'}</span></div><button class="btn btn-outline btn-sm logout-btn" id="logout"><span>↗</span> Đăng xuất</button></div>
   </header>
   <div class="content" id="content"><div class="loading-line">Đang tải dữ liệu…</div></div>
  </section>
 </div>`;
 $$('[data-page]').forEach(b=>b.onclick=()=>go(b.dataset.page));
 $('#logout').onclick=logout;
 const closeMenu=()=>$('#sidebar')?.classList.remove('open');
 $('#menu-toggle')?.addEventListener('click',()=>$('#sidebar').classList.toggle('open'));
 $('#sidebar-backdrop')?.addEventListener('click',closeMenu);
 go(state.page||(admin?'dashboard':'customer-home'));
}
function logout(){state.token='';state.user=null;localStorage.removeItem('hotel_token');localStorage.removeItem('hotel_user');state.page='dashboard';authScreen();}
function go(p){state.page=p;$$('[data-page]').forEach(b=>b.classList.toggle('active',b.dataset.page===p));$('#sidebar')?.classList.remove('open');if(p==='dashboard')dashboard();else if(cfg[p])listPage(p);else if(p==='reports')reportsPage();else if(p==='customer-home')customerHome();else if(p==='my-bookings')myBookings();else if(p==='my-invoices')myInvoices();}
async function dashboard(){
 const c=$('#content');
 c.innerHTML=`<section class="admin-hero"><div><div class="eyebrow">HOTEL OPERATIONS · OVERVIEW</div><h1>Chào mừng trở lại, ${esc(state.user.full_name||'Quản trị viên')}!</h1><p>Theo dõi hoạt động phòng, Booking và giao dịch trên cùng một màn hình.</p></div><div class="admin-hero-actions"><span class="live-indicator"><i></i> Dữ liệu từ API</span><button class="btn btn-light" id="dashboard-refresh">↻ Làm mới dữ liệu</button></div></section>
 <div class="dashboard-section-head"><div><span class="eyebrow">TỔNG QUAN HỆ THỐNG</span><h2>Chỉ số vận hành</h2></div><span class="dashboard-caption">Số liệu lấy từ dữ liệu hiện có</span></div>
 <div class="stats-grid admin-stats-grid" id="admin-stats">${Array.from({length:6},()=>'<div class="stat-card"><div class="loading-line">Đang tải…</div></div>').join('')}</div>
 <div class="quick-actions-panel"><div><span class="eyebrow">THAO TÁC NHANH</span><h3>Truy cập chức năng</h3></div><div class="quick-actions"><button class="quick-action" data-dashboard-go="bookings"><span>▤</span><b>Quản lý Booking</b><small>Xem và xử lý đặt phòng</small></button><button class="quick-action" data-dashboard-go="rooms"><span>▣</span><b>Quản lý phòng</b><small>Cập nhật trạng thái phòng</small></button><button class="quick-action" data-dashboard-go="customers"><span>♙</span><b>Khách hàng</b><small>Tra cứu hồ sơ khách</small></button><button class="quick-action" data-dashboard-go="reports"><span>▥</span><b>Báo cáo doanh thu</b><small>Đối chiếu giao dịch</small></button></div></div>
 <div class="grid dashboard-main-grid">
  <section class="panel dashboard-panel"><div class="panel-head"><div><span class="eyebrow">BOOKING</span><h3 class="panel-title">Trạng thái đặt phòng</h3></div><button class="btn btn-outline btn-sm" data-dashboard-go="bookings">Xem Booking</button></div><div id="booking-state" class="status-breakdown loading-line">Đang tải…</div></section>
  <section class="panel dashboard-panel"><div class="panel-head"><div><span class="eyebrow">ROOM STATUS</span><h3 class="panel-title">Tình trạng phòng</h3></div><button class="btn btn-outline btn-sm" data-dashboard-go="rooms">Quản lý phòng</button></div><div id="room-state" class="room-status-list loading-line">Đang tải…</div><div id="room-summary-note" class="dashboard-footnote"></div></section>
 </div>
 <div class="grid dashboard-bottom-grid">
  <section class="panel dashboard-panel"><div class="panel-head"><div><span class="eyebrow">RECENT ACTIVITY</span><h3 class="panel-title">Booking mới nhất</h3></div><button class="btn btn-outline btn-sm" data-dashboard-go="bookings">Tất cả</button></div><div id="recent-bookings" class="loading-line">Đang tải…</div></section>
  <section class="panel dashboard-panel"><div class="panel-head"><div><span class="eyebrow">PAYMENTS</span><h3 class="panel-title">Giao dịch gần đây</h3></div><button class="btn btn-outline btn-sm" data-dashboard-go="payments">Tất cả giao dịch</button></div><div id="recent-payments" class="loading-line">Đang tải…</div><div class="payment-state-footnote"><span>Thành công / Hoàn tiền / Chờ xử lý được thống kê riêng.</span></div></section>
 </div>`;
 $('#dashboard-refresh').onclick=()=>dashboard();
 $$('[data-dashboard-go]').forEach(b=>b.onclick=()=>go(b.dataset.dashboardGo));
 try{
  const [bookings,rooms,customers,paymentResult,invoiceResult]=await Promise.all([api('/api/bookings/'),api('/api/rooms/'),api('/api/customers/'),api('/api/payments/'),api('/api/invoices/')]);
  const payments=paymentResult.payments||[];
  const invoices=invoiceResult.invoices||[];
  const bookingCount=(status)=>bookings.filter(x=>x.trang_thai===status).length;
  const roomCount=(status)=>rooms.filter(x=>x.trang_thai===status).length;
  const paymentCount=(status)=>payments.filter(x=>x.status===status).length;
  const activeBookings=bookings.filter(x=>!['DA_HUY','HOAN_THANH'].includes(x.trang_thai)).length;
  const successPayments=paymentCount('THANH_CONG');
  const refundPayments=paymentCount('HOAN_TIEN');
  const pendingPayments=paymentCount('CHO_THANH_TOAN');
  const cards=[
   ['Phòng sẵn sàng',`${roomCount('SAN_SANG')}/${rooms.length}`,'▣','Phòng có trạng thái Sẵn sàng','blue'],
   ['Booking đang xử lý',activeBookings,'▤','Không bao gồm đã hủy / hoàn thành','purple'],
   ['Tổng khách hàng',customers.length,'♙','Hồ sơ khách hàng','teal'],
   ['Chờ thanh toán',pendingPayments,'◷','Giao dịch cần theo dõi','orange'],
   ['Thanh toán thành công',successPayments,'₫','Số giao dịch ghi nhận thành công','green'],
   ['Giao dịch hoàn tiền',refundPayments,'↶','Theo trạng thái Pay hiện tại','rose']
  ];
  $('#admin-stats').innerHTML=cards.map(([label,value,icon,note,tone])=>`<article class="stat-card stat-${tone}"><div class="stat-top"><span class="stat-label">${label}</span><span class="stat-icon">${icon}</span></div><div class="stat-value">${value}</div><div class="stat-note">${note}</div></article>`).join('');
  const bookingStates=[['CHO_XAC_NHAN','Chờ xác nhận'],['DA_XAC_NHAN','Đã xác nhận'],['DANG_O','Đang lưu trú'],['HOAN_THANH','Hoàn thành'],['DA_HUY','Đã hủy']];
  const maxBooking=Math.max(1,...bookingStates.map(([key])=>bookingCount(key)),...bookings.map(x=>bookingCount(x.trang_thai)));
  const extras=[...new Set(bookings.map(x=>x.trang_thai).filter(x=>!bookingStates.some(y=>y[0]===x)))].map(x=>[x,statusLabel[x]||x]);
  $('#booking-state').innerHTML=[...bookingStates,...extras].map(([key,label])=>{const n=bookingCount(key),pct=Math.round(n/maxBooking*100);return `<div class="status-row"><div class="status-row-head"><span>${badge(key)}<small>${label}</small></span><b>${n}</b></div><div class="status-track"><i class="status-fill fill-${key.toLowerCase()}" style="width:${pct}%"></i></div></div>`;}).join('')+`<div class="status-total"><span>Tổng Booking</span><b>${bookings.length}</b></div>`;
  const roomStates=[['SAN_SANG','Phòng sẵn sàng'],['DANG_SU_DUNG','Đang sử dụng'],['BAO_TRI','Bảo trì']];
  const extraRooms=[...new Set(rooms.map(x=>x.trang_thai).filter(x=>!roomStates.some(y=>y[0]===x)))].map(x=>[x,statusLabel[x]||x]);
  $('#room-state').innerHTML=[...roomStates,...extraRooms].map(([key,label])=>{const n=roomCount(key),pct=rooms.length?Math.round(n/rooms.length*100):0;return `<div class="room-state-row"><div class="room-state-label">${badge(key)}<b>${label}</b></div><div class="room-state-count">${n}<small>${pct}%</small></div></div>`;}).join('');
  $('#room-summary-note').textContent=`${rooms.length} phòng đang được quản lý · ${invoices.length} hóa đơn đã phát hành.`;
  $('#recent-bookings').innerHTML=miniTable(bookings.slice(0,6),[['id','Booking'],['so_phong','Phòng'],['ho_ten','Khách hàng'],['ngay_nhan','Ngày nhận'],['trang_thai','Trạng thái']]);
  $('#recent-payments').innerHTML=miniTable(payments.slice(0,6),[['id','Pay'],['booking_id','Booking'],['so_tien','Số tiền'],['method','Phương thức'],['status','Trạng thái']]);
  $$('[data-dashboard-go]').forEach(b=>b.onclick=()=>go(b.dataset.dashboardGo));
 }catch(e){c.insertAdjacentHTML('beforeend',`<div class="dashboard-error"><b>Không tải được toàn bộ dữ liệu tổng quan.</b><span>${esc(e.message)}</span><button class="btn btn-outline btn-sm" id="dashboard-retry">Thử lại</button></div>`);$('#dashboard-retry')?.addEventListener('click',()=>dashboard());}
}
function miniTable(rows,cols){if(!rows.length)return '<div class="empty">Chưa có dữ liệu</div>';return `<div class="table-scroll"><table><thead><tr>${cols.map(c=>`<th>${c[1]}</th>`).join('')}</tr></thead><tbody>${rows.map(r=>`<tr>${cols.map(([k])=>`<td>${k==='trang_thai'||k==='status'?badge(r[k]):k==='method'?esc(({TIEN_MAT:'Tiền mặt',CHUYEN_KHOAN:'Chuyển khoản',THE:'Thẻ'})[r[k]]||r[k]):valFmt(k,r[k])}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;}

function valFmt(key,v){if(key.includes('tien')||key==='don_gia'||key==='gia_co_ban'||key==='so_tien')return money(v);if(key.includes('ngay'))return dateText(v);if(key==='method')return esc(({CHUA_CHON:'Chưa chọn',TIEN_MAT:'Tiền mặt',CHUYEN_KHOAN:'Chuyển khoản',THE:'Thẻ'})[v]||v);if(key==='trang_thai'||key==='status')return badge(v);if(key==='he_so_gia')return `${Math.round(Number(v)*100)}%`;if(key==='loai_dichvu')return v==='MAC_DINH'?'Mặc định miễn phí':v==='TUY_CHON'?'Bổ sung tính phí':esc(v);if(key==='pham_vi')return v==='DANH_MUC_CHUNG'?'Danh mục dùng chung':v==='PHONG'?'Theo phòng':esc(v);if(key==='nhom_dich_vu'){const m={AN_SANG:'Ăn sáng',GIUONG_PHU:'Giường phụ',GIAT_UI:'Giặt ủi',MINIBAR:'Minibar',DUA_DON:'Đưa đón sân bay',TRANG_TRI:'Trang trí',DO_DUNG:'Đồ dùng phòng',KHAC:'Khác'};return esc(m[v]||v);}if(key==='dang_hoat_dong')return Number(v)?'<span class="badge green">Đang kinh doanh</span>':'<span class="badge red">Ngừng cung cấp</span>';return esc(v);}
async function listPage(key){const conf=cfg[key],c=$('#content');c.innerHTML=`<div class="page-heading"><div><div class="eyebrow">MANAGEMENT</div><h1>${conf.title}</h1><p>${key==='peak-seasons'?'Thiết lập khoảng ngày cao điểm cho tất cả phòng; mỗi phòng giữ mức phụ thu riêng và khách sẽ thấy giá trước khi đặt.':'Theo dõi, tìm kiếm và quản lý dữ liệu trên hệ thống.'}</p></div><div class="heading-actions">${key==='invoices'?'<button class="btn btn-primary" id="new-invoice">＋ Lập hóa đơn</button>':key==='payments'?'<button class="btn btn-primary" id="new-invoice">＋ Tạo Pay / hóa đơn</button>':key==='services'?'<button class="btn btn-primary" id="new-service">＋ Thêm dịch vụ</button>':key==='peak-seasons'?'<button class="btn btn-primary" id="create">＋ Tạo mùa cho tất cả phòng</button>':key==='bookings'?'<button class="btn btn-primary" id="front-desk-booking">＋ Đặt phòng tại quầy</button>':`<button class="btn btn-primary" id="create">＋ Thêm ${conf.singular}</button>`}</div></div><div class="table-panel"><div class="toolbar" style="padding:15px 16px 0"><div class="search-wrap"><input class="search-input" id="search" placeholder="Tìm trong danh sách…"></div><button class="btn btn-outline btn-sm" id="refresh">↻ Làm mới</button></div><div id="table-area" class="loading-line">Đang tải danh sách…</div><div class="table-foot" id="table-count"></div></div>`;$('#refresh').onclick=()=>listPage(key);$('#search').oninput=()=>renderTable(key);if(key==='invoices')$('#new-invoice').onclick=()=>invoiceCreate();else if(key==='payments'){$('#new-invoice').onclick=()=>invoiceCreate();}else if(key==='services')$('#new-service').onclick=()=>openForm(key);else if(key==='peak-seasons')$('#create').onclick=()=>openPeakSeasonBulkForm();else if(key==='bookings')$('#front-desk-booking').onclick=()=>frontDeskBookingCreate();else $('#create').onclick=()=>openForm(key);try{let data=await api(conf.endpoint);if(key==='payments')data=data.payments||[];if(key==='invoices')data=data.invoices||[];state.cache[key]=data;state.rows=data;renderTable(key);}catch(e){$('#table-area').innerHTML=`<div class="empty">Không tải được dữ liệu: ${esc(e.message)}</div>`;}}
function renderBookingTableRows(rows, columns){
 return rows.map(r=>{
  const id=esc(r.id??r.booking_id);
  const cells=columns.map(([key])=>`<td>${valFmt(key,r[key])}</td>`).join('');
  const actions=bookingActions(r);
  return `<tr class="booking-data-row" data-booking-row="${id}">${cells}</tr>
  <tr class="booking-actions-row" data-booking-actions-row="${id}">
   <td colspan="${columns.length}">
    <div class="booking-action-strip">
     <span class="booking-action-caption">Thao tác <strong>#${id}</strong></span>
     <div class="actions actions-booking">${actions}</div>
    </div>
   </td>
  </tr>`;
 }).join('');
}
function renderTable(key){
 const conf=cfg[key],area=$('#table-area');
 if(!area)return;
 const q=($('#search')?.value||'').toLowerCase();
 const rows=(state.cache[key]||[]).filter(r=>!q||Object.values(r).some(v=>String(v??'').toLowerCase().includes(q)));
 if(!rows.length){area.innerHTML='<div class="empty">Không có dữ liệu phù hợp.</div>';$('#table-count').textContent='0 bản ghi';return;}
 const columns=conf.columns;
 const isBookings=key==='bookings';
 const headers=columns.map(x=>`<th>${x[1]}</th>`).join('')+(isBookings?'':'<th>Thao tác</th>');
 const body=isBookings
  ? renderBookingTableRows(rows,columns)
  : rows.map(r=>`<tr>${columns.map(([k])=>`<td>${valFmt(k,r[k])}</td>`).join('')}<td><div class="actions">${key==='payments'?paymentActions(r):key==='invoices'?'<button class="btn btn-outline btn-sm" data-view="'+r.id+'">Chi tiết</button>':key==='room-types'?`<button class="btn btn-success btn-sm" data-room-type-services="${r.id}">Dịch vụ mặc định</button><button class="btn btn-outline btn-sm" data-edit="${r[conf.id]}">Sửa</button><button class="btn btn-danger btn-sm" data-delete="${r[conf.id]}">Xóa</button>`:`<button class="btn btn-outline btn-sm" data-edit="${r[conf.id]}">Sửa</button><button class="btn btn-danger btn-sm" data-delete="${r[conf.id]}">Xóa</button>`}</div></td></tr>`).join('');
 area.innerHTML=`<div class="table-scroll ${isBookings?'booking-table-scroll':''}"><table class="${isBookings?'booking-table':''}"><thead><tr>${headers}</tr></thead><tbody>${body}</tbody></table></div>`;
 $('#table-count').textContent=`Hiển thị ${rows.length} / ${(state.cache[key]||[]).length} bản ghi`;
 $$('[data-edit]',area).forEach(b=>b.onclick=()=>openForm(key,rows.find(x=>String(x[conf.id])===b.dataset.edit)));
 $$('[data-delete]',area).forEach(b=>b.onclick=()=>removeRecord(key,b.dataset.delete));
 $$('[data-action]',area).forEach(b=>b.onclick=()=>bookingAction(b.dataset.action,b.dataset.id));
 $$('[data-status]',area).forEach(b=>b.onclick=()=>editPaymentStatus(rows.find(x=>String(x.id)===b.dataset.id)));
 $$('[data-view]',area).forEach(b=>b.onclick=()=>viewInvoice(b.dataset.view));
 $$('[data-booking-view]',area).forEach(b=>b.onclick=()=>viewBooking(b.dataset.bookingView));
 $$('[data-booking-edit]',area).forEach(b=>b.onclick=()=>openForm('bookings',rows.find(x=>String(x.id)===b.dataset.bookingEdit)));
 $$('[data-booking-services-edit]',area).forEach(b=>b.onclick=()=>editAdminBookingServices(Number(b.dataset.bookingServicesEdit)));
 $$('[data-payment-delete]',area).forEach(b=>b.onclick=()=>deletePayment(b.dataset.paymentDelete));
 $$('[data-room-type-services]',area).forEach(b=>b.onclick=()=>openRoomTypeServices(b.dataset.roomTypeServices));
}
function normalizeBookingStatus(value){
 const raw=String(value??'').trim().toUpperCase();
 const unaccented=raw.normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[Đđ]/g,'D');
 const key=unaccented.replace(/[\s-]+/g,'_');
 const compact=key.replaceAll('_','');
 const aliases={
  'CHO_XAC_NHAN':'CHO_XAC_NHAN','CHOXACNHAN':'CHO_XAC_NHAN','PENDING_CONFIRMATION':'CHO_XAC_NHAN',
  'DA_XAC_NHAN':'DA_XAC_NHAN','DAXACNHAN':'DA_XAC_NHAN','CONFIRMED':'DA_XAC_NHAN',
  'DANG_O':'DANG_O','DANGO':'DANG_O','DANG_LUU_TRU':'DANG_O','DANGLUUTRU':'DANG_O','DANG_SU_DUNG':'DANG_O',
  'HOAN_THANH':'HOAN_THANH','HOANTHANH':'HOAN_THANH','COMPLETED':'HOAN_THANH',
  'DA_HUY':'DA_HUY','DAHUY':'DA_HUY','CANCELLED':'DA_HUY'
 };
 return aliases[key]||aliases[compact]||key;
}
function bookingActions(r){
 // Accept the canonical API field and compatible aliases so a status label
 // cannot suppress its corresponding Admin action.
 const status=normalizeBookingStatus(r.trang_thai??r.booking_trang_thai??r.booking_status??r.status);
 const id=esc(r.id??r.booking_id);
 const a=[`<button class="btn btn-outline btn-sm" data-booking-view="${id}">Chi tiết</button>`];
 const activePay=Number(r.so_pay_dang_hoat_dong||0)>0;
 const lastPayment=String(r.trang_thai_thanh_toan||'').trim().toUpperCase();
 if(status==='CHO_XAC_NHAN'){
  // Put the state transition first so it remains visible at narrow table widths.
  a.push(`<button class="btn btn-success btn-sm" data-action="confirm" data-id="${id}" title="Xác nhận Booking và chuyển sang ĐÃ XÁC NHẬN">Xác nhận</button>`);
  a.push(`<button class="btn btn-outline btn-sm" data-booking-edit="${id}">Sửa</button>`);
  a.push(`<button class="btn btn-outline btn-sm" data-booking-services-edit="${id}">Dịch vụ</button>`);
  a.push(`<button class="btn btn-danger btn-sm" data-action="cancel" data-id="${id}">Hủy</button>`);
 }else if(status==='DA_XAC_NHAN'){
  a.push(`<button class="btn btn-primary btn-sm" data-action="check-in" data-id="${id}" title="Nhận phòng và chuyển Booking sang ĐANG Ở">Nhận phòng</button>`);
  a.push(`<button class="btn btn-outline btn-sm" data-booking-edit="${id}">Sửa</button>`);
  a.push(`<button class="btn btn-outline btn-sm" data-booking-services-edit="${id}">Dịch vụ</button>`);
  if(!activePay && lastPayment!=='HOAN_TIEN') a.push(`<button class="btn btn-outline btn-sm" data-action="create-payment" data-id="${id}">Lập thanh toán</button>`);
  a.push(`<button class="btn btn-danger btn-sm" data-action="cancel" data-id="${id}">Hủy</button>`);
 }else if(status==='DANG_O'){
  a.push(`<button class="btn btn-primary btn-sm" data-action="check-out" data-id="${id}" title="Trả phòng và hoàn tất lưu trú">Trả phòng</button>`);
  a.push(`<button class="btn btn-outline btn-sm" data-booking-services-edit="${id}">Dịch vụ</button>`);
  if(!activePay && lastPayment!=='HOAN_TIEN') a.push(`<button class="btn btn-outline btn-sm" data-action="create-payment" data-id="${id}">Lập thanh toán</button>`);
 }else if(status==='HOAN_THANH'){
  if(!activePay && lastPayment!=='HOAN_TIEN') a.push(`<button class="btn btn-outline btn-sm" data-action="create-payment" data-id="${id}">Lập thanh toán</button>`);
 }
 return a.join('');
}
function paymentActions(r){return `<button class="btn btn-outline btn-sm" data-status="1" data-id="${r.id}">Sửa</button><button class="btn btn-danger btn-sm" data-payment-delete="${r.id}">Xóa</button>`;}
async function bookingAction(action,id){if(action==='cancel'&&!confirm('Bạn chắc chắn muốn hủy Booking này?'))return;try{if(action==='create-payment'){const result=await api(`/api/bookings/${id}/create-payment`,{method:'POST',body:'{}'});toast(result.already_exists?`Booking đã có Pay #${result.pay_id}.`:`Đã lập Pay #${result.pay_id} và Hóa đơn #${result.invoice_id}; giao dịch đang chờ chọn phương thức/thanh toán.`);listPage('payments');return;}const names={confirm:'confirm','check-in':'check-in','check-out':'check-out',cancel:null};const result=await api(`/api/bookings/${id}/${action==='cancel'?'':names[action]}`.replace(/\/$/,''),{method:action==='cancel'?'DELETE':'POST',body:action==='cancel'?undefined:'{}'});if(action==='check-out'&&result.pay_id)toast(`Đã trả phòng. Tạo Pay #${result.pay_id} và Hóa đơn #${result.invoice_id}; trạng thái chờ thanh toán.`);else toast('Đã cập nhật Booking.');listPage('bookings');}catch(e){toast(e.message,'error');}}
async function editPaymentStatus(r){
 const d=(r.ngay_thanh_toan||'').toString().replace(' ','T').slice(0,16);
 const canChoose=r.method==='CHUA_CHON'&&r.status==='CHO_THANH_TOAN';
 const methodLabel=({TIEN_MAT:'Tiền mặt',CHUYEN_KHOAN:'Chuyển khoản VietQR',THE:'Thẻ',CHUA_CHON:'Chưa chọn'})[r.method]||r.method;
 const methodControl=canChoose
  ?`<select name="method" required>${opts.methods.filter(([v])=>v!=='CHUA_CHON').map(([v,l])=>`<option value="${v}">${l}</option>`).join('')}</select><small>Khách chưa chọn phương thức. Chọn phương thức thực nhận trước khi xác nhận thanh toán.</small>`
  :`<input type="text" value="${esc(methodLabel)}" readonly><small>Phương thức này đã được chọn từ Customer Portal hoặc tại quầy. Admin chỉ cần đối soát và cập nhật trạng thái; không cần chọn lại.</small>`;
 openModal(`Cập nhật Pay #${r.id}`,`<form id="entity-form"><div class="form-grid"><div class="field"><label>Ngày ghi nhận thanh toán</label><input type="datetime-local" name="ngay_thanh_toan" value="${esc(d)}" disabled></div><div class="field"><label>Phương thức thanh toán</label>${methodControl}</div><div class="field full"><label>Trạng thái</label><select name="status">${opts.paystatus.map(([v,l])=>`<option value="${v}" ${v===r.status?'selected':''}>${l}</option>`).join('')}</select><small>Số tiền: ${money(r.so_tien)}. Chỉ chọn “Thành công” sau khi đã thực nhận tiền / đối soát chuyển khoản. Tổng tiền được kiểm tra bởi API/Database.</small></div></div><div class="form-actions"><button class="btn btn-secondary" type="button" data-close>Đóng</button><button class="btn btn-primary">Lưu thay đổi</button></div></form>`);
 $('#entity-form').onsubmit=async e=>{
  e.preventDefault();
  const f=Object.fromEntries(new FormData(e.currentTarget));
  const payload={status:f.status};
  if(canChoose) payload.method=f.method;
  try{await api(`/api/payments/${r.id}`,{method:'PUT',body:JSON.stringify(payload)});closeModal();toast('Đã cập nhật thanh toán.');listPage('payments');}
  catch(x){toast(x.message,'error');}
 };
}
async function deletePayment(id){if(!confirm(`Xóa giao dịch Pay #${id}? Database sẽ từ chối nếu giao dịch đã gắn hóa đơn/thanh toán hoàn tất.`))return;try{await api(`/api/payments/${id}`,{method:'DELETE'});toast('Đã xóa giao dịch.');listPage('payments');}catch(e){toast(e.message,'error');}}
async function viewBooking(id){try{const r=await api(`/api/bookings/${id}`);const detail=r.dich_vu||[];openModal(`Chi tiết Booking #${id}`,`<div class="invoice-summary">${[['Phòng',r.so_phong],['Khách hàng',r.ho_ten],['Nhận phòng',dateText(r.ngay_nhan)],['Trả phòng dự kiến',dateText(r.ngay_tra)],['Trả phòng thực tế',dateText(r.ngay_thuc_tra)],['Trạng thái',r.trang_thai],['Tiền phòng',money(r.tien_phong_du_kien)],['Phụ phí mùa cao điểm',money(r.tien_phu_phi_mua_cao_diem)]].map(([k,v])=>`<div class="summary-row"><span>${k}</span><b>${esc(v)}</b></div>`).join('')}</div><h4 style="font:700 13px Manrope;margin:18px 0 8px">Dịch vụ đã chọn</h4>${miniTable(detail,[['dichvu_id','Mã'],['ten','Dịch vụ'],['don_gia','Đơn giá'],['so_luong','Số lượng'],['thanh_tien','Thành tiền']])}`);}catch(e){toast(e.message,'error');}}

async function loadSelect(type){if(type==='rooms')return (await api('/api/rooms/')).map(x=>[x.id,`Phòng ${x.so_phong} · ${x.ten_loai_phong}`]);if(type==='roomtypes')return (await api('/api/room-types/')).map(x=>[x.id,x.ten]);if(type==='customers')return (await api('/api/customers/')).map(x=>[x.id,`${x.ho_ten} (#${x.id})`]);if(opts[type])return opts[type];return [];}
async function formMarkup(key,row={}){const conf=cfg[key];let html='';const defaults={loai_dichvu:'TUY_CHON',nhom_dich_vu:'KHAC',don_vi_tinh:'lần',so_luong:1,dang_hoat_dong:1};for(const [name,label,type,required] of conf.fields){let value=row[name]??defaults[name]??'';let input='';if(type.startsWith('select:')){const options=await loadSelect(type.split(':')[1]);input=`<select name="${name}" ${required?'required':''}><option value="">-- Chọn --</option>${options.map(([v,l])=>`<option value="${v}" ${String(v)===String(value)?'selected':''}>${esc(l)}</option>`).join('')}</select>`;}else input=`<input name="${name}" type="${type}" value="${esc(value)}" ${required?'required':''} ${type==='number'?'step="any" min="0"':''}>`;html+=`<div class="field"><label>${label}</label>${input}</div>`;}if(key==='services')html=`<p class="muted full service-config-note">Danh mục tính phí: chọn “Dịch vụ bổ sung”, để trống Phòng và Booking, nhập giá lớn hơn 0. Dịch vụ mặc định phải gắn với Phòng và có giá 0. Dịch vụ bổ sung chỉ xuất hiện cho khách khi đang kinh doanh.</p>${html}`;return `<form id="entity-form"><div class="form-grid">${html}</div><div class="form-actions"><button type="button" class="btn btn-secondary" data-close>Hủy</button><button class="btn btn-primary">${row.id?'Lưu thay đổi':'Tạo mới'}</button></div></form>`;}
async function openForm(key,row=null){const conf=cfg[key];const body=await formMarkup(key,row||{});openModal(`${row?'Cập nhật':'Thêm'} ${conf.singular}`,body);$('#entity-form').onsubmit=async e=>{e.preventDefault();const form=new FormData(e.currentTarget),payload={};for(const [name,,type] of conf.fields){let v=form.get(name);if(type==='number'||type.startsWith('select:')&&v!==''&&(name==='phong_id'||name==='loai_phong_id'||name==='booking_id'||name==='dang_hoat_dong'))v=v===''?null:Number(v);payload[name]=v===''?null:v;}if(key==='services'){payload.booking_id=payload.booking_id||null;payload.phong_id=payload.phong_id||null;if(payload.booking_id!==null){if((payload.loai_dichvu==='TUY_CHON'&&Number(payload.don_gia)<=0)||(payload.loai_dichvu==='MAC_DINH'&&Number(payload.don_gia)!==0)){toast('Giá dịch vụ Booking không khớp loại dịch vụ.','error');return;}}else if(payload.loai_dichvu==='TUY_CHON'&&payload.phong_id===null){if(Number(payload.don_gia)<=0){toast('Dịch vụ bổ sung phải có đơn giá lớn hơn 0.','error');return;}}else if(payload.loai_dichvu==='MAC_DINH'){if(payload.phong_id===null||Number(payload.don_gia)!==0){toast('Dịch vụ mặc định phải gắn với phòng và có giá 0.','error');return;}}else if(payload.phong_id!==null){toast('Dịch vụ bổ sung toàn cục không được gắn với phòng.','error');return;}}try{await api(row?`${conf.endpoint}${row.id}`:conf.endpoint,{method:row?'PUT':'POST',body:JSON.stringify(payload)});closeModal();toast(`${row?'Cập nhật':'Thêm'} ${conf.singular} thành công.`);listPage(key);}catch(err){toast(err.message,'error');}};}
async function openModal(title,body){$('#modal-root').innerHTML=`<div class="modal-backdrop"><section class="modal"><div class="modal-head"><h3>${title}</h3><button class="icon-btn" data-close>×</button></div><div class="modal-body">${body}</div></section></div>`;$$('[data-close]').forEach(b=>b.onclick=closeModal);$('.modal-backdrop').onclick=e=>{if(e.target.classList.contains('modal-backdrop'))closeModal();};}
function closeModal(){$('#modal-root').innerHTML='';}
function roomTypeDefaultServiceRow(service={}){
 const qty=service.so_luong??service.so_luong_min??1;
 return `<div class="default-service-row" data-default-service-row>
  <div class="field"><label>Tên dịch vụ</label><input type="text" data-service-name maxlength="100" value="${esc(service.ten||'')}" placeholder="Ví dụ: Nước suối miễn phí"></div>
  <div class="field"><label>Đơn giá (VNĐ)</label><input type="number" data-service-price min="0" step="0.01" value="${esc(service.don_gia??0)}"></div>
  <div class="field"><label>Số lượng / phòng</label><input type="number" data-service-quantity min="1" step="1" value="${esc(qty)}"></div>
  <div class="default-service-remove"><button type="button" class="btn btn-danger btn-sm" data-remove-room-service> Xóa </button></div>
 </div>`;
}

async function openRoomTypeServices(roomTypeId){
 try{
  const data=await api(`/api/room-types/${roomTypeId}/default-services`);
  const roomType=data.room_type||{};
  const services=Array.isArray(data.services)?data.services:[];
  const initialRows=services.length?services:[{ten:'',don_gia:0,so_luong:1}];
  const warning=data.is_consistent===false?'<div class="service-config-warning">Một số phòng hiện có danh sách dịch vụ hoặc số lượng khác nhau. Khi lưu, hệ thống sẽ đồng bộ lại cùng một cấu hình cho tất cả phòng thuộc loại này.</div>':'';
  const noRooms=Number(data.room_count||0)===0;
  const roomNote=noRooms
   ?'<div class="service-config-warning">Loại phòng chưa có phòng thực tế. Hãy thêm ít nhất một phòng trước khi cấu hình dịch vụ mặc định.</div>'
   :`<p class="muted service-config-note">Cấu hình này sẽ được áp dụng cho toàn bộ <b>${Number(data.room_count)}</b> phòng thuộc loại <b>${esc(roomType.ten||'')}</b>. Khi khách đặt phòng, các dịch vụ được sao chép vào Booking; những Booking đã tạo trước đó vẫn giữ nguyên dữ liệu dịch vụ lịch sử.</p>`;
  openModal(`Dịch vụ mặc định · ${esc(roomType.ten||'Loại phòng')}`,`
   ${roomNote}${warning}
   <form id="room-type-default-services-form">
    <div class="default-service-list" id="room-type-default-service-list">${initialRows.map(roomTypeDefaultServiceRow).join('')}</div>
    <button type="button" class="btn btn-outline" id="add-room-type-default-service" ${noRooms?'disabled':''}>＋ Thêm dịch vụ</button>
    <div class="form-actions">
     <button type="button" class="btn btn-secondary" data-close>Hủy</button>
     <button type="submit" class="btn btn-primary" ${noRooms?'disabled':''}>Lưu và đồng bộ</button>
    </div>
   </form>`);
  const list=$('#room-type-default-service-list');
  $('#add-room-type-default-service').onclick=()=>list.insertAdjacentHTML('beforeend',roomTypeDefaultServiceRow());
  list.addEventListener('click',event=>{
   const remove=event.target.closest('[data-remove-room-service]');
   if(remove)remove.closest('[data-default-service-row]')?.remove();
  });
  $('#room-type-default-services-form').onsubmit=async event=>{
   event.preventDefault();
   const rows=[...list.querySelectorAll('[data-default-service-row]')];
   const payloadServices=[];
   for(const row of rows){
    const ten=row.querySelector('[data-service-name]').value.trim();
    const priceText=row.querySelector('[data-service-price]').value;
    const qtyText=row.querySelector('[data-service-quantity]').value;
    if(!ten||priceText===''||qtyText===''){toast('Vui lòng nhập đầy đủ tên, đơn giá và số lượng cho từng dịch vụ.','error');return;}
    const don_gia=Number(priceText),so_luong=Number(qtyText);
    if(!Number.isFinite(don_gia)||don_gia<0||!/^[0-9]+(?:\.[0-9]{1,2})?$/.test(priceText)){toast('Đơn giá phải là số không âm và tối đa 2 chữ số thập phân.','error');return;}
    if(!Number.isInteger(so_luong)||so_luong<=0){toast('Số lượng mỗi phòng phải là số nguyên lớn hơn 0.','error');return;}
    payloadServices.push({ten,don_gia,so_luong});
   }
   try{
    const result=await api(`/api/room-types/${roomTypeId}/default-services`,{method:'PUT',body:JSON.stringify({services:payloadServices})});
    closeModal();
    toast(result.message||'Đã đồng bộ dịch vụ mặc định.');
    listPage('room-types');
   }catch(error){toast(error.message,'error');}
  };
 }catch(error){toast(error.message,'error');}
}

function defaultPeakSurchargeForRoomType(typeName){
 const key=String(typeName||'').trim().toLowerCase();
 const rates={standard:0.20,deluxe:0.25,vip:0.30,family:0.35};
 if(!(key in rates))throw new Error(`Chưa cấu hình phụ thu mùa cao điểm cho loại phòng "${typeName}".`);
 return rates[key];
}
async function openPeakSeasonBulkForm(){
 try{
  const rooms=await api('/api/rooms/');
  if(!rooms.length){toast('Khách sạn chưa có phòng để áp dụng mùa cao điểm.','error');return;}
  const roomRows=rooms.map(room=>{
   const rate=defaultPeakSurchargeForRoomType(room.ten_loai_phong);
   return `<tr><td><b>Phòng ${esc(room.so_phong)}</b><small class="muted" style="display:block">${esc(room.ten_loai_phong)} · ID: ${room.id}</small></td><td><b>${Math.round(rate*100)}%</b></td></tr>`;
  }).join('');
  const today=new Date();const dateValue=d=>[d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');
  openModal('Tạo mùa cao điểm cho tất cả phòng',`
   <p class="muted" style="margin:0 0 14px">Một khoảng ngày chỉ tạo <b>một bản ghi muacaodiem</b>. Mỗi phòng được liên kết qua <b>phong_muacaodiem</b>. Tỷ lệ tự động lấy theo loại phòng của từng phòng: Standard 20%, Deluxe 25%, VIP 30%, Family 35%.</p>
   <form id="peak-season-all-form">
    <div class="form-grid">
     <div class="field"><label>Từ ngày</label><input type="date" name="tu_ngay" required></div>
     <div class="field"><label>Đến ngày</label><input type="date" name="den_ngay" required></div>
    </div>
    <div class="table-scroll" style="margin-top:16px;max-height:330px;overflow:auto"><table><thead><tr><th>Phòng / Loại phòng</th><th>Tỷ lệ phụ thu</th></tr></thead><tbody>${roomRows}</tbody></table></div>
    <p class="muted" style="font-size:11px;margin:10px 0 0">Tỷ lệ được hệ thống xác định tự động theo loại phòng đang gán cho từng phòng vật lý, không nhập mức phụ thu chung cho loại phòng.</p>
    <div class="form-actions"><button type="button" class="btn btn-secondary" data-close>Hủy</button><button class="btn btn-primary">Áp dụng cho ${rooms.length} phòng</button></div>
   </form>`);
  const form=$('#peak-season-all-form');
  form.onsubmit=async event=>{
   event.preventDefault();
   const data=new FormData(form),start=String(data.get('tu_ngay')||''),end=String(data.get('den_ngay')||'');
   if(!start||!end||end<=start){toast('Ngày kết thúc phải sau ngày bắt đầu.','error');return;}
   try{
    const result=await api('/api/peak-seasons/apply-all',{method:'POST',body:JSON.stringify({tu_ngay:start,den_ngay:end})});
    closeModal();toast(result.message||'Đã tạo mùa cao điểm với tỷ lệ theo từng loại phòng.');listPage('peak-seasons');
   }catch(error){toast(error.message,'error');}
  };
 }catch(error){toast(error.message,'error');}
}
async function removeRecord(key,id){if(!confirm(`Xóa ${cfg[key].singular} #${id}?`))return;try{await api(`${cfg[key].endpoint}${id}`,{method:'DELETE'});toast('Đã xóa dữ liệu.');listPage(key);}catch(e){toast(e.message,'error');}}
function localDateInputValue(offsetDays=0){const d=new Date();d.setDate(d.getDate()+offsetDays);const y=d.getFullYear(),m=String(d.getMonth()+1).padStart(2,'0'),day=String(d.getDate()).padStart(2,'0');return `${y}-${m}-${day}`;}

async function frontDeskBookingCreate(){
 try{
  const [roomTypes,customers]=await Promise.all([api('/api/bookings/room-types'),api('/api/customers/')]);
  if(!roomTypes.length){toast('Chưa có loại phòng để đặt.','error');return;}
  const customerOptions=customers.map(c=>`<option value="${c.id}" data-account="${Number(c.co_tai_khoan||0)}">${esc(c.ho_ten)} · ${esc(c.sdt||'Chưa có SĐT')} · #${c.id}${Number(c.co_tai_khoan)?' · Có tài khoản':' · Hồ sơ tại quầy'}</option>`).join('');
  const roomTypeOptions=roomTypes.map(t=>`<option value="${t.id}">${esc(t.ten)} · ${money(t.gia_co_ban)}/đêm · ${t.suc_chua} khách</option>`).join('');
  const body=`<form id="front-desk-booking-form" class="front-desk-form">
   <div class="front-desk-section"><div class="front-desk-section-title">1. Hồ sơ khách hàng</div>
    <div class="field"><label>Chọn khách hàng hiện có</label><select id="front-customer"><option value="">-- Chọn khách hàng --</option>${customerOptions}</select></div>
    <label class="front-desk-check"><input type="checkbox" id="front-new-customer"> Khách mới đến trực tiếp, tạo hồ sơ tại quầy</label>
    <div id="front-new-customer-fields" class="form-grid" hidden>
     <div class="field"><label>Họ và tên</label><input id="front-new-name" maxlength="100"></div>
     <div class="field"><label>Số điện thoại</label><input id="front-new-phone" maxlength="20"></div>
     <div class="field"><label>CCCD (không bắt buộc)</label><input id="front-new-cccd" maxlength="20"></div>
    </div>
    <p class="front-desk-note" id="front-customer-note">Booking sẽ gắn vào đúng hồ sơ khách hàng đã chọn.</p>
   </div>
   <div class="front-desk-section"><div class="front-desk-section-title">2. Ngày lưu trú và loại phòng</div>
    <div class="form-grid">
     <div class="field"><label>Ngày nhận phòng</label><input type="date" id="front-checkin" value="${localDateInputValue(0)}" required></div>
     <div class="field"><label>Ngày trả phòng</label><input type="date" id="front-checkout" value="${localDateInputValue(1)}" required></div>
     <div class="field full"><label>Loại phòng</label><select id="front-room-type" required>${roomTypeOptions}</select></div>
    </div>
    <div class="front-desk-availability-head"><b>Phòng khả dụng trong khoảng ngày đã chọn</b><button type="button" class="btn btn-outline btn-sm" id="front-refresh-rooms">Kiểm tra lại</button></div>
    <div id="front-available-rooms" class="front-desk-room-list"><div class="empty">Đang tải danh sách phòng…</div></div>
    <div id="front-room-quote" class="front-desk-quote" hidden></div>
   </div>
   <div class="front-desk-section"><div class="front-desk-section-title">3. Dịch vụ cho Booking</div>
    <p class="front-desk-note">Dịch vụ mặc định miễn phí được chọn sẵn. Nhân viên có thể bỏ chọn hoặc thêm dịch vụ tính phí và thay đổi số lượng.</p>
    <div id="front-service-options" class="front-desk-service-list"><div class="empty">Chọn phòng khả dụng để xem dịch vụ.</div></div>
    <div id="front-total-preview" class="front-desk-total" hidden></div>
   </div>
   <div class="front-desk-section"><div class="front-desk-section-title">4. Thanh toán và xác nhận</div>
    <div class="field"><label>Hình thức thanh toán</label><select id="front-payment-mode"><option value="CUSTOMER_LATER">Xác nhận Booking – thanh toán sau</option><option value="COUNTER">Thu tiền và xác nhận tại quầy</option></select></div>
    <div id="front-counter-fields" class="form-grid" hidden>
     <div class="field"><label>Phương thức thu</label><select id="front-method"><option value="TIEN_MAT">Tiền mặt</option><option value="CHUYEN_KHOAN">Chuyển khoản (đã đối soát)</option><option value="THE">Thẻ</option></select></div>
     <label class="front-desk-confirm"><input type="checkbox" id="front-confirm-received"> Tôi xác nhận đã nhận đủ tiền / đã kiểm tra giao dịch chuyển khoản</label>
    </div>
    <p class="front-desk-note" id="front-payment-note">Chỉ tạo Booking và lưu vào lịch sử Customer. Không tạo giao dịch hoặc hóa đơn cho đến khi khách tự thanh toán trong tài khoản.</p>
   </div>
   <div class="form-actions"><button type="button" class="btn btn-secondary" data-close>Hủy</button><button type="submit" class="btn btn-primary" id="front-submit" disabled>Tạo Booking tại quầy</button></div>
  </form>`;
  await openModal('Đặt phòng tại quầy',body);
  $('.modal')?.classList.add('frontdesk-modal');
  const form=$('#front-desk-booking-form'), customerSelect=$('#front-customer'), newCustomer=$('#front-new-customer'), newFields=$('#front-new-customer-fields'), typeSelect=$('#front-room-type'), checkin=$('#front-checkin'), checkout=$('#front-checkout'), roomArea=$('#front-available-rooms'), serviceArea=$('#front-service-options'), quoteArea=$('#front-room-quote'), totalArea=$('#front-total-preview'), submit=$('#front-submit'), paymentMode=$('#front-payment-mode'), counterFields=$('#front-counter-fields');
  let availableRooms=[],selectedRoom=null,serviceOptions=[],loadingRooms=false;
  const selectedCustomerHasAccount=()=>{const opt=customerSelect.selectedOptions[0];return !!Number(opt?.dataset.account||0);};
  const refreshPaymentUI=()=>{
   const isNew=newCustomer.checked, hasAccount=!isNew&&selectedCustomerHasAccount();
   if(isNew)customerSelect.disabled=true;else customerSelect.disabled=false;
   $('#front-customer-note').textContent=isNew?'Hồ sơ khách vãng lai sẽ được lưu trong hệ thống. Có thể lập thanh toán sau tại màn hình Booking/Thanh toán.':(hasAccount?'Booking sẽ xuất hiện trong lịch sử tài khoản Customer; khách có thể thanh toán sau hoặc Admin lập thanh toán tại quầy.':'Hồ sơ chưa có tài khoản Customer. Booking vẫn được xác nhận; Admin có thể lập Pay và thu tiền sau tại màn hình Booking/Thanh toán.');
   counterFields.hidden=paymentMode.value!=='COUNTER';
   $('#front-payment-note').textContent=paymentMode.value==='COUNTER'?'Thu đủ tiền tại quầy: hệ thống tạo Pay + Hóa đơn, xác nhận thanh toán và chuyển Booking sang ĐANG Ở để tiếp tục ghi nhận dịch vụ phát sinh.':'Không thu tiền lúc đặt: hệ thống chỉ tạo Booking ở trạng thái ĐÃ XÁC NHẬN. Khi khách thanh toán sau, Admin chọn “Lập thanh toán” trong danh sách Booking.';
  };
  const refreshTotal=()=>{
   if(!selectedRoom){totalArea.hidden=true;return;}
   const nights=Number(selectedRoom.so_dem||0);let serviceTotal=0;
   $$('[data-front-service]:checked',serviceArea).forEach(ch=>{const row=serviceOptions.find(x=>String(x.dichvu_id)===ch.dataset.frontService);const qty=Number($(`[data-front-qty="${ch.dataset.frontService}"]`,serviceArea)?.value||1);const multiplier=String(row?.don_vi_tinh||'').toLowerCase()==='giường/đêm'?nights:1;serviceTotal+=Number(row?.don_gia||0)*qty*multiplier;});
   const roomAmount=Number(selectedRoom.tien_phong_du_kien||0),peak=Number(selectedRoom.tien_phu_phi_mua_cao_diem||0),grand=roomAmount+peak+serviceTotal;
   totalArea.hidden=false;totalArea.innerHTML=`<div><span>Tiền phòng</span><b>${money(roomAmount)}</b></div><div><span>Phụ phí cao điểm</span><b>${money(peak)}</b></div><div><span>Dịch vụ</span><b>${money(serviceTotal)}</b></div><div class="grand"><span>Tổng dự kiến</span><b>${money(grand)}</b></div>`;
  };
  const loadServices=async roomId=>{
   selectedRoom=availableRooms.find(r=>Number(r.phong_id)===Number(roomId))||null;
   if(!selectedRoom){serviceArea.innerHTML='<div class="empty">Chọn phòng để xem dịch vụ.</div>';quoteArea.hidden=true;refreshTotal();return;}
   try{
    const data=await api(`/api/bookings/rooms/${roomId}/service-options`);serviceOptions=data.services||[];
    serviceArea.innerHTML=serviceOptions.length?serviceOptions.map(s=>{
     const checked=Number(s.mac_dinh_chon)===1;
     const meta=s.loai_dichvu==='MAC_DINH'?'Mặc định · Miễn phí':`${esc(s.nhom_dich_vu||'Dịch vụ bổ sung')} · ${money(s.don_gia)} / ${esc(s.don_vi_tinh||'lần')}`;
     return `<label class="front-desk-service"><span><input type="checkbox" data-front-service="${s.dichvu_id}" ${checked?'checked':''}><span><b>${esc(s.ten)}</b><small>${meta}</small></span></span><input class="front-service-qty" type="number" min="1" max="99" value="${Number(s.so_luong||1)}" data-front-qty="${s.dichvu_id}" aria-label="Số lượng ${esc(s.ten)}"></label>`;
    }).join(''):'<div class="empty">Phòng này chưa có dịch vụ mặc định hoặc tùy chọn.</div>';
    $$('[data-front-service]',serviceArea).forEach(ch=>ch.onchange=()=>{const q=$(`[data-front-qty="${ch.dataset.frontService}"]`,serviceArea);if(q)q.disabled=!ch.checked;refreshTotal();});
    $$('[data-front-qty]',serviceArea).forEach(q=>q.oninput=refreshTotal);
    $$('[data-front-service]',serviceArea).forEach(ch=>{const q=$(`[data-front-qty="${ch.dataset.frontService}"]`,serviceArea);if(q)q.disabled=!ch.checked;});
    quoteArea.hidden=false;quoteArea.innerHTML=`<div><span>Phòng đã chọn</span><b>Phòng ${esc(selectedRoom.so_phong)} · ${esc(selectedRoom.loai_phong)}</b></div><div><span>Sức chứa</span><b>${esc(selectedRoom.suc_chua)} khách</b></div><div><span>Giá phòng & phụ phí</span><b>${money(Number(selectedRoom.tien_phong_du_kien||0)+Number(selectedRoom.tien_phu_phi_mua_cao_diem||0))}</b></div>`;
    refreshTotal();
   }catch(e){serviceArea.innerHTML=`<div class="empty">Không tải được dịch vụ: ${esc(e.message)}</div>`;}
  };
  const loadAvailableRooms=async()=>{
   if(loadingRooms)return;loadingRooms=true;submit.disabled=true;selectedRoom=null;serviceOptions=[];serviceArea.innerHTML='<div class="empty">Chọn phòng khả dụng để xem dịch vụ.</div>';quoteArea.hidden=true;totalArea.hidden=true;
   const start=checkin.value,end=checkout.value,type=typeSelect.value;
   if(!start||!end||end<=start){roomArea.innerHTML='<div class="empty">Ngày trả phòng phải sau ngày nhận phòng.</div>';loadingRooms=false;return;}
   roomArea.innerHTML='<div class="loading-line">Đang kiểm tra phòng theo ngày và loại phòng…</div>';
   try{
    const query=new URLSearchParams({ngay_nhan:start,ngay_tra:end,loai_phong_id:type});
    const result=await api(`/api/bookings/available-rooms?${query}`);availableRooms=result.rooms||[];
    if(!availableRooms.length){roomArea.innerHTML='<div class="empty">Không còn phòng khả dụng thuộc loại này trong khoảng ngày đã chọn.</div>';return;}
    roomArea.innerHTML=availableRooms.map((r,i)=>`<label class="front-desk-room"><input type="radio" name="front-room" value="${r.phong_id}" ${i===0?'checked':''}><span><b>Phòng ${esc(r.so_phong)}</b><small>${esc(r.loai_phong)} · ${r.suc_chua} khách · ${money(r.gia_co_ban)}/đêm</small></span><strong>${money(Number(r.tien_phong_du_kien||0)+Number(r.tien_phu_phi_mua_cao_diem||0))}</strong></label>`).join('');
    $$('input[name="front-room"]',roomArea).forEach(r=>r.onchange=()=>loadServices(Number(r.value)));
    await loadServices(Number(roomArea.querySelector('input[name="front-room"]:checked')?.value));
   }catch(e){roomArea.innerHTML=`<div class="empty">Không tải được phòng khả dụng: ${esc(e.message)}</div>`;}
   finally{loadingRooms=false;submit.disabled=!selectedRoom;}
  };
  $('#front-refresh-rooms').onclick=loadAvailableRooms;
  [checkin,checkout,typeSelect].forEach(el=>el.addEventListener('change',loadAvailableRooms));
  customerSelect.onchange=refreshPaymentUI;newCustomer.onchange=()=>{newFields.hidden=!newCustomer.checked;refreshPaymentUI();};paymentMode.onchange=refreshPaymentUI;
  refreshPaymentUI();await loadAvailableRooms();
  form.onsubmit=async e=>{
   e.preventDefault();if(!selectedRoom){toast('Hãy chọn một phòng còn khả dụng.','error');return;}
   if(checkout.value<=checkin.value){toast('Ngày trả phải sau ngày nhận.','error');return;}
   const isNew=newCustomer.checked;
   let khach_hang_moi=null,khach_id=null;
   if(isNew){const ho_ten=$('#front-new-name').value.trim(),sdt=$('#front-new-phone').value.trim(),cccd=$('#front-new-cccd').value.trim();if(ho_ten.length<2||sdt.length<8){toast('Nhập họ tên và số điện thoại hợp lệ cho khách mới.','error');return;}khach_hang_moi={ho_ten,sdt,cccd:cccd||null};}
   else{if(!customerSelect.value){toast('Hãy chọn hồ sơ khách hàng.','error');return;}khach_id=Number(customerSelect.value);}
   const services=$$('[data-front-service]:checked',serviceArea).map(ch=>({dichvu_id:Number(ch.dataset.frontService),so_luong:Number($(`[data-front-qty="${ch.dataset.frontService}"]`,serviceArea)?.value||1)}));
   if(services.some(x=>!Number.isInteger(x.so_luong)||x.so_luong<1||x.so_luong>99)){toast('Số lượng dịch vụ phải từ 1 đến 99.','error');return;}
   const isCounter=paymentMode.value==='COUNTER';
   if(isCounter&&!$('#front-confirm-received').checked){toast('Hãy xác nhận đã nhận đủ tiền trước khi ghi nhận thanh toán thành công.','error');return;}
   const payload={loai_phong_id:Number(typeSelect.value),phong_id:Number(selectedRoom.phong_id),khach_id,khach_hang_moi,ngay_nhan:checkin.value,ngay_tra:checkout.value,dich_vu:services,payment_mode:paymentMode.value,method:isCounter?$('#front-method').value:null,confirm_at_desk:isCounter&&$('#front-confirm-received').checked};
   submit.disabled=true;submit.textContent='Đang tạo Booking…';
   try{
    const result=await api('/api/bookings/front-desk',{method:'POST',body:JSON.stringify(payload)});closeModal();
    if(result.pay_id)toast(`Đã tạo Booking #${result.booking_id}, Pay #${result.pay_id} và Hóa đơn #${result.invoice_id}. Đã thu tiền và chuyển Booking sang ĐANG Ở.`);
    else toast(`Đã tạo Booking #${result.booking_id} ở trạng thái ĐÃ XÁC NHẬN. Có thể lập thanh toán sau tại danh sách Booking.`);
    listPage('bookings');
   }catch(err){toast(err.message,'error');submit.disabled=false;submit.textContent='Tạo Booking tại quầy';}
  };
 }catch(e){toast(`Không mở được form đặt phòng tại quầy: ${e.message}`,'error');}
}

async function editAdminBookingServices(bookingId){
 try{
  const data=await api(`/api/bookings/${bookingId}/service-options`);
  if(!data.editable){toast(data.has_pay?'Booking đã có giao dịch Pay; không thể sửa dịch vụ để bảo toàn hóa đơn.':'Trạng thái Booking hiện tại không cho phép sửa dịch vụ.','error');return;}
  const current=data.current_services||[],options=data.options||[],nights=Number(data.so_dem||1);
  const key=s=>`${String(s.ten||'').toLowerCase()}|${s.loai_dichvu}|${Number(s.don_gia||0)}`;
  const currentMap=new Map(current.map(s=>[key(s),String(s.don_vi_tinh||'').toLowerCase()==='giường/đêm'?Math.max(1,Math.round(Number(s.so_luong||1)/nights)):Number(s.so_luong||1)]));
  const body=`<p class="front-desk-note">Chỉ chỉnh sửa khi Booking chưa phát sinh giao dịch Pay. Dịch vụ đã chọn được lưu trực tiếp vào cùng Booking để Customer và Admin cùng nhìn thấy một dữ liệu. Với dịch vụ tính theo giường/đêm, nhập số giường mỗi đêm; hệ thống tự nhân ${nights} đêm khi lưu.</p>
   <div id="admin-booking-service-list" class="front-desk-service-list">${options.map(s=>{const selected=currentMap.has(key(s)),qty=currentMap.get(key(s))??Number(s.so_luong||1);const meta=s.loai_dichvu==='MAC_DINH'?'Mặc định · Miễn phí':`${esc(s.nhom_dich_vu||'Bổ sung')} · ${money(s.don_gia)} / ${esc(s.don_vi_tinh||'lần')}`;return `<label class="front-desk-service"><span><input type="checkbox" data-admin-service="${s.dichvu_id}" ${selected?'checked':''}><span><b>${esc(s.ten)}</b><small>${meta}</small></span></span><input class="front-service-qty" type="number" min="1" max="99" value="${qty}" data-admin-qty="${s.dichvu_id}" ${selected?'':'disabled'}></label>`;}).join('')||'<div class="empty">Không có dịch vụ khả dụng.</div>'}</div>
   <div class="form-actions"><button class="btn btn-secondary" type="button" data-close>Đóng</button><button class="btn btn-primary" type="button" id="save-admin-booking-services">Lưu dịch vụ</button></div>`;
  await openModal(`Chỉnh sửa dịch vụ · Booking #${bookingId}`,body);$('.modal')?.classList.add('frontdesk-modal');
  const area=$('#admin-booking-service-list');
  $$('[data-admin-service]',area).forEach(ch=>ch.onchange=()=>{const qty=$(`[data-admin-qty="${ch.dataset.adminService}"]`,area);if(qty)qty.disabled=!ch.checked;});
  $('#save-admin-booking-services').onclick=async()=>{
   const services=$$('[data-admin-service]:checked',area).map(ch=>({dichvu_id:Number(ch.dataset.adminService),so_luong:Number($(`[data-admin-qty="${ch.dataset.adminService}"]`,area)?.value||1)}));
   if(services.some(x=>!Number.isInteger(x.so_luong)||x.so_luong<1||x.so_luong>99)){toast('Số lượng dịch vụ phải từ 1 đến 99.','error');return;}
   try{const result=await api(`/api/bookings/${bookingId}/services`,{method:'PUT',body:JSON.stringify({services})});closeModal();toast(`Đã cập nhật dịch vụ Booking #${bookingId}. Tổng dự kiến ${money(result.tong_tien_du_kien)}.`);listPage('bookings');}
   catch(e){toast(e.message,'error');}
  };
 }catch(e){toast(e.message,'error');}
}

async function invoiceCreate(){try{const res=await api('/api/invoices/eligible-bookings');const rows=res.bookings||[];if(!rows.length){toast('Không có Booking đủ điều kiện lập hóa đơn.','error');return;}openModal('Lập hóa đơn từ Booking',`<form id="invoice-form"><div class="field"><label>Booking</label><select name="booking_id" required>${rows.map(b=>`<option value="${b.id}">#${b.id} · Phòng ${esc(b.so_phong)} · ${esc(b.ho_ten)} · ${esc(b.trang_thai)}</option>`).join('')}</select></div><div class="field" style="margin-top:14px"><label>Phương thức thanh toán</label><select name="method">${opts.methods.map(([v,l])=>`<option value="${v}">${l}</option>`).join('')}</select></div><div class="form-actions"><button class="btn btn-secondary" type="button" data-close>Hủy</button><button class="btn btn-primary">Lập hóa đơn & tính tiền</button></div></form>`);$('#invoice-form').onsubmit=async e=>{e.preventDefault();const d=Object.fromEntries(new FormData(e.currentTarget));d.booking_id=Number(d.booking_id);try{const result=await api('/api/invoices/',{method:'POST',body:JSON.stringify(d)});closeModal();toast(result.message||'Đã lập hóa đơn.');listPage('invoices');}catch(x){toast(x.message,'error');}};}catch(e){toast(e.message,'error');}}
async function viewInvoice(id) {
  try {
    const r = await api(`/api/invoices/${id}`);
    const inv = r.invoice || r;
    const services = (Array.isArray(inv.dich_vu_tinh_phi) ? inv.dich_vu_tinh_phi : [])
      .filter(service => Number(service.don_gia || 0) > 0 && Number(service.so_luong || 0) > 0);
    const toSurchargePercent = value => {
      let rate = Number(value);
      if (!Number.isFinite(rate) || rate <= 0) return null;
      // Legacy snapshots may store a multiplier (1.30); current snapshots store 0.30.
      if (rate > 1) rate -= 1;
      const percent = Math.round(rate * 100);
      return percent > 0 ? percent : null;
    };
    let rawSnapshot = inv.chi_tiet_mua_cao_diem || [];
    if (typeof rawSnapshot === 'string') {
      try { rawSnapshot = JSON.parse(rawSnapshot); } catch (_) { rawSnapshot = []; }
    }
    const snapshotRates = Array.isArray(rawSnapshot)
      ? rawSnapshot
          .filter(item => item && (item.mua_cao_diem_id != null || Number(item.phi_mua_cao_diem || 0) > 0))
          .map(item => toSurchargePercent(item.he_so_gia))
          .filter(rate => rate !== null)
      : [];
    const apiRates = (Array.isArray(inv.he_so_mua_cao_diem) ? inv.he_so_mua_cao_diem : [])
      .map(toSurchargePercent).filter(rate => rate !== null);
    const peakRates = [...new Set(apiRates.length ? apiRates : snapshotRates)];
    const peakLabel = peakRates.length
      ? `Phụ phí mùa cao điểm (${peakRates.map(rate => `${rate}%`).join(', ')})`
      : 'Phụ phí mùa cao điểm';
    const serviceRows = services.map(service => {
      const amount = service.thanh_tien ?? (Number(service.don_gia || 0) * Number(service.so_luong || 0));
      const quantity = Number(service.so_luong || 0);
      const unit = service.don_vi_tinh ? ` ${esc(service.don_vi_tinh)}` : '';
      return `<tr><td>${esc(service.ten)}</td><td>${money(service.don_gia)}</td><td>${quantity}${unit}</td><td>${money(amount)}</td></tr>`;
    }).join('');
    const serviceDetailMarkup = services.length
      ? `<section class="invoice-services"><h4>CHI TIẾT DỊCH VỤ TÍNH PHÍ</h4><div class="table-scroll"><table><thead><tr><th>Dịch vụ</th><th>Đơn giá</th><th>Số lượng</th><th>Thành tiền</th></tr></thead><tbody>${serviceRows}</tbody></table></div></section>`
      : `<section class="invoice-services"><h4>CHI TIẾT DỊCH VỤ TÍNH PHÍ</h4><p>${Number(inv.tien_dich_vu || 0) > 0 ? 'Hóa đơn có tiền dịch vụ nhưng API chưa trả về từng dòng dịch vụ. Hãy tải lại Backend và kiểm tra dữ liệu dichvu theo Booking.' : 'Không có dịch vụ tính phí được ghi nhận cho Booking này.'}</p></section>`;

    const summaryRows = [
      ['Mã hóa đơn', inv.id],
      ['Mã thanh toán', inv.pay_id],
      ['Tiền phòng', money(inv.tien_phong)],
      [peakLabel, money(inv.tien_phu_phi_mua_cao_diem)],
      ['Tiền dịch vụ', money(inv.tien_dich_vu)],
      ['TỔNG TIỀN', money(inv.tong_tien)],
    ];
    openModal(`Hóa đơn #${id}`, `<div class="invoice-summary">${summaryRows.map(([k,v],i)=>`<div class="summary-row ${i===summaryRows.length-1?'total':''}"><span>${esc(k)}</span><b>${esc(v)}</b></div>`).join('')}</div>${serviceDetailMarkup}<div class="form-actions"><button class="btn btn-primary" id="print-invoice">In / Lưu PDF</button></div>`);

    $('#print-invoice').onclick = () => {
      const w = window.open('', '_blank');
      if (!w) {
        toast('Trình duyệt đã chặn cửa sổ in hóa đơn. Hãy cho phép cửa sổ bật lên rồi thử lại.', 'error');
        return;
      }
      const printServiceRows = services.map(service => {
        const amount = service.thanh_tien ?? (Number(service.don_gia || 0) * Number(service.so_luong || 0));
        const quantity = Number(service.so_luong || 0);
        const unit = service.don_vi_tinh ? ` ${esc(service.don_vi_tinh)}` : '';
        return `<tr><td>${esc(service.ten)}</td><td>${money(service.don_gia)}</td><td>${quantity}${unit}</td><td>${money(amount)}</td></tr>`;
      }).join('');
      const servicePrintBlock = services.length
        ? `<h2>CHI TIẾT DỊCH VỤ TÍNH PHÍ</h2><table class="service-table"><thead><tr><th>Dịch vụ</th><th>Đơn giá</th><th>Số lượng</th><th>Thành tiền</th></tr></thead><tbody>${printServiceRows}</tbody></table>`
        : `<h2>CHI TIẾT DỊCH VỤ TÍNH PHÍ</h2><p>Không có dịch vụ tính phí được ghi nhận cho Booking này.</p>`;
      const printRows = [
        ['Mã thanh toán', inv.pay_id],
        ['Tiền phòng', money(inv.tien_phong)],
        [peakLabel, money(inv.tien_phu_phi_mua_cao_diem)],
        ['Tiền dịch vụ', money(inv.tien_dich_vu)],
        ['TỔNG TIỀN', money(inv.tong_tien)],
      ];
      w.document.write(`<html><head><meta charset="UTF-8"><title>Hóa đơn ${id}</title><style>
        body{font:15px Arial,sans-serif;padding:40px;color:#20364a}h1{text-align:center;margin-bottom:28px}
        h2{font-size:16px;margin:28px 0 10px}p{margin:14px 0}
        table{width:100%;border-collapse:collapse;margin-top:18px}th,td{padding:11px 12px;border-bottom:1px solid #ddd;text-align:left}
        td:last-child,th:last-child{text-align:right;font-weight:bold}.summary-table td:first-child{width:70%}
        .total{font-size:20px}.service-table{font-size:13px}.service-table th{background:#f5f7fa}
        @media print{body{padding:15mm}}
      </style></head><body><h1>HÓA ĐƠN THANH TOÁN</h1><p>Mã hóa đơn: #${esc(inv.id)}</p><table class="summary-table">${printRows.map(([k,v],i)=>`<tr class="${i===printRows.length-1?'total':''}"><td>${esc(k)}</td><td>${esc(v)}</td></tr>`).join('')}</table>${servicePrintBlock}</body></html>`);
      w.document.close();
      w.focus();
      w.print();
    };
  } catch (e) {
    toast(e.message, 'error');
  }
}
function reportDateText(value, withTime = false) {
  if (!value) return 'Chưa lưu';
  const normalized = String(value).replace('T', ' ');
  return withTime ? normalized.slice(0, 19) : normalized.slice(0, 10);
}

function reportPaymentMethod(value) {
  return ({
    TIEN_MAT: 'Tiền mặt',
    CHUYEN_KHOAN: 'Chuyển khoản',
    THE: 'Thẻ'
  })[value] || value || '—';
}

function revenueDetailRows(rows) {
  return rows.map(row => `
    <tr>
      <td><b>Booking #${esc(row.booking_id)}</b><div class="muted" style="font-size:10px">HĐ #${esc(row.hoa_don_id || '—')} · Pay #${esc(row.pay_id)}</div></td>
      <td>${esc(row.ten_khach_hang || '—')}</td>
      <td>${esc(row.so_phong || '—')}</td>
      <td>${esc(reportDateText(row.ngay_dat))}</td>
      <td>${esc(reportDateText(row.ngay_nhan))}</td>
      <td>${esc(reportDateText(row.ngay_thanh_toan, true))}</td>
      <td>${esc(reportDateText(row.ngay_tra))}</td>
      <td>${esc(reportPaymentMethod(row.phuong_thuc_thanh_toan))}</td>
      <td>${money(row.tien_phong)}</td>
      <td>${money(row.tien_phu_phi_mua_cao_diem)}</td>
      <td>${money(row.tien_dich_vu)}</td>
      <td><b>${money(row.tong_tien)}</b></td>
      <td>${badge(row.trang_thai_thanh_toan)}</td>
    </tr>`).join('');
}

async function reportsPage() {
  const c = $('#content');
  const now = new Date();
  const from = new Date(now.getFullYear(), now.getMonth(), 1);
  const isoDate = value => [
    value.getFullYear(),
    String(value.getMonth() + 1).padStart(2, '0'),
    String(value.getDate()).padStart(2, '0')
  ].join('-');

  c.innerHTML = `
    <div class="page-heading">
      <div>
        <div class="eyebrow">ANALYTICS</div>
        <h1>Báo cáo doanh thu</h1>
        <p>Tra cứu giao dịch và đối chiếu chi tiết từng hóa đơn theo ngày thanh toán.</p>
      </div>
    </div>
    <div class="panel">
      <form id="report-form" class="form-grid">
        <div class="field">
          <label>Từ ngày thanh toán</label>
          <input type="date" name="tu_ngay" value="${isoDate(from)}" required>
        </div>
        <div class="field">
          <label>Đến ngày thanh toán</label>
          <input type="date" name="den_ngay" value="${isoDate(now)}" required>
        </div>
        <div class="field revenue-booking-filter">
          <label for="revenue-booking-search">Tìm kiếm theo số Booking</label>
          <label class="report-booking-search" for="revenue-booking-search">
            <svg viewBox="0 0 24 24" aria-hidden="true" focusable="false">
              <circle cx="10.8" cy="10.8" r="6.8"></circle>
              <path d="m16 16 5 5"></path>
            </svg>
            <input id="revenue-booking-search" type="search" inputmode="numeric"
                   autocomplete="off" placeholder="Nhập số Booking..."
                   aria-label="Tìm kiếm theo số Booking">
          </label>
          <small>Lọc bảng chi tiết sau khi xem báo cáo.</small>
        </div>
        <div class="full">
          <button class="btn btn-primary">Xem báo cáo</button>
        </div>
      </form>
    </div>
    <div id="report-results" style="margin-top:18px"></div>`;

  $('#report-form').onsubmit = async event => {
    event.preventDefault();
    const filters = Object.fromEntries(new FormData(event.currentTarget));
    const results = $('#report-results');
    results.innerHTML = '<div class="loading-line">Đang tổng hợp dữ liệu doanh thu…</div>';

    try {
      const report = await api(
        `/api/reports/revenue?tu_ngay=${encodeURIComponent(filters.tu_ngay)}&den_ngay=${encodeURIComponent(filters.den_ngay)}`
      );
      const summary = report.data?.[0] || {};
      const details = Array.isArray(report.details) ? report.details : [];

      const detailTable = `
        <div class="table-panel">
          <div class="panel-head revenue-report-head" style="padding:18px 18px 12px">
            <div>
              <h3 class="panel-title" style="margin-bottom:4px">Chi tiết doanh thu theo hóa đơn</h3>
              <div id="revenue-detail-count" class="muted" style="font-size:12px">${details.length} giao dịch trong khoảng thời gian đã chọn</div>
            </div>
          </div>
          <div class="table-scroll">
            <table class="revenue-detail-table">
              <thead><tr>
                <th>Booking</th>
                <th>Khách hàng</th>
                <th>Phòng</th>
                <th>Ngày đặt</th>
                <th>Ngày nhận phòng</th>
                <th>Ngày thanh toán</th>
                <th>Ngày trả phòng</th>
                <th>Phương thức</th>
                <th>Tiền phòng</th>
                <th>Phụ phí mùa cao điểm</th>
                <th>Tiền dịch vụ</th>
                <th>Tổng hóa đơn</th>
                <th>Trạng thái</th>
              </tr></thead>
              <tbody id="revenue-detail-body">
                ${revenueDetailRows(details) || '<tr><td colspan="13" class="revenue-empty-row">Không có giao dịch thanh toán trong khoảng ngày đã chọn.</td></tr>'}
              </tbody>
              <tfoot><tr>
                <td colspan="11" style="text-align:right;font-weight:800">Tổng giá trị hóa đơn trong kết quả tìm kiếm</td>
                <td colspan="2" id="revenue-detail-total" style="font-weight:800">${money(details.reduce((sum, row) => sum + Number(row.tong_tien || 0), 0))}</td>
              </tr></tfoot>
            </table>
          </div>
        </div>`;

      results.innerHTML = `
        <div class="stats-grid">
          <div class="stat-card"><div class="stat-label">Doanh thu thực thu</div><div class="stat-value">${money(summary.doanh_thu_thuc_thu ?? 0)}</div></div>
          <div class="stat-card"><div class="stat-label">Giao dịch thành công</div><div class="stat-value">${esc(summary.so_giao_dich_thanh_cong ?? 0)}</div></div>
          <div class="stat-card"><div class="stat-label">Tổng tiền hoàn</div><div class="stat-value">${money(summary.tong_tien_hoan ?? 0)}</div></div>
          <div class="stat-card"><div class="stat-label">Số giao dịch hoàn</div><div class="stat-value">${esc(summary.so_giao_dich_hoan_tien ?? 0)}</div></div>
        </div>
        ${detailTable}
        <div class="panel report-json-panel">
          <details>
            <summary>Dữ liệu kỹ thuật (JSON API) – mở để xem code trả về</summary>
            <pre>${esc(JSON.stringify(report, null, 2))}</pre>
          </details>
        </div>`;

      // Bộ lọc chỉ thu hẹp bảng chi tiết; các thẻ tổng quan vẫn phản ánh toàn bộ khoảng ngày.
      const bookingSearch = $('#revenue-booking-search');
      const detailBody = $('#revenue-detail-body');
      const detailCount = $('#revenue-detail-count');
      const detailTotal = $('#revenue-detail-total');

      if (bookingSearch) bookingSearch.oninput = () => {
        const rawQuery = bookingSearch.value.trim().toLowerCase();
        const query = rawQuery.replace(/^booking\s*#?/i, '').replace(/^#/, '').trim();
        const filtered = query
          ? details.filter(row => String(row.booking_id ?? '').toLowerCase().includes(query))
          : details;

        detailBody.innerHTML = revenueDetailRows(filtered)
          || `<tr><td colspan="13" class="revenue-empty-row">${details.length
            ? 'Không tìm thấy Booking phù hợp với số bạn nhập.'
            : 'Không có giao dịch thanh toán trong khoảng ngày đã chọn.'}</td></tr>`;
        detailCount.textContent = query
          ? `${filtered.length} / ${details.length} giao dịch khớp số Booking`
          : `${details.length} giao dịch trong khoảng thời gian đã chọn`;
        detailTotal.textContent = money(
          filtered.reduce((sum, row) => sum + Number(row.tong_tien || 0), 0)
        );
      };
    } catch (error) {
      results.innerHTML = `<div class="empty panel">Không thể tải báo cáo: ${esc(error.message)}</div>`;
      toast(error.message, 'error');
    }
  };

  $('#report-form').requestSubmit();
}

function peakRateText(record){
 let nights=record?.chi_tiet_mua_cao_diem||[];
 if(typeof nights==='string'){try{nights=JSON.parse(nights);}catch(_){nights=[];}}
 const rates=[...new Set((Array.isArray(nights)?nights:[])
  .filter(n=>n&&Number(n.phi_mua_cao_diem||0)>0)
  .map(n=>{let rate=Number(n.he_so_gia||0);if(rate>1)rate-=1;return Math.round(rate*100);})
  .filter(rate=>rate>0))].sort((a,b)=>a-b);
 return rates.length?rates.map(rate=>`${rate}%`).join(', '):'';
}

async function customerHome() {
    const c = $('#content');

    // Ngày hiện tại và ngày tiếp theo
    const localDate = d => [
        d.getFullYear(),
        String(d.getMonth() + 1).padStart(2, '0'),
        String(d.getDate()).padStart(2, '0')
    ].join('-');

    const todayDate = new Date();
    const tomorrowDate = new Date(todayDate);
    tomorrowDate.setDate(tomorrowDate.getDate() + 1);

    const today = localDate(todayDate);
    const tomorrow = localDate(tomorrowDate);

    // Tải danh sách loại phòng từ API Customer
    let roomTypes = [];

    try {
        roomTypes = await api('/api/customer/room-types');
    } catch (e) {
        c.innerHTML = `
            <div class="empty panel">
                Không tải được danh sách loại phòng:
                ${esc(e.message)}
            </div>`;
        return;
    }

    if (!Array.isArray(roomTypes) || roomTypes.length === 0) {
        c.innerHTML = `
            <div class="empty panel">
                Hiện chưa có loại phòng để đặt.
                Vui lòng liên hệ khách sạn.
            </div>`;
        return;
    }

    // Dữ liệu tổng quan chỉ lấy từ API đã giới hạn theo tài khoản Customer hiện tại.
    const [bookingResponse, invoiceResponse] = await Promise.allSettled([
        api('/api/customer/bookings'),
        api('/api/customer/invoices')
    ]);
    const customerBookingsAvailable = bookingResponse.status === 'fulfilled';
    const customerInvoicesAvailable = invoiceResponse.status === 'fulfilled';
    const customerBookings = customerBookingsAvailable
        ? (bookingResponse.value.bookings || []) : [];
    const customerInvoices = customerInvoicesAvailable
        ? (invoiceResponse.value.invoices || []) : [];
    const activeCustomerBookings = customerBookings.filter(b => !['DA_HUY', 'HOAN_THANH'].includes(b.trang_thai));
    const waitingCustomerBookings = customerBookings.filter(b => b.trang_thai === 'CHO_XAC_NHAN');
    const upcomingBooking = activeCustomerBookings
        .filter(b => String(b.ngay_tra || '') >= today)
        .sort((a, b) => String(a.ngay_nhan || '').localeCompare(String(b.ngay_nhan || '')))[0];
    const upcomingMarkup = !customerBookingsAvailable ? `
        <div class="customer-next-booking customer-next-empty">
            <div class="next-booking-icon">!</div><div class="next-booking-copy"><small>LƯU TRÚ TIẾP THEO</small><b>Chưa tải được lịch Booking</b><span>Vào Booking của tôi hoặc tải lại trang để thử lại.</span></div>
            <button class="btn btn-outline btn-sm" data-customer-go="my-bookings">Mở Booking</button>
        </div>` : upcomingBooking ? `
        <div class="customer-next-booking">
            <div class="next-booking-icon">⌂</div>
            <div class="next-booking-copy"><small>LƯU TRÚ TIẾP THEO</small><b>Phòng ${esc(upcomingBooking.so_phong)} · ${esc(upcomingBooking.loai_phong)}</b><span>${dateText(upcomingBooking.ngay_nhan)} → ${dateText(upcomingBooking.ngay_tra)}</span></div>
            ${badge(upcomingBooking.trang_thai)}
            <button class="btn btn-outline btn-sm" data-customer-go="my-bookings">Chi tiết</button>
        </div>` : `
        <div class="customer-next-booking customer-next-empty">
            <div class="next-booking-icon">＋</div><div class="next-booking-copy"><small>LƯU TRÚ TIẾP THEO</small><b>Chưa có Booking sắp tới</b><span>Chọn loại phòng bên dưới để bắt đầu đặt phòng.</span></div>
            <span class="badge blue">Sẵn sàng đặt phòng</span>
        </div>`;

    // Ánh xạ tên loại phòng với ảnh tương ứng
    const imageSlug = (name, id) => {
        const key = String(name || '')
            .normalize('NFD')
            .replace(/[\u0300-\u036f]/g, '')
            .toLowerCase()
            .trim();

        if (key.includes('standard')) return 'standard';
        if (key.includes('deluxe')) return 'deluxe';
        if (key.includes('vip')) return 'vip';
        if (key.includes('family')) return 'family';

        return `room-type-${id}`;
    };

    // Ảnh được FastAPI phục vụ trực tiếp từ thư mục Hotel_project5/images.
    // Giữ placeholder làm dự phòng nếu thiếu ảnh hoặc tên file không khớp.
    const imageMarkup = t => {
        const slug = imageSlug(t.ten, t.id);
        const imagePath = `/images/${slug}.jpg`;

        return `
            <div class="room-type-image-placeholder">
                <img
                    class="room-type-photo"
                    src="${imagePath}"
                    alt="Ảnh loại phòng ${esc(t.ten)}"
                    loading="lazy"
                    onload="this.nextElementSibling.hidden=true"
                    onerror="this.hidden=true;this.nextElementSibling.hidden=false"
                >

                <div class="room-type-image-placeholder-inner" hidden>
                    <span class="room-type-image-icon">▧</span>
                    <strong>Ảnh ${esc(t.ten)}</strong>
                    <small>Chưa có ảnh cho loại phòng này</small>
                </div>
            </div>
        `;
    };

    // Danh sách dịch vụ mặc định của từng loại phòng
    const serviceMarkup = t => {
        const services = Array.isArray(t.dich_vu_mac_dinh)
            ? t.dich_vu_mac_dinh
            : Array.isArray(t.default_services)
                ? t.default_services
                : [];

        if (services.length === 0) {
            return `
                <div class="room-type-no-services">
                    Chưa cấu hình dịch vụ mặc định
                </div>
            `;
        }

        return `
            <ul class="room-type-services">
                ${services.map(service => {
                    const price = Number(service.don_gia || 0) === 0
                        ? 'Miễn phí'
                        : money(service.don_gia);

                    const appliedRooms = Number(
                        service.so_phong_co_dich_vu ?? service.so_phong_ap_dung ?? 0
                    );
                    const roomCount = `${appliedRooms}/${Number(t.so_phong || 0)} phòng`;
                    const qtyMin = Number(service.so_luong_min ?? service.so_luong ?? 1);
                    const qtyMax = Number(service.so_luong_max ?? qtyMin);
                    const quantityText = qtyMin === qtyMax
                        ? `${qtyMin} phần/phòng`
                        : `${qtyMin}–${qtyMax} phần/phòng`;

                    return `
                        <li>
                            <span class="room-service-name">
                                ${esc(service.ten)}
                            </span>
                            <span class="room-service-meta">
                                ${price} · ${roomCount} · ${quantityText}
                            </span>
                        </li>
                    `;
                }).join('')}
            </ul>
        `;
    };

    // Giao diện Customer Portal
    c.innerHTML = `
        <section class="customer-hero">
            <div class="customer-hero-copy">
                <div class="eyebrow">YOUR STAY, YOUR WAY</div>
                <h1>Xin chào, ${esc(state.user.full_name || state.user.username || 'Quý khách')}!</h1>
                <p>Quản lý kỳ lưu trú, xem hóa đơn và tìm căn phòng phù hợp với chuyến đi tiếp theo.</p>
                <div class="customer-hero-actions"><button class="btn btn-light" data-customer-go="my-bookings">Booking của tôi <span>→</span></button><button class="btn btn-hero-ghost" data-customer-go="my-invoices">Xem hóa đơn</button></div>
            </div>
            <div class="customer-hero-art"><span class="hero-art-window">⌂</span><span class="hero-art-orbit"></span></div>
        </section>
        <section class="customer-dashboard-grid">
            <article class="customer-metric-card"><span class="customer-metric-icon metric-blue">▤</span><div><small>TỔNG BOOKING</small><b>${customerBookingsAvailable ? customerBookings.length : '—'}</b><span>${customerBookingsAvailable ? 'Tất cả kỳ lưu trú' : 'Không tải được dữ liệu'}</span></div></article>
            <article class="customer-metric-card"><span class="customer-metric-icon metric-teal">◷</span><div><small>BOOKING ĐANG XỬ LÝ</small><b>${customerBookingsAvailable ? activeCustomerBookings.length : '—'}</b><span>${customerBookingsAvailable ? `${waitingCustomerBookings.length} Booking chờ xác nhận` : 'Không tải được dữ liệu'}</span></div></article>
            <article class="customer-metric-card"><span class="customer-metric-icon metric-gold">▧</span><div><small>HÓA ĐƠN CỦA TÔI</small><b>${customerInvoicesAvailable ? customerInvoices.length : '—'}</b><span>${customerInvoicesAvailable ? 'Chứng từ đã phát hành' : 'Không tải được dữ liệu'}</span></div></article>
        </section>
        ${upcomingMarkup}
        <div class="page-heading customer-room-heading">
            <div>
                <h1>Chọn loại phòng</h1>
                <p>
                    Xem hình ảnh, giá, sức chứa và dịch vụ mặc định
                    trước khi tìm phòng khả dụng.
                </p>
                <p class="room-type-help">
                    Dịch vụ mặc định do khách sạn cấu hình theo từng loại phòng
                    và được đồng bộ cho các phòng thuộc loại đó.
                </p>
            </div>
        </div>

        <!-- BỐ CỤC 4 THẺ: 2 CỘT x 2 HÀNG -->
        <section
            id="customer-room-type-grid"
            class="room-type-grid"
            aria-label="Danh sách loại phòng"
        >
            ${roomTypes.map(t => `
                <article
                    class="room-type-card"
                    data-room-type-card="${Number(t.id)}"
                >
                    ${imageMarkup(t)}

                    <div class="room-type-card-body">

                        <div class="room-type-card-top">
                            <span class="room-type-kicker">
                                LOẠI PHÒNG
                            </span>
                            <span class="badge blue">
                                ${Number(t.so_phong || 0)} phòng
                            </span>
                        </div>

                        <h2>${esc(t.ten)}</h2>

                        <div class="room-type-price">
                            ${money(t.gia_co_ban)}
                            <small>/ đêm</small>
                        </div>

                        <div class="room-type-facts">
                            <span>Sức chứa tối đa</span>
                            <b>${Number(t.suc_chua || 0)} khách</b>
                        </div>

                        <div class="room-type-services-title">
                            Dịch vụ mặc định
                        </div>

                        ${serviceMarkup(t)}

                        <button
                            type="button"
                            class="btn btn-outline room-type-select"
                            data-select-room-type="${Number(t.id)}"
                        >
                            Chọn loại phòng này
                        </button>

                    </div>
                </article>
            `).join('')}
        </section>

        <!-- CHỌN NGÀY SAU KHI CHỌN LOẠI PHÒNG -->
        <section
            id="customer-date-panel"
            class="panel customer-date-panel"
            hidden
        >
            <div class="panel-head">
                <div>
                    <h3 class="panel-title">
                        Chọn ngày lưu trú
                    </h3>
                    <p
                        class="muted"
                        id="customer-selected-type-label"
                        style="font-size:12px;margin:4px 0 0"
                    ></p>
                </div>
                <span class="badge green">
                    Đã chọn loại phòng
                </span>
            </div>

            <form id="room-search" class="form-grid">

                <input
                    type="hidden"
                    name="loai_phong_id"
                    id="customer-room-type"
                >

                <div class="field">
                    <label>Ngày nhận phòng</label>
                    <input
                        name="ngay_nhan"
                        type="date"
                        value="${today}"
                        min="${today}"
                        required
                    >
                </div>

                <div class="field">
                    <label>Ngày trả phòng</label>
                    <input
                        name="ngay_tra"
                        type="date"
                        value="${tomorrow}"
                        min="${tomorrow}"
                        required
                    >
                </div>

                <div class="full">
                    <button class="btn btn-primary" type="submit">
                        Tìm phòng khả dụng →
                    </button>
                </div>
            </form>
        </section>

        <div id="room-results" style="margin-top:20px"></div>
    `;

    // Điều hướng nhanh trong khu vực Customer.
    $$('[data-customer-go]').forEach(button => {
        button.onclick = () => go(button.dataset.customerGo);
    });

    // Xử lý chọn loại phòng
    let selectedType = null;

    const datePanel = $('#customer-date-panel');

    const clearResults = () => {
        $('#room-results').innerHTML = '';
    };

    $$('[data-select-room-type]').forEach(button => {
        button.onclick = () => {
            const id = Number(button.dataset.selectRoomType);

            selectedType = roomTypes.find(
                t => Number(t.id) === id
            );

            if (!selectedType) return;

            $('#customer-room-type').value =
                String(selectedType.id);

            $('#customer-selected-type-label').textContent =
                `${selectedType.ten} · ` +
                `${money(selectedType.gia_co_ban)}/đêm · ` +
                `${Number(selectedType.suc_chua || 0)} khách`;

            // Đánh dấu thẻ đang chọn
            $$('[data-room-type-card]').forEach(card => {
                const active =
                    Number(card.dataset.roomTypeCard) === id;

                card.classList.toggle('selected', active);

                const selectButton =
                    card.querySelector('[data-select-room-type]');

                if (selectButton) {
                    selectButton.classList.toggle(
                        'btn-primary', active
                    );
                    selectButton.classList.toggle(
                        'btn-outline', !active
                    );

                    selectButton.textContent = active
                        ? 'Đã chọn loại phòng ✓'
                        : 'Chọn loại phòng này';
                }
            });

            clearResults();
            datePanel.hidden = false;

            datePanel.scrollIntoView({
                behavior: 'smooth',
                block: 'nearest'
            });
        };
    });

    // Kiểm tra ngày nhận và ngày trả
    const checkIn = $('input[name="ngay_nhan"]');
    const checkOut = $('input[name="ngay_tra"]');

    checkIn.onchange = () => {
        const nextDay = new Date(`${checkIn.value}T00:00:00`);
        nextDay.setDate(nextDay.getDate() + 1);

        const minCheckout = localDate(nextDay);

        checkOut.min = minCheckout;

        if (!checkOut.value || checkOut.value <= checkIn.value) {
            checkOut.value = minCheckout;
        }

        clearResults();
    };

    checkOut.onchange = clearResults;

    // Tìm phòng khả dụng theo loại phòng đã chọn
    $('#room-search').onsubmit = async e => {
        e.preventDefault();

        const d = Object.fromEntries(
            new FormData(e.currentTarget)
        );

        if (
            !selectedType ||
            Number(d.loai_phong_id) !== Number(selectedType.id)
        ) {
            toast(
                'Vui lòng chọn loại phòng trước.',
                'error'
            );
            return;
        }

        if (d.ngay_tra <= d.ngay_nhan) {
            toast(
                'Ngày trả phải sau ngày nhận.',
                'error'
            );
            return;
        }

        $('#room-results').innerHTML = `
            <div class="loading-line">
                Đang tìm phòng thuộc loại đã chọn…
            </div>
        `;

        try {
            const url =
                `/api/customer/available-rooms` +
                `?ngay_nhan=${encodeURIComponent(d.ngay_nhan)}` +
                `&ngay_tra=${encodeURIComponent(d.ngay_tra)}` +
                `&loai_phong_id=${encodeURIComponent(d.loai_phong_id)}`;

            const r = await api(url);

            state.cache.customerDates = {
                ngay_nhan: d.ngay_nhan,
                ngay_tra: d.ngay_tra,
                loai_phong_id: Number(d.loai_phong_id)
            };

            const rooms = r.rooms || [];

            $('#room-results').innerHTML = `
                <div class="panel" style="margin-bottom:15px">
                    <div class="panel-head" style="margin-bottom:7px">
                        <h3 class="panel-title">
                            ${esc(selectedType.ten)}
                        </h3>
                        <span class="badge blue">
                            ${rooms.length} phòng khả dụng
                        </span>
                    </div>

                    <div class="muted" style="font-size:12px">
                        ${money(selectedType.gia_co_ban)} / đêm ·
                        Sức chứa ${selectedType.suc_chua} khách ·
                        ${d.ngay_nhan} → ${d.ngay_tra}
                    </div>
                </div>

                ${rooms.length ? `
                    <div class="room-grid">
                        ${rooms.map(room => `
                            <article class="room-card">
                                <span class="badge green">
                                    Có thể đặt
                                </span>

                                <h3>
                                    Phòng ${esc(
                                        room.so_phong || room.phong_id
                                    )}
                                </h3>

                                <p class="muted" style="font-size:12px">
                                    ${esc(
                                        room.loai_phong || selectedType.ten
                                    )}
                                    · Tối đa
                                    ${room.suc_chua ?? selectedType.suc_chua}
                                    khách
                                </p>

                                <div class="price">
                                    ${money(
                                        room.tong_tien_phong_va_phu_phi
                                    )}
                                </div>

                                <div class="muted" style="font-size:11px">
                                    Tiền phòng:
                                    ${money(room.tien_phong_du_kien)}
                                    · Phụ phí mùa cao điểm${peakRateText(room)?` (${esc(peakRateText(room))})`:''}:
                                    ${money(
                                        room.tien_phu_phi_mua_cao_diem
                                    )}
                                </div>

                                <button
                                    class="btn btn-primary"
                                    style="width:100%;margin-top:15px"
                                    data-select-room="${room.phong_id || room.id}"
                                >
                                    Chọn phòng này
                                </button>
                            </article>
                        `).join('')}
                    </div>
                ` : `
                    <div class="empty panel">
                        Không còn phòng thuộc loại này
                        trong khoảng ngày đã chọn.
                        Bạn hãy đổi ngày hoặc chọn loại phòng khác.
                    </div>
                `}
            `;

            $$('[data-select-room]').forEach(button => {
                button.onclick = () => {
                    chooseCustomerRoom(
                        Number(button.dataset.selectRoom),
                        {
                            ngay_nhan: d.ngay_nhan,
                            ngay_tra: d.ngay_tra
                        }
                    );
                };
            });

        } catch (x) {
            $('#room-results').innerHTML = `
                <div class="empty panel">
                    ${esc(x.message)}
                </div>
            `;
        }
    };
}

async function chooseCustomerRoom(roomId,dates){
 try{
  const [s,p]=await Promise.all([
   api(`/api/customer/rooms/${roomId}/services`),
   api(`/api/customer/rooms/${roomId}/price-preview?ngay_nhan=${dates.ngay_nhan}&ngay_tra=${dates.ngay_tra}`)
  ]);
  const defaults=s.default_services||s.services||[];
  const addons=s.addon_services||[];
  const defaultMarkup=defaults.length?defaults.map(x=>`
   <div class="service-option">
    <label><input type="checkbox" name="service-${x.dichvu_id}" checked>
     <span><b>${esc(x.ten)}</b><br><small class="muted">Miễn phí · ${Number(x.so_luong)} ${esc(x.don_vi_tinh||'phần')}</small></span>
    </label>
    <input aria-label="Số lượng ${esc(x.ten)}" type="number" min="1" max="99" value="${x.so_luong}" name="qty-${x.dichvu_id}" style="width:76px;padding:7px;border:1px solid var(--line);border-radius:7px">
   </div>`).join(''):'<div class="empty">Phòng này chưa có dịch vụ mặc định.</div>';
  const addonGroupNames={AN_SANG:'Ăn sáng',GIUONG_PHU:'Giường phụ',GIAT_UI:'Giặt ủi',MINIBAR:'Minibar',DUA_DON:'Đưa đón sân bay',TRANG_TRI:'Trang trí phòng',KHAC:'Dịch vụ khác'};
  const groupedAddons=addons.reduce((groups,item)=>{const key=item.nhom_dich_vu||'KHAC';(groups[key]??=[]).push(item);return groups;},{});
  const addonMarkup=addons.length?Object.entries(groupedAddons).map(([group,items])=>`
   <section class="paid-service-group"><h5>${esc(addonGroupNames[group]||group)}</h5>${items.map(x=>{
    const unit=x.don_vi_tinh||'lần';
    const detail=unit==='giường/đêm'?'Số giường phụ mỗi đêm':unit==='suất/buổi'?'Số suất ăn':'Số lượng ('+unit+')';
    return `<div class="paid-service-row">
     <label class="paid-service-choice"><input type="checkbox" name="addon-${x.dichvu_id}">
      <span><b>${esc(x.ten)}</b><small>${money(x.don_gia)} / ${esc(unit)} · chỉ tính khi chọn</small></span>
     </label>
     <div class="paid-service-quantity"><label>${detail}</label><input type="number" min="1" max="99" step="1" value="${Number(x.so_luong)||1}" name="qty-${x.dichvu_id}" data-addon-qty="${x.dichvu_id}" data-price="${Number(x.don_gia)}" data-unit="${esc(unit)}" disabled></div>
    </div>`;
   }).join('')}</section>`).join(''):'<div class="empty">Chưa có dịch vụ bổ sung đang kinh doanh.</div>';
  openModal(`Chọn dịch vụ · Phòng ${s.phong.so_phong}`,`
   <form id="customer-book-form">
    <div class="invoice-summary" style="margin-bottom:16px">
     <div class="summary-row"><span>Số đêm</span><b>${p.so_dem}</b></div>
     <div class="summary-row"><span>Tiền phòng</span><b>${money(p.tien_phong_du_kien)}</b></div>
     <div class="summary-row"><span>Phụ phí mùa cao điểm${peakRateText(p)?` (${esc(peakRateText(p))})`:''}</span><b>${money(p.tien_phu_phi_mua_cao_diem)}</b></div>
     <div class="summary-row total"><span>Tiền phòng + phụ phí</span><b>${money(p.tong_tien_phong_va_phu_phi)}</b></div>
    </div>
    <h4 class="service-section-title">Dịch vụ mặc định miễn phí</h4>
    <p class="muted service-section-note">Các dịch vụ được chọn sẵn. Bạn có thể bỏ chọn hoặc thay đổi số lượng nhận.</p>
    ${defaultMarkup}
    <h4 class="service-section-title paid-title">Dịch vụ bổ sung tính phí</h4>
    <p class="muted service-section-note">Không có dịch vụ nào được chọn sẵn. Chỉ dịch vụ bạn tích chọn mới được tính vào hóa đơn.</p>
    ${addonMarkup}
    <div class="paid-service-total"><span>Tạm tính dịch vụ bổ sung</span><b id="addon-estimate">0 ₫</b></div>
    <p class="muted service-section-note">Giường phụ được tính theo số giường mỗi đêm × số đêm lưu trú. Các dịch vụ khác tính theo số lượng bạn chọn.</p>
    <div class="form-actions"><button type="button" class="btn btn-secondary" data-close>Quay lại</button><button class="btn btn-primary">Xác nhận đặt phòng</button></div>
   </form>`);
  const form=$('#customer-book-form');
  const updateAddonTotal=()=>{
   let total=0;
   addons.forEach(x=>{
    const checked=form.querySelector(`[name="addon-${x.dichvu_id}"]`)?.checked;
    const qty=form.querySelector(`[name="qty-${x.dichvu_id}"]`);
    if(!qty)return;
    qty.disabled=!checked;
    if(checked){let amount=Math.max(1,Number(qty.value)||1);if(qty.dataset.unit==='giường/đêm')amount*=Number(p.so_dem||1);total+=amount*Number(x.don_gia||0);}
   });
   const output=$('#addon-estimate');if(output)output.textContent=money(total);
  };
  form.addEventListener('change',updateAddonTotal);
  form.addEventListener('input',updateAddonTotal);
  updateAddonTotal();
  form.onsubmit=async e=>{
   e.preventDefault();
   const f=new FormData(form);
   const selectedDefaults=defaults.filter(x=>f.has(`service-${x.dichvu_id}`)).map(x=>({dichvu_id:x.dichvu_id,so_luong:Number(f.get(`qty-${x.dichvu_id}`)||1)}));
   const selectedAddons=addons.filter(x=>f.has(`addon-${x.dichvu_id}`)).map(x=>({dichvu_id:x.dichvu_id,so_luong:Number(f.get(`qty-${x.dichvu_id}`)||1)}));
   const dich_vu=[...selectedDefaults,...selectedAddons];
   try{
    const r=await api('/api/customer/bookings',{method:'POST',body:JSON.stringify({phong_id:roomId,ngay_nhan:dates.ngay_nhan,ngay_tra:dates.ngay_tra,dich_vu})});
    closeModal();
    toast(`Đặt phòng thành công · Booking #${r.booking_id} · Dịch vụ ${money(r.tong_tien_dich_vu||0)}`);
    go('my-bookings');
   }catch(x){toast(x.message,'error');}
  };
 }catch(e){toast(e.message,'error');}
}
async function myBookings(){
 const c=$('#content');
 c.innerHTML=`<div class="page-heading"><div><div class="eyebrow">MY RESERVATIONS</div><h1>Booking của tôi</h1><p>Theo dõi trạng thái đặt phòng, dịch vụ và yêu cầu thanh toán.</p></div><button class="btn btn-primary" id="find-room">＋ Đặt phòng mới</button></div><div id="my-bookings" class="loading-line">Đang tải…</div>`;
 $('#find-room').onclick=()=>go('customer-home');
 try{
  const r=await api('/api/customer/bookings');const rows=r.bookings||[];
  $('#my-bookings').innerHTML=rows.length?`<div class="grid">${rows.map(b=>{
   const editable=['CHO_XAC_NHAN','DANG_O'].includes(b.trang_thai);
   return `<article class="panel"><div class="panel-head"><div><div class="eyebrow">BOOKING #${b.booking_id}</div><h3 class="panel-title">Phòng ${esc(b.so_phong)} · ${esc(b.loai_phong)}</h3></div>${badge(b.trang_thai)}</div><div class="grid booking-cost-grid"><div><small class="muted">Thời gian lưu trú</small><p><b>${dateText(b.ngay_nhan)} → ${dateText(b.ngay_tra)}</b></p></div><div><small class="muted">Tiền phòng</small><p><b>${money(b.tien_phong_du_kien)}</b></p></div><div><small class="muted">Phụ phí mùa cao điểm</small><p><b>${money(b.tien_phu_phi_mua_cao_diem)}</b></p></div><div><small class="muted">Tiền dịch vụ</small><p><b>${money(b.tong_tien_dich_vu??0)}</b></p></div><div class="booking-cost-total"><small>Tổng dự kiến</small><p><b>${money(Number(b.tien_phong_du_kien||0)+Number(b.tien_phu_phi_mua_cao_diem||0)+Number(b.tong_tien_dich_vu||0))}</b></p></div></div><div class="actions" style="margin-top:12px">${editable?`<button class="btn btn-outline btn-sm" data-edit-services="${b.booking_id}">＋ / − Chỉnh sửa dịch vụ</button>`:((['CHO_XAC_NHAN','DANG_O'].includes(b.trang_thai)&&Number(b.da_thanh_toan||0)>0)?'<small class="muted">Booking đã thanh toán; vui lòng liên hệ lễ tân để ghi nhận dịch vụ phát sinh.</small>':'')}${['DA_XAC_NHAN','DANG_O','HOAN_THANH'].includes(b.trang_thai)?`<button class="btn btn-primary btn-sm" data-pay-booking="${b.booking_id}">Thanh toán / Hóa đơn</button>`:''}${!['DA_HUY','HOAN_THANH'].includes(b.trang_thai)?`<button class="btn btn-danger btn-sm" data-cancel-booking="${b.booking_id}">Hủy Booking</button>`:''}</div></article>`;
  }).join('')}</div>`:'<div class="empty panel">Bạn chưa có Booking nào. Hãy tìm phòng để bắt đầu.</div>';
  $$('[data-pay-booking]').forEach(b=>b.onclick=()=>customerPay(Number(b.dataset.payBooking)));
  $$('[data-cancel-booking]').forEach(b=>b.onclick=()=>cancelCustomerBooking(Number(b.dataset.cancelBooking)));
  $$('[data-edit-services]').forEach(b=>b.onclick=()=>editCustomerBookingServices(Number(b.dataset.editServices)));
 }catch(e){$('#my-bookings').innerHTML=`<div class="empty">${esc(e.message)}</div>`;}
}

async function editCustomerBookingServices(bookingId){
 try{
  const data=await api(`/api/customer/bookings/${bookingId}/services`);
  if(!data.editable){toast('Booking đã thanh toán hoặc không ở trạng thái được chỉnh sửa.','error');return;}
  const key=s=>`${s.ten}::${Number(s.don_gia)}::${s.loai_dichvu}`;
  const selected=new Map();(data.current_services||[]).forEach(s=>selected.set(key(s),Number(s.so_luong||1)));
  const options=data.options||[];
  const body=`<p class="muted">Bạn có thể thêm hoặc bỏ chọn dịch vụ. Giá sẽ được tính lại ngay; dịch vụ miễn phí có đơn giá 0đ. Nếu đã có QR chờ thanh toán, yêu cầu cũ sẽ bị vô hiệu hóa sau khi lưu.</p><div class="service-edit-list">${options.map(s=>{const qty=selected.get(key(s));return `<label class="service-edit-row"><input type="checkbox" data-booking-service="${s.dichvu_id}" ${qty!==undefined?'checked':''}><span class="service-edit-name"><b>${esc(s.ten)}</b><small>${s.loai_dichvu==='MAC_DINH'?'Mặc định · Miễn phí':esc(s.nhom_dich_vu||'Dịch vụ bổ sung')} · ${money(s.don_gia)} / ${esc(s.don_vi_tinh||'lần')}</small></span><input aria-label="Số lượng ${esc(s.ten)}" class="service-edit-qty" type="number" min="1" max="99" value="${qty??1}" data-service-qty="${s.dichvu_id}" ${qty===undefined?'disabled':''}></label>`;}).join('')||'<div class="empty">Hiện không có dịch vụ khả dụng cho phòng này.</div>'}</div><div class="service-edit-total"><span>Tổng dịch vụ mới</span><b id="service-edit-total">0 ₫</b></div><div class="form-actions"><button type="button" class="btn btn-secondary" data-close>Đóng</button><button type="button" class="btn btn-primary" id="save-booking-services">Lưu dịch vụ</button></div>`;
  openModal(`Dịch vụ Booking #${bookingId}`,body);
  const recalc=()=>{let total=0;$$('[data-booking-service]').forEach(ch=>{const id=ch.dataset.bookingService;const option=options.find(x=>String(x.dichvu_id)===id);const qty=$(`[data-service-qty="${id}"]`);if(ch.checked&&option&&qty)total+=Number(option.don_gia||0)*Math.max(1,Number(qty.value||1));});$('#service-edit-total').textContent=money(total);};
  $$('[data-booking-service]').forEach(ch=>{ch.onchange=()=>{$(`[data-service-qty="${ch.dataset.bookingService}"]`).disabled=!ch.checked;recalc();};});
  $$('[data-service-qty]').forEach(q=>q.oninput=recalc);recalc();
  $('#save-booking-services').onclick=async()=>{const services=$$('[data-booking-service]:checked').map(ch=>({dichvu_id:Number(ch.dataset.bookingService),so_luong:Number($(`[data-service-qty="${ch.dataset.bookingService}"]`).value)}));if(services.some(x=>!Number.isInteger(x.so_luong)||x.so_luong<1||x.so_luong>99)){toast('Số lượng dịch vụ phải từ 1 đến 99.','error');return;}try{const result=await api(`/api/customer/bookings/${bookingId}/services`,{method:'PUT',body:JSON.stringify({services})});closeModal();toast(`Đã cập nhật dịch vụ. Tổng dự kiến: ${money(result.tong_tien_du_kien)}`);myBookings();}catch(e){toast(e.message,'error');}};
 }catch(e){toast(e.message,'error');}
}
async function cancelCustomerBooking(id){if(!confirm(`Bạn muốn hủy Booking #${id}?`))return;try{await api(`/api/customer/bookings/${id}/cancel`,{method:'POST',body:'{}'});toast('Đã gửi yêu cầu hủy Booking.');myBookings();}catch(e){toast(e.message,'error');}}
async function customerPay(id){
 let qrAvailable=false,qrMessage='Thanh toán QR chưa được cấu hình tài khoản nhận tiền.';
 try{const methods=await api('/api/customer/payment-methods');qrAvailable=Boolean(methods.qr_available);qrMessage=methods.qr_message||qrMessage;}
 catch(error){qrAvailable=false;qrMessage='Không kiểm tra được cấu hình QR. Bạn vẫn có thể chọn tiền mặt hoặc thẻ.';}
 const qrOption=qrAvailable
  ?'<option value="CHUYEN_KHOAN">Chuyển khoản QR</option>'
  :'<option value="CHUYEN_KHOAN" disabled>Chuyển khoản QR (chưa cấu hình)</option>';
 const defaultMethod=qrAvailable?'CHUYEN_KHOAN':'TIEN_MAT';
 const guidance=qrAvailable
  ?'Booking cần được khách sạn xác nhận trước khi yêu cầu thanh toán.'
  :`${esc(qrMessage)} Chọn tiền mặt hoặc thẻ để tiếp tục. Muốn bật QR, hãy cấu hình tài khoản nhận tiền trong file .env rồi khởi động lại API.`;
 openModal(`Thanh toán Booking #${id}`,`<form id="customer-pay-form"><div class="field"><label>Phương thức thanh toán</label><select name="method">${qrOption}<option value="TIEN_MAT" ${defaultMethod==='TIEN_MAT'?'selected':''}>Tiền mặt tại quầy</option><option value="THE">Thẻ</option></select></div><p class="muted" style="font-size:11px;line-height:1.6;margin-top:12px">${guidance}</p><div class="form-actions"><button type="button" class="btn btn-secondary" data-close>Đóng</button><button type="submit" class="btn btn-primary">Tạo yêu cầu thanh toán</button></div></form>`);
 const form=$('#customer-pay-form');
 form.onsubmit=async e=>{
  e.preventDefault();
  if(form.dataset.submitting==='1')return;
  const method=new FormData(form).get('method');
  const submit=form.querySelector('button[type="submit"]');
  form.dataset.submitting='1';submit.disabled=true;submit.textContent='Đang xử lý…';
  try{
   const r=await api(`/api/customer/bookings/${id}/payment`,{method:'POST',body:JSON.stringify({method})});
   closeModal();
   if(method==='CHUYEN_KHOAN'&&r.invoice?.pay_id){await showQr(r.invoice.pay_id);}
   else{toast(r.message||'Đã tạo yêu cầu thanh toán.');myBookings();}
  }catch(x){toast(x.message,'error');}
  finally{form.dataset.submitting='0';if(submit.isConnected){submit.disabled=false;submit.textContent='Tạo yêu cầu thanh toán';}}
 };
}
async function showQr(payId){try{const q=await api(`/api/customer/payments/${payId}/qr`);openModal(`Thanh toán QR · Pay #${payId}`,`<div style="display:grid;justify-items:center;gap:10px;text-align:center"><h3 style="font:800 22px Manrope;margin:0">${money(q.amount)}</h3><p class="muted" style="font-size:12px">Ngân hàng: ${esc(q.bank_code)} · ${esc(q.account_name)}</p><p class="muted" style="font-size:12px">Số tài khoản: <b>${esc(q.account_number)}</b></p><img class="qr-img" src="${esc(q.qr_url)}" alt="QR thanh toán"><div class="badge blue">Nội dung: ${esc(q.payment_code)}</div><p class="muted" style="font-size:11px">Giữ nguyên nội dung chuyển khoản để hệ thống tự đối soát.</p><button class="btn btn-outline" id="check-pay-status">Kiểm tra trạng thái thanh toán</button></div>`);$('#check-pay-status').onclick=async()=>{try{const s=await api(`/api/customer/payments/${payId}/status`);toast(`Trạng thái: ${s.payment.status}`);if(s.payment.status==='THANH_CONG'){closeModal();myBookings();}}catch(e){toast(e.message,'error');}};}catch(e){toast(e.message,'error');}}
async function myInvoices(){const c=$('#content');c.innerHTML=`<div class="page-heading"><div><div class="eyebrow">MY DOCUMENTS</div><h1>Hóa đơn của tôi</h1><p>Tra cứu hóa đơn và chi tiết các khoản thanh toán.</p></div></div><div id="my-invoices" class="loading-line">Đang tải…</div>`;try{const r=await api('/api/customer/invoices'),rows=r.invoices||[];$('#my-invoices').innerHTML=rows.length?`<div class="table-panel"><div class="table-scroll"><table><thead><tr><th>Hóa đơn</th><th>Booking</th><th>Phòng</th><th>Tiền phòng</th><th>Phụ phí mùa cao điểm</th><th>Dịch vụ</th><th>Tổng tiền</th><th>Thanh toán</th></tr></thead><tbody>${rows.map(x=>`<tr><td>#${x.hoa_don_id}</td><td>#${x.booking_id}</td><td>${esc(x.so_phong)}</td><td>${money(x.tien_phong)}</td><td>${money(x.tien_phu_phi_mua_cao_diem)}</td><td>${money(x.tien_dich_vu)}</td><td><b>${money(x.tong_tien)}</b></td><td>${badge(x.trang_thai_thanh_toan)}</td></tr>`).join('')}</tbody></table></div></div>`:'<div class="empty panel">Chưa có hóa đơn.</div>';}catch(e){$('#my-invoices').innerHTML=`<div class="empty">${esc(e.message)}</div>`;}}
async function init(){if(!state.token){authScreen();return;}try{const r=await api('/api/auth/me');state.user=r.user||state.user;renderShell();}catch(e){state.token='';state.user=null;localStorage.removeItem('hotel_token');localStorage.removeItem('hotel_user');authScreen();}}
window.addEventListener('DOMContentLoaded',init);
