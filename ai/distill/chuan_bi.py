"""Bước 1: dựng dữ liệu chưng cất (SFT trên câu trả lời của mô hình thầy) từ gói xuất ViBlind-VQA.

Đầu vào là một gói `xuat_distill_vN/` (messages_{train,test}.jsonl, ảnh nằm ở thư mục cha của gói).
Đầu ra (thư mục --ra):
  train.jsonl, test.jsonl   mỗi dòng một hội thoại: {id, nhom, anh (đường tuyệt đối), messages}
                            messages = [{role, content: str, loai?}], lượt trợ lý giữ nhãn `loai` để sau này
                            tính loss theo đoạn (trọng số theo loai) mà không phải dựng lại dữ liệu.
  thong_tin.json            số hội thoại / lượt theo loai, md5 của gói để biết đợt dữ liệu nào đã dùng.

Chạy:  python -X utf8 chuan_bi.py --goi E:\\dataset_khiem_thi\\viblind_vqa\\xuat_distill_v3 --ra D:\\sgbe-train\\distill\\v3
"""
import argparse
import collections
import hashlib
import json
import random
from pathlib import Path


def doc(p):
    return [json.loads(l) for l in open(p, encoding='utf-8') if l.strip()]


def chuyen(x, goc_anh, bo_loai):
    """Gói HF chat -> dạng phẳng; bỏ lượt có loai trong bo_loai (kèm câu hỏi của nó)."""
    anh = (goc_anh / x['images'][0]).resolve()
    msgs, ms = [], x['messages']
    for i, m in enumerate(ms):
        text = m['content'] if isinstance(m['content'], str) else ''.join(
            c.get('text', '') for c in m['content'] if c.get('type') == 'text')
        if m['role'] == 'assistant':
            if m.get('loai') in bo_loai:
                msgs.pop()  # bỏ câu hỏi vừa thêm
                continue
            msgs.append({'role': 'assistant', 'content': text, 'loai': m.get('loai', '')})
        else:
            msgs.append({'role': m['role'], 'content': text})
    if not any(m['role'] == 'assistant' for m in msgs):
        return None
    return {'id': x['id'], 'nhom': x.get('nhom', ''), 'anh': str(anh), 'messages': msgs}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--goi', required=True, help='thư mục gói xuat_distill_vN')
    ap.add_argument('--ra', required=True)
    ap.add_argument('--anh-goc', default='', help='thư mục chứa anh/ (mặc định: thư mục cha của gói)')
    ap.add_argument('--them', nargs='*', default=[], help='gói bổ sung (chỉ lấy train), vd xuat_tong_hop của them_tong_hop.py')
    ap.add_argument('--bo-loai', nargs='*', default=[], help='bỏ các lượt có loai này')
    ap.add_argument('--cat-dau', type=float, default=0.0,
                    help='tỉ lệ hội thoại train được thêm một bản bắt đầu từ một câu hỏi sau (bỏ lượt trước), '
                         'để mô hình không học lối tắt "câu hỏi đầu cụ thể = ảnh lỗi, phải từ chối"')
    ap.add_argument('--toi-da', type=int, default=0, help='chỉ lấy N hội thoại train (chạy thử)')
    ap.add_argument('--seed', type=int, default=2711)
    a = ap.parse_args()

    goi, ra = Path(a.goi), Path(a.ra)
    goc_anh = Path(a.anh_goc) if a.anh_goc else goi.parent
    ra.mkdir(parents=True, exist_ok=True)
    tt = {'goi': str(goi), 'md5': {}, 'bo_loai': a.bo_loai}
    for tap in ('train', 'test'):
        src = goi / f'messages_{tap}.jsonl'
        tt['md5'][src.name] = hashlib.md5(src.read_bytes()).hexdigest()
        ds = [y for y in (chuyen(x, goc_anh, set(a.bo_loai)) for x in doc(src)) if y]
        if tap == 'train':
            for g in map(Path, a.them):
                p = g / 'messages_train.jsonl'
                tt['md5'][str(p)] = hashlib.md5(p.read_bytes()).hexdigest()
                ds += [y for y in (chuyen(x, g.parent, set(a.bo_loai)) for x in doc(p)) if y]
        thieu = [y['anh'] for y in ds if not Path(y['anh']).exists()]
        if thieu:
            raise SystemExit(f'{tap}: thiếu {len(thieu)} ảnh, ví dụ {thieu[:3]}')
        if tap == 'train' and a.cat_dau:
            r = random.Random(a.seed + 1)
            them = []
            for y in ds:
                vt = [i for i, m in enumerate(y['messages']) if m['role'] == 'user'][1:]
                if vt and r.random() < a.cat_dau:
                    i = r.choice(vt)
                    them.append({**y, 'id': f"{y['id']}_cat{i}", 'messages': y['messages'][:1] + y['messages'][i:]})
            ds += them
            tt['cat_dau'] = {'ti_le': a.cat_dau, 'so_ban_them': len(them)}
        if tap == 'train':
            random.Random(a.seed).shuffle(ds)
            if a.toi_da:
                ds = ds[:a.toi_da]
        with open(ra / f'{tap}.jsonl', 'w', encoding='utf-8') as f:
            for y in ds:
                f.write(json.dumps(y, ensure_ascii=False) + '\n')
        dem = collections.Counter(m['loai'] for y in ds for m in y['messages'] if m['role'] == 'assistant')
        tt[tap] = {'hoi_thoai': len(ds), 'luot': sum(dem.values()), 'theo_loai': dict(sorted(dem.items()))}
        print(f'{tap}: {len(ds)} hội thoại, {sum(dem.values())} lượt trợ lý', flush=True)
    (ra / 'thong_tin.json').write_text(json.dumps(tt, ensure_ascii=False, indent=1), encoding='utf-8')


if __name__ == '__main__':
    main()
