# Kịch bản tương tác bằng lời — app TNP Vision

Người phụ trách: Toàn (Mảng C). Bản giao diện mới ngày 18/11/2026 (nhánh `toan/frontend`), thay bản MVP 19/10.

Người dùng không nhìn màn hình. Mỗi bước ghi rõ người dùng **làm** gì, app **nói** gì, **âm báo** và **rung** nào phát ra. Câu nói nằm trong `lib/strings.dart`; sửa văn phong ở đó. Ảnh chụp màn hình: `docs/anh-giao-dien/`.

## Quy ước thao tác (giống nhau trên mọi màn hình)

| Thao tác | Kết quả | Âm | Rung |
|---|---|---|---|
| **Chạm một lần** vào một nút | Nghe tên nút và việc nó làm; nút được viền trắng | tách nhẹ | ngắn |
| **Chạm hai lần liền** (cách nhau ≤ 0,5 giây) vào cùng nút | Dùng nút đó | hai nốt đi lên | vừa |
| **Giữ và rê ngón tay** | Đi qua nút nào nghe tên nút đó; không dùng nút nào | tách nhẹ | ngắn |
| **Chạm bất kỳ khi app đang đọc** | Dừng đọc ngay, rồi nghe tên chỗ vừa chạm | tách nhẹ | ngắn |
| **Nút âm lượng** (chỉ ở màn hình chính) | Đang đọc thì dừng; còn lại thì **chụp ngay**, không cần chạm hai lần | chụp | mạnh |
| **Bật TalkBack** | App tắt lớp "chạm nghe" của riêng mình; TalkBack đọc nhãn, chạm hai lần để dùng như mọi app | của TalkBack | của TalkBack |

Âm báo trạng thái: **chụp** (một tiếng ngắn, cao), **chờ** (hai nhịp nhẹ, lặp mỗi 3 giây), **xong** (hai nốt đi lên), **lỗi** (hai nốt đi xuống, rung ba nhịp). Tắt được âm báo và rung trong Cài đặt.

## Bố cục: ba vùng, không bao giờ đổi chỗ

```
┌──────────────┬──────────────┐
│   Cài đặt    │   Trợ giúp   │  ← hai góc trên
├──────────────┴──────────────┤
│                             │
│     VÙNG CHỤP (camera)      │  ← giữa, chiếm phần lớn màn hình;
│  kết quả hiện ngay ở đây    │    chụp xong, mô tả hiện tại chỗ
│                             │
├─────────────────────────────┤
│  phụ đề: câu app đang nói   │
├─────────┬─────────┬─────────┤
│ Đọc lại │   Hỏi   │Thư viện │  ← mép dưới
└─────────┴─────────┴─────────┘
```

Ở các màn hình con (Hỏi, Thư viện, Cài đặt), cả dải mép dưới là nút **Quay lại**. Phím quay lại của Android cũng dùng được.

## Kịch bản 1 — Mở app lần đầu

| Bước | Người dùng | App nói | Âm |
|---|---|---|---|
| 1 | Mở app | Màn hình chờ nền tối (không chớp trắng), rồi vào thẳng camera | — |
| 2 | — | Lần đầu: lời hướng dẫn đầy đủ ("Chào bạn, đây là TNP Vision… Chạm một lần để nghe tên nút. Chạm hai lần để dùng…"). Từ lần hai: "TNP Vision sẵn sàng. Bấm nút âm lượng, hoặc chạm hai lần vào giữa màn hình để chụp trang sách." | — |
| 3 | (Android hỏi quyền camera) Từ chối, rồi chụp | "TNP Vision chưa được phép dùng camera…"; vùng chụp hiện thẻ lỗi | lỗi |

Nghe lại hướng dẫn: chạm hai lần **Trợ giúp** (góc trên phải), hoặc Cài đặt → Cho người hỗ trợ → Nghe lại hướng dẫn.

Máy chưa có giọng tiếng Việt: app nói một câu tiếng Anh hướng dẫn cài giọng, màn hình hiện cảnh báo đỏ kèm nút "Mở cài đặt giọng đọc".

## Kịch bản 2 — Chụp và nghe một trang (luồng chính)

| Bước | Người dùng | App nói / hiện | Âm |
|---|---|---|---|
| 1 | Cầm máy cao khoảng 30 cm trên trang sách | Camera tràn màn hình, bốn góc vàng ôm trang. Hướng dẫn căn chỉnh nhắc nếu cần (xem bảng dưới) | sẵn sàng (khi khung đạt) |
| 2 | Bấm nút âm lượng (hoặc chạm hai lần giữa màn hình) | Màn hình nháy sáng. "Đang đọc trang, xin chờ." Ảnh vừa chụp đứng yên, vạch vàng quét dọc trang | chụp |
| 3 | Chờ | Sau 20 giây nếu chưa xong: "Vẫn đang đọc trang này, xin chờ thêm." | chờ, mỗi 3 giây |
| 4 | — | Thẻ kết quả hiện trong vùng chụp: ảnh nhỏ của trang, loại hình (vd "Biểu đồ cột"), mô tả. Máy chủ trả tóm tắt ngắn (`summary_vi`) thì app **chỉ đọc tóm tắt** (một câu, vd "Đây là bản đồ hành chính Việt Nam…"), thẻ hiện đúng câu đó. Không có tóm tắt, hoặc tóm tắt dài quá 60% bản đầy đủ, hoặc trang bị cắt ngắn / không đọc được: đọc bản đầy đủ như cũ. App đọc **từng câu**, câu đang đọc được tô vàng và tự cuộn theo | xong |
| 5 | Nghe xong | Về trạng thái sẵn sàng, thẻ kết quả vẫn ở đó. Ba lần đầu (trang hỏi được), nói một câu gợi ý: có tóm tắt thì "Muốn nghe chi tiết, chạm hai lần nút Nghe chi tiết. Muốn hỏi, chạm hai lần nút Hỏi."; không có thì "Muốn hỏi chi tiết, chạm hai lần nút Hỏi ở giữa mép dưới." | — |
| 6 | Chạm hai lần **Nghe chi tiết** (nút mép dưới bên trái, cùng chỗ Đọc lại) | Đọc bản đầy đủ, thẻ hiện bản đầy đủ; nút trở lại thành **Đọc lại** (đọc lại bản đầy đủ) | mở |

**Hướng dẫn căn chỉnh khi ngắm** (Cài đặt → "Hướng dẫn căn chỉnh khi ngắm", mặc định bật). Chỉ chạy khi đang ở camera; app lấy khoảng 3 khung xem trước mỗi giây, đo độ sáng, độ nét (vùng giữa khung) và độ nghiêng (gia tốc kế):

| Khung đang ngắm | App nói | Âm / rung |
|---|---|---|
| Quá tối | "Tối quá, bạn bật thêm đèn." | — |
| Máy nghiêng quá 15° so với mặt bàn | "Đặt máy song song với mặt bàn." | — |
| Máy rung hoặc khung mờ | "Giữ yên máy." | — |
| Đủ sáng, đủ nét, máy song song mặt bàn | (không nói) | sẵn sàng (ba nốt nhẹ đi lên) + rung nhẹ |

- Trạng thái phải giữ hai khung liền mới báo; cùng một lời nhắc không nói lại trong 4 giây; vẫn chưa sửa thì sau 8 giây nhắc lại.
- Không nói chồng: app đang nói (tên nút, lời chào, kết quả) hoặc đang chụp/gửi thì hoãn. Xem kết quả, mở màn hình khác, app chạy nền: tắt hẳn.
- TalkBack bật: app không chen giọng, chỉ còn âm báo sẵn sàng + rung.
- **Không tự chụp.** Học sinh vẫn bấm nút âm lượng hoặc chạm hai lần; chụp khi chưa sẵn sàng vẫn chụp bình thường.
- Ngưỡng ở `lib/reader/framing_guide.dart` (`FramingThresholds`), tham khảo `ai/capture/quality.py`; cần hiệu chỉnh trên điện thoại thật (checklist B12).

Ảnh đọc được một phần: sau mô tả app nói thêm "Có chỗ mình không đọc được…". Ảnh hỏng hẳn: app giải thích rồi hướng dẫn chụp lại.

## Kịch bản 3 — Dừng, nghe lại, chụp trang mới

| Bước | Người dùng | App nói | Âm |
|---|---|---|---|
| 1 | Đang nghe, chạm bất kỳ đâu (hoặc bấm nút âm lượng) | Dừng đọc ngay | tách |
| 2 | Chạm hai lần **Đọc lại** | Đọc lại mô tả từ đầu, tô câu đang đọc | mở |
| 3 | Chạm hai lần vào thẻ kết quả | "Camera sẵn sàng…" — về camera để chụp trang mới | mở |
| 3' | Hoặc bấm nút âm lượng | Chụp trang mới luôn | chụp |

Chạm khi app đang chờ máy chủ: "Đang đọc trang, xin chờ.", không gửi thêm ảnh.

## Kịch bản 4 — Hỏi thêm về trang vừa chụp (bằng giọng nói)

| Bước | Người dùng | App nói / hiện |
|---|---|---|
| 1 | Chạm hai lần **Hỏi** (chưa chụp trang nào) | "Hãy chụp một trang trước khi hỏi." (âm lỗi), không mở màn hình |
| 2 | Chạm hai lần **Hỏi** (đã chụp) | Mở màn hình Hỏi: "Hỏi về trang vừa chụp. Bấm nút âm lượng, hoặc chạm hai lần nút Nói câu hỏi…" |
| 3 | Bấm nút âm lượng (hoặc chạm hai lần **Nói câu hỏi**, ngay trên Quay lại) | "Mời bạn nói." rồi tiếng mở micro; thẻ giữa màn hình hiện micro vàng, chữ nghe được hiện dần |
| 4 | Nói câu hỏi, ví dụ "Hình vẽ có mấy phần?" | Ngừng nói thì app tự dừng nghe; câu hỏi hiện thành bong bóng xanh; "Đang hỏi, xin chờ." rồi đọc câu trả lời, tô vàng từng câu |
| 5 | Muốn hỏi tiếp | Sau câu trả lời đầu của trang, app nhắc: "Muốn hỏi tiếp, bấm nút âm lượng hoặc chạm hai lần nút Nói câu hỏi." Bấm lần nữa (kể cả khi đang đọc câu trả lời) là hỏi tiếp ngay, không phải thoát ra; câu hỏi sau gửi kèm các lượt trước. Lịch sử giữ trong cùng trang, chụp trang mới thì xoá |
| 6 | Chạm hai lần **Quay lại** | Về màn hình chụp: "Màn hình chụp." |

- Lần đầu nghe, Android hỏi quyền micro.
- Đang nghe mà chạm bất kỳ đâu: dừng nghe ngay (app không đọc tên nút lúc này để giọng app không lọt vào micro).
- Không nghe rõ: "Mình chưa nghe rõ. Bạn bấm nút âm lượng rồi nói lại nhé." Vẫn ở màn hình Hỏi, bấm là nói lại được ngay. Mạng yếu, dịch vụ không trả lời: sau 12 giây tự dừng, thêm 8 giây thì báo lỗi mạng, không bao giờ kẹt ở "Đang nghe".
- Nhận giọng nói dùng dịch vụ có sẵn của Android (Google), tiếng Việt. Có mạng là chạy; muốn chạy không cần mạng thì tải gói "Nhận dạng giọng nói ngoại tuyến" tiếng Việt trong cài đặt Google của điện thoại.
- Máy không có dịch vụ nhận giọng nói: màn hình hiện ba câu hỏi gợi ý thay cho nút nói.

## Kịch bản 5 — Thư viện (bản mẫu)

| Bước | Người dùng | App nói |
|---|---|---|
| 1 | Chạm hai lần **Thư viện** | "Thư viện, bản mẫu. Có hai cuốn sách…" |
| 2 | Chạm hai lần một cuốn | Mở sách, đọc ngay: "Tự nhiên và Xã hội 3. Trang 42. Cây đậu lớn lên như thế nào." rồi đọc lời mô tả trang |
| 3 | Chạm hai lần **Trang sau** / **Trang trước** | Đọc trang kế; ở trang cuối: "Đây là trang cuối." |
| 4 | Chạm hai lần **Đọc trang** hoặc thẻ trang | Đọc lại trang hiện tại |

Sách và lời mô tả hiện là dữ liệu mẫu do nhóm tự viết (`assets/library/sach_mau.json`), màn hình ghi rõ "Bản mẫu". Thay bằng kho của Mảng B (`/v1/library`) khi có.

## Kịch bản 6 — Cài đặt

| Mục | Chạm hai lần để | App nói |
|---|---|---|
| Tốc độ đọc | Đổi vòng: Chậm → Bình thường → Nhanh → Rất nhanh | "Tốc độ đọc: Nhanh. Đây là tốc độ đọc hiện tại." (ở tốc độ mới) |
| Âm báo | Bật / tắt | "Âm báo: Tắt." |
| Rung | Bật / tắt | "Rung: Bật." (kèm một lần rung) |
| Hướng dẫn căn chỉnh khi ngắm | Bật / tắt | "Hướng dẫn căn chỉnh khi ngắm: Tắt." |
| Đọc ảnh có sẵn | Về màn hình chính, mở thư viện ảnh, đọc ảnh đã chọn | như kịch bản 2 |
| Cho người hỗ trợ | Mở biểu mẫu: địa chỉ máy chủ, kiểm tra kết nối, tốc độ chỉnh tinh 0,3–1,0, loại trang, chế độ demo, giọng đọc của máy, nghe lại hướng dẫn | đọc kết quả từng thao tác |

Ở các màn hình con, nút âm lượng chỉnh âm lượng như bình thường.

## Kịch bản 7 — Lỗi

Mọi lỗi đều báo bằng giọng nói kèm âm **lỗi** và rung ba nhịp; vùng chụp hiện thẻ "Có lỗi" kèm câu giải thích.

| Tình huống | App nói |
|---|---|
| Máy chủ trả lỗi | Đọc nguyên câu `error.message` của máy chủ |
| Mất Wi-Fi, sai địa chỉ máy chủ | "Không kết nối được máy chủ. Bạn kiểm tra Wi-Fi và địa chỉ máy chủ trong Cài đặt." |
| Máy chủ quá 130 giây không trả lời | "Máy chủ trả lời quá lâu. Bạn thử chụp lại nhé." |
| Máy chủ trả dữ liệu không đúng hợp đồng | "Máy chủ trả về dữ liệu lạ. Bạn thử lại sau nhé." |

Sau lỗi: bấm nút âm lượng là chụp lại ngay; hoặc chạm hai lần thẻ lỗi để về camera.

## Lệnh nói trong màn hình Hỏi (từ bản 1.1.0)

Bấm nút âm lượng rồi nói. Cả câu phải là lệnh (thêm "nhé", "giúp mình" cũng được); câu dài hơn được coi là câu hỏi về trang.

| Nói | App làm |
|---|---|
| "Đọc lại", "Nhắc lại" | Đọc lại câu trả lời gần nhất; chưa hỏi câu nào thì đọc lại mô tả trang |
| "Đọc chậm lại" / "Đọc nhanh hơn" | Đổi tốc độ đọc một mức và nghe thử |
| "Dừng lại", "Thôi" | Không hỏi gì |
| "Quay lại", "Chụp trang mới" | Về màn hình chụp |
| "Trợ giúp", "Hướng dẫn" | Nghe các câu lệnh |

Lần đầu bấm nói, app báo trước rồi điện thoại mới hỏi quyền micro.
