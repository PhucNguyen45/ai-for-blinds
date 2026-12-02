# Chưng cất Gemma 4 E4B → E2B (chạy trong venv, không docker)

Học trò: Gemma 4 E2B (`unsloth/gemma-4-E2B-it-unsloth-bnb-4bit`, QLoRA r=16, chỉ phần ngôn ngữ).
Thầy: Gemma 4 E4B — câu trả lời của thầy đã có sẵn trong gói dữ liệu ViBlind-VQA (`xuat_distill_vN`).

Bản đầu là **chưng cất mức chuỗi** (sequence-level KD): SFT học trò trên câu trả lời của thầy, loss chỉ trên lời trợ lý.
Chưa dùng logit / loss theo đoạn / pruning vì chưa chốt cách làm với anh Duy (`viblind_vqa/CAU_HOI_ANH_DUY.md`);
dữ liệu đã giữ nhãn `loai` từng lượt để thêm sau mà không phải dựng lại.

Dữ liệu và ảnh **chỉ ở máy**, không đưa lên git (có trang SGK bản quyền NXB).

## Chạy một lệnh

Venv: `D:\sgbe-train\.venv` (torch cu128, unsloth, trl, peft). Từ thư mục gốc repo:

```powershell
powershell -ExecutionPolicy Bypass -File ai\distill\chay.ps1 -Goi E:\dataset_khiem_thi\viblind_vqa\xuat_distill_v3 -Ten thu150 -Buoc 150
```

Mỗi đợt dữ liệu mới (sau khi rà dữ liệu và xuất gói `xuat_distill_vN` mới): chạy lại với `-Goi` trỏ gói mới và `-Ten` mới.
Bỏ `-Buoc` để chạy đủ `-Epoch 1` (~3.000 hội thoại ≈ 380 bước ≈ 45 phút trên RTX 5060 8 GB).

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `-Goi` | (bắt buộc) | thư mục gói xuất; ảnh lấy theo đường tương đối từ thư mục cha của gói |
| `-Ten` | `thu` | tên lần chạy |
| `-Buoc` / `-Epoch` | 0 / 1 | số bước tối đa (0 = theo epoch); batch 1 × tích lũy 8 |
| `-SoLuot` | 200 | số lượt test để chấm, phân tầng theo `loai` (0 = cả 978 lượt) |
| `-ToiDa` | 0 | chỉ lấy N hội thoại train |
| `-BoQuaHuanLuyen` | | chỉ chấm lại một lần chạy đã có `lora/` |

Kết quả ở `D:\sgbe-train\distill\<tên gói>\`:
- `du_lieu/{train,test}.jsonl`, `thong_tin.json` (md5 gói, số lượt theo loai)
- `goc_<SoLuot>.jsonl` câu trả lời E2B gốc (dùng chung cho mọi lần chạy của cùng gói)
- `<Ten>/lora/` adapter, `<Ten>/nhat_ky.jsonl` loss từng bước, `<Ten>/hoc_tro_<SoLuot>.jsonl`, `<Ten>/bao_cao.md`

## Các bước

| File | Việc |
|---|---|
| `chuan_bi.py` | gói HF chat → `train/test.jsonl` phẳng, đường ảnh tuyệt đối, kiểm đủ ảnh |
| `huan_luyen.py` | QLoRA Unsloth, `train_on_responses_only` (marker `<\|turn>user` / `<\|turn>model`) |
| `danh_gia.py` | trả lời từng lượt test với lịch sử lấy từ dữ liệu (mỗi lượt chấm độc lập) |
| `bao_cao.py` | chrF, F1 từ so với câu thầy; kiểm hành vi theo luật cho `bay`, `can_chinh`, `tu_choi`, `khai_quat` |

## Dữ liệu bổ sung, bộ đo và chạy trên HPC

- `chay.sh`: bản Linux của `chay.ps1`. `--them`/`THEM`: thêm gói chỉ dùng cho train. `--cat-dau`/`CAT_DAU`: thêm bản hội thoại
  bắt đầu từ câu hỏi sau, chống lối tắt "câu đầu cụ thể = từ chối". `HAU_TO`: đổi khi đổi gói `THEM` để không ghi đè đợt trước.
- `them_tong_hop.py` (kd2, kd3) và `them_toan_bay.py` (kd4: toán có bước tính + câu bẫy, thay gói trước).
- Bộ dev `danh_gia/nang_luc` được dùng để phân tích lỗi. Bộ khóa kín `danh_gia/khoa_v1` (451 câu, md5 trong `khoa.json`) chạy
  bằng `KHOA=1`, **chỉ đọc điểm tổng**, không xem từng câu sai để sửa dữ liệu. `doi_chung` không tính vào điểm chung.

## Mở rộng sau

- **Loss theo đoạn (trọng số theo `loai`)**: sau collator, nhãn khác -100 tạo thành các đoạn liên tiếp, đoạn thứ i ứng
  với lượt trợ lý thứ i của hội thoại (sau khi cắt độ dài). Ghi đè `compute_loss` của `SFTTrainer`: tính CE từng token,
  nhân trọng số của `loai` tương ứng, chia tổng trọng số. Cần bật `UNSLOTH_RETURN_LOGITS=1` để có logits.
- **KD theo logit**: nạp E4B làm thầy (4-bit, 8 GB không đủ chạy cùng lúc → nên chạy trên HPC/A100), KL trên cùng các đoạn.
- **Pruning**: theo hướng anh Duy (https://github.com/DuyTa506/research_).
