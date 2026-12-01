"""Bước 2: chưng cất mức chuỗi (sequence-level KD) Gemma 4 E4B -> E2B = QLoRA E2B trên câu trả lời của thầy.

Chỉ tính loss trên lời trợ lý (mọi lượt `<|turn>model`), không tính trên system / câu hỏi / ảnh.
Giữ nguyên bộ mã hóa ảnh, LoRA phần ngôn ngữ. Chạy được trên RTX 5060 8 GB (Unsloth 4-bit, đẩy bớt tầng sang RAM).

Chỗ để mở rộng khi anh Duy chốt cách chưng cất:
  - loss theo đoạn: mỗi lượt trợ lý trong dữ liệu có `loai`; các đoạn nhãn != -100 trong batch theo đúng thứ tự
    các lượt trợ lý, nên chỉ cần ghi đè compute_loss và nhân trọng số theo loai (xem README).
  - KD theo logit: thêm mô hình thầy, tính KL trên cùng các đoạn đó.

Chạy:  python -X utf8 huan_luyen.py --du-lieu D:\\sgbe-train\\distill\\v3\\train.jsonl --ra D:\\sgbe-train\\distill\\v3\\thu --buoc 150
Nhật ký từng bước: <ra>/nhat_ky.jsonl (loss, lr, VRAM).
"""
import argparse
import json
import os
import time
from pathlib import Path

if os.name == 'nt':  # máy nhóm; trên HPC dùng HF_HOME mặc định hoặc biến môi trường
    os.environ.setdefault('HF_HOME', r'D:\sgbe-train\hf_cache')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--model', default='unsloth/gemma-4-E2B-it-unsloth-bnb-4bit')
    ap.add_argument('--du-lieu', required=True)
    ap.add_argument('--ra', required=True)
    ap.add_argument('--buoc', type=int, default=0, help='số bước tối đa (0 = theo epoch)')
    ap.add_argument('--epoch', type=float, default=1.0)
    ap.add_argument('--do-dai', type=int, default=2048)
    ap.add_argument('--r', type=int, default=16)
    ap.add_argument('--lr', type=float, default=1e-4)
    ap.add_argument('--tich-luy', type=int, default=8, help='gradient accumulation (batch 1)')
    ap.add_argument('--offload', default='auto', help="'auto' hoặc số tầng đẩy sang RAM (0 = tắt)")
    a = ap.parse_args()
    if a.offload != 'auto':
        a.offload = int(a.offload)
    ra = Path(a.ra)
    ra.mkdir(parents=True, exist_ok=True)
    nk = ra / 'nhat_ky.jsonl'
    nk.write_text('', encoding='utf-8')

    def ghi(**k):
        with open(nk, 'a', encoding='utf-8') as f:
            f.write(json.dumps({'t': time.time(), **k}, ensure_ascii=False) + '\n')

    ghi(su_kien='bat_dau', cau_hinh=vars(a))
    from unsloth import FastVisionModel  # nạp trước transformers để Unsloth vá
    import datasets
    import torch
    from PIL import Image
    from transformers import TrainerCallback
    from trl import SFTConfig, SFTTrainer
    from unsloth.trainer import UnslothVisionDataCollator

    model, tok = FastVisionModel.from_pretrained(a.model, load_in_4bit=True, use_gradient_checkpointing='unsloth',
                                                 offload_layers=a.offload)
    model = FastVisionModel.get_peft_model(
        model, finetune_vision_layers=False, finetune_language_layers=True, finetune_attention_modules=True,
        finetune_mlp_modules=True, r=a.r, lora_alpha=a.r, lora_dropout=0, bias='none', random_state=2711)
    ghi(su_kien='da_nap_model', vram_gb=round(torch.cuda.memory_allocated() / 2**30, 2))

    goc = [json.loads(l) for l in open(a.du_lieu, encoding='utf-8')]

    def dung(x):
        """Ảnh gắn vào câu hỏi đầu tiên, giống lúc chạy thật. Mở ảnh lúc lấy mẫu (không nạp hết vào RAM)."""
        with Image.open(x['anh']) as im:
            anh = im.convert('RGB')
        msgs, co_anh = [], False
        for m in x['messages']:
            noi = [{'type': 'text', 'text': m['content']}]
            if m['role'] == 'user' and not co_anh:
                noi = [{'type': 'image', 'image': anh}] + noi
                co_anh = True
            msgs.append({'role': m['role'], 'content': noi})
        return msgs

    tap = datasets.Dataset.from_dict({'i': list(range(len(goc)))}).with_transform(
        lambda b: {'messages': [dung(goc[i]) for i in b['i']]})
    ghi(su_kien='du_lieu', so_mau=len(tap))

    class GhiTienTrinh(TrainerCallback):
        def on_log(self, args, state, control, logs=None, **kw):
            if logs and 'loss' in logs:
                ghi(su_kien='log', buoc=state.global_step, tong_buoc=state.max_steps, loss=logs['loss'],
                    lr=logs.get('learning_rate'), epoch=round(state.epoch or 0, 3),
                    vram_gb=round(torch.cuda.max_memory_allocated() / 2**30, 2))

    FastVisionModel.for_training(model)
    collator = UnslothVisionDataCollator(model, tok, max_seq_length=a.do_dai, train_on_responses_only=True,
                                         instruction_part='<|turn>user\n', response_part='<|turn>model\n')
    trainer = SFTTrainer(
        model=model, tokenizer=tok, data_collator=collator, train_dataset=tap, callbacks=[GhiTienTrinh()],
        args=SFTConfig(
            per_device_train_batch_size=1, gradient_accumulation_steps=a.tich_luy, warmup_steps=10,
            max_steps=a.buoc if a.buoc else -1, num_train_epochs=a.epoch, learning_rate=a.lr, logging_steps=1,
            optim='adamw_8bit', weight_decay=0.01, lr_scheduler_type='cosine', seed=2711,
            output_dir=str(ra / 'checkpoint'), save_steps=200, save_total_limit=1, report_to='none',
            remove_unused_columns=False, dataset_text_field='', dataset_kwargs={'skip_prepare_dataset': True},
            max_length=a.do_dai, dataloader_num_workers=0))
    t0 = time.time()
    trainer.train()
    model.save_pretrained(str(ra / 'lora'))
    tok.save_pretrained(str(ra / 'lora'))
    ghi(su_kien='xong', giay=round(time.time() - t0), vram_max_gb=round(torch.cuda.max_memory_allocated() / 2**30, 2))


if __name__ == '__main__':
    main()
