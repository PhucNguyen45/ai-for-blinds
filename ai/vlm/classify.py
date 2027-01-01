"""Nhận loại ảnh trước khi mô tả: học liệu (trang sách, biểu đồ, bảng...) hay ảnh đời thường (đồ vật, người, cảnh).

Một prompt chung cho cả hai loại đã thử (b0g_v2, b0g_v3, 01/01/2027) và không dùng: mô hình nhỏ tả cảnh tốt hơn nhưng
làm mất chữ của trang sách. Tách một lượt hỏi ngắn (trả lời một chữ cái, ảnh thu nhỏ) rồi chọn prompt riêng.
Không nhận được câu trả lời rõ ràng thì coi là học liệu, tức là chạy như trước khi có bước này.
"""

from __future__ import annotations

import base64
import io
import os
import re
from pathlib import Path

from dotenv import dotenv_values
from PIL import Image

from vlm.client import build_messages_payload, post_chat_completion
from vlm.common import AI_ROOT, PostFn, StageFailure, chat_once, load_prompt
from vlm.providers import ConfigError, resolve_provider

PROMPT_ID = "phan_loai_v1"
STUDY, EVERYDAY = "hoc_lieu", "doi_thuong"
MAX_SIDE = 512  # đủ để biết là trang sách hay cảnh vật, không cần đọc được chữ


def classify_image(image_path: str | Path, *, model: str | None = None, provider: str | None = None,
                   timeout: float | None = None, post: PostFn = post_chat_completion,
                   env: dict | None = None) -> str:
    """`STUDY` hoặc `EVERYDAY`. Không ném ngoại lệ: lỗi bất kỳ trả `STUDY`, lượt mô tả sau sẽ báo lỗi nếu còn lỗi."""
    config = env if env is not None else {**dotenv_values(AI_ROOT / ".env"), **os.environ}
    try:
        prov = resolve_provider(config, provider, model)
        with Image.open(image_path) as im:
            small = im.convert("RGB")
        small.thumbnail((MAX_SIDE, MAX_SIDE))
        buf = io.BytesIO()
        small.save(buf, format="JPEG", quality=85)
        url = "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode("ascii")
        messages = [{"role": "user", "content": [{"type": "text", "text": load_prompt(PROMPT_ID)},
                                                 {"type": "image_url", "image_url": {"url": url}}]}]
        payload = build_messages_payload(prov.model, messages, 0.0, 8, prov.name, prov.reasoning_effort)
        text, *_ = chat_once(payload, prov.api_key, prov.base_url, timeout or prov.timeout, post, prov.name)
    except (OSError, ValueError, ConfigError, StageFailure):
        return STUDY
    answer = re.match(r"\W*([AB])\b", text)
    return EVERYDAY if answer and answer.group(1) == "B" else STUDY
