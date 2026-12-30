# Nhận giọng nói tiếng Việt trên máy (tnp_asr)

Nối [tinyasr](https://github.com/dkaraush/tinyasr) (Apache-2.0) với app: người dùng nói câu hỏi, chữ ra ngay trên
điện thoại, không cần mạng, âm thanh không gửi đi đâu.

| Phần | Ở đâu |
|---|---|
| Luật nghe và tự dừng, cầu nối JNI (Rust) | `native/tnp_asr/src` |
| Thu micro, nạp mô hình (Kotlin) | `android/app/src/main/kotlin/vn/nckh/tnpvision/TinyAsr.kt` |
| Thư viện dựng sẵn (arm64, x86_64) | `android/app/src/main/jniLibs` |
| Mô hình `vi.tzf` 36,8 MB, Silero VAD 1,9 MB | Gradle tự tải ở lần build đầu (`taiMoHinhGiongNoi`), kiểm SHA-256, không để trong git |

Build app như cũ, không cần Rust. Chỉ khi sửa mã Rust mới chạy `tool/dung_thu_vien_giong_noi.sh`.

## Khi nào dừng nghe

- Mô hình cho là đã hết câu: dừng sau 0,9 s im lặng. Chưa chắc: chờ 2 s, để người nói ngập ngừng không bị cắt.
- Không ai nói gì: dừng sau 8 s. Chạm màn hình hoặc bấm nút âm lượng: dừng ngay, vẫn lấy phần đã nghe.

## Khi nào dùng Google

Chip không phải arm64/x86_64, nạp mô hình lỗi, hoặc tắt "Nhận giọng nói ngay trên máy" trong cài đặt cho người hỗ trợ.

## Số đo (30/12/2026, trên máy tính, chưa phải điện thoại)

| Bộ thử | Kết quả |
|---|---|
| 100 đoạn đầu của FLEURS tiếng Việt (dev, giọng người đọc tin, có nhiều tên nước ngoài) | sai 7,7% số từ, 4,4% số ký tự; tự dừng sớm 1/100 câu |
| 30 câu hỏi kiểu học sinh, giọng máy đọc (mms-tts-vie) | sai 7,3% số từ, 22/30 câu đúng hoàn toàn; dừng trung bình 1,8 s sau khi nói xong |

Tính cả khác biệt cách viết số ("mười hai" và "12") là lỗi. Chờ 1,6 s thay vì 2 s thì cắt sớm 6/100 câu.
Tác giả tinyasr báo 6,8% trên toàn bộ FLEURS tiếng Việt, so với 9,9% của Google ML Kit và 10,8% của Apple.
Chưa so với dịch vụ nhận giọng của Google mà app dùng trước đây.

Đo lại: `cargo run --release --example do_wav -- vi.tzf silero_vad.onnx tep.wav ...` (hai tệp mô hình đã giải nén gzip).
