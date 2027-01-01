"""So lời mô tả và câu trả lời của nhiều prompt trên ảnh chụp thật (đồ vật, đường phố, người, màn hình, trang sách).

Ảnh được xử lý y như backend: xoay theo EXIF, cạnh dài 1600, JPEG 85; bản mô tả thu tiếp về cỡ ghi trong từng nhánh.
Chạy từ thư mục ai/ (cấu hình mô hình đọc từ ai/.env hoặc biến môi trường, như khi chạy thật):

    python -m evaluation.runner.so_sanh_prompt_anh_that --anh <thư mục ảnh> --ra <thư mục kết quả> \
        --mo-ta b0g_v1@768 b0g_v2@768 b0g_v2@1600 --hoi ask_v2 ask_v3 --cau-hoi cau_hoi.json

`cau_hoi.json`: {"ten_anh.jpg": ["câu hỏi", ...]}. Chạy tuần tự, bỏ qua lượt đã có trong ban_ghi.jsonl nên dừng giữa
chừng rồi chạy lại được. Kết quả: ban_ghi.jsonl (thô) và so_sanh.md (đặt cạnh nhau để người đọc).
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageOps

from capture.quality import check_image
from vlm.ask import ask_about_image
from vlm.describer import describe_image

CANH_BACKEND = 1600


def chuan_bi(goc: Path, canh: int, tam: Path) -> Path:
    """Bản JPEG đúng như backend gửi cho mô hình (thu về 1600 rồi mới thu về `canh`)."""
    ra = tam / f"{goc.stem}_{canh}.jpg"
    if ra.is_file():
        return ra
    day_du = tam / f"{goc.stem}_{CANH_BACKEND}.jpg"
    if not day_du.is_file():
        img = ImageOps.exif_transpose(Image.open(goc)).convert("RGB")
        img.thumbnail((CANH_BACKEND, CANH_BACKEND))
        img.save(day_du, format="JPEG", quality=85)
    if canh < CANH_BACKEND:
        img = Image.open(day_du).convert("RGB")
        img.thumbnail((canh, canh))
        img.save(ra, format="JPEG", quality=85)
    return ra if canh < CANH_BACKEND else day_du


def viec(args, anh: list[Path], cau_hoi: dict[str, list[str]]):
    for p in anh:
        for nhanh in args.mo_ta:
            yield p, nhanh, None
        for q in cau_hoi.get(p.name, []):
            for nhanh in args.hoi:
                yield p, nhanh, q


def chay(p: Path, nhanh: str, q: str | None, tam: Path) -> dict:
    if q is None:
        prompt, canh = nhanh.split("@")
        tep = chuan_bi(p, int(canh), tam)
        cong = check_image(tep)
        r = describe_image(tep, prompt_id=prompt)
        chu, them = r.interpretation_vi or r.summary_vi, {"tom_tat": r.summary_vi, "cong_anh": list(cong.issues)}
    else:
        r = ask_about_image(chuan_bi(p, CANH_BACKEND, tam), q, prompt_id=nhanh)
        chu, them = r.answer_vi, {}
    meta = r.meta
    return {"anh": p.name, "nhanh": nhanh, "cau_hoi": q, "trang_thai": r.status, "chu": chu, **them,
            "giay": meta.latency_seconds if meta else None,
            "token_vao": meta.usage.prompt_tokens if meta and meta.usage else None,
            "token_ra": meta.usage.completion_tokens if meta and meta.usage else None,
            "loi": r.error.message if r.error else None}


def viet_md(ghi: list[dict], ra: Path) -> None:
    dong = []
    for anh in dict.fromkeys(g["anh"] for g in ghi):
        dong.append(f"\n## {anh}\n")
        for g in (g for g in ghi if g["anh"] == anh):
            dau = f"**{g['nhanh']}**" + (f" · hỏi: {g['cau_hoi']}" if g["cau_hoi"] else "")
            dong.append(f"{dau} ({g['trang_thai']}, {g['giay']} s, {g['token_vao']} token vào)\n\n> "
                        + (g["chu"] or g["loi"] or "").replace("\n", "\n> ") + "\n")
    ra.write_text("\n".join(dong), encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--anh", type=Path, required=True)
    ap.add_argument("--ra", type=Path, required=True)
    ap.add_argument("--mo-ta", nargs="*", default=["b0g_v1@768", "b0g_v2@768"])
    ap.add_argument("--hoi", nargs="*", default=["ask_v2", "ask_v3"])
    ap.add_argument("--cau-hoi", type=Path)
    args = ap.parse_args()

    anh = sorted(p for p in args.anh.iterdir() if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"})
    cau_hoi = json.loads(args.cau_hoi.read_text(encoding="utf-8")) if args.cau_hoi else {}
    args.ra.mkdir(parents=True, exist_ok=True)
    tam = args.ra / "anh_gui"
    tam.mkdir(exist_ok=True)
    tep = args.ra / "ban_ghi.jsonl"
    ghi = [json.loads(l) for l in tep.read_text(encoding="utf-8").splitlines()] if tep.is_file() else []
    xong = {(g["anh"], g["nhanh"], g["cau_hoi"]) for g in ghi if not g["loi"]}
    ghi = [g for g in ghi if not g["loi"]]
    loi_lien = 0
    with open(tep, "w", encoding="utf-8") as f:
        for g in ghi:
            f.write(json.dumps(g, ensure_ascii=False) + "\n")
        for p, nhanh, q in viec(args, anh, cau_hoi):
            if (p.name, nhanh, q) in xong:
                continue
            g = chay(p, nhanh, q, tam)
            ghi.append(g)
            f.write(json.dumps(g, ensure_ascii=False) + "\n")
            f.flush()
            print(p.name, nhanh, q or "", g["trang_thai"], g["giay"], flush=True)
            loi_lien = loi_lien + 1 if g["loi"] else 0
            if loi_lien >= 4:
                print("Dừng sau 4 lỗi liên tiếp:", g["loi"])
                break
    viet_md(ghi, args.ra / "so_sanh.md")


if __name__ == "__main__":
    main()
