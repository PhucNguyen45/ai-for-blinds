"""Đường ống mức hệ thống của module AI: cổng chất lượng ảnh -> nhận loại ảnh -> mô tả (VLM) -> hỏi đáp.

Backend chỉ cần gọi hai hàm ở đây. Ảnh hỏng vật lý (quá tối, quá mờ) bị chặn trước khi tốn lượt VLM và nhận ngay lời
hướng dẫn chụp lại; lỗi phụ thuộc nội dung (chói che một phần, hình bị cắt) do prompt `b0g_v1` của VLM xử lý.
"""

from __future__ import annotations

import hashlib
import re
from pathlib import Path

from capture.quality import CaptureReport, Thresholds, check_image
from contract.models import AnswerResult, DescriptionResult
from vlm.ask import ask_about_image
from vlm.classify import EVERYDAY, classify_image
from vlm.common import SUPPORTED_SUFFIXES, error_result
from vlm.describer import describe_image

DEFAULT_PROMPT = "b0g_v1"   # học liệu: trang sách, biểu đồ, bảng, sơ đồ, bản đồ
EVERYDAY_PROMPT = "b0s_v2"  # đồ vật, người, màn hình, đường phố, cảnh vật
# b0s_v2 trả "TRANG SÁCH" khi ảnh thật ra là trang sách nhiều tranh mà bước nhận loại bỏ sót (đo 01/01/2027: 3/38 trang).
_BOOK_PAGE_RE = re.compile(r"\W*(?:TRANG SÁCH\b\W|(?i:trang sách)\W*$)")


def describe_page(image_path: str | Path, *, gate: bool = True, thresholds: Thresholds = Thresholds(),
                  prompt_id: str | None = None, image_id: str | None = None,
                  full_image: str | Path | None = None, **kwargs) -> DescriptionResult:
    """Mô tả ảnh đã chụp. `prompt_id` bỏ trống: tự nhận loại ảnh rồi chọn prompt.

    `full_image`: bản ảnh đầy đủ khi `image_path` là bản thu nhỏ. Ảnh đời thường dùng bản này (chữ trên biển, bao bì
    nhỏ, lời tả ngắn nên không chậm hơn); học liệu dùng `image_path` (ảnh to làm lời mô tả dài tới mức bị cắt).
    `kwargs` chuyển nguyên cho `describe_image` (model, provider, timeout, ...)."""
    path = Path(image_path).expanduser()
    if gate and path.is_file() and path.suffix.lower() in SUPPORTED_SUFFIXES:
        try:
            report: CaptureReport = check_image(path, thresholds)
        except OSError:
            return error_result("invalid_image", "Không đọc được tệp ảnh.", False, image_id=image_id)
        if not report.ok:
            return DescriptionResult(
                image_id=image_id, image_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                status="unreadable", summary_vi=report.guidance_vi,
                uncertainties=[f"capture_gate:{issue}" for issue in report.issues])
    if prompt_id is None:
        prompt_id = DEFAULT_PROMPT
        if path.is_file():
            shared = {k: kwargs[k] for k in ("model", "provider", "timeout", "post", "env") if k in kwargs}
            full = Path(full_image).expanduser() if full_image else path
            if classify_image(full, **shared) == EVERYDAY:
                result = describe_image(full, prompt_id=EVERYDAY_PROMPT, image_id=image_id, **kwargs)
                if not _BOOK_PAGE_RE.match((result.interpretation_vi or "") + "\n"):
                    return result
    return describe_image(path, prompt_id=prompt_id, image_id=image_id, **kwargs)


def ask_page(image_path: str | Path, question: str, **kwargs) -> AnswerResult:
    """Hỏi đáp theo hình (xem `vlm.ask.ask_about_image` về tham số `description`, `history`)."""
    return ask_about_image(image_path, question, **kwargs)
