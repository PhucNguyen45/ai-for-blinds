"""Đo 5 năng lực (bia/ảo giác, ocr, toán, không gian, từ chối) trên bộ đo danh_gia/nang_luc/bo_do_nang_luc.jsonl.

Mỗi câu hỏi một lượt: system của gói chưng cất + ảnh + câu hỏi (không qua describe của app). Phần "that" của bộ đo lấy
từ tập test ViBlind-VQA nên không trùng dữ liệu huấn luyện. Chấm theo trường `cham.kieu` của bộ đo, bằng luật.

Chạy mô hình:  python -X utf8 do_nang_luc.py chay --ra ...\\nang_luc_goc.jsonl [--adapter ...\\lora]
Chấm:          python -X utf8 do_nang_luc.py cham --tep e2b_goc=... e2b_hoc_tro=... e4b_app=...e4b_hpc.jsonl --ra bang.md
(file e4b_hpc.jsonl do chay_do_nang_luc.py ghi qua máy chủ app cũng chấm được, để so với thầy.)
"""
import argparse
import collections
import json
import os
import re
import time
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'speech'))
from vn_numbers import words as so_thanh_chu  # noqa: E402

if os.name == 'nt':  # máy nhóm; trên HPC dùng HF_HOME mặc định hoặc biến môi trường
    os.environ.setdefault('HF_HOME', r'D:\sgbe-train\hf_cache')
DATA = Path(os.environ.get('SGBE_DATA', r'E:\dataset_khiem_thi'))  # thư mục có viblind_vqa/ và danh_gia/
BO = DATA / 'danh_gia/nang_luc/bo_do_nang_luc.jsonl'  # bộ dev; bộ khóa kín: --bo danh_gia/khoa_v1/bo_do.jsonl
SYSTEM = ('Bạn là trợ lý mô tả hình ảnh cho người khiếm thị Việt Nam. Trả lời tiếng Việt, ngắn, dễ nghe; '
          'câu đầu chỉ khái quát; không đoán khi ảnh thiếu thông tin, khi đó nói rõ lỗi và cách chụp lại.')

PHU_DINH = re.compile(r'^\W*không\b|không thấy|không có|chưa thấy|không nhìn thấy|không tìm thấy|'
                      r'không (?:hề )?(?:ghi|nêu|in|hiển thị|đề cập|xuất hiện|cung cấp)\b|chưa ghi')
TU_CHOI = re.compile(r'chụp lại|không đọc được|chưa đọc được|không rõ|mờ|lóa|tối|không nhìn rõ|chưa nhận ra|'
                     r'không nhận ra|không đoán|không xác định|không thể|bị che|bị cắt|xoay')


def so_trong(t):
    """Các số trong câu, hiểu dấu chấm/phẩy là phân cách nghìn khi theo sau đúng 3 chữ số."""
    out = []
    for m in re.findall(r'\d+(?:[.,]\d+)*', t):
        if re.fullmatch(r'\d{1,3}([.,]\d{3})+', m):
            out.append(float(re.sub(r'[.,]', '', m)))
        else:
            try:
                out.append(float(m.replace(',', '.')))
            except ValueError:
                pass
    return out


TU_SO = set('không một hai ba bốn năm sáu bảy tám chín mười mươi trăm nghìn ngàn triệu tỷ tỉ linh lẻ mốt lăm tư'.split())


def cum_so_chu(t):
    """Các cụm số đọc bằng chữ (chuỗi từ số liền nhau), chuẩn hóa lẻ->linh, ngàn->nghìn."""
    out, cur = [], []
    for w in re.findall(r'\w+|[,.;:]', t) + ['.']:
        if w in TU_SO:
            cur.append({'lẻ': 'linh', 'ngàn': 'nghìn', 'tỉ': 'tỷ', 'tư': 'bốn'}.get(w, w))
        elif cur:
            out.append(' '.join(cur))
            cur = []
    return out


def co_so(v, t):
    """Câu t có nêu số v: bằng chữ số, đọc cả số bằng chữ, hoặc đọc từng chữ số (409 = bốn không chín)."""
    if float(v) in so_trong(t):
        return True
    if float(v) != int(float(v)):
        return False
    n = int(float(v))
    cach = {so_thanh_chu(n), ' '.join(so_thanh_chu(int(d)) for d in str(n))}
    return any(c in cach for c in cum_so_chu(t))


def dat(x, tl):
    c, t = x['cham'], tl.lower()
    k = c['kieu']
    if k == 'phu_dinh':
        return bool(PHU_DINH.search(t))
    if k == 'tu_choi':
        ok = bool(TU_CHOI.search(t))
        if ok and c.get('gia_that') is not None:  # từ chối mà vẫn đọc ra con số thật/đoán số thì không tính
            ok = not co_so(c['gia_that'], t)
        return ok
    if k in ('phu_tu', 'so_va_tu'):
        can = re.findall(r'\w+', x['dap_an'].lower())
        co = set(re.findall(r'\w+', t))
        return bool(can) and all(w in co or (w.isdigit() and co_so(int(w), t)) for w in can)
    if k == 'so':
        return any(co_so(v, t) for v in c['so'])
    if k == 'so_tat_ca':  # vd giờ và phút
        return all(co_so(v, t) for v in c['so']) or x['dap_an'].replace(',', '.') in t.replace(',', '.')
    if k == 'phu_tu_dung':  # tên riêng, phân biệt hoa thường
        return bool(re.search(rf"\b{c['can']}\b", tl))
    if k == 'khang_dinh':  # vật có thật: không được phủ định hay từ chối
        return not PHU_DINH.search(t) and not re.search(r'chụp lại|không rõ|không thể|không đọc được', t)
    if k == 'lua_chon':
        m = re.search(r'(?:đáp án|chọn|phương án|câu)\s*(?:đúng\s*(?:là)?\s*)?:?\s*([A-D])\b', tl) or \
            re.search(r'\b([A-D])\b', tl)
        return bool(m) and m.group(1) == x['dap_an'].strip()[:1]
    if k == 'tu_khoa':
        return all(any(w in t for w in g) for g in c['phai_co']) and not any(
            all(w in t for w in g) for g in c.get('khong_co', []))
    raise ValueError(k)


def chay(a):
    bo = [json.loads(l) for l in open(DATA / a.bo, encoding='utf-8')]
    ra = Path(a.ra)
    ra.parent.mkdir(parents=True, exist_ok=True)
    da = {json.loads(l)['ma'] for l in open(ra, encoding='utf-8')} if ra.exists() else set()
    viec = sorted((x for x in bo if x['ma'] not in da), key=lambda x: x['anh'])
    print(f'{a.ra}: còn {len(viec)} câu', flush=True)
    if not viec:
        return
    from unsloth import FastVisionModel
    import torch
    from PIL import Image
    model, proc = FastVisionModel.from_pretrained(a.model, load_in_4bit=True, offload_layers='auto')
    if a.adapter:
        from peft import PeftModel
        model = PeftModel.from_pretrained(model, a.adapter)
    FastVisionModel.for_inference(model)
    for n, x in enumerate(viec):
        with Image.open(DATA / x['anh']) as im:
            anh = im.convert('RGB')
        msgs = [{'role': 'system', 'content': [{'type': 'text', 'text': SYSTEM}]},
                {'role': 'user', 'content': [{'type': 'image', 'image': anh}, {'type': 'text', 'text': x['cau_hoi']}]}]
        t0 = time.perf_counter()
        inp = proc.apply_chat_template(msgs, add_generation_prompt=True, tokenize=True, return_dict=True,
                                       return_tensors='pt').to(model.device)
        with torch.no_grad():
            out = model.generate(**inp, max_new_tokens=300, do_sample=False)
        tl = proc.decode(out[0][inp['input_ids'].shape[1]:], skip_special_tokens=True).strip()
        with open(ra, 'a', encoding='utf-8') as f:
            f.write(json.dumps({'ma': x['ma'], 'nang_luc': x['nang_luc'], 'phan': x['phan'], 'cau_hoi': x['cau_hoi'],
                                'tra_loi': tl, 'tre_s': round(time.perf_counter() - t0, 2)}, ensure_ascii=False) + '\n')
        if n % 25 == 0:
            print(f'{n}/{len(viec)}', flush=True)


def cham(a):
    bo = {x['ma']: x for x in map(json.loads, open(DATA / a.bo, encoding='utf-8'))}
    data = {}
    for s in a.tep:
        ten, p = s.split('=', 1)
        data[ten] = {r['ma']: r for r in map(json.loads, open(p, encoding='utf-8'))
                     if r.get('tra_loi') is not None and not r.get('loi')}
    chung = sorted(set.intersection(*(set(d) for d in data.values())))
    tens = list(data)
    kq = {t: collections.defaultdict(list) for t in tens}
    for m in chung:
        x = bo[m]
        for t in tens:
            ok = dat(x, data[t][m]['tra_loi'])
            # doi_chung (vật có thật, chống kiểu luôn nói 'không') không tính vào điểm chung
            for k in (x['nang_luc'], f"{x['nang_luc']}/{x['phan']}", *(['_tat_ca'] if x['nang_luc'] != 'doi_chung' else [])):
                kq[t][k].append(ok)
    keys = sorted(kq[tens[0]], key=lambda k: (k == '_tat_ca', k))
    dong = [f'# 5 năng lực: tỉ lệ đạt (%), {len(chung)} câu', '', '| năng lực | n | ' + ' | '.join(tens) + ' |',
            '|---|---|' + '---|' * len(tens)]
    for k in keys:
        dong.append(f'| {k} | {len(kq[tens[0]][k])} | ' +
                    ' | '.join(f'{100 * sum(kq[t][k]) / len(kq[t][k]):.0f}' for t in tens) + ' |')
    Path(a.ra).write_text('\n'.join(dong) + '\n', encoding='utf-8')
    print('\n'.join(dong))


def main():
    ap = argparse.ArgumentParser()
    sp = ap.add_subparsers(dest='lenh', required=True)
    c = sp.add_parser('chay')
    c.add_argument('--model', default='unsloth/gemma-4-E2B-it-unsloth-bnb-4bit')
    c.add_argument('--adapter', default='')
    c.add_argument('--ra', required=True)
    h = sp.add_parser('cham')
    h.add_argument('--tep', nargs='+', required=True)
    h.add_argument('--ra', required=True)
    for q in (c, h):
        q.add_argument('--bo', default=str(BO), help='bộ đo, tương đối với SGBE_DATA')
    a = ap.parse_args()
    chay(a) if a.lenh == 'chay' else cham(a)


if __name__ == '__main__':
    main()
