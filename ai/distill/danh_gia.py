"""Bước 3: cho mô hình (E2B gốc hoặc E2B + LoRA chưng cất) trả lời các lượt của tập test để so với câu trả lời thầy.

Mỗi lượt được hỏi với lịch sử ĐÚNG như dữ liệu (các lượt trước dùng câu trả lời tham chiếu), nên từng lượt chấm độc
lập, không bị lỗi lượt trước kéo theo. Lấy mẫu phân tầng theo `loai` (--so-luot, 0 = toàn bộ test).
Chạy lại thì bỏ qua lượt đã có trong file ra.

Chạy:  python -X utf8 danh_gia.py --test D:\\sgbe-train\\distill\\v3\\test.jsonl --ra ...\\goc.jsonl --so-luot 200
       python -X utf8 danh_gia.py --test ... --adapter ...\\lora --ra ...\\hoc_tro.jsonl --so-luot 200
"""
import argparse
import collections
import json
import os
import random
import time
from pathlib import Path

if os.name == 'nt':  # máy nhóm; trên HPC dùng HF_HOME mặc định hoặc biến môi trường
    os.environ.setdefault('HF_HOME', r'D:\sgbe-train\hf_cache')


def chon_luot(ds, so_luot, seed):
    """Danh sách (chỉ số hội thoại, chỉ số message trợ lý), phân tầng theo loai, mỗi loai ít nhất 10 lượt."""
    theo = collections.defaultdict(list)
    for i, x in enumerate(ds):
        for j, m in enumerate(x['messages']):
            if m['role'] == 'assistant':
                theo[m['loai']].append((i, j))
    tong = sum(len(v) for v in theo.values())
    if not so_luot or so_luot >= tong:
        return sorted(p for v in theo.values() for p in v)
    r = random.Random(seed)
    chon = []
    for k in sorted(theo):
        v = theo[k]
        n = min(len(v), max(10, round(so_luot * len(v) / tong)))
        chon += r.sample(v, n)
    return sorted(chon)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--model', default='unsloth/gemma-4-E2B-it-unsloth-bnb-4bit')
    ap.add_argument('--adapter', default='')
    ap.add_argument('--test', required=True)
    ap.add_argument('--ra', required=True)
    ap.add_argument('--so-luot', type=int, default=200)
    ap.add_argument('--seed', type=int, default=2711)
    ap.add_argument('--max-new', type=int, default=400)
    a = ap.parse_args()

    ds = [json.loads(l) for l in open(a.test, encoding='utf-8')]
    viec = chon_luot(ds, a.so_luot, a.seed)
    ra = Path(a.ra)
    ra.parent.mkdir(parents=True, exist_ok=True)
    da = set()
    if ra.exists():
        da = {(r['id'], r['j']) for r in map(json.loads, open(ra, encoding='utf-8'))}
    viec = [(i, j) for i, j in viec if (ds[i]['id'], j) not in da]
    print(f'{a.ra}: còn {len(viec)} lượt', flush=True)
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

    anh_cache = {}
    for n, (i, j) in enumerate(viec):
        x = ds[i]
        if x['anh'] not in anh_cache:
            anh_cache.clear()
            with Image.open(x['anh']) as im:
                anh_cache[x['anh']] = im.convert('RGB')
        msgs, co_anh = [], False
        for m in x['messages'][:j]:
            noi = [{'type': 'text', 'text': m['content']}]
            if m['role'] == 'user' and not co_anh:
                noi = [{'type': 'image', 'image': anh_cache[x['anh']]}] + noi
                co_anh = True
            msgs.append({'role': m['role'], 'content': noi})
        t0 = time.perf_counter()
        inp = proc.apply_chat_template(msgs, add_generation_prompt=True, tokenize=True, return_dict=True,
                                       return_tensors='pt').to(model.device)
        with torch.no_grad():
            out = model.generate(**inp, max_new_tokens=a.max_new, do_sample=False)
        tl = proc.decode(out[0][inp['input_ids'].shape[1]:], skip_special_tokens=True).strip()
        rec = {'id': x['id'], 'nhom': x['nhom'], 'j': j, 'loai': x['messages'][j]['loai'],
               'hoi': x['messages'][j - 1]['content'], 'tham_chieu': x['messages'][j]['content'],
               'tra_loi': tl, 'tre_s': round(time.perf_counter() - t0, 2)}
        with open(ra, 'a', encoding='utf-8') as f:
            f.write(json.dumps(rec, ensure_ascii=False) + '\n')
        if n % 20 == 0:
            print(f'{n}/{len(viec)} {rec["tre_s"]} s', flush=True)


if __name__ == '__main__':
    main()
