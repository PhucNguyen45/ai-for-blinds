# Prompt backend (`prompts/v1`)

Thư mục này là prompt cho **backend** ở chế độ `VLM_MODE=openai` (Nam). `backend/app/prompts.py` đọc trực tiếp từ `prompts/<version>/*.md`.

Đây **không phải** prompt của module AI. Module AI (`VLM_MODE=ai`, pipeline của Phúc) dùng bộ prompt riêng ở `ai/prompts/*.txt`.

Không đổi tên/thay đường dẫn thư mục này nếu chưa sửa `backend/app/config.py` và tài liệu liên quan.
