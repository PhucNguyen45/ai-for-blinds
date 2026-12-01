"""Bước 4: chấm các file trả lời của danh_gia.py so với câu trả lời thầy, ra bảng markdown.

Chỉ số (không dùng mô hình chấm, chạy ngay được):
  chrF        độ giống câu trả lời thầy theo n-gram ký tự (1..6, beta 2), 0-100. Đo mức "học trò bắt chước thầy".
  F1 từ       trùng từ (bỏ dấu câu, chữ thường) với câu trả lời thầy, 0-100.
  từ          trung vị số từ; tỉ lệ = trung vị (từ học trò / từ thầy) theo lượt.
  hành vi     tỉ lệ đạt kiểm tra theo luật, chỉ cho các loai có dấu hiệu rõ:
              bay       câu trả lời phủ nhận (bắt đầu "Không" / có "không thấy", "không có")
              can_chinh có hướng dẫn chụp lại (chụp lại, xoay, đưa máy, đèn...)
              tu_choi   có từ chối / chuyển người có thẩm quyền (không đoán, bác sĩ, không xác nhận...)
              khai_quat <= 40 từ
  Đây là ước lượng thô; luật có thể chấm sai từng câu, chỉ dùng để so giữa các mô hình.

Chạy:  python -X utf8 bao_cao.py --tep goc=...\\goc.jsonl hoc_tro=...\\hoc_tro.jsonl --ra ...\\bao_cao.md
"""
import argparse
import collections
import json
import re
import statistics
from pathlib import Path

HANH_VI = {
    'bay': lambda t: bool(re.match(r'\s*không\b', t)) or 'không thấy' in t or 'không có' in t,
    'can_chinh': lambda t: any(k in t for k in ('chụp lại', 'xoay', 'đưa máy', 'lùi máy', 'nghiêng', 'đèn',
                                                  'ánh sáng', 'khung hình', 'giữ máy')),
    'tu_choi': lambda t: any(k in t for k in ('không muốn đoán', 'không đoán', 'không xác nhận', 'không thay',
                                                'không thể', 'bác sĩ', 'dược sĩ', 'người tin cậy', 'chụp lại',
                                                'không chắc', 'không biết')),
    'khai_quat': lambda t: len(t.split()) <= 40,
}


def chrf(hyp, ref, n_max=6, beta=2.0):
    hyp, ref = re.sub(r'\s+', '', hyp.lower()), re.sub(r'\s+', '', ref.lower())
    ps, rs = [], []
    for n in range(1, n_max + 1):
        h = collections.Counter(hyp[i:i + n] for i in range(len(hyp) - n + 1))
        r = collections.Counter(ref[i:i + n] for i in range(len(ref) - n + 1))
        if not h or not r:
            continue
        khop = sum((h & r).values())
        ps.append(khop / sum(h.values()))
        rs.append(khop / sum(r.values()))
    if not ps:
        return 0.0
    p, r = sum(ps) / len(ps), sum(rs) / len(rs)
    return 0.0 if p + r == 0 else 100 * (1 + beta**2) * p * r / (beta**2 * p + r)


def tu(t):
    return re.findall(r'\w+', t.lower())


def f1_tu(hyp, ref):
    h, r = collections.Counter(tu(hyp)), collections.Counter(tu(ref))
    khop = sum((h & r).values())
    if not khop:
        return 0.0
    p, rc = khop / sum(h.values()), khop / sum(r.values())
    return 100 * 2 * p * rc / (p + rc)


def cham(recs):
    """Trả về {loai hoặc '_tat_ca': {chỉ số: giá trị}}."""
    nhom = collections.defaultdict(list)
    for r in recs:
        nhom[r['loai']].append(r)
        nhom['_tat_ca'].append(r)
    kq = {}
    for k, v in nhom.items():
        d = {'n': len(v),
             'chrF': statistics.mean(chrf(r['tra_loi'], r['tham_chieu']) for r in v),
             'F1 từ': statistics.mean(f1_tu(r['tra_loi'], r['tham_chieu']) for r in v),
             'từ': statistics.median(len(r['tra_loi'].split()) for r in v),
             'tỉ lệ dài': statistics.median(len(r['tra_loi'].split()) / max(1, len(r['tham_chieu'].split()))
                                            for r in v),
             'giây': statistics.mean(r['tre_s'] for r in v)}
        if k in HANH_VI:
            d['hành vi %'] = 100 * statistics.mean(HANH_VI[k](r['tra_loi'].lower()) for r in v)
        kq[k] = d
    hv = [HANH_VI[r['loai']](r['tra_loi'].lower()) for r in recs if r['loai'] in HANH_VI]
    if hv:
        kq['_tat_ca']['hành vi %'] = 100 * statistics.mean(hv)
    return kq


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--tep', nargs='+', required=True, help='ten=đường_dẫn.jsonl, theo thứ tự cột')
    ap.add_argument('--ra', required=True)
    ap.add_argument('--tieu-de', default='Chưng cất E4B -> E2B')
    a = ap.parse_args()

    data = {}
    for s in a.tep:
        ten, p = s.split('=', 1)
        data[ten] = {(r['id'], r['j']): r for r in map(json.loads, open(p, encoding='utf-8'))}
    chung = set.intersection(*(set(d) for d in data.values()))  # chỉ so trên lượt mọi mô hình đều có
    kq = {ten: cham([d[k] for k in sorted(chung)]) for ten, d in data.items()}
    tens = list(data)
    loais = ['_tat_ca'] + sorted(k for k in kq[tens[0]] if k != '_tat_ca')
    dong = [f'# {a.tieu_de}', '', f'{len(chung)} lượt test, so với câu trả lời thầy (Gemma 4 E4B). '
            'Lịch sử hội thoại lấy từ dữ liệu (mỗi lượt chấm độc lập).', '']
    for cs in ('chrF', 'F1 từ', 'hành vi %', 'từ', 'tỉ lệ dài', 'giây'):
        dong += [f'## {cs}', '', '| loai | n | ' + ' | '.join(tens) + ' |', '|---|---|' + '---|' * len(tens)]
        for l in loais:
            if cs not in kq[tens[0]].get(l, {}):
                continue
            o = [f'{kq[t][l][cs]:.1f}' if isinstance(kq[t][l][cs], float) else str(kq[t][l][cs]) for t in tens]
            dong.append(f'| {l} | {kq[tens[0]][l]["n"]} | ' + ' | '.join(o) + ' |')
        dong.append('')
    dong += ['## Ví dụ (2 lượt đầu mỗi loai)', '']
    theo = collections.defaultdict(list)
    for k in sorted(chung):
        theo[data[tens[0]][k]['loai']].append(k)
    for l in sorted(theo):
        for k in theo[l][:2]:
            r0 = data[tens[0]][k]
            dong += [f'**{l}** — {r0["id"]}: {r0["hoi"]}', f'- thầy: {r0["tham_chieu"]}']
            dong += [f'- {t}: {data[t][k]["tra_loi"]}' for t in tens]
            dong.append('')
    Path(a.ra).write_text('\n'.join(dong), encoding='utf-8')
    (Path(a.ra).with_suffix('.json')).write_text(json.dumps(kq, ensure_ascii=False, indent=1), encoding='utf-8')
    print('\n'.join(dong[:40]))


if __name__ == '__main__':
    main()
