# Bếp Nhà AI

App Flutter dạy nấu món Việt cơm nhà, ưu tiên Android. Có chế độ nấu rảnh tay (chữ lớn, màn hình luôn sáng, hẹn giờ nhiều món, đọc bước bằng giọng, ra lệnh bằng giọng nói) và trợ lý AI dùng Gemini do chính bạn cung cấp API key.

Tài liệu thiết kế: `docs/PLAN.md` (đặc tả Phase 1), `docs/PLAN_PHASE2.md` (đặc tả Phase 2), `docs/PLAN_PHASE3.md` (đặc tả Phase 3), `docs/DEV_RULES.md` (quy tắc), `docs/DEV_CHECKLIST.md` (nghiệm thu).

## Tính năng

- Kho 27 món Việt có sẵn, dùng được hoàn toàn không cần mạng và không cần API key: tìm kiếm có/không dấu, lọc theo thời gian/độ khó/nguồn/yêu thích, đổi số người ăn thì định lượng tự quy đổi.
- Chế độ Nấu: từng bước chữ lớn, nút Trước/Sau to, hẹn giờ song song (tối đa 5) có chuông kể cả khi tắt màn hình, đọc bước (TTS tiếng Việt), nói lệnh ("tiếp theo", "hẹn giờ năm phút"...).
- AI (cần Gemini API key):
  - Quét AI: chụp ảnh nguyên liệu, sửa danh sách, nhận 3-5 món gợi ý, soạn công thức, lưu vào Sổ tay món nhà.
  - AI Chef SOS: hỏi nhanh ngay trong lúc nấu (gõ chữ, nói, hoặc kèm ảnh).
  - Hồ sơ gia đình (số người, dị ứng, món không ăn...) được gắn vào mọi câu hỏi; công thức AI có nguyên liệu trùng danh sách dị ứng sẽ hiện cảnh báo đỏ.

### Phase 2 (thông minh hóa và dùng cho gia đình)

Bottom nav 5 tab: Trang chủ, Khám phá, Thực đơn, Tủ lạnh, Hồ sơ. Mọi tính năng dưới đây trừ các nút AI đều chạy offline, không cần key.

- Tủ lạnh: thêm nhanh đồ trong tủ (nhóm tự đoán, hạn gợi ý theo nhóm), nhãn Hết hạn / còn ≤ 2 ngày, thông báo nhắc 08:00 ngày trước hạn (tắt được trong Cài đặt AI), gợi ý món nấu được từ đồ có sẵn, "Lưu vào tủ lạnh" từ Quét AI.
- Thực đơn tuần: xếp món cho từng bữa Sáng / Trưa / Tối bằng tay, hoặc nhờ AI xếp từ thư viện món của bạn (xem trước rồi mới áp dụng).
- Đi chợ: tạo danh sách từ thực đơn (gộp nguyên liệu cùng tên + cùng đơn vị, nhóm theo khu vực, đánh dấu đồ tủ lạnh có sẵn), tick, thêm tay, "Đã mua xong" chuyển vào tủ lạnh, chia sẻ văn bản qua Zalo/Messenger.
- Nhập công thức bằng AI (Khám phá > biểu tượng tải xuống, hoặc Hồ sơ > Nhập công thức): từ ảnh sách/giấy/màn hình (tối đa 4 ảnh), văn bản dán (tối đa 20.000 ký tự), link bài viết (app tải trang rồi lọc chữ, ưu tiên khối công thức JSON-LD nếu có) hoặc link video YouTube công khai. Kết quả là bản nháp để kiểm tra, bấm Lưu thì thành món "Tự thêm" kèm link nguồn.
- Nhật ký bếp: sau khi bấm Hoàn thành ở món đã lưu có bảng ghi nhật ký tuỳ chọn (ảnh, 1-5 sao, ghi chú, nút "AI nhận xét"), bỏ qua được. Ảnh được nén (tối đa 1280 px) và lưu trong thư mục của app. Chi tiết món có khối "Lần nấu gần nhất"; Trang chủ cho biết tuần này đã nấu mấy lần; Hồ sơ > Nhật ký bếp xem/sửa/xoá và lọc theo món.
- Sao lưu và khôi phục (Hồ sơ > Sao lưu & khôi phục): xuất file `bepnha-backup-YYYYMMDD-HHmm.json` rồi gửi qua Zalo/Drive; ở máy mới chọn file để khôi phục theo hai kiểu Gộp (giữ dữ liệu hiện có) hoặc Thay thế toàn bộ (hỏi xác nhận 2 lần). File gồm món tự thêm/AI đã lưu, yêu thích, tủ lạnh, thực đơn, đi chợ, nhật ký (không kèm ảnh), hồ sơ gia đình, model AI; KHÔNG chứa API key (nhập lại key ở máy mới). Khôi phục chạy trong một transaction: lỗi giữa chừng thì dữ liệu cũ nguyên vẹn.

### Phase 3 (học nấu bài bản và động lực)

Khám phá có 3 tab con: Món ăn, Lộ trình học, Mẹo bếp. Toàn bộ phần dưới đây chạy offline, trừ nút "Hỏi AI Chef".

- Lộ trình học: 17 kỹ năng chia 3 cấp (Cơ bản, Cơm nhà, Nâng cao rút gọn), mỗi bài có các phần giải thích, ghi nhớ nhanh, món thực hành và mẹo liên quan. Khoá mềm: mở được mọi bài, chỉ gợi ý thứ tự và hiện % tiến độ. Nấu xong món thực hành thì kỹ năng tự hoàn thành (kỹ năng chỉ học lý thuyết có nút "Tôi đã nắm được"); lịch sử nấu cũ được bù tiến độ một lần khi cập nhật hoặc sau khi khôi phục sao lưu. Trang chủ có thẻ "Bài học tiếp theo".
- Mẹo bếp và thay thế nguyên liệu: hơn 50 mẹo (Sơ chế, Chọn mua, Nấu nướng, Bảo quản, Cứu bếp) và hơn 30 mục thay thế nguyên liệu quen thuộc của bếp Việt, tra offline, tìm không dấu, lọc theo nhóm. Chi tiết mẹo có liên kết sang kỹ năng liên quan; trong Chi tiết món, nguyên liệu nào có mục thay thế sẽ hiện biểu tượng 🔄 để mở nhanh. Không thấy câu trả lời thì bấm "Hỏi AI Chef" (cần key): câu hỏi tự do, trả lời dưới 120 từ, có hồ sơ gia đình và cùng quy tắc an toàn thực phẩm như AI Chef SOS.
- Thống kê và huy hiệu (Hồ sơ > Thống kê & huy hiệu, hoặc chạm thẻ streak ở Trang chủ): chuỗi ngày nấu liên tiếp hiện tại (chưa nấu hôm nay thì chuỗi vẫn giữ đến hết ngày) và dài nhất, số món đã chinh phục, món mới tháng này, số lần nấu và số suất theo tuần/tháng/toàn bộ, biểu đồ cột 8 tuần, và 11 huy hiệu tính từ dữ liệu (có tiến độ cho huy hiệu chưa đạt).
- Tiết kiệm ước tính: số suất x (giá một suất ăn ngoài - chi phí tự nấu một suất). Hai giá này do bạn nhập (mặc định 40.000 và 20.000 đồng, tối đa 1.000.000), đây chỉ là con số tham khảo, không phải số tiền thật; giá được lưu trong file sao lưu.
- Nhắc nấu ăn hằng ngày (Cài đặt, mặc định tắt): chọn giờ (mặc định 17:00); nội dung nhắc món trong thực đơn của ngày đó, nếu không có thực đơn thì nhắc giữ chuỗi ngày. Nội dung được cập nhật mỗi lần mở app.
- Sao lưu định dạng phiên bản 2 gồm thêm tiến độ học và giá ước tính; vẫn đọc được file sao lưu phiên bản 1.

## Lấy Gemini API key và nhập vào app

1. Mở https://aistudio.google.com và đăng nhập tài khoản Google.
2. Chọn "Get API key" rồi "Create API key", sao chép chuỗi key.
3. Trong app: tab Hồ sơ, bấm biểu tượng bánh răng (hoặc trên Trang chủ bấm biểu tượng cài đặt) để vào Cài đặt AI.
4. Dán key vào ô "Dán API Key" rồi bấm "Lưu key". Dùng nút con mắt để hiện/ẩn khi gõ.
5. Bấm "Kiểm tra key": app gọi danh sách model của Google; thành công sẽ báo "Key hợp lệ". Nút làm mới cạnh ô model để tải danh sách model mới nhất, rồi chọn model muốn dùng.

Về key:
- Key chỉ lưu trong kho an toàn của hệ điều hành (flutter_secure_storage), không nằm trong mã nguồn hay APK, không được ghi log và không có trong sao lưu của app.
- Key được gửi tới Google qua header `x-goog-api-key`, không đặt trong đường dẫn URL.
- Bản miễn phí có giới hạn số lượt gọi mỗi phút/ngày; khi hết hạn mức app sẽ báo và bạn đợi một lúc rồi thử lại.

## Build và cài APK

Yêu cầu: Flutter 3.47 (Dart ^3.13), Android SDK (compileSdk 37), JDK 17.

```
cd cooking_app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug      # bản debug
flutter build apk --release    # bản phát hành
```

Kết quả nằm ở `build/app/outputs/flutter-apk/`: `app-release.apk` và bản sao tên `BepNhaAI.apk`.

Ký bản release: nếu có file `android/key.properties` (không commit, đã nằm trong `.gitignore`) với các khoá `storeFile`, `storePassword`, `keyAlias`, `keyPassword` thì build ký bằng keystore đó; nếu không có thì ký bằng debug key (đủ để cài thử trên máy cá nhân, không dùng để đưa lên cửa hàng ứng dụng).

Cài lên điện thoại: bật "Cài ứng dụng từ nguồn không xác định" cho trình quản lý file, chép `BepNhaAI.apk` sang máy và mở; hoặc `adb install -r build/app/outputs/flutter-apk/BepNhaAI.apk`.

## Quyền cần cấp

| Quyền | Dùng để | Khi nào |
|---|---|---|
| Thông báo | Chuông khi hết giờ hẹn (Android 13+) | Lần đầu bấm hẹn giờ |
| Báo thức chính xác | Chuông đúng giờ khi tắt màn hình; nếu không cấp, chuông có thể trễ | Bấm "Mở cài đặt" ở thông báo gợi ý sau khi hẹn giờ |
| Micro | Nói lệnh và nói câu hỏi cho AI Chef | Lần đầu bấm nút mic |
| Camera | Chụp nguyên liệu / ảnh tình huống đang nấu / ảnh món cho nhật ký / ảnh công thức khi nhập | Lần đầu bấm Chụp ảnh |
| Thông báo (nhắc nấu ăn hằng ngày) | Nhắc vào bếp mỗi ngày vào giờ bạn chọn; mặc định tắt, bật/tắt trong Cài đặt | Khi bật công tắc Nhắc nấu ăn |
| Thông báo (nhắc hạn dùng) | Nhắc 08:00 ngày trước hạn của đồ trong tủ lạnh; tắt được trong Cài đặt AI | Lần đầu thêm đồ có hạn |
| Chọn file / ảnh | Chọn file sao lưu để khôi phục, chọn ảnh từ thư viện: dùng hộp chọn của hệ thống, không cần cấp quyền đọc bộ nhớ | Khi bấm Chọn file / Chọn ảnh |
| Internet | Gọi Gemini và tải link bài viết bạn nhập khi nhập công thức; các tính năng khác không cần mạng | - |

Từ chối quyền thì tính năng liên quan báo nhẹ nhàng, phần còn lại của app vẫn dùng bình thường.

## Giới hạn đã biết

- Chỉ nghiệm thu Android; iOS có khai báo quyền nhưng chưa build/kiểm thử.
- Nhận giọng nói là bấm-để-nói (nghe tối đa khoảng 5 giây), không có đánh thức bằng giọng. Cần máy có dịch vụ nhận giọng và giọng đọc tiếng Việt (nếu thiếu app sẽ báo, vẫn dùng nút bấm).
- Kết quả AI có thể sai (nhận diện nhầm nguyên liệu, định lượng lệch): luôn kiểm tra danh sách nguyên liệu trước khi soạn công thức; cảnh báo dị ứng chỉ là kiểm tra theo tên nguyên liệu, không thay thế việc đọc kỹ công thức. Câu hỏi về sức khoẻ trẻ em/dị ứng cần hỏi chuyên gia.
- Bản nháp AI chưa lưu chỉ nằm trong bộ nhớ: thoát app là mất, và nấu bản nháp không lưu phiên "Tiếp tục nấu". Nấu xong bản nháp chưa lưu mà chọn "Không lưu" thì không ghi lịch sử nấu.
- Tên model mặc định lấy theo app music_player; nếu model không còn tồn tại hãy vào Cài đặt AI tải lại danh sách model.
- Import công thức: link TikTok, Facebook, Instagram và các trang YouTube không phải video không đọc được (app gợi ý dán phần mô tả vào ô văn bản). Video YouTube riêng tư/bị giới hạn không đọc được. Trang web nặng hơn 2 MB, không phải HTML, hoặc phải đăng nhập/tải bằng JavaScript có thể không lấy được chữ. Link bài viết là nơi duy nhất ngoài Gemini mà app dùng Internet.
- Sao lưu: chưa có đồng bộ tự động qua cloud giữa các thành viên/nhiều máy (để dành Phase 2b); chuyển máy bằng file sao lưu. Ảnh nhật ký không nằm trong file sao lưu. Tối đa 20 MB mỗi file.
- Đi chợ gộp nguyên liệu chỉ khi cùng tên và cùng đơn vị (chỉ quy đổi g/kg và ml/l); khác đơn vị sẽ là các dòng riêng.
- Mẹo bếp và bài học là kiến thức tham khảo cho bếp gia đình, không thay thế tư vấn y tế/dinh dưỡng; trẻ nhỏ, bà bầu, người già và người sức khoẻ yếu cần chú ý các ghi chú an toàn thực phẩm (trứng lòng đào, đồ sống, mật ong cho trẻ dưới 1 tuổi...).
- Nhắc nấu ăn hằng ngày dùng thông báo thường nên giờ nhắc có thể lệch vài phút khi máy tiết kiệm pin; nội dung nhắc cố định tại lúc đặt (cập nhật khi mở app).
- Thống kê tính theo giờ địa phương của máy; đổi múi giờ hoặc chỉnh giờ máy sẽ làm chuỗi ngày thay đổi theo.
- Chưa có: calo/dinh dưỡng, đồng bộ nhiều máy qua mạng.

## Danh sách kiểm thử thủ công trên máy thật

Chạy trên một máy Android thật (nên thử cả máy Android 13+).

Hẹn giờ và thông báo
- [ ] Hẹn giờ 1 phút, tắt màn hình: có chuông đúng giờ; bấm vào thông báo mở lại app.
- [ ] Lần đầu hẹn giờ có hộp thoại xin quyền thông báo; từ chối thì có thông báo giải thích, hẹn giờ vẫn chạy khi mở màn hình.
- [ ] Chưa cấp báo thức chính xác: có gợi ý "Mở cài đặt" và dẫn đúng màn cấp quyền.
- [ ] 2 hẹn giờ chạy song song, thoát hẳn app (vuốt tắt) rồi mở lại: còn đúng thời gian; hẹn giờ đã quá hạn hơn 10 phút bị bỏ.
- [ ] Hết giờ khi đang mở app: hiện hộp thoại Hết giờ, rung và có âm báo; "+1 phút" và "Tắt" hoạt động.

Giọng nói
- [ ] Giọng đọc tiếng Việt rõ ràng; bật/tắt "Tự đọc"; đổi bước thì đọc bước mới.
- [ ] Bấm mic, nói "tiếp theo", "quay lại", "đọc lại", "hẹn giờ năm phút": đúng lệnh; TTS dừng trước khi nghe.
- [ ] Nói một câu hỏi tự do (ví dụ "nước kho mặn quá thì sao"): mở AI Chef và tự gửi câu hỏi.
- [ ] Từ chối quyền micro: có thông báo, nút bấm vẫn dùng được.
- [ ] Máy chưa cài giọng tiếng Việt: app báo một lần, không treo.

Màn hình khi nấu
- [ ] Nấu liên tục 20 phút trở lên: màn hình không tự tắt; thoát Cooking Mode thì màn hình tắt lại bình thường.
- [ ] Chữ hướng dẫn đọc được khi đứng cách khoảng 1 m; nút Trước/Sau dễ bấm khi tay ướt.

AI
- [ ] Chưa có key: tab Quét AI và AI Chef hiện hướng dẫn và nút "Nhập API Key", các màn khác vẫn chạy.
- [ ] Nhập key, "Kiểm tra key" báo hợp lệ; key sai báo lỗi tiếng Việt; xoá key hoạt động.
- [ ] Bật chế độ máy bay: bấm gợi ý AI báo "Không có kết nối mạng", app không treo; kho món có sẵn vẫn dùng được.
- [ ] Chụp ảnh tủ lạnh thật: nhận diện hợp lý, sửa được danh sách, "Gợi ý lại" chạy nhanh hơn (không gửi lại ảnh), soạn công thức, Lưu thành "AI đã lưu" và xem được khi tắt mạng.
- [ ] Ảnh gửi đi đã được thu nhỏ (cạnh dài tối đa 1024 px); chọn quá 4 ảnh trong thư viện không gửi quá 4.
- [ ] Đặt dị ứng "tôm" trong Hồ sơ rồi sinh món có tôm (hoặc món đã lưu có tôm): hiện cảnh báo đỏ ở Chi tiết.
- [ ] Số người mặc định trong Hồ sơ được dùng khi mở Chi tiết món.
- [ ] SOS với ảnh (chụp nồi đang nấu) trả lời ngắn gọn, tiếng Việt.
- [ ] Nấu xong bản nháp AI: hỏi "Lưu vào Sổ tay món nhà?"; chọn Lưu thì món hiện ở Khám phá (lọc "AI đã lưu").

Phase 2 (đặc tả `docs/PLAN_PHASE2.md`)
- [ ] Tủ lạnh: thêm đồ có hạn là ngày mai rồi chỉnh giờ máy tới 08:00 ngày hôm nay: có thông báo nhắc; xoá món thì không còn nhắc; tắt công tắc "Nhắc hạn dùng" thì mất toàn bộ nhắc.
- [ ] Thực đơn + Đi chợ: xếp vài món, tạo danh sách đi chợ, bấm Chia sẻ sang Zalo/Messenger: hiển thị đúng nhóm và ô tick.
- [ ] Nhập công thức bằng link YouTube công thức thật (video công khai): ra bản nháp đúng món, có link nguồn sau khi Lưu.
- [ ] Nhập công thức bằng một link bài viết công thức thật (ví dụ trang món ngon có công thức): ra đủ nguyên liệu và các bước; thử một link TikTok: app báo cần dán văn bản.
- [ ] Nhập công thức từ ảnh chụp trang sách/giấy ghi tay và từ ảnh chụp màn hình.
- [ ] Nấu xong một món đã lưu, bấm Hoàn thành: hiện bảng nhật ký; chụp ảnh, chấm sao, ghi chú, bấm "AI nhận xét"; lưu rồi mở Nhật ký bếp xem lại ảnh; mở Chi tiết món thấy khối "Lần nấu gần nhất"; xoá lần nấu thì ảnh biến mất.
- [ ] Sao lưu rồi gỡ app, cài lại, nhập lại API key, khôi phục (Thay thế): món tự thêm, yêu thích, tủ lạnh, thực đơn, đi chợ, nhật ký, hồ sơ gia đình đều còn; nhắc hạn dùng được đặt lại. Thử cả chế độ Gộp trên máy đã có dữ liệu.
- [ ] Chọn một file không phải sao lưu (ảnh, file văn bản bất kỳ) ở màn khôi phục: báo lỗi tiếng Việt, dữ liệu không đổi.
- [ ] Mở file sao lưu bằng trình soạn thảo văn bản: không thấy API key.

Phase 3 (đặc tả `docs/PLAN_PHASE3.md`)
- [ ] Cài đè bản Phase 3 lên bản cũ: có 27 món, yêu thích và món đã lưu còn nguyên, kỹ năng có món thực hành đã nấu trước đó được đánh dấu hoàn thành.
- [ ] Nấu xong một món thực hành (ví dụ Cơm trắng): hiện SnackBar "Hoàn thành kỹ năng" và bài học "Nấu cơm ngon" chuyển sang đã xong; "Đánh dấu chưa xong" hoạt động.
- [ ] Khám phá > Mẹo bếp: tìm "khu tanh", "thay giam", "com nhao" (không dấu) ra đúng mẹo; chạm vào mẹo xem chi tiết và kỹ năng liên quan; mở Chi tiết món có "Dầu hào" thấy 🔄 và mở đúng mục thay thế.
- [ ] Hỏi AI Chef: chưa có key thì hiện hướng dẫn nhập key; có key thì hỏi "thay sả bằng gì khi kho cá" nhận trả lời dưới 120 từ, tiếng Việt.
- [ ] Đọc soát nội dung mẹo và bài học có liên quan an toàn thực phẩm (trứng lòng đào, rã đông, cơm nguội, mật ong cho trẻ dưới 1 tuổi) xem có đúng với thực tế bếp nhà bạn không.
- [ ] Thống kê: nấu vài món liên tiếp nhiều ngày (hoặc chỉnh giờ máy), kiểm tra chuỗi ngày, món đã chinh phục, biểu đồ 8 tuần, huy hiệu mở khoá; sửa giá ăn ngoài/tự nấu thì số "Tiết kiệm (ước tính)" đổi theo; thẻ streak ở Trang chủ chạm vào mở Thống kê.
- [ ] Qua nửa đêm khi chưa nấu: chuỗi ngày của hôm qua vẫn còn đến hết ngày mới; sang ngày kế tiếp mà vẫn chưa nấu thì chuỗi về 0.
- [ ] Nhắc nấu ăn hằng ngày: bật trong Cài đặt, chọn giờ gần (ví dụ 2 phút nữa) rồi khoá máy: có thông báo đúng giờ, nội dung đúng (thực đơn hôm nay hoặc "Giữ chuỗi"); hôm sau vẫn nhắc; tắt công tắc thì hết nhắc; từ chối quyền thông báo thì có SnackBar hướng dẫn.
- [ ] Sao lưu rồi khôi phục (Thay thế) ở máy khác: tiến độ học và giá ước tính được giữ; khôi phục file sao lưu cũ (phiên bản 1) vẫn thành công.
