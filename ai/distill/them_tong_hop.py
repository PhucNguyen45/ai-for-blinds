"""Gói bổ sung: ảnh tổng hợp SẠCH (biểu đồ, bảng, sơ đồ, hình học) có đáp án chắc chắn, từ ai/finetune/train_gen.py.

Lý do (02/12): đợt kd1 học quá tay mẫu từ chối, gặp biểu đồ sạch cũng trả "Ảnh quá tối...", toán/OCR tụt.
Gói này cân lại bằng các lượt đọc số / tính toán trên ảnh rõ. Đáp án sinh từ chính dữ liệu vẽ ảnh nên đúng tuyệt đối.

Đầu vào: thư mục do `train_gen.py generate --issue-rate 0` sinh (tr_*.json + tr_*.jpg).
Đầu ra (--ra): anh/TH/*.jpg và xuat_tong_hop/messages_train.jsonl cùng dạng gói xuat_distill_vN, dùng với
    chuan_bi.py --them <ra>/xuat_tong_hop
Chạy:  python -X utf8 them_tong_hop.py --nguon <thư mục train_gen> --ra <thư mục ra>
"""
import argparse
import json
import re
import shutil
from pathlib import Path

SYSTEM = ('Bạn là trợ lý mô tả hình ảnh cho người khiếm thị Việt Nam. Trả lời tiếng Việt, ngắn, dễ nghe; '
          'câu đầu chỉ khái quát; không đoán khi ảnh thiếu thông tin, khi đó nói rõ lỗi và cách chụp lại.')
HOI_DAU = ['Đây là gì?', 'Mô tả giúp mình ảnh này.', 'Trang này có gì?', 'Hình này nói về gì?']
# Tránh chủ đề gần với ảnh tổng hợp của bộ đo 5 năng lực (biểu đồ số bạn đọc sách theo lớp, kệ hàng, hóa đơn, thẻ giá).
CAM = ('đọc sách', 'kệ', 'hóa đơn', 'giá tiền', 'thẻ giá')


def khai_quat(mo_ta, toi_da=40):
    """Lấy các câu đầu của lời mô tả cho tới khi đủ ý mà không quá toi_da từ; bỏ câu mời nghe thêm."""
    cau = [c.strip() for c in re.split(r'(?<=[.!?])\s+', mo_ta) if c.strip() and not c.strip().startswith('Bạn có muốn')]
    ra = []
    for c in cau:
        if len(' '.join(ra + [c]).split()) > toi_da:
            break
        ra.append(c)
    return ' '.join(ra) or ' '.join(mo_ta.split()[:toi_da])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--nguon', required=True)
    ap.add_argument('--ra', required=True)
    a = ap.parse_args()
    src, ra = Path(a.nguon), Path(a.ra)
    (ra / 'anh/TH').mkdir(parents=True, exist_ok=True)
    (ra / 'xuat_tong_hop').mkdir(parents=True, exist_ok=True)
    n, bo = 0, 0
    with open(ra / 'xuat_tong_hop/messages_train.jsonl', 'w', encoding='utf-8') as f:
        for i, p in enumerate(sorted(src.glob('tr_*.json'))):
            x = json.loads(p.read_text(encoding='utf-8'))
            title = (x['truth'].get('title') if isinstance(x['truth'], dict) else '') or ''
            if x.get('capture_issue') or x.get('split') != 'train' or any(k in title.lower() for k in CAM):
                bo += 1
                continue
            shutil.copy(src / x['image'], ra / 'anh/TH' / x['image'])
            msgs = [{'role': 'system', 'content': SYSTEM},
                    {'role': 'user', 'content': [{'type': 'image'}, {'type': 'text', 'text': HOI_DAU[i % len(HOI_DAU)]}]},
                    {'role': 'assistant', 'content': [{'type': 'text', 'text': khai_quat(x['target']['description'])}],
                     'loai': 'khai_quat'}]
            for q in x['qa']:
                loai = 'con_so' if q['type'] in ('computation', 'lookup', 'comparison') else 'chi_tiet'
                msgs += [{'role': 'user', 'content': [{'type': 'text', 'text': q['question']}]},
                         {'role': 'assistant', 'content': [{'type': 'text', 'text': q['answer_spoken']}], 'loai': loai}]
            f.write(json.dumps({'id': f"th_{x['id']}", 'nhom': 'TH_tong_hop_sach', 'images': [f"anh/TH/{x['image']}"],
                                'messages': msgs}, ensure_ascii=False) + '\n')
            n += 1
    (ra / 'xuat_tong_hop/messages_test.jsonl').write_text('', encoding='utf-8')
    print(f'{n} hội thoại, bỏ {bo} (lỗi chụp / tập val / chủ đề gần bộ đo)')


if __name__ == '__main__':
    main()
