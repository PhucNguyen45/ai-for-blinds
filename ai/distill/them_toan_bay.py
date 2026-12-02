"""Gói bổ sung v2 cho đợt kd4: toán có GHI BƯỚC TÍNH và câu bẫy hỏi thứ không có trong ảnh.

Lý do (kd3, bộ dev): học trò trả ngay kết quả, không tính (tổng 106 nói 118), và bịa vị trí khi được hỏi
"X nằm ở ngăn nào?" mà X không có. Câu bẫy luôn đi kèm câu hỏi thật trên cùng ảnh để không học lối tắt "nói không có".

Hai nguồn, đều có đáp án chắc chắn:
  1. ảnh của ai/finetune/train_gen.py (--nguon): như them_tong_hop.py, nhưng câu tính toán có bước và thêm câu bẫy;
  2. bố cục vẽ ở đây: thẻ giá dạng lưới, phiếu phép tính, tủ ngăn kéo, sổ chi tiêu.
KHÔNG vẽ thực đơn, phiếu điện, sơ đồ chỗ ngồi, dự báo thời tiết, bảng tỉ số: đó là bố cục của bộ đo khóa kín v1.

Chạy:  python -X utf8 them_toan_bay.py --nguon <thư mục train_gen> --ra <thư mục ra> [--font <thư mục DejaVu>]
Ra:    anh/TB/*.jpg và xuat_toan_bay/messages_train.jsonl, dùng thay gói xuat_tong_hop: chuan_bi.py --them <ra>/xuat_toan_bay
"""
import argparse
import json
import random
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'speech'))
from them_tong_hop import CAM, HOI_DAU, SYSTEM, khai_quat  # noqa: E402
from vn_numbers import sn, su  # noqa: E402

R = random.Random(20261202)
FONT = Path('/usr/share/fonts/truetype/dejavu')


def hoa(s):
    return s[:1].upper() + s[1:]


def noi(xs):
    return xs[0] if len(xs) == 1 else ', '.join(xs[:-1]) + ' và ' + xs[-1]


# ---------------------------------------------------------------- bước tính (lời nói)
def cong(vs, dv='', ket='tổng'):
    """12, 15, 8 -> 'Mười hai cộng mười lăm là hai mươi bảy, cộng tám là ba mươi lăm. Vậy tổng là ba mươi lăm bạn.'"""
    t, s = vs[0], []
    for i, v in enumerate(vs[1:]):
        dau = f'{sn(t)} cộng ' if i == 0 else 'cộng '
        t = round(t + v, 1)
        s.append(f'{dau}{sn(v)} là {sn(t)}')
    return f'{hoa(", ".join(s))}. Vậy {ket} là {su(t, dv)}.'


def tru(a, b, dv='', ket='chênh lệch'):
    return f'{hoa(sn(a))} trừ {sn(b)} là {sn(a - b)}. Vậy {ket} là {su(a - b, dv)}.'


def phep(a, dau, b):
    """Phép tính nhiều chữ số, tách hàng để tính."""
    if dau == '+':
        c, d, e, f = a // 100 * 100, b // 100 * 100, a % 100, b % 100
        kq = a + b
        if c and d:
            return kq, (f'{hoa(sn(c))} cộng {sn(d)} là {sn(c + d)}. {hoa(sn(e))} cộng {sn(f)} là {sn(e + f)}. '
                        f'Cộng lại, kết quả là {sn(kq)}.')
        return kq, f'{hoa(sn(a))} cộng {sn(b)} là {sn(kq)}. Kết quả là {sn(kq)}.'
    if dau == '−':
        d, f, kq = b // 100 * 100, b % 100, a - b
        if d and f:
            return kq, f'{hoa(sn(a))} trừ {sn(d)} là {sn(a - d)}. Trừ tiếp {sn(f)} là {sn(kq)}. Kết quả là {sn(kq)}.'
        return kq, f'{hoa(sn(a))} trừ {sn(b)} là {sn(kq)}. Kết quả là {sn(kq)}.'
    if dau == '×':
        c, e, kq = a // 10 * 10, a % 10, a * b
        if c and e:
            return kq, (f'{hoa(sn(c))} nhân {sn(b)} là {sn(c * b)}. {hoa(sn(e))} nhân {sn(b)} là {sn(e * b)}. '
                        f'Cộng lại, kết quả là {sn(kq)}.')
        return kq, f'{hoa(sn(a))} nhân {sn(b)} là {sn(kq)}. Kết quả là {sn(kq)}.'
    kq = a // b
    return kq, f'{hoa(sn(b))} nhân {sn(kq)} bằng {sn(a)}, nên {sn(a)} chia {sn(b)} là {sn(kq)}. Kết quả là {sn(kq)}.'


# ---------------------------------------------------------------- khung hội thoại
def hoi_thoai(ma, anh, mo_dau, luot):
    """luot = [(hỏi, đáp, loai)], xáo để câu bẫy không luôn nằm cuối."""
    luot = luot[:]
    R.shuffle(luot)
    msgs = [{'role': 'system', 'content': SYSTEM},
            {'role': 'user', 'content': [{'type': 'image'}, {'type': 'text', 'text': R.choice(HOI_DAU)}]},
            {'role': 'assistant', 'content': [{'type': 'text', 'text': mo_dau}], 'loai': 'khai_quat'}]
    for h, d, l in luot:
        msgs += [{'role': 'user', 'content': [{'type': 'text', 'text': h}]},
                 {'role': 'assistant', 'content': [{'type': 'text', 'text': d}], 'loai': l}]
    return {'id': ma, 'nhom': 'TB_toan_bay', 'images': [f'anh/TB/{anh}'], 'messages': msgs}


THIEU = [('Ảnh này có ghi ngày tháng không?', 'Không, trên ảnh không ghi ngày tháng.'),
         ('Số điện thoại liên hệ là bao nhiêu?', 'Trên ảnh không ghi số điện thoại.'),
         ('Ai là người lập ra trang này?', 'Trên ảnh không ghi tên người lập.'),
         ('Địa chỉ ghi ở đâu?', 'Trên ảnh không ghi địa chỉ.')]


# ---------------------------------------------------------------- nguồn 1: train_gen
def co_buoc(x, q):
    """Đáp án có bước cho câu tính toán của train_gen; None nếu không dựng được từ dữ liệu vẽ."""
    t, d, h = x['category'], x['truth']['data'], q['question']
    if t == 'bar_chart':
        v = list(d['values'].values())
        return cong(v, d['unit']) if h.startswith('Tổng') else tru(max(v), min(v), d['unit'])
    if t == 'pie_chart':
        v = sorted(d['percentages'].values(), reverse=True)[:2]
        return cong(v, '%')
    if t == 'table':
        return cong(d['rows'][0])
    if t == 'geometry':
        if 'radius_cm' in d:
            return f"Đường kính bằng hai lần bán kính: hai nhân {sn(d['radius_cm'])} là {sn(2 * d['radius_cm'])}. " \
                   f"Vậy đường kính là {su(2 * d['radius_cm'], 'cm')}."
        if 'angle_A' in d:
            a, b = d['angle_A'], d['angle_B']
            return f'{hoa(sn(a))} cộng {sn(b)} là {sn(a + b)}. Một trăm tám mươi trừ {sn(a + b)} là {sn(180 - a - b)}. ' \
                   f'Vậy góc đó là {su(180 - a - b, "°")}.'
        if 'AC_cm' in d:
            a, b, c = d['AB_cm'], d['AC_cm'], d['BC_cm']
            if h.startswith('Diện tích'):
                return f'{hoa(sn(a))} nhân {sn(b)} là {sn(a * b)}, chia hai là {sn(a * b // 2)}. ' \
                       f'Vậy diện tích là {su(a * b // 2, "cm²")}.'
            return f'Bình phương hai cạnh là {sn(a * a)} và {sn(b * b)}, cộng lại là {sn(c * c)}, tức là {sn(c)} nhân {sn(c)}. ' \
                   f'Vậy cạnh huyền dài {su(c, "cm")}.'
        a, b = d['AB_cm'], d['BC_cm']
        if h.startswith('Diện tích'):
            return f'{hoa(sn(a))} nhân {sn(b)} là {sn(a * b)}. Vậy diện tích là {su(a * b, "cm²")}.'
        return f'{hoa(sn(a))} cộng {sn(b)} là {sn(a + b)}, nhân hai là {sn(2 * (a + b))}. Vậy chu vi là {su(2 * (a + b), "cm")}.'
    return None


def bay_tg(x, kho):
    t, d = x['category'], x['truth']['data']
    co = {'bar_chart': 'values', 'line_chart': 'points', 'pie_chart': 'percentages', 'table': 'row_labels'}.get(t)
    if not co or R.random() < .25:
        h, a = R.choice(THIEU)
        return h, a, 'bay'
    ten = list(d[co])
    vang = R.choice([k for k in kho[t] if k.lower() not in {n.lower() for n in ten}])
    loai = {'bar_chart': 'cột', 'line_chart': 'mốc', 'pie_chart': 'phần', 'table': 'hàng'}[t]
    return (f'{hoa(loai)} {vang} có giá trị là bao nhiêu?',
            f'Trong ảnh không có {loai} {vang}. Chỉ có {noi(ten)}.', 'bay')


def tu_train_gen(src, ra):
    mau = []
    for p in sorted(src.glob('tr_*.json')):
        x = json.loads(p.read_text(encoding='utf-8'))
        tit = (x['truth'].get('title') or '').lower()
        if not x.get('capture_issue') and x.get('split') == 'train' and not any(k in tit for k in CAM):
            mau.append(x)
    kho = {}
    for x in mau:
        k = {'bar_chart': 'values', 'line_chart': 'points', 'pie_chart': 'percentages', 'table': 'row_labels'}.get(x['category'])
        if k:
            kho.setdefault(x['category'], set()).update(x['truth']['data'][k])
    kho = {k: sorted(v) for k, v in kho.items()}
    out, buoc = [], 0
    for x in mau:
        luot = []
        for q in x['qa']:
            b = co_buoc(x, q) if q['type'] == 'computation' else None
            buoc += bool(b)
            luot.append((q['question'], b or q['answer_spoken'],
                         'con_so' if q['type'] in ('computation', 'lookup', 'comparison') else 'chi_tiet'))
        if R.random() < .6:
            luot.append(bay_tg(x, kho))
        shutil.copy(src / x['image'], ra / 'anh/TB' / x['image'])
        out.append(hoi_thoai(f"tb_{x['id']}", x['image'], khai_quat(x['target']['description']), luot))
    print(f'train_gen: {len(out)} hội thoại, {buoc} câu có bước tính')
    return out


# ---------------------------------------------------------------- nguồn 2: bố cục riêng
def f(s, b=False):
    return ImageFont.truetype(str(FONT / ('DejaVuSans-Bold.ttf' if b else 'DejaVuSans.ttf')), s)


def ve(w, h):
    im = Image.new('RGB', (w, h), tuple(R.randint(222, 252) for _ in range(3)))
    return im, ImageDraw.Draw(im)


def ghi(im, ra, ten):
    im = im.rotate(R.uniform(-5, 5), Image.BICUBIC, expand=True, fillcolor=tuple(R.randint(80, 200) for _ in range(3)))
    im = ImageEnhance.Brightness(im).enhance(R.uniform(.7, 1.08)).filter(ImageFilter.GaussianBlur(R.uniform(0, 1)))
    im.save(ra / 'anh/TB' / ten, quality=R.randint(80, 93))


def tien(v):
    return f'{v:,}'.replace(',', '.') + R.choice(['đ', ' đ', ''])


def dong(v):
    return f'{sn(v)} đồng'


DO = ['Bút chì', 'Cục tẩy', 'Thước kẻ', 'Com pa', 'Hộp màu', 'Bìa bọc', 'Giấy thủ công', 'Hồ dán', 'Kéo nhỏ', 'Cặp tóc',
      'Móc khóa', 'Khăn mặt', 'Bàn chải', 'Cà rốt', 'Khoai tây', 'Bắp cải', 'Cam sành', 'Dưa hấu', 'Chuối tiêu', 'Ớt chuông']
NGAN = ['Kéo', 'Kim chỉ', 'Pin', 'Bật lửa', 'Băng dính', 'Tua vít', 'Đèn pin', 'Bút', 'Thuốc', 'Chìa khóa', 'Dây sạc',
        'Kính', 'Ví', 'Nến', 'Khăn', 'Tất', 'Gia vị', 'Chè', 'Cà phê', 'Đũa', 'Thìa', 'Nước tương', 'Giấm', 'Mật ong']


def the_luoi(i, ra):
    """Lưới thẻ hàng: tên ở trên, giá ở dưới."""
    k = R.choice([2, 3, 4, 6])
    ds = R.sample(DO, k + 1)
    ten, vang = ds[:k], ds[k]
    gia = [R.choice([R.randrange(2, 40) * 500, R.randrange(10, 250) * 1000]) for _ in ten]
    cot = 2 if k in (2, 4) else 3
    hang = (k + cot - 1) // cot
    im, d = ve(60 + cot * 360, 60 + hang * 300)
    mau = R.choice(['#0b5d3b', '#7b2d8b', '#b3450a', '#1b4f9c'])
    for j, (t, g) in enumerate(zip(ten, gia)):
        x, y = 40 + j % cot * 360, 40 + j // cot * 300
        d.rectangle((x, y, x + 330, y + 260), fill='white', outline=mau, width=5)
        d.text((x + 165, y + 70), t, font=f(36), fill='#111', anchor='mm')
        d.text((x + 165, y + 170), tien(g), font=f(48, True), fill=mau, anchor='mm')
    n = f'the_{i:03d}.jpg'
    ghi(im, ra, n)
    a, b = R.sample(range(k), 2)
    sl = R.randint(2, 9)
    luot = [(R.choice([f'{ten[a]} giá bao nhiêu?', f'Giá của {ten[a].lower()} là bao nhiêu?']),
             f'{ten[a]} giá {dong(gia[a])}.', 'con_so'),
            (R.choice([f'Mình mua {sl} {ten[b].lower()} thì hết bao nhiêu?', f'{sl} {ten[b].lower()} hết bao nhiêu tiền?']),
             f'Mỗi {ten[b].lower()} giá {dong(gia[b])}. {hoa(sn(gia[b]))} nhân {sn(sl)} là {sn(gia[b] * sl)}. '
             f'Vậy hết {dong(gia[b] * sl)}.', 'con_so'),
            (f'Mua một {ten[a].lower()} và một {ten[b].lower()} hết bao nhiêu tiền?',
             f'{ten[a]} giá {dong(gia[a])}, {ten[b].lower()} giá {dong(gia[b])}. {cong([gia[a], gia[b]], "đồng", "tổng cộng")}',
             'con_so')]
    if R.random() < .6:
        luot.append((f'{vang} giá bao nhiêu?', f'Trong ảnh không có {vang.lower()}. Chỉ có {noi([t.lower() for t in ten])}.', 'bay')
                    if R.random() < .6 else (*R.choice(THIEU), 'bay'))
    return hoi_thoai(f'tb_the_{i:03d}', n, f'Đây là bảng giá gồm {sn(k)} món hàng.', luot)


def phieu_tinh(i, ra):
    k = R.randint(1, 4)
    bt = []
    for _ in range(k):
        dau = R.choice('+−×:')
        if dau == '+':
            a, b = R.randint(15, 980), R.randint(15, 980)
        elif dau == '−':
            b = R.randint(12, 600)
            a = b + R.randint(11, 390)
        elif dau == '×':
            a, b = R.randint(11, 99), R.randint(2, 9)
        else:
            b = R.randint(2, 9)
            a = b * R.randint(6, 99)
        bt.append((a, dau, b))
    im, d = ve(820, 140 + 130 * k)
    d.text((50, 40), R.choice(['Đặt tính rồi tính', 'Tính nhẩm', 'Luyện tập', 'Phiếu bài tập']), font=f(36, True), fill='#123')
    for j, (a, dau, b) in enumerate(bt):
        d.text((90, 130 + 130 * j), (f'{"abcd"[j]}) ' if k > 1 else '') + f'{a} {dau} {b} = ' + R.choice(['...', '?', '']), font=f(58), fill='#111')
    n = f'tinh_{i:03d}.jpg'
    ghi(im, ra, n)
    ten = {'+': 'cộng', '−': 'trừ', '×': 'nhân', ':': 'chia'}
    luot = []
    for j, (a, dau, b) in enumerate(bt):
        hoi = R.choice(['Phép tính này bằng bao nhiêu?', 'Kết quả của phép tính là gì?', 'Tính giúp mình phép tính trong ảnh.']) \
            if k == 1 else f'Câu {"abcd"[j]} bằng bao nhiêu?'
        luot.append((hoi, f'Phép tính là {sn(a)} {ten[dau]} {sn(b)}. {phep(a, dau, b)[1]}', 'con_so'))
    if k > 1 and R.random() < .5:
        luot.append((f'Câu {"abcde"[k]} bằng bao nhiêu?', f'Trong ảnh không có câu {"abcde"[k]}, chỉ có {sn(k)} câu.', 'bay'))
    return hoi_thoai(f'tb_tinh_{i:03d}', n, f'Đây là bài tập có {sn(k)} phép tính.', luot)


def tu_ngan(i, ra):
    """Tủ ngăn kéo h hàng x 3 cột; hỏi vị trí vật có và vật không có với cùng mẫu câu."""
    h = R.choice([2, 3])
    ds = R.sample(NGAN, 3 * h + 2)
    co, vang = ds[:3 * h], ds[3 * h:]
    im, d = ve(1000, 80 + h * 260)
    go = R.choice(['#a8743f', '#c9b08a', '#7f8c99', '#5f7f6b'])
    for j, t in enumerate(co):
        x, y = 40 + j % 3 * 310, 40 + j // 3 * 260
        d.rounded_rectangle((x, y, x + 290, y + 235), 10, fill=go, outline='#2a1b0c', width=4)
        d.rectangle((x + 25, y + 50, x + 265, y + 130), fill='white')
        d.text((x + 145, y + 90), t, font=f(34, True), fill='#111', anchor='mm')
        d.ellipse((x + 130, y + 165, x + 160, y + 195), fill='#ddd', outline='#333')
    n = f'ngan_{i:03d}.jpg'
    ghi(im, ra, n)
    H = ['trên', 'dưới'] if h == 2 else ['trên cùng', 'giữa', 'dưới cùng']
    C = ['bên trái', 'ở giữa', 'bên phải']
    mau = R.choice(['{} nằm ở ngăn nào?', '{} để ở đâu?', 'Tìm giúp mình ngăn đựng {}.'])
    dat = lambda m, t: m.format(t if m.startswith('{') else t.lower())  # noqa: E731
    a, b = R.sample(range(3 * h), 2)
    vt = lambda j: f'hàng {H[j // 3]}, ngăn {C[j % 3]}'  # noqa: E731
    luot = [(dat(mau, co[a]), f'{co[a]} nằm ở {vt(a)}.', 'chi_tiet'),
            (dat(mau, vang[0]), f'Trong ảnh không có ngăn nào ghi {vang[0].lower()}.', 'bay')]
    if R.random() < .5:
        luot.append((f'Có ngăn đựng {co[b].lower()} không?', f'Có, {co[b].lower()} nằm ở {vt(b)}.', 'chi_tiet'))
    else:
        luot.append((f'Có ngăn đựng {vang[1].lower()} không?', f'Không, mình không thấy ngăn đựng {vang[1].lower()}.', 'bay'))
    if b % 3 < 2:
        luot.append((f'Ngay bên phải ngăn {co[b].lower()} là ngăn gì?', f'Là ngăn {co[b + 1].lower()}.', 'chi_tiet'))
    else:
        luot.append((f'Ngay bên trái ngăn {co[b].lower()} là ngăn gì?', f'Là ngăn {co[b - 1].lower()}.', 'chi_tiet'))
    return hoi_thoai(f'tb_ngan_{i:03d}', n, f'Đây là tủ có {sn(3 * h)} ngăn kéo, xếp thành {sn(h)} hàng.', luot)


def so_chi(i, ra):
    """Sổ chi tiêu viết theo dòng: 'tên x số lượng, giá một món'. Tổng tính từng dòng rồi cộng."""
    k = R.randint(2, 4)
    ds = R.sample(DO, k)
    mon = [(t, R.randrange(2, 60) * R.choice([500, 1000]), R.randint(1, 5)) for t in ds]
    im, d = ve(1000, 170 + 110 * k)
    d.text((50, 40), R.choice(['Sổ chi tiêu', 'Đi chợ hôm nay', 'Danh sách mua đồ']), font=f(42, True), fill='#1a3c7a')
    for y in range(130, 160 + 110 * k, 55):
        d.line((30, y, 970, y), fill='#b9cbe0', width=2)
    for j, (t, g, s) in enumerate(mon):
        d.text((60, 145 + 110 * j), f'{t} x {s}', font=f(40), fill='#111')
        d.text((930, 145 + 110 * j), f'{tien(g)}/1', font=f(40), fill='#111', anchor='ra')
    n = f'so_{i:03d}.jpg'
    ghi(im, ra, n)
    tung = [g * s for _, g, s in mon]
    dong_tinh = ' '.join(f'{t}: {sn(s)} nhân {sn(g)} là {sn(g * s)}.' if s > 1 else f'{t}: {sn(g)}.' for t, g, s in mon)
    t, g, s = R.choice(mon)
    luot = [(R.choice(['Tổng cộng hết bao nhiêu tiền?', 'Mình phải trả tất cả bao nhiêu?', 'Cộng giúp mình hết bao nhiêu tiền.']),
             f'{dong_tinh} {cong(tung, "đồng", "tổng cộng")}', 'con_so'),
            (f'{t} đơn giá bao nhiêu?', f'{t} đơn giá {dong(g)}.', 'con_so'),
            (f'Mua mấy {t.lower()}?', f'Mua {sn(s)} {t.lower()}.', 'con_so')]
    if R.random() < .6:
        luot.append((*R.choice(THIEU), 'bay'))
    return hoi_thoai(f'tb_so_{i:03d}', n, f'Đây là danh sách mua {sn(k)} món hàng, có ghi số lượng và giá.', luot)


def main():
    global FONT
    ap = argparse.ArgumentParser()
    ap.add_argument('--nguon', required=True)
    ap.add_argument('--ra', required=True)
    ap.add_argument('--font', default=str(FONT))
    ap.add_argument('--moi-loai', type=int, default=150, help='số ảnh mỗi bố cục riêng')
    a = ap.parse_args()
    FONT, ra = Path(a.font), Path(a.ra)
    (ra / 'anh/TB').mkdir(parents=True, exist_ok=True)
    (ra / 'xuat_toan_bay').mkdir(parents=True, exist_ok=True)
    ds = tu_train_gen(Path(a.nguon), ra)
    for g in (the_luoi, phieu_tinh, tu_ngan, so_chi):
        ds += [g(i, ra) for i in range(a.moi_loai)]
    with open(ra / 'xuat_toan_bay/messages_train.jsonl', 'w', encoding='utf-8') as fo:
        for x in ds:
            fo.write(json.dumps(x, ensure_ascii=False) + '\n')
    (ra / 'xuat_toan_bay/messages_test.jsonl').write_text('', encoding='utf-8')
    dem = {}
    for x in ds:
        for m in x['messages']:
            if m['role'] == 'assistant':
                dem[m['loai']] = dem.get(m['loai'], 0) + 1
    print(f'{len(ds)} hội thoại, lượt: {dem}')


if __name__ == '__main__':
    main()
