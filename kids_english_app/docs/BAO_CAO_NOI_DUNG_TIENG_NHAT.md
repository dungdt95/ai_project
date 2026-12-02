# Báo cáo nội dung 25 chủ đề tiếng Nhật (`ja_t01` → `ja_t25`)

> Ngày: 25/11/2026. Nguồn: [CHUONG_TRINH_25_CHU_DE_TIENG_NHAT.md](CHUONG_TRINH_25_CHU_DE_TIENG_NHAT.md).
> Nguồn nội dung: `kids_english_app/content_packs/ja_tXX_*/` (topic.json + images/ + audio/).
> Gói phát hành: `kids_english_app/docs/packs/ja_tXX_*.bvpack` (version 1, `"lang": "ja"` trong `index.json`).

## 1. Tổng kết

| Hạng mục | Số lượng | Ghi chú |
|---|---|---|
| Chủ đề | 25 | 5 level × 5 chủ đề |
| Từ vựng | **266** | Giáo trình ghi 264 — đếm thực tế theo danh sách là 266 |
| Ảnh dùng lại từ bộ tiếng Anh | 238 | |
| Ảnh cần vẽ mới | **28** | App hiện ô chữ thay thế cho tới khi có ảnh (mục 3) |
| Mẫu câu Học cùng con | 36 | Giáo trình ghi 50 — danh sách thực tế chỉ có 36 |
| Bài học | 100 | 4 bài/chủ đề, cấu trúc theo chủ đề tiếng Anh tương ứng |
| Lệnh vận động TPR | 49 | Tiếng Nhật, dùng lại ảnh động tác có sẵn |
| File giọng đọc mp3 | 642 | Edge TTS `ja-JP-NanamiNeural`, 0 lỗi |
| Bài hát | 0 | Chưa có (cần Suno) → app ẩn nút "うたおう" |

Kiểm tra tự động (`app/test/japanese_content_test.dart`): cả 25 chủ đề qua `Topic.fromJson` + `validateTopic` của app, `lang = ja`, id không trùng và có tiền tố `ja_`, không có Kanji trong chữ hiển thị, mỗi từ có `reading` (romaji), đủ mọi file âm thanh, không dùng âm thanh hướng dẫn tiếng Anh; 25 gói `.bvpack` cài được qua `PackInstaller`.

## 2. Bảng theo chủ đề

| # | Mã | Từ | Ảnh dùng lại | Ảnh thiếu | Mẫu câu | Lệnh TPR | File mp3 |
|---|---|---|---|---|---|---|---|
| 01 | ja_t01_aisatsu | 10 | 4 | 6 | 2 | 1 | 24 |
| 02 | ja_t02_iro | 10 | 10 | 0 | 2 | 1 | 24 |
| 03 | ja_t03_kazu | 10 | 10 | 0 | 2 | 1 | 24 |
| 04 | ja_t04_doubutsu | 12 | 12 | 0 | 2 | 2 | 29 |
| 05 | ja_t05_karada | 12 | 11 | 1 | 2 | 4 | 31 |
| 06 | ja_t06_kazoku | 10 | 10 | 0 | 2 | 2 | 25 |
| 07 | ja_t07_doubutsuen | 12 | 11 | 1 | 2 | 2 | 29 |
| 08 | ja_t08_umi_mushi | 10 | 10 | 0 | 2 | 2 | 25 |
| 09 | ja_t09_katachi | 10 | 10 | 0 | 1 | 2 | 24 |
| 10 | ja_t10_ookisa | 10 | 6 | 4 | 1 | 2 | 24 |
| 11 | ja_t11_kudamono | 10 | 9 | 1 | 1 | 2 | 24 |
| 12 | ja_t12_tabemono | 12 | 9 | 3 | 2 | 2 | 29 |
| 13 | ja_t13_omocha | 10 | 10 | 0 | 2 | 2 | 25 |
| 14 | ja_t14_fuku | 10 | 9 | 1 | 2 | 2 | 25 |
| 15 | ja_t15_ouchi | 12 | 11 | 1 | 1 | 2 | 28 |
| 16 | ja_t16_kimochi | 10 | 10 | 0 | 1 | 2 | 24 |
| 17 | ja_t17_ugoki | 12 | 11 | 1 | 1 | 2 | 28 |
| 18 | ja_t18_seikatsu | 10 | 10 | 0 | 1 | 2 | 24 |
| 19 | ja_t19_shokki | 10 | 9 | 1 | 1 | 2 | 24 |
| 20 | ja_t20_hantai | 10 | 10 | 0 | 1 | 2 | 24 |
| 21 | ja_t21_norimono | 12 | 11 | 1 | 1 | 2 | 28 |
| 22 | ja_t22_tenki_shizen | 12 | 8 | 4 | 1 | 2 | 28 |
| 23 | ja_t23_youchien | 10 | 9 | 1 | 1 | 2 | 24 |
| 24 | ja_t24_oshigoto | 10 | 10 | 0 | 1 | 2 | 24 |
| 25 | ja_t25_matsuri | 10 | 8 | 2 | 1 | 2 | 24 |
| | **Tổng** | **266** | **238** | **28** | **36** | **49** | **642** |

## 3. 28 ảnh cần vẽ mới

Đặt file đúng đường dẫn `content_packs/<topic>/images/topics/<topic>/<tên>.png` (512×512, nền trong suốt, cùng phong cách chibi với bộ ảnh hiện có — xem `ASSET_SPEC_20_NEW_TOPICS.md` mục 1), rồi đóng gói lại chủ đề đó.

| Topic | Tên file | Từ | Nghĩa | Gợi ý vẽ (English) |
|---|---|---|---|---|
| ja_t01_aisatsu | arigatou.png | ありがとう | Cảm ơn | Cartoon child bowing/smiling with hands together, heart sparkles |
| ja_t01_aisatsu | gomen_ne.png | ごめんね | Xin lỗi | Child with apologetic face, hands pressed together, small sweat drop |
| ja_t01_aisatsu | hai.png | はい | Vâng / Có ạ | Child smiling, raising one hand, nodding yes |
| ja_t01_aisatsu | iie.png | いいえ | Không ạ | Child shaking head, hands crossed in front |
| ja_t01_aisatsu | itadakimasu.png | いただきます | Con xin mời cơm | Child with palms together before a bowl of rice and chopsticks |
| ja_t01_aisatsu | gochisousama.png | ごちそうさま | Cảm ơn vì bữa ăn ngon | Child with palms together, happy full tummy, empty bowl |
| ja_t05_karada | ha.png | は | Răng | Big smiling mouth showing shiny white teeth |
| ja_t07_doubutsuen | koara.png | コアラ | Gấu túi Koala | Cute koala hugging a eucalyptus branch |
| ja_t10_ookisa | mijikai.png | みじかい | Ngắn | Very short pencil next to a long one |
| ja_t10_ookisa | karui.png | かるい | Nhẹ | Feather floating / child lifting a light box easily |
| ja_t10_ookisa | ippai.png | いっぱい | Nhiều | Glass overflowing with water / many items piled up |
| ja_t10_ookisa | sukoshi.png | すこし | Ít | Glass with just a little water |
| ja_t11_kudamono | meron.png | メロン | Dưa lưới | Whole green melon with a slice showing pale-green flesh |
| ja_t12_tabemono | onigiri.png | おにぎり | Cơm nắm Nhật | Triangle rice ball wrapped with nori |
| ja_t12_tabemono | sushi.png | すし | Sushi | Nigiri sushi (salmon/egg) on a small plate |
| ja_t12_tabemono | misoshiru.png | みそしる | Súp Miso | Lacquer bowl of miso soup with tofu and wakame, steam |
| ja_t14_fuku | pajama.png | パジャマ | Đồ ngủ | Child in cute pajamas with moon/stars pattern |
| ja_t15_ouchi | toire.png | トイレ | Nhà vệ sinh | Child-friendly toilet in a small bathroom |
| ja_t17_ugoki | tataku.png | たたく | Vỗ | Hands patting a drum, motion lines |
| ja_t19_shokki | obentou.png | おべんとう | Hộp cơm Bento | Open bento box with rice, egg, sausage octopus, broccoli |
| ja_t21_norimono | shinkansen.png | しんかんせん | Tàu Shinkansen | White bullet train with blue line, speed lines |
| ja_t22_tenki_shizen | sakura.png | さくら | Hoa anh đào | Cherry blossom branch, pink petals falling |
| ja_t22_tenki_shizen | haru.png | はる | Mùa xuân | Spring scene: blossoms, tulips, butterflies |
| ja_t22_tenki_shizen | natsu.png | なつ | Mùa hè | Summer scene: bright sun, watermelon, beach |
| ja_t22_tenki_shizen | fuyu.png | ふゆ | Mùa đông | Winter scene: snow, scarf, snowman |
| ja_t23_youchien | origami.png | おりがみ | Giấy gấp Origami | Colorful folded paper crane and squares |
| ja_t25_matsuri | koinobori.png | こいのぼり | Cờ cá chép Nhật | Carp streamers on a pole, blue sky |
| ja_t25_matsuri | yukidaruma.png | ゆきだるま | Người tuyết | Snowman with carrot nose, scarf, bucket hat |

## 4. Quyết định nội dung cần người biết tiếng Nhật duyệt

- **Câu ví dụ cho 266 từ** được soạn mới (giáo trình không có): câu ngắn, chỉ Hiragana/Katakana, nhiều từ tượng thanh (`いぬが わんわん ほえるよ！`, `はみがき ごしごし！`).
- **Lệnh TPR** tiếng Nhật soạn theo lệnh của chủ đề tiếng Anh tương ứng (`てを ふって！`, `ことりさんみたいに とぼう！`).
- **Ảnh dùng gần đúng**: おはよう → `wake_up`, おやすみ → `good_night`, ひくい → `short`, あし → `legs`, みかん → `orange`, ママ/パパ/あかちゃん/ともだち → ảnh t01 tiếng Anh.
- **ja_t01**: bản tiếng Anh t01 chỉ có 3 bài, nên ja_t01 theo mẫu 4 bài của t06; một lệnh TPR `ja_cmd_wave_hello`.
- **Giọng đọc**: Edge chỉ có 2 giọng Nhật (`Nanami`, `Keita`). Dùng Nanami: từ/câu tốc độ −10%; lệnh của Momo −5%, cao độ +20Hz.
- **Đọc đúng từ đồng âm**: `tools/voice/ja_tts_overrides.json` cho TTS đọc theo Kanji ẩn (は→歯, め→目, はち→蜂, たこ→蛸/凧, はな→鼻/花, số 1–10…); chữ hiển thị vẫn là kana. Nên nghe duyệt các từ này.
- **Trùng âm giữa chủ đề**: はな (t05/t22), はち (t03/t08), たこ (t08/t13) — id tách theo số chủ đề.

## 5. Việc còn lại

1. Vẽ 28 ảnh (mục 3) rồi đóng gói lại các chủ đề liên quan: trong `app/`, chạy `dart run tools/pack_topic.dart <topic_id> --out ../docs/packs` (version tự tăng).
2. 25 bài hát tiếng Nhật trên Suno + căn karaoke (`integrate-song` skill), thêm khối `song` vào `topic.json`.
3. Người biết tiếng Nhật duyệt câu ví dụ, lệnh TPR, và nghe thử giọng đọc.
4. (Tuỳ chọn) bổ sung mẫu câu thứ hai cho các chủ đề chỉ có 1 câu để đủ 50.
5. Tải `docs/packs/index.json` + 25 file `ja_*.bvpack` lên folder Google Drive.
