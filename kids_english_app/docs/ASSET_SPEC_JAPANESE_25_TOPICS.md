# ĐẶC TẢ TÀI NGUYÊN TIẾNG NHẬT (ASSET SPECIFICATION – JAPANESE)
## 25 Chủ Đề Tiếng Nhật (`ja_t01` → `ja_t25`) – Ứng dụng "Bé Vui Ngoại Ngữ"

> **Mục đích:** Tài liệu độc lập dùng để sản xuất toàn bộ hình ảnh mới, âm thanh giọng đọc tiếng Nhật (`ja-JP`), giọng hướng dẫn Momo tiếng Nhật và **25 bài hát Suno AI tiếng Nhật** (100% lời sáng tác gốc chống bản quyền) cho 25 gói `.bvpack` tiếng Nhật (`"lang": "ja"`).
>
> **Tài liệu liên quan:**
> - Kiến trúc Đa ngôn ngữ: [KE_HOACH_DA_NGON_NGU.md](file:///d:/workspace/ai_project/kids_english_app/docs/KE_HOACH_DA_NGON_NGU.md)
> - Chương trình 25 chủ đề Tiếng Nhật: [CHUONG_TRINH_25_CHU_DE_TIENG_NHAT.md](file:///d:/workspace/ai_project/kids_english_app/docs/CHUONG_TRINH_25_CHU_DE_TIENG_NHAT.md)
> - Đặc tả hình ảnh gốc Tiếng Anh: [ASSET_SPEC.md](file:///d:/workspace/ai_project/kids_english_app/docs/ASSET_SPEC.md) & [ASSET_SPEC_20_NEW_TOPICS.md](file:///d:/workspace/ai_project/kids_english_app/docs/ASSET_SPEC_20_NEW_TOPICS.md)

---

## 1. Style Guide & Quy Chuẩn Kỹ Thuật

### 1.1. Master Style Prompt (Giữ đồng nhất 100% với bản Tiếng Anh)
```text
children's book flat vector illustration for 4-year-old preschoolers, cute rounded friendly shapes, thick clean dark-brown outlines (#3D2C2E), warm soft pastel color palette, minimal details, single clear subject centered, isolated on a pure transparent background (or solid white #FFFFFF for easy background removal), no text, no watermark, no complex shadows, Duolingo ABC and Khan Academy Kids art style
```

### 1.2. Character Sheet – Chú khỉ MOMO (Phiên bản Tiếng Nhật)
```text
CHARACTER MOMO: A cute happy baby monkey mascot, 4 years old look, warm cinnamon brown fur (#C67D3B), cream beige face and round tummy (#FFF1D6), big expressive dark brown eyes, round ears, wearing a bright turquoise T-shirt (#2EC4B6) with a small yellow star (#FFD23F) on the chest (or a cute turquoise Japanese festival happi coat for festival covers), short tail curled up. Flat vector illustration style, thick clean dark-brown outlines (#3D2C2E), consistent proportions.
```

### 1.3. Quy chuẩn Âm thanh Tiếng Nhật (`ja-JP`)
| Loại âm thanh | Định dạng | Thông số | Giọng đọc khuyến nghị (Edge-TTS / Voice Actor) |
|---|---|---|---|
| **Từ vựng & Câu (`audio/words/`, `audio/sentences/`)** | `.mp3` | 44.1kHz, Mono, 64–128kbps | `ja-JP-NanamiNeural` (nữ ấm áp, chuẩn Tokyo, rate `-10%`) hoặc `ja-JP-MayuNeural` (giọng trẻ thơ dễ thương) |
| **Giọng Momo hướng dẫn (`audio/instructions/ja/`)** | `.mp3` | 44.1kHz, Mono, 64–128kbps | `ja-JP-MayuNeural` (hào hứng, pitch `+5%`, rate `-5%`) |
| **Bài hát Karaoke (`audio/songs/ja_sXX_*.mp3`)** | `.mp3` | 44.1kHz, Stereo, 128kbps | **Suno AI** (96–108 BPM, rõ chữ Hiragana, độ dài 30–65s, căn mốc `0.1s` bằng `integrate_song.js` v2.2) |

---

## 2. PHẦN A – HÌNH ẢNH CẦN TẠO MỚI & CHIẾN LƯỢC TÁI SỬ DỤNG

* **Chiến lược tái sử dụng:** **236 / 264 từ vựng**, toàn bộ **25 ảnh đảo 2.5D (`island_t01..t25.png`)**, **25 ảnh bìa bài hát**, và **100 ảnh sticker** có thể **copy tái sử dụng 100%** từ bộ tài nguyên Tiếng Anh.
* **Chỉ cần tạo mới 28 ảnh PNG (`512×512`, nền trong suốt)** cho các từ vựng đặc trưng văn hóa Nhật Bản dưới đây:

### A1. 28 Hình Từ Vựng Đặc Trưng Nhật Bản Cần Tạo Mới (`512×512`, PNG nền trong suốt)

| # | `word_id` | Chữ Nhật (`reading`) | Nghĩa TV | Đường dẫn file | Prompt chi tiết (+ `[Master Style Prompt]`) |
|---|---|---|---|---|---|
| 1 | `ja_t01_arigatou` | ありがとう (`arigatou`) | Cảm ơn | `images/topics/ja_t01_aisatsu/arigatou.png` | A cute 4-year-old Japanese child bowing gently with a warm grateful smile and a glowing pink heart floating above |
| 2 | `ja_t01_gomen_ne` | ごめんね (`gomen ne`) | Xin lỗi | `images/topics/ja_t01_aisatsu/gomen_ne.png` | A cute apologetic 4-year-old child putting both palms together softly with a gentle shy smile |
| 3 | `ja_t01_hai` | はい (`hai`) | Vâng / Có ạ | `images/topics/ja_t01_aisatsu/hai.png` | A cheerful 4-year-old child raising one hand high enthusiastically with a big green circle OK badge behind |
| 4 | `ja_t01_iie` | いいえ (`iie`) | Không ạ | `images/topics/ja_t01_aisatsu/iie.png` | A cute child gently waving one hand side-to-side with a polite calm expression |
| 5 | `ja_t01_itadakimasu` | いただきます (`itadakimasu`) | Con xin mời cơm | `images/topics/ja_t01_aisatsu/itadakimasu.png` | A happy 4-year-old child sitting before a bowl of rice putting both palms together respectfully before eating |
| 6 | `ja_t01_gochisousama` | ごちそうさま (`gochisousama`) | Cảm ơn bữa ăn | `images/topics/ja_t01_aisatsu/gochisousama.png` | A happy satisfied child smiling with an empty sparkling clean rice bowl and palms together thanking for the meal |
| 7 | `ja_t05_ha` | は (`ha`) | Răng | `images/topics/ja_t05_karada/ha.png` | A cute glossy smiling white TOOTH character sparkling clean with tiny yellow stars |
| 8 | `ja_t07_koara` | コアラ (`koara`) | Gấu túi Koala | `images/topics/ja_t07_doubutsuen/koara.png` | A cute fluffy pastel-gray baby koala hugging a small green eucalyptus branch with a sleepy happy smile |
| 9 | `ja_t10_mijikai` | みじかい (`mijikai`) | Ngắn | `images/topics/ja_t10_ookisa/mijikai.png` | A cute SHORT yellow crayon next to a very long pencil to clearly show SHORT length |
| 10 | `ja_t10_karui` | かるい (`karui`) | Nhẹ | `images/topics/ja_t10_ookisa/karui.png` | A soft pastel white feather floating lightly in the air with tiny breeze swirls |
| 11 | `ja_t10_ippai` | いっぱい (`ippai`) | Nhiều | `images/topics/ja_t10_ookisa/ippai.png` | A bright basket overflowing with MANY colorful shiny stars and red apples |
| 12 | `ja_t10_sukoshi` | すこし (`sukoshi`) | Ít | `images/topics/ja_t10_ookisa/sukoshi.png` | A small wooden plate holding just TWO tiny red strawberries to clearly show A LITTLE |
| 13 | `ja_t11_meron` | メロン (`meron`) | Dưa lưới Nhật | `images/topics/ja_t11_kudamono/meron.png` | A round Japanese musk MELON with pale green netted skin, a cute T-shaped stem, and a juicy green slice in front |
| 14 | `ja_t12_onigiri` | おにぎり (`onigiri`) | Cơm nắm Nhật | `images/topics/ja_t12_tabemono/onigiri.png` | A cute triangular white rice ONIGIRI wrapped at the bottom with a crisp dark-green nori seaweed strip and a tiny smiling face |
| 15 | `ja_t12_sushi` | すし (`sushi`) | Sushi | `images/topics/ja_t12_tabemono/sushi.png` | Two cute colorful pieces of Japanese nigiri SUSHI (orange salmon and yellow tamago egg) on a small wooden plate |
| 16 | `ja_t12_misoshiru` | みそしる (`misoshiru`) | Súp Miso | `images/topics/ja_t12_tabemono/misoshiru.png` | A traditional red-and-black Japanese lacquer bowl of warm MISO SOUP with soft white tofu cubes and green onions, gentle steam |
| 17 | `ja_t14_pajama` | パジャマ (`pajama`) | Đồ ngủ | `images/topics/ja_t14_fuku/pajama.png` | A cozy pastel-blue two-piece child's PAJAMAS set decorated with tiny yellow moons and stars |
| 18 | `ja_t15_toire` | トイレ (`toire`) | Nhà vệ sinh | `images/topics/ja_t15_ouchi/toire.png` | A clean cute pastel-white toddler-friendly TOILET with a yellow duck decal and a small roll of toilet paper |
| 19 | `ja_t17_tataku` | たたく (`tataku`) | Vỗ / Đánh trống | `images/topics/ja_t17_ugoki/tataku.png` | A cheerful 4-year-old child clapping both hands together happily with yellow sound-burst lines |
| 20 | `ja_t19_obentou` | おべんとう (`obentou`) | Hộp cơm Bento | `images/topics/ja_t19_shokki/obentou.png` | A cute open Japanese BENTO lunchbox with a smiling rice ball, cherry tomatoes, broccoli, and rolled yellow egg |
| 21 | `ja_t21_shinkansen` | しんかんせん (`shinkansen`) | Tàu Shinkansen | `images/topics/ja_t21_norimono/shinkansen.png` | A sleek cute white-and-blue Japanese SHINKANSEN bullet train zooming happily along a track with speed lines |
| 22 | `ja_t22_sakura` | さくら (`sakura`) | Hoa anh đào | `images/topics/ja_t22_tenki_shizen/sakura.png` | A blooming branch of soft pastel-pink Japanese SAKURA cherry blossoms with floating petals |
| 23 | `ja_t22_haru` | はる (`haru`) | Mùa xuân | `images/topics/ja_t22_tenki_shizen/haru.png` | A sunny SPRING vignette with pink cherry blossom trees, tulips, and a fluttering yellow butterfly |
| 24 | `ja_t22_natsu` | なつ (`natsu`) | Mùa hè | `images/topics/ja_t22_tenki_shizen/natsu.png` | A bright SUMMER vignette with a big yellow sunflower, warm sun, and a slice of watermelon |
| 25 | `ja_t22_fuyu` | ふゆ (`fuyu`) | Mùa đông | `images/topics/ja_t22_tenki_shizen/fuyu.png` | A cozy WINTER vignette with gentle falling snowflakes, a snowy pine tree, and warm mittens |
| 26 | `ja_t23_origami` | おりがみ (`origami`) | Giấy gấp Origami | `images/topics/ja_t23_youchien/origami.png` | A colorful folded red paper ORIGAMI crane next to neat square sheets of pastel origami paper |
| 27 | `ja_t25_koinobori` | こいのぼり (`koinobori`) | Cờ cá chép Nhật | `images/topics/ja_t25_matsuri/koinobori.png` | Three colorful Japanese KOINOBORI carp streamers (black, red, blue) flying joyfully on a wooden pole in the breeze |
| 28 | `ja_t25_yukidaruma` | ゆきだるま (`yukidaruma`) | Người tuyết Nhật | `images/topics/ja_t25_matsuri/yukidaruma.png` | A cute traditional Japanese two-ball snowman YUKIDARUMA wearing a red bucket hat and cozy scarf |

---

## 3. PHẦN B – DANH SÁCH ÂM THANH TIẾNG NHẬT (`ja-JP`)

### B1. Giọng đọc Từ vựng & Câu ví dụ – 25 Chủ đề (`528 file MP3`: 264 từ + 264 câu)

#### Chủ đề 1: あいさつ (`ja_t01_aisatsu`)
| # | `word_id` | Chữ Nhật (`text`) | Romaji (`reading`) | Nghĩa TV (`vi`) | File TỪ (`audio/words/...`) | Câu ví dụ Tiếng Nhật (`sentence`) |
|---|---|---|---|---|---|---|
| 1 | `ja_t01_ohayou` | おはよう | ohayou | Chào buổi sáng | `audio/words/ja_t01_ohayou.mp3` | おはよう！きょうも げんき！ |
| 2 | `ja_t01_konnichiwa` | こんにちは | konnichiwa | Xin chào | `audio/words/ja_t01_konnichiwa.mp3` | こんにちは！あそぼうね！ |
| 3 | `ja_t01_sayounara` | さようなら | sayounara | Tạm biệt | `audio/words/ja_t01_sayounara.mp3` | さようなら！また あした！ |
| 4 | `ja_t01_oyasumi` | おやすみ | oyasumi | Chúc ngủ ngon | `audio/words/ja_t01_oyasumi.mp3` | おやすみ！いい ゆめ みてね！ |
| 5 | `ja_t01_arigatou` | ありがとう | arigatou | Cảm ơn | `audio/words/ja_t01_arigatou.mp3` | ありがとう！うれしいな！ |
| 6 | `ja_t01_gomen_ne` | ごめんね | gomen ne | Xin lỗi | `audio/words/ja_t01_gomen_ne.mp3` | ごめんね！いいよ！ |
| 7 | `ja_t01_hai` | はい | hai | Vâng / Có ạ | `audio/words/ja_t01_hai.mp3` | はい！わかりました！ |
| 8 | `ja_t01_iie` | いいえ | iie | Không ạ | `audio/words/ja_t01_iie.mp3` | いいえ、だいじょうぶ だよ！ |
| 9 | `ja_t01_itadakimasu` | いただきます | itadakimasu | Con xin mời cơm | `audio/words/ja_t01_itadakimasu.mp3` | て を あわせて、いただきます！ |
| 10 | `ja_t01_gochisousama` | ごちそうさま | gochisousama | Cảm ơn bữa ăn | `audio/words/ja_t01_gochisousama.mp3` | おいしかった！ごちそうさま！ |

#### Chủ đề 2: いろ (`ja_t02_iro`)
| # | `word_id` | Chữ Nhật | Romaji | Nghĩa TV | File TỪ | Câu ví dụ Tiếng Nhật |
|---|---|---|---|---|---|---|
| 11 | `ja_t02_aka` | あか | aka | Màu đỏ | `audio/words/ja_t02_aka.mp3` | あか！あかい りんご！ |
| 12 | `ja_t02_ao` | あお | ao | Màu xanh dương | `audio/words/ja_t02_ao.mp3` | あお！あおい そら！ |
| 13 | `ja_t02_kiiro` | きいろ | kiiro | Màu vàng | `audio/words/ja_t02_kiiro.mp3` | きいろ！きいろい おひさま！ |
| 14 | `ja_t02_midori` | みどり | midori | Màu xanh lá | `audio/words/ja_t02_midori.mp3` | みどり！みどりの はっぱ！ |
| 15 | `ja_t02_orenji` | オレンジ | orenji | Màu cam | `audio/words/ja_t02_orenji.mp3` | オレンジ！おいしい みかん！ |
| 16 | `ja_t02_pinku` | ピンク | pinku | Màu hồng | `audio/words/ja_t02_pinku.mp3` | ピンク！かわいい おはな！ |
| 17 | `ja_t02_murasaki` | むらさき | murasaki | Màu tím | `audio/words/ja_t02_murasaki.mp3` | むらさき！あまい ぶどう！ |
| 18 | `ja_t02_kuro` | くろ | kuro | Màu đen | `audio/words/ja_t02_kuro.mp3` | くろ！くろい ぼうし！ |
| 19 | `ja_t02_shiro` | しろ | shiro | Màu trắng | `audio/words/ja_t02_shiro.mp3` | しろ！ふわふわ しろい くも！ |
| 20 | `ja_t02_chairo` | ちゃいろ | chairo | Màu nâu | `audio/words/ja_t02_chairo.mp3` | ちゃいろ！モモは ちゃいろ！ |

#### Chủ đề 3: かず 1–10 (`ja_t03_kazu`)
| # | `word_id` | Chữ Nhật | Romaji | Nghĩa TV | File TỪ | Câu ví dụ Tiếng Nhật |
|---|---|---|---|---|---|---|
| 21 | `ja_t03_ichi` | いち | ichi | Số 1 | `audio/words/ja_t03_ichi.mp3` | いち！きらきら ほし ひとつ！ |
| 22 | `ja_t03_ni` | に | ni | Số 2 | `audio/words/ja_t03_ni.mp3` | に！いちご が ふたつ！ |
| 23 | `ja_t03_san` | さん | san | Số 3 | `audio/words/ja_t03_san.mp3` | さん！あひる が さんば！ |
| 24 | `ja_t03_yon` | よん | yon | Số 4 | `audio/words/ja_t03_yon.mp3` | よん！よんさい に なったよ！ |
| 25 | `ja_t03_go` | ご | go | Số 5 | `audio/words/ja_t03_go.mp3` | ご！ての ゆび ごほん！ |
| 26 | `ja_t03_roku` | ろく | roku | Số 6 | `audio/words/ja_t03_roku.mp3` | ろく！ふうせん が ろっこ！ |
| 27 | `ja_t03_nana` | なな | nana | Số 7 | `audio/words/ja_t03_nana.mp3` | なな！にじいろ の ほし！ |
| 28 | `ja_t03_hachi` | はち | hachi | Số 8 | `audio/words/ja_t03_hachi.mp3` | はち！にんじん が はっぽん！ |
| 29 | `ja_t03_kyuu` | きゅう | kyuu | Số 9 | `audio/words/ja_t03_kyuu.mp3` | きゅう！あおい ちょうちょ！ |
| 30 | `ja_t03_juu` | じゅう | juu | Số 10 | `audio/words/ja_t03_juu.mp3` | じゅう！りょうて の ゆび じゅっぽん！ |

#### Chủ đề 4: どうぶつ (`ja_t04_doubutsu`)
| # | `word_id` | Chữ Nhật | Romaji | Nghĩa TV | File TỪ | Câu ví dụ Tiếng Nhật |
|---|---|---|---|---|---|---|
| 31 | `ja_t04_inu` | いぬ | inu | Con chó | `audio/words/ja_t04_inu.mp3` | いぬ だよ！わんわん！ |
| 32 | `ja_t04_neko` | ねこ | neko | Con mèo | `audio/words/ja_t04_neko.mp3` | ねこ だよ！にゃーにゃー！ |
| 33 | `ja_t04_tori` | とり | tori | Con chim | `audio/words/ja_t04_tori.mp3` | とり が ちゅんちゅん とぶよ！ |
| 34 | `ja_t04_sakana` | さかな | sakana | Con cá | `audio/words/ja_t04_sakana.mp3` | さかな が すいすい およぐよ！ |
| 35 | `ja_t04_ahiru` | あひる | ahiru | Con vịt | `audio/words/ja_t04_ahiru.mp3` | あひる だよ！がーがー！ |
| 36 | `ja_t04_niwatori` | にわとり | niwatori | Con gà | `audio/words/ja_t04_niwatori.mp3` | にわとり！こけこっこー！ |
| 37 | `ja_t04_ushi` | うし | ushi | Con bò | `audio/words/ja_t04_ushi.mp3` | おおきい うし！もーもー！ |
| 38 | `ja_t04_buta` | ぶた | buta | Con heo | `audio/words/ja_t04_buta.mp3` | ピンクの ぶた！ぶーぶー！ |
| 39 | `ja_t04_uma` | うま | uma | Con ngựa | `audio/words/ja_t04_uma.mp3` | うま が パカパカ はしるよ！ |
| 40 | `ja_t04_usagi` | うさぎ | usagi | Con thỏ | `audio/words/ja_t04_usagi.mp3` | うさぎ が ぴょんぴょん とぶよ！ |
| 41 | `ja_t04_nezumi` | ねずみ | nezumi | Con chuột | `audio/words/ja_t04_nezumi.mp3` | ちいさい ねずみ！ちゅーちゅー！ |
| 42 | `ja_t04_hitsuji` | ひつじ | hitsuji | Con cừu | `audio/words/ja_t04_hitsuji.mp3` | ふわふわ ひつじ！めーめー！ |

#### Chủ đề 5: からだ (`ja_t05_karada`)
| # | `word_id` | Chữ Nhật | Romaji | Nghĩa TV | File TỪ | Câu ví dụ Tiếng Nhật |
|---|---|---|---|---|---|---|
| 43 | `ja_t05_atama` | あたま | atama | Đầu | `audio/words/ja_t05_atama.mp3` | あたま に さわって ポンポン！ |
| 44 | `ja_t05_me` | め | me | Mắt | `audio/words/ja_t05_me.mp3` | きらきら おおきい め！ |
| 45 | `ja_t05_mimi` | みみ | mimi | Tai | `audio/words/ja_t05_mimi.mp3` | みみ で よく きいてね！ |
| 46 | `ja_t05_hana` | はな | hana | Mũi | `audio/words/ja_t05_hana.mp3` | かわいい ちいさい はな！ |
| 47 | `ja_t05_kuchi` | くち | kuchi | Miệng | `audio/words/ja_t05_kuchi.mp3` | おおきく くち を あー！ |
| 48 | `ja_t05_kami` | かみ | kami | Tóc | `audio/words/ja_t05_kami.mp3` | かみ を きれいに とかそう！ |
| 49 | `ja_t05_te` | て | te | Bàn tay | `audio/words/ja_t05_te.mp3` | て を ぱちぱち たたこう！ |
| 50 | `ja_t05_yubi` | ゆび | yubi | Ngón tay | `audio/words/ja_t05_yubi.mp3` | ゆび を にぎにぎ うごかそう！ |
| 51 | `ja_t05_ude` | うで | ude | Cánh tay | `audio/words/ja_t05_ude.mp3` | うで を たかく のばそう！ |
| 52 | `ja_t05_ashi` | あし | ashi | Chân | `audio/words/ja_t05_ashi.mp3` | あし で どんっ！あるこう！ |
| 53 | `ja_t05_onaka` | おなか | onaka | Bụng | `audio/words/ja_t05_onaka.mp3` | まるい おなか を なでなで！ |
| 54 | `ja_t05_ha` | は | ha | Răng | `audio/words/ja_t05_ha.mp3` | しろい は を ごしごし みがこう！ |

#### Chủ đề 6 → Chủ đề 15 (Level 2 & Level 3 – Danh sách từ vựng chuẩn)
*(Mỗi từ đều có file câu tương ứng `audio/sentences/<word_id>_s.mp3` đọc câu mẫu bên cột cuối)*

| Chủ đề | Danh sách từ (`word_id` : `text` / `reading` / `vi` – Câu ví dụ) |
|---|---|
| **6. かぞく** (`ja_t06_kazoku`) | `ja_t06_kazoku`: かぞく (*kazoku* – Gia đình – だいすきな かぞく！) · `ja_t06_mama`: ママ (*mama* – Mẹ – ママ だいすき！) · `ja_t06_papa`: パパ (*papa* – Bố – パパ と あそぶよ！) · `ja_t06_akachan`: あかちゃん (*akachan* – Em bé – かわいい あかちゃん！) · `ja_t06_oniichan`: おにいちゃん (*oniichan* – Anh trai – やさしい おにいちゃん！) · `ja_t06_oneechan`: おねえちゃん (*oneechan* – Chị gái – おねえちゃん と うたうよ！) · `ja_t06_obaachan`: おばあちゃん (*obaachan* – Bà – おばあちゃん にっこり！) · `ja_t06_ojiichan`: おじいちゃん (*ojiichan* – Ông – おじいちゃん げんき！) · `ja_t06_tomodachi`: ともだち (*tomodachi* – Bạn bè – なかよし ともだち！) · `ja_t06_daisuki`: だいすき (*daisuki* – Yêu lắm – みんな だいすき！) |
| **7. どうぶつえん** (`ja_t07_doubutsuen`) | `ja_t07_raion`: ライオン (*raion* – Sư tử – がおー！ライオン！) · `ja_t07_tora`: とら (*tora* – Hổ – しましま の とら！) · `ja_t07_zou`: ぞう (*zou* – Voi – おはなが ながい ぞう！) · `ja_t07_saru`: さる (*saru* – Khỉ – モモは げんきな さる！) · `ja_t07_kuma`: くま (*kuma* – Gấu – ちゃいろい おおきい くま！) · `ja_t07_kirin`: きりん (*kirin* – Hươu cao cổ – くびが ながい きりん！) · `ja_t07_shimauma`: しまうま (*shimauma* – Ngựa vằn – しろくろ しまうま！) · `ja_t07_kaba`: かば (*kaba* – Hà mã – おおきい おくち の かば！) · `ja_t07_wani`: わに (*wani* – Cá sấu – パクパク みどりの わに！) · `ja_t07_hebi`: へび (*hebi* – Rắn – にょろにょろ ながい へび！) · `ja_t07_panda`: パンダ (*panda* – Gấu trúc – かわいい パンダ！) · `ja_t07_koara`: コアラ (*koara* – Koala – き に のぼる コアラ！) |
| **8. うみと むし** (`ja_t08_umi_mushi`) | `ja_t08_same`: さめ (*same* – Cá mập – うみ の さめ！) · `ja_t08_kujira`: くじら (*kujira* – Cá voi – おおきい くじら！) · `ja_t08_iruka`: いるか (*iruka* – Cá heo – ジャンプする いるか！) · `ja_t08_kame`: かめ (*kame* – Rùa – ゆっくり およぐ かめ！) · `ja_t08_kani`: かに (*kani* – Cua – ちょきちょき あかい かに！) · `ja_t08_tako`: たこ (*tako* – Bạch tuộc – あしが はっぽん たこ！) · `ja_t08_hitode`: ひとで (*hitode* – Sao biển – うみ の おほしさま ひとで！) · `ja_t08_hachi`: はち (*hachi* – Ong – ぶんぶん きいろい はち！) · `ja_t08_choucho`: ちょうちょ (*choucho* – Bướm – ひらひら ちょうちょ！) · `ja_t08_tentoumushi`: てんとうむし (*tentoumushi* – Bọ rùa – あかい てんとうむし！) |
| **9. かたち** (`ja_t09_katachi`) | `ja_t09_maru`: まる (*maru* – Tròn – まんまる ボール！) · `ja_t09_shikaku`: しかく (*shikaku* – Vuông – きちんと しかく！) · `ja_t09_sankaku`: さんかく (*sankaku* – Tam giác – おにぎり さんかく！) · `ja_t09_hoshi`: ほし (*hoshi* – Ngôi sao – きらきら ほし！) · `ja_t09_haato`: ハート (*haato* – Trái tim – ピンクの ハート！) · `ja_t09_nagashikaku`: ながしかく (*nagashikaku* – Chữ nhật – ドアは ながしかく！) · `ja_t09_daen`: だえん (*daen* – Bầu dục – たまご の かたち だえん！) · `ja_t09_hishigata`: ひしがた (*hishigata* – Hình thoi – きらっと ひしがた！) · `ja_t09_niji`: にじ (*niji* – Cầu vồng – なないろ の にじ！) · `ja_t09_sen`: せん (*sen* – Đường thẳng – まっすぐ な せん！) |
| **10. おおきさ** (`ja_t10_ookisa`) | `ja_t10_ookii`: おおきい (*ookii* – To – ぞう は おおきい！) · `ja_t10_chiisai`: ちいさい (*chiisai* – Nhỏ – ねずみ は ちいさい！) · `ja_t10_takai`: たかい (*takai* – Cao – きりん は たかい！) · `ja_t10_hikui`: ひくい (*hikui* – Thấp – こいぬ は ひくい！) · `ja_t10_nagai`: ながい (*nagai* – Dài – でんしゃ は ながい！) · `ja_t10_mijikai`: みじかい (*mijikai* – Ngắn – みじかい クレヨン！) · `ja_t10_omoi`: おもい (*omoi* – Nặng – この はこ は おもい！) · `ja_t10_karui`: かるい (*karui* – Nhẹ – ふわふわ かるい はね！) · `ja_t10_ippai`: いっぱい (*ippai* – Nhiều – りんご が いっぱい！) · `ja_t10_sukoshi`: すこし (*sukoshi* – Ít – いちご が すこし！) |
| **11. くだもの** (`ja_t11_kudamono`) | `ja_t11_ringo`: りんご (*ringo* – Táo – シャキシャキ あかい りんご！) · `ja_t11_banana`: バナナ (*banana* – Chuối – モモは バナナ が だいすき！) · `ja_t11_mikan`: みかん (*mikan* – Quýt – あまい みかん！) · `ja_t11_momo`: もも (*momo* – Đào – ふわふわ ピンクの もも！) · `ja_t11_suika`: すいか (*suika* – Dưa hấu – おおきい すいか！) · `ja_t11_budou`: ぶどう (*budou* – Nho – むらさき の ぶどう！) · `ja_t11_ichigo`: いちご (*ichigo* – Dâu tây – かわいい あかい いちご！) · `ja_t11_painappuru`: パイナップル (*painappuru* – Dứa – きいろい パイナップル！) · `ja_t11_meron`: メロン (*meron* – Dưa lưới – あまい メロン！) · `ja_t11_mangoo`: マンゴー (*mangoo* – Xoài – とろける マンゴー！) |
| **12. たべもの** (`ja_t12_tabemono`) | `ja_t12_gohan`: ごはん (*gohan* – Cơm – ほかほか しろい ごはん！) · `ja_t12_onigiri`: おにぎり (*onigiri* – Cơm nắm – さんかく おにぎり！) · `ja_t12_sushi`: すし (*sushi* – Sushi – おいしい おすし！) · `ja_t12_raamen`: ラーメン (*raamen* – Mì Ramen – ちゅるちゅる ラーメン！) · `ja_t12_pan`: パン (*pan* – Bánh mì – ふわふわ パン！) · `ja_t12_tamago`: たまご (*tamago* – Trứng – まあるい たまご！) · `ja_t12_misoshiru`: みそしる (*misoshiru* – Súp Miso – あたたかい みそしる！) · `ja_t12_keeki`: ケーキ (*keeki* – Bánh kem – あまい いちご ケーキ！) · `ja_t12_aisu`: アイスクリーム (*aisukuriimu* – Kem – つめたい アイスクリーム！) · `ja_t12_gyuunyuu`: ぎゅうにゅう (*gyuunyuu* – Sữa – ぎゅうにゅう を ごくごく！) · `ja_t12_mizu`: みず (*mizu* – Nước – つめたい おみず！) · `ja_t12_juusu`: ジュース (*juusu* – Nước ép – オレンジ ジュース！) |
| **13. おもちゃ** (`ja_t13_omocha`) | `ja_t13_booru`: ボール (*booru* – Bóng – ぽんぽん ボール！) · `ja_t13_ningyou`: にんぎょう (*ningyou* – Búp bê – かわいい にんぎょう！) · `ja_t13_nuigurumi`: ぬいぐるみ (*nuigurumi* – Gấu bông – ふわふわ ぬいぐるみ！) · `ja_t13_minikaa`: ミニカー (*minikaa* – Xe đồ chơi – ぶーぶー ミニカー！) · `ja_t13_tsumiki`: つみき (*tsumiki* – Xếp gỗ – たかく つむ つみき！) · `ja_t13_tako`: たこ (*tako* – Diều – そら に とぶ たこ！) · `ja_t13_robotto`: ロボット (*robotto* – Người máy – ギコギコ ロボット！) · `ja_t13_fuusen`: ふうせん (*fuusen* – Bóng bay – ふわふわ ふうせん！) · `ja_t13_pazuru`: パズル (*pazuru* – Xếp hình – パズル を あわせよう！) · `ja_t13_taiko`: たいこ (*taiko* – Trống – どんっ どんっ たいこ！) |
| **14. ようふく** (`ja_t14_fuku`) | `ja_t14_shatsu`: シャツ (*shatsu* – Áo sơ mi – きれいな シャツ！) · `ja_t14_tiishatsu`: Tシャツ (*tiishatsu* – Áo thun – モモ の Tシャツ！) · `ja_t14_zubon`: ズボン (*zubon* – Quần dài – ズボン を はこう！) · `ja_t14_sukaato`: スカート (*sukaato* – Chân váy – ひらひら スカート！) · `ja_t14_wanpiisu`: ワンピース (*wanpiisu* – Váy liền – ピンク の ワンピース！) · `ja_t14_kutsu`: くつ (*kutsu* – Giày – あかい くつ を はこう！) · `ja_t14_kutsushita`: くつした (*kutsushita* – Tất – しましま くつした！) · `ja_t14_boushi`: ぼうし (*boushi* – Mũ – ぼうし を かぶろう！) · `ja_t14_kooto`: コート (*kooto* – Áo khoác – あたたかい コート！) · `ja_t14_pajama`: パジャマ (*pajama* – Đồ ngủ – おほしさま の パジャマ！) |
| **15. おうち** (`ja_t15_ouchi`) | `ja_t15_ie`: いえ (*ie* – Nhà – あたたかい おうち！) · `ja_t15_doa`: ドア (*doa* – Cửa – トントン ドア を あけて！) · `ja_t15_mado`: まど (*mado* – Cửa sổ – まど から おひさま！) · `ja_t15_beddo`: ベッド (*beddo* – Giường – ふわふわ ベッド！) · `ja_t15_teeburu`: テーブル (*teeburu* – Bàn – まるい テーブル！) · `ja_t15_isu`: いす (*isu* – Ghế – いす に すわろう！) · `ja_t15_sofa`: ソファ (*sofa* – Sô-pha – ソファ で えほん！) · `ja_t15_denki`: でんき (*denki* – Đèn – でんき を つけよう！) · `ja_t15_tokei`: とけい (*tokei* – Đồng hồ – カチコチ とけい！) · `ja_t15_kicchin`: キッチン (*kicchin* – Bếp – キッチン で りょうり！) · `ja_t15_ofuro`: おふろ (*ofuro* – Phòng tắm – ぽかぽか おふろ！) · `ja_t15_toire`: トイレ (*toire* – Nhà vệ sinh – じょうず に トイレ！) |

| **16. きもち** (`ja_t16_kimochi`) | `ja_t16_ureshii`: うれしい (*ureshii* – Vui – とっても うれしい！) · `ja_t16_kanashii`: かなしい (*kanashii* – Buồn – ちょっと かなしいよ。) · `ja_t16_okoru`: おこる (*okoru* – Giận – ぷんぷん おこる！) · `ja_t16_kowai`: こわい (*kowai* – Sợ – ちょっと こわいよ。) · `ja_t16_nemui`: ねむい (*nemui* – Buồn ngủ – ふわあ ねむいね。) · `ja_t16_tsukareta`: つかれた (*tsukareta* – Mệt – あそんで つかれたよ。) · `ja_t16_onaka_suita`: おなかすいた (*onaka suita* – Đói bụng – ぐうぐう おなかすいた！) · `ja_t16_nodo_kawaita`: のどかわいた (*nodo kawaita* – Khát nước – のどかわいた、おみず ちょうだい！) · `ja_t16_bikkuri`: びっくり (*bikkuri* – Ngạc nhiên – わあ びっくり！) · `ja_t16_tanoshii`: たのしい (*tanoshii* – Vui vẻ – まいにち たのしいね！) |
| **17. うごき** (`ja_t17_ugoki`) | `ja_t17_hashiru`: はしる (*hashiru* – Chạy – ビューン と はしる！) · `ja_t17_tobu`: とぶ (*tobu* – Nhảy/Bay – ぴょんぴょん とぶよ！) · `ja_t17_aruku`: あるく (*aruku* – Đi bộ – てくてく あるく！) · `ja_t17_odoru`: おどる (*odoru* – Nhảy múa – くるくる おどろう！) · `ja_t17_utau`: うたう (*utau* – Ca hát – たのしく うたおう！) · `ja_t17_oyogu`: およぐ (*oyogu* – Bơi – すいすい およぐよ！) · `ja_t17_noboru`: のぼる (*noboru* – Leo trèo – よいしょ のぼるよ！) · `ja_t17_suwaru`: すわる (*suwaru* – Ngồi – いす に すわるよ！) · `ja_t17_tatsu`: たつ (*tatsu* – Đứng – しゃきっと たつよ！) · `ja_t17_warau`: わらう (*warau* – Cười – にこにこ わらおう！) · `ja_t17_dakko`: だっこ (*dakko* – Ôm/Bế – ぎゅっと だっこ！) · `ja_t17_tataku`: たたく (*tataku* – Vỗ – ぱちぱち て を たたく！) |
| **18. せいかつ** (`ja_t18_seikatsu`) | `ja_t18_okiru`: おきる (*okiru* – Thức dậy – あさ おきるよ！) · `ja_t18_hamigaki`: はみがき (*hamigaki* – Đánh răng – ごしごし はみがき！) · `ja_t18_kao_wo_arau`: かおをあらう (*kao wo arau* – Rửa mặt – じゃぶじゃぶ かおをあらう！) · `ja_t18_te_wo_arau`: てをあらう (*te wo arau* – Rửa tay – あわあわ てをあらう！) · `ja_t18_kami_wo_tokasu`: かみをとかす (*kami wo tokasu* – Chải tóc – きれいに かみをとかす！) · `ja_t18_ofuro_ni_hairu`: おふろにはいる (*ofuro ni hairu* – Tắm – ぽかぽか おふろにはいる！) · `ja_t18_asagohan`: あさごはん (*asagohan* – Ăn sáng – おいしい あさごはん！) · `ja_t18_ehon_wo_yomu`: えほんをよむ (*ehon wo yomu* – Đọc sách tranh – いっしょに えほんをよむ！) · `ja_t18_neru`: ねる (*neru* – Đi ngủ – ぐっすり ねるよ！) · `ja_t18_oyasuminasai`: おやすみなさい (*oyasuminasai* – Chúc ngủ ngon – おやすみなさい、また あした！) |
| **19. しょっき** (`ja_t19_shokki`) | `ja_t19_supuun`: スプーン (*supuun* – Thìa – スプーン で たべよう！) · `ja_t19_fooku`: フォーク (*fooku* – Nĩa – フォーク で パクッ！) · `ja_t19_ohashi`: おはし (*ohashi* – Đôi đũa – おはし が じょうず！) · `ja_t19_ochawan`: おちゃわん (*ochawan* – Bát cơm – おちゃわん に ごはん！) · `ja_t19_osara`: おさら (*osara* – Đĩa – しろい おさら！) · `ja_t19_koppu`: コップ (*koppu* – Cốc – コップ で ゴクゴク！) · `ja_t19_suitou`: すいとう (*suitou* – Bình nước – すいとう を もっていこう！) · `ja_t19_napukin`: ナプキン (*napukin* – Khăn ăn – ナプキン で ふこう！) · `ja_t19_onabe`: おなべ (*onabe* – Nồi – おなべ が グツグツ！) · `ja_t19_obentou`: おべんとう (*obentou* – Hộp Bento – わくわく おべんとう！) |
| **20. はんたい** (`ja_t20_hantai`) | `ja_t20_atsui`: あつい (*atsui* – Nóng – ふうふう あついよ！) · `ja_t20_tsumetai`: つめたい (*tsumetai* – Lạnh – ひんやり つめたいね！) · `ja_t20_hayai`: はやい (*hayai* – Nhanh – ビューン と はやい！) · `ja_t20_osoi`: おそい (*osoi* – Chậm – かめさん おそいね！) · `ja_t20_ue`: うえ (*ue* – Trên – おそら は うえ！) · `ja_t20_shita`: した (*shita* – Dưới – テーブル の した！) · `ja_t20_akeru`: あける (*akeru* – Mở – はこ を あけるよ！) · `ja_t20_shimeru`: しめる (*shimeru* – Đóng – ドア を しめるよ！) · `ja_t20_kirei`: きれい (*kirei* – Sạch sẽ – ピカピカ きれい！) · `ja_t20_kitanai`: きたない (*kitanai* – Bẩn – どろんこ きたない、あらおう！) |
| **21. のりもの** (`ja_t21_norimono`) | `ja_t21_kuruma`: くるま (*kuruma* – Ô tô – ぶーぶー くるま！) · `ja_t21_basu`: バス (*basu* – Xe buýt – おおきな バス！) · `ja_t21_jitensha`: じてんしゃ (*jitensha* – Xe đạp – チリンチリン じてんしゃ！) · `ja_t21_baiku`: バイク (*baiku* – Xe máy – ブーン バイク！) · `ja_t21_densha`: でんしゃ (*densha* – Tàu điện – ガタンゴトン でんしゃ！) · `ja_t21_shinkansen`: しんかんせん (*shinkansen* – Shinkansen – ビューン しんかんせん！) · `ja_t21_hikouki`: ひこうき (*hikouki* – Máy bay – そら を とぶ ひこうき！) · `ja_t21_herikoputaa`: ヘリコプター (*herikoputaa* – Trực thăng – パタパタ ヘリコプター！) · `ja_t21_fune`: ふね (*fune* – Tàu thuyền – うみ の ふね！) · `ja_t21_torakku`: トラック (*torakku* – Xe tải – おおきな トラック！) · `ja_t21_shoubousha`: しょうぼうしゃ (*shoubousha* – Xe cứu hỏa – うーうー しょうぼうしゃ！) · `ja_t21_patokaa`: パトカー (*patokaa* – Xe cảnh sát – ぴーぽー パトカー！) |
| **22. てんきと しぜん** (`ja_t22_tenki_shizen`) | `ja_t22_taiyou`: たいよう (*taiyou* – Mặt trời – ぽかぽか たいよう！) · `ja_t22_tsuki`: つき (*tsuki* – Mặt trăng – きいろい おつきさま！) · `ja_t22_kumo`: くも (*kumo* – Đám mây – ふわふわ くも！) · `ja_t22_ame`: あめ (*ame* – Mưa – ぽつぽつ あめ だよ！) · `ja_t22_kaze`: かぜ (*kaze* – Gió – びゅうびゅう かぜ！) · `ja_t22_yuki`: ゆき (*yuki* – Tuyết – こんこん ゆき が ふる！) · `ja_t22_ki`: き (*ki* – Cây – みどり の おおきな き！) · `ja_t22_hana`: はな (*hana* – Hoa – かわいい おはな！) · `ja_t22_sakura`: さくら (*sakura* – Hoa anh đào – ひらひら さくら！) · `ja_t22_haru`: はる (*haru* – Mùa xuân – あたたかい はる！) · `ja_t22_natsu`: なつ (*natsu* – Mùa hè – げんきな なつ！) · `ja_t22_fuyu`: ふゆ (*fuyu* – Mùa đông – ゆき の ふゆ！) |
| **23. ようちえん** (`ja_t23_youchien`) | `ja_t23_youchien`: ようちえん (*youchien* – Trường mẫu giáo – たのしい ようちえん！) · `ja_t23_sensei`: せんせい (*sensei* – Cô/Thầy giáo – やさしい せんせい！) · `ja_t23_kyoushitsu`: きょうしつ (*kyoushitsu* – Lớp học – あかるい きょうしつ！) · `ja_t23_ehon`: えほん (*ehon* – Sách tranh – えほん を みよう！) · `ja_t23_kureyon`: クレヨン (*kureyon* – Bút sáp màu – カラフル クレヨン！) · `ja_t23_enpitsu`: えんぴつ (*enpitsu* – Bút chì – えんぴつ で かこう！) · `ja_t23_origami`: おりがみ (*origami* – Giấy Origami – おりがみ で つる！) · `ja_t23_ryukku`: リュック (*ryukku* – Ba lô – リュック を しょおう！) · `ja_t23_hasami`: はさみ (*hasami* – Kéo – チョキチョキ はさみ！) · `ja_t23_suberidai`: すべりだい (*suberidai* – Cầu trượt – シューッ と すべりだい！) |
| **24. おしごと** (`ja_t24_oshigoto`) | `ja_t24_oishasan`: おいしゃさん (*oishasan* – Bác sĩ – やさしい おいしゃさん！) · `ja_t24_kangoshisan`: かんごしさん (*kangoshisan* – Y tá – にこにこ かんごしさん！) · `ja_t24_shouboushi`: しょうぼうし (*shouboushi* – Lính cứu hỏa – かっこいい しょうぼうし！) · `ja_t24_keisatsukan`: けいさつかん (*keisatsukan* – Cảnh sát – まち を まもる けいさつかん！) · `ja_t24_kokkusan`: コックさん (*kokkusan* – Đầu bếp – おいしい コックさん！) · `ja_t24_nouka`: のうか (*nouka* – Nông dân – やさい を つくる のうか！) · `ja_t24_untenshu`: うんてんしゅ (*untenshu* – Tài xế – バス の うんてんしゅ！) · `ja_t24_daikusan`: だいくさん (*daikusan* – Thợ mộc – トントン だいくさん！) · `ja_t24_kashu`: かしゅ (*kashu* – Ca sĩ – たのしく うたう かしゅ！) · `ja_t24_uchuuhikoushi`: うちゅうひこうし (*uchuuhikoushi* – Phi hành gia – うちゅう へ いくよ！) |
| **25. おまつり** (`ja_t25_matsuri`) | `ja_t25_tanjoubi`: たんじょうび (*tanjoubi* – Sinh nhật – ハッピー たんじょうび！) · `ja_t25_purezento`: プレゼント (*purezento* – Hộp quà – うれしい プレゼント！) · `ja_t25_rousoku`: ろうそく (*rousoku* – Ngọn nến – ふうー ろうそく！) · `ja_t25_oukan`: おうかん (*oukan* – Vương miện – キラキラ おうかん！) · `ja_t25_ongaku`: おんがく (*ongaku* – Âm nhạc – たのしい おんがく！) · `ja_t25_hanabi`: はなび (*hanabi* – Pháo hoa – ドーン と はなび！) · `ja_t25_chouchin`: ちょうちん (*chouchin* – Đèn lồng Nhật – あかい ちょうちん！) · `ja_t25_koinobori`: こいのぼり (*koinobori* – Cờ cá chép – そら およぐ こいのぼり！) · `ja_t25_yukidaruma`: ゆきだるま (*yukidaruma* – Người tuyết – ころころ ゆきだるま！) · `ja_t25_omedetou`: おめでとう (*omedetou* – Chúc mừng! – おめでとう、やったね！) |

---

### B2. Câu Giao Tiếp "Học Cùng Con" (50 file MP3 — 2 câu/chủ đề)

> Lưu tại `audio/sentences/ja_p_<topic_num>_<1|2>.mp3`. Đọc bằng giọng `ja-JP-NanamiNeural` tốc độ `-10%`, ngữ điệu tự nhiên như mẹ Nhật nói chuyện với bé 4 tuổi.

| Chủ đề | File MP3 | Câu Tiếng Nhật (Text) | Romaji (`reading`) | Phiên âm đọc gợi ý cho Bố/Mẹ (`pron_vi`) | Nghĩa Tiếng Việt (`vi`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **01. あいさつ** | `ja_p_01_1.mp3` | おはよう！げんき？ | Ohayou! Genki? | Ô-ha-dô! Gên-ki? | Chào buổi sáng! Con khỏe không? |
| | `ja_p_01_2.mp3` | ありがとう！どういたしまして！ | Arigatou! Douitashimashite! | A-ri-ga-tô! Đô-i-ta-si-ma-si-tê! | Cảm ơn! Không có gì đâu! |
| **02. いろ** | `ja_p_02_1.mp3` | なにいろ？ あか だよ！ | Nani iro? Aka da yo! | Na-ni i-rô? A-ka đa-dô! | Màu gì đây? Màu đỏ đấy! |
| | `ja_p_02_2.mp3` | あお が すき！ | Ao ga suki! | A-ô ga xư-ki! | Con thích màu xanh dương! |
| **03. かず** | `ja_p_03_1.mp3` | いっしょに かぞえよう！ いち、に、さん！ | Issho ni kazoeyou! Ichi, ni, san! | Ít-sô-ni ka-dô-ê-dô! I-chi, ni, xan! | Cùng đếm nào! Một, hai, ba! |
| | `ja_p_03_2.mp3` | いくつ あるかな？ ご！ | Ikutsu aru kana? Go! | I-kư-tsư a-rư ka-na? Gô! | Có mấy cái nhỉ? Năm! |
| **04. どうぶつ** | `ja_p_04_1.mp3` | これ なに？ いぬ だよ！ | Kore nani? Inu da yo! | Kô-rê na-ni? I-nư đa-dô! | Con gì đây? Là con chó đấy! |
| | `ja_p_04_2.mp3` | ねこ は にゃーにゃー！ | Neko wa nyaa-nyaa! | Nê-kô oa nha-nha! | Con mèo kêu meo meo! |
| **05. からだ** | `ja_p_05_1.mp3` | はな に さわって！ | Hana ni sawatte! | Ha-na ni xa-oa-tê! | Chạm vào mũi nào! |
| | `ja_p_05_2.mp3` | て を たたこう！ぱちぱち！ | Te wo tatakou! Pachi-pachi! | Tê ô ta-ta-kô! Pa-chi pa-chi! | Vỗ tay nào! Bộp bộp! |
| **06. かぞく** | `ja_p_06_1.mp3` | だれ かな？ おばあちゃん だよ！ | Dare kana? Obaachan da yo! | Đa-rê ka-na? Ô-ba-chan đa-dô! | Ai đây nhỉ? Là bà đấy! |
| | `ja_p_06_2.mp3` | ママ、だいすき！ | Mama, daisuki! | Ma-ma, đai-xư-ki! | Con yêu mẹ lắm! |
| **07. どうぶつえん** | `ja_p_07_1.mp3` | どうぶつえん に いこう！ | Doubutsuen ni ikou! | Đô-bư-tsư-ên ni i-kô! | Cùng đi sở thú nào! |
| | `ja_p_07_2.mp3` | おおきい ぞう だよ！ | Ookii zou da yo! | Ô-ki dô đa-dô! | Chú voi to quá! |
| **08. うみと むし** | `ja_p_08_1.mp3` | うみ に いるか が いるよ！ | Umi ni iruka ga iru yo! | Ư-mi ni i-rư-ka ga i-rư dô! | Có cá heo ở dưới biển kìa! |
| | `ja_p_08_2.mp3` | ちょうちょ が ひらひら！ | Choucho ga hira-hira! | Chô-chô ga hi-ra hi-ra! | Chú bướm bay dập dờn! |
| **09. かたち** | `ja_p_09_1.mp3` | どんな かたち？ まる だよ！ | Donna katachi? Maru da yo! | Đôn-na ka-ta-chi? Ma-rư đa-dô! | Hình gì đây? Hình tròn đấy! |
| | `ja_p_09_2.mp3` | ほし が キラキラ ひかるよ！ | Hoshi ga kira-kira hikaru yo! | Hô-si ga ki-ra ki-ra hi-ka-rư dô! | Ngôi sao sáng lấp lánh kìa! |
| **10. おおきさ** | `ja_p_10_1.mp3` | おおきい かな？ ちいさい かな？ | Ookii kana? Chiisai kana? | Ô-ki ka-na? Chi-xai ka-na? | To hay nhỏ nhỉ? |
| | `ja_p_10_2.mp3` | いっぱい あるね！ | Ippai aru ne! | Íp-pai a-rư nê! | Có nhiều quá nhỉ! |
| **11. くだもの** | `ja_p_11_1.mp3` | りんご すき？ うん、おいしい！ | Ringo suki? Un, oishii! | Rin-gô xư-ki? Ưn, ôi-si! | Con thích táo không? Dạ ngon lắm! |
| | `ja_p_11_2.mp3` | あまい いちご だよ！ | Amai ichigo da yo! | A-mai i-chi-gô đa-dô! | Quả dâu tây ngọt quá! |
| **12. たべもの** | `ja_p_12_1.mp3` | おなか すいた！ おにぎり ちょうだい！ | Onaka suita! Onigiri choudai! | Ô-na-ka xưi-ta! Ô-ni-gi-ri chô-đai! | Con đói bụng! Cho con cơm nắm ạ! |
| | `ja_p_12_2.mp3` | いただきます！ おいしいね！ | Itadakimasu! Oishii ne! | I-ta-đa-ki-ma-xư! Ôi-si nê! | Mời cơm! Ngon quá! |
| **13. おもちゃ** | `ja_p_13_1.mp3` | いっしょに あそぼう！ | Issho ni asobou! | Ít-sô-ni a-xô-bô! | Cùng chơi nào! |
| | `ja_p_13_2.mp3` | おかたづけ しようね！ | Okatazuke shiyou ne! | Ô-ka-ta-dư-kê si-dô nê! | Dọn đồ chơi gọn gàng nhé! |
| **14. ようふく** | `ja_p_14_1.mp3` | くつ を はこうね！ | Kutsu wo hakou ne! | Kư-tsư ô ha-kô nê! | Đi giày vào nào con! |
| | `ja_p_14_2.mp3` | ぼうし を かぶろう！ | Boushi wo kaburou! | Bô-si ô ka-bư-rô! | Đội mũ lên nào! |
| **15. おうち** | `ja_p_15_1.mp3` | ドア を あけて！ しめて！ | Doa wo akete! Shimete! | Đô-a ô a-kê-tê! Si-mê-tê! | Mở cửa nào! Đóng cửa nào! |
| | `ja_p_15_2.mp3` | おふろ で ぽかぽか！ | Ofuro de poka-poka! | Ô-phư-rô đê pô-ka pô-ka! | Tắm bồn ấm áp quá! |
| **16. きもち** | `ja_p_16_1.mp3` | きょうは どんな きもち？ うれしい！ | Kyou wa donna kimochi? Ureshii! | Kiô-oa đôn-na ki-mô-chi? Ư-rê-si! | Hôm nay con thấy thế nào? Con vui lắm! |
| | `ja_p_16_2.mp3` | だいじょうぶ、ママ が いるよ！ | Daijoubu, Mama ga iru yo! | Đai-jô-bư, Ma-ma ga i-rư dô! | Không sao đâu, có mẹ ở đây rồi! |
| **17. うごき** | `ja_p_17_1.mp3` | いっしょに ジャンプ！ ぴょんぴょん！ | Issho ni janpu! Pyon-pyon! | Ít-sô-ni chăm-pư! Piông-piông! | Cùng nhảy lên nào! |
| | `ja_p_17_2.mp3` | ぎゅっと だっこ しよう！ | Gyutto dakko shiyou! | Giứt-tô đắc-kô si-dô! | Ôm nhau thật chặt nào! |
| **18. せいかつ** | `ja_p_18_1.mp3` | はみがき しよう！ ごしごし！ | Hamigaki shiyou! Goshi-goshi! | Ha-mi-ga-ki si-dô! Gô-si gô-si! | Đánh răng nào! Chà chà! |
| | `ja_p_18_2.mp3` | て を あらおう！ あわあわ！ | Te wo araou! Awa-awa! | Tê ô a-ra-ô! A-oa a-oa! | Rửa tay nào! Bọt xà phòng! |
| **19. しょっき** | `ja_p_19_1.mp3` | スプーン を もってね！ | Supuun wo motte ne! | Xư-pưn ô mốt-tê nê! | Cầm thìa lên nhé con! |
| | `ja_p_19_2.mp3` | おべんとう、おいしそう！ | Obentou, oishisou! | Ô-bên-tô, ôi-si-xô! | Hộp cơm Bento trông ngon quá! |
| **20. はんたい** | `ja_p_20_1.mp3` | あつい から きをつけて！ | Atsui kara ki wo tsukete! | A-tsưi ka-ra ki-ô tsư-kê-tê! | Nóng đấy, cẩn thận nhé! |
| | `ja_p_20_2.mp3` | ピカピカ きれい に なったね！ | Pika-pika kirei ni natta ne! | Pi-ka pi-ka ki-rêi ni nát-ta nê! | Sạch sẽ bóng loáng rồi kìa! |
| **21. のりもの** | `ja_p_21_1.mp3` | あっ！しんかんせん だ！はやいね！ | A! Shinkansen da! Hayai ne! | Át! Sin-kan-xên đa! Ha-dai nê! | Ôi! Tàu Shinkansen kìa! Nhanh quá! |
| | `ja_p_21_2.mp3` | バス に のって しゅっぱつ！ | Basu ni notte shuppatsu! | Ba-xư ni nốt-tê súp-pa-tsư! | Lên xe buýt xuất phát thôi! |
| **22. てんきと しぜん** | `ja_p_22_1.mp3` | きょうの てんきは？ はれ だよ！ | Kyou no tenki wa? Hare da yo! | Kiô nô tên-ki oa? Ha-rê đa-dô! | Thời tiết hôm nay thế nào? Trời nắng đẹp! |
| | `ja_p_22_2.mp3` | さくら が きれい だね！ | Sakura ga kirei da ne! | Xa-kư-ra ga ki-rêi đa nê! | Hoa anh đào đẹp quá nhỉ! |
| **23. ようちえん** | `ja_p_23_1.mp3` | ようちえん たのしいね！ | Youchien tanoshii ne! | Dô-chi-ên ta-nô-si nê! | Trường mẫu giáo vui quá! |
| | `ja_p_23_2.mp3` | クレヨン で え を かこう！ | Kureyon de e wo kakou! | Kư-rê-dôn đê ê ô ka-kô! | Cùng vẽ tranh bằng bút sáp màu nào! |
| **24. おしごと** | `ja_p_24_1.mp3` | おおきくなったら なに に なりたい？ | Ookiku nattara nani ni naritai? | Ô-ki-kư nát-ta-ra na-ni ni na-ri-tai? | Lớn lên con muốn làm nghề gì? |
| | `ja_p_24_2.mp3` | かっこいい しょうぼうし さん！ | Kakkoii shouboushi-san! | Kắc-kô-i sô-bô-si xan! | Chú lính cứu hỏa thật ngầu! |
| **25. おまつり** | `ja_p_25_1.mp3` | おたんじょうび おめでとう！ | Otanjoubi omedetou! | Ô-tan-jô-bi ô-mê-đê-tô! | Chúc mừng sinh nhật con! |
| | `ja_p_25_2.mp3` | はなび が ドーン！ きれい！ | Hanabi ga doon! Kirei! | Ha-na-bi ga đôn! Ki-rêi! | Pháo hoa nổ bùm! Đẹp quá! |

---

### B3. Giọng Momo Hướng Dẫn, Khen Ngợi & TPR (28 file MP3)

> Lưu trong thư mục `audio/instructions/ja/`. Giọng `ja-JP-MayuNeural` (tươi vui, trong trẻo), pitch `+4Hz`, tốc độ `-8%`.

| Nhóm | File MP3 | Câu Tiếng Nhật | Romaji | Nghĩa Tiếng Việt |
| :--- | :--- | :--- | :--- | :--- |
| **Chào mừng** | `momo_hello.mp3` | こんにちは！わたし は モモ だよ！ | Konnichiwa! Watashi wa Momo da yo! | Xin chào! Tớ là Momo đây! |
| | `momo_lets_play.mp3` | いっしょに あそぼう！ | Issho ni asobou! | Cùng chơi với tớ nhé! |
| **Khen ngợi** | `praise_sugoi.mp3` | すごいね！ | Sugoi ne! | Giỏi quá đi! |
| | `praise_yatta.mp3` | やったね！ | Yatta ne! | Làm được rồi! |
| | `praise_jouzu.mp3` | じょうず だよ！ | Jouzu da yo! | Bé làm khéo lắm! |
| | `praise_seikai.mp3` | せいかい！ピンポーン！ | Seikai! Pinpoon! | Chính xác! Ting tong! |
| | `praise_kawaii.mp3` | とっても すてき！ | Tottemo suteki! | Tuyệt vời lắm! |
| | `praise_kakkoii.mp3` | かっこいい！ | Kakkoii! | Ngầu quá đi! |
| **Động viên** | `try_again_1.mp3` | もう いっかい やってみよう！ | Mou ikkai yatte miyou! | Thử lại một lần nữa nhé! |
| | `try_again_2.mp3` | おしい！もう すこし だよ！ | Oshii! Mou sukoshi da yo! | Suýt đúng rồi! Cố thêm chút nữa! |
| | `try_again_3.mp3` | だいじょうぶ、できるよ！ | Daijoubu, dekiru yo! | Không sao đâu, bé làm được mà! |
| **Hướng dẫn Game** | `inst_tap.mp3` | どれ かな？ タッチ してね！ | Dore kana? Tacchi shite ne! | Cái nào nhỉ? Chạm vào nhé! |
| | `inst_listen.mp3` | よく きいてね！ | Yoku kiite ne! | Nghe kỹ nhé! |
| | `inst_repeat.mp3` | モモ と いっしょに いってみよう！ | Momo to issho ni itte miyou! | Nói cùng Momo nào! |
| | `inst_match.mp3` | おなじ の を みつけよう！ | Onaji no wo mitsukeyou! | Tìm hình giống nhau nào! |
| | `inst_sing.mp3` | いっしょに うたおう！ | Issho ni utaou! | Cùng hát vang nào! |
| | `inst_review.mp3` | ふくしゅう タイム だよ！ | Fukushuu taimu da yo! | Đến giờ ôn tập rồi! |
| **Hoàn thành** | `finish_topic.mp3` | ぜんぶ できたね！お星さま プレゼント！ | Zenbu dekita ne! Ohoshisama purezento! | Làm hết rồi! Tặng bé ngôi sao nhé! |
| | `finish_sticker.mp3` | あたらしい シール を ゲット したよ！ | Atarashii shiiru wo getto shita yo! | Bé nhận được sticker mới rồi! |
| **TPR Vận động** | `tpr_clap.mp3` | て を たたこう！ ぱちぱち！ | Te wo tatakou! Pachi-pachi! | Vỗ tay nào! Bộp bộp! |
| | `tpr_jump.mp3` | ジャンプ しよう！ ぴょんぴょん！ | Janpu shiyou! Pyon-pyon! | Nhảy lên nào! Piong piong! |
| | `tpr_wave.mp3` | て を ふろう！ バイバイ！ | Te wo furou! Baibai! | Vẫy tay nào! Tạm biệt! |
| | `tpr_spin.mp3` | くるっと まわろう！ | Kurutto mawarou! | Xoay một vòng nào! |
| | `tpr_touch_nose.mp3` | はな に さわって！ | Hana ni sawatte! | Chạm vào mũi nào! |
| | `tpr_big_hug.mp3` | ぎゅっと だっこ！ | Gyutto dakko! | Ôm thật chặt nào! |
| | `tpr_smile.mp3` | にこにこ わらおう！ | Niko-niko waraou! | Cười thật tươi nào! |
| | `tpr_shh.mp3` | シーッ！ しずかに きいてね！ | Shii! Shizuka ni kiite ne! | Suỵt! Im lặng lắng nghe nhé! |
| | `tpr_bye.mp3` | また あした あそぼうね！バイバイ！ | Mata ashita asobou ne! Baibai! | Mai lại chơi tiếp nhé! Tạm biệt! |

---

### B4. 25 Bài Hát Thiếu Nhi Tiếng Nhật (Suno AI — Sáng Tác Gốc 100% Bản Quyền Sạch)

> **Quy tắc sản xuất Suno AI cho gói Tiếng Nhật:**
> * **File lưu:** `audio/songs/ja_s01.mp3` → `ja_s25.mp3` (độ dài mục tiêu `40–55 giây`, `128kbps`, chuẩn hóa `-14 LUFS`).
> * **Style Tag chung (Global Suno Style):** `Japanese children song, Doyo style, cheerful female preschool teacher vocal, cute ukulele, glockenspiel, xylophone, hand claps, bright major key, slow clear articulation for toddlers, 105-115 BPM, playful, nursery rhyme`
> * **Lời bài hát (Lyrics):** Viết hoàn toàn bằng **Hiragana/Katakana có khoảng trắng giữa các từ** (kèm Romaji tham khảo) để Suno AI hát chuẩn âm tiếng Nhật (không bị đọc nhầm Kanji) và đồng bộ Karaoke trực tiếp bằng `integrate_song.js` v2.2.

---

#### 1. `ja_s01.mp3` — 「おはよう！モモの あいさつ」 (Chào buổi sáng cùng Momo)
* **Suno Prompt:** `Upbeat Japanese Doyo nursery rhyme, cheerful female voice, acoustic guitar, glockenspiel, hand claps, 110 BPM, bright C major, happy morning greeting vibe`
* **Lyrics (8 dòng):**
  1. おはよう おはよう あさ だよ (*Ohayou ohayou asa da yo*)
  2. こんにちは こんにちは げんき かな (*Konnichiwa konnichiwa genki kana*)
  3. ありがとう ありがとう にこにこ (*Arigatou arigatou niko-niko*)
  4. ごめんね ごめんね なかよし (*Gomen ne gomen ne nakayoshi*)
  5. いただきます もぐもぐ ごはん (*Itadakimasu mogu-mogu gohan*)
  6. ごちそうさま おいしかったね (*Gochisousama oishikatta ne*)
  7. またね またね て を ふろう (*Mata ne mata ne te wo furou*)
  8. おやすみ おやすみ バイバイ (*Oyasumi oyasumi baibai*)

#### 2. `ja_s02.mp3` — 「にじの いろ うたおう！」 (Hát bài sắc màu cầu vồng)
* **Suno Prompt:** `Sweet Japanese kids song, playful marimba, ukulele, bells, cheerful female vocal, 108 BPM, colorful bright melody`
* **Lyrics (8 dòng):**
  1. あか は りんご まっかな いろ (*Aka wa ringo makka na iro*)
  2. あお は おそら ひろい いろ (*Ao wa osora hiroi iro*)
  3. きいろ は たいよう ぽかぽか (*Kiiro wa taiyou poka-poka*)
  4. みどり は はっぱ ぐんぐん (*Midori wa happa gun-gun*)
  5. オレンジ ピンク かわいいね (*Orenji pinku kawaii ne*)
  6. むらさき ぶどう あまいね (*Murasaki budou amai ne*)
  7. しろ と くろ と ちゃいろ だよ (*Shiro to kuro to chairo da yo*)
  8. キラキラ にじ の いろ うたおう (*Kira-kira niji no iro utaou*)

#### 3. `ja_s03.mp3` — 「いち に さん！キラキラ ほし」 (Một hai ba! Những ngôi sao lấp lánh)
* **Suno Prompt:** `Bouncy Japanese counting song for toddlers, xylophone, light snare march, bright female vocal, 112 BPM, catchy rhythm`
* **Lyrics (8 dòng):**
  1. いち に さん で て を たたこう (*Ichi ni san de te wo tatakou*)
  2. よん ご ろく で ぴょんぴょん (*Yon go roku de pyon-pyon*)
  3. なな はち きゅう で くるくる (*Nana hachi kyuu de kuru-kuru*)
  4. じゅう で おおきく バンザイ (*Juu de ookiku banzai*)
  5. いち に さん し ご (*Ichi ni san shi go*)
  6. ろく なな はち きゅう じゅう (*Roku nana hachi kyuu juu*)
  7. キラキラ おほしさま かぞえよう (*Kira-kira ohoshisama kazoeyou*)
  8. じょうず に かぞえたよ やったね (*Jouzu ni kazoeta yo yatta ne*)

#### 4. `ja_s04.mp3` — 「モモの たのしい まきば」 (Nông trại vui vẻ của Momo)
* **Suno Prompt:** `Fun Japanese farm animal song, acoustic guitar, banjo, playful percussion, cute female vocal, 114 BPM, cheerful Doyo`
* **Lyrics (8 dòng):**
  1. モモ の まきば に あつまれ (*Momo no makiba ni atsumare*)
  2. いぬ は わんわん げんき だよ (*Inu wa wan-wan genki da yo*)
  3. ねこ は にゃーにゃー かわいいね (*Neko wa nyaa-nyaa kawaii ne*)
  4. うし は もーもー おおきいね (*Ushi wa moo-moo ookii ne*)
  5. ぶた は ぶーぶー ころころ (*Buta wa buu-buu koro-koro*)
  6. あひる は がーがー およぐよ (*Ahiru wa gaa-gaa oyogu yo*)
  7. ひつじ は めーめー ふわふわ (*Hitsuji wa mee-mee fuwa-fuwa*)
  8. みんな なかよし たのしいね (*Minna nakayoshi tanoshii ne*)

#### 5. `ja_s05.mp3` — 「あたま・おなか・てと あし」 (Đầu, bụng, tay và chân)
* **Suno Prompt:** `Energetic Japanese TPR kids action song, piano, claps, bright female vocal, 112 BPM, clear tempo for pointing body parts`
* **Lyrics (8 dòng):**
  1. あたま に ポンポン さわってみよう (*Atama ni pon-pon sawatte miyou*)
  2. め と みみ はな と くち (*Me to mimi hana to kuchi*)
  3. おなか を ポンポン げんき かな (*Onaka wo pon-pon genki kana*)
  4. て と ゆび ぱちぱち たたこう (*Te to yubi pachi-pachi tatakou*)
  5. あし を トントン ふみならそう (*Ashi wo ton-ton fuminarasou*)
  6. うで を ぐるぐる まわそうよ (*Ude wo guru-guru mawasou yo*)
  7. しろい は ピカピカ にこにこ (*Shiroi ha pika-pika niko-niko*)
  8. わたし の からだ げんき だよ (*Watashi no karada genki da yo*)

#### 6. `ja_s06.mp3` — 「だいすき！わたし の かぞく」 (Yêu lắm gia đình của bé)
* **Suno Prompt:** `Warm gentle Japanese family nursery rhyme, ukulele, music box, soft flute, sweet female vocal, 100 BPM, heartwarming`
* **Lyrics (8 dòng):**
  1. ママ だいすき やさしい ママ (*Mama daisuki yasashii Mama*)
  2. パパ だいすき たのもしい パパ (*Papa daisuki tanomoshii Papa*)
  3. おにいちゃん おねえちゃん あそぼうよ (*Oniichan oneechan asobou yo*)
  4. あかちゃん にこにこ かわいいね (*Akachan niko-niko kawaii ne*)
  5. おじいちゃん おばあちゃん げんき かな (*Ojiichan obaachan genki kana*)
  6. ともだち も いっしょに わらおう (*Tomodachi mo issho ni waraou*)
  7. ぎゅっと だっこ で あったかい (*Gyutto dakko de attakai*)
  8. わたし の かぞく が だいすき (*Watashi no kazoku ga daisuki*)

#### 7. `ja_s07.mp3` — 「どうぶつえん へ いこう！」 (Cùng đi sở thú nào!)
* **Suno Prompt:** `Adventurous playful Japanese zoo kids song, marimba, light brass, woodblocks, cheerful female vocal, 114 BPM`
* **Lyrics (8 dòng):**
  1. さあ どうぶつえん へ いこうよ (*Saa doubutsuen he ikou yo*)
  2. ライオン ガオー かっこいい (*Raion gaoo kakkoii*)
  3. ぞうさん パオーン ながい はな (*Zousan paoon nagai hana*)
  4. きりんさん くび が たかいね (*Kirinsan kubi ga takai ne*)
  5. さるさん ウキキ き に のぼる (*Sarusan ukiki ki ni noboru*)
  6. パンダ と コアラ ふわふわ (*Panda to koara fuwa-fuwa*)
  7. しまうま かば わに も いるよ (*Shimauma kaba wani mo iru yo*)
  8. どうぶつえん は たのしいね (*Doubutsuen wa tanoshii ne*)

#### 8. `ja_s08.mp3` — 「うみ の なか で およごう！」 (Bơi lội dưới đại dương!)
* **Suno Prompt:** `Breezy Japanese ocean & bugs kids song, kalimba, ukulele, bubbly chimes, bright female vocal, 108 BPM`
* **Lyrics (8 dòng):**
  1. あおい うみ で すいすい およごう (*Aoi umi de sui-sui oyogou*)
  2. おおきな くじら ザブーン と ジャンプ (*Ookina kujira zabuun to janpu*)
  3. いるか と かめ が なかよし (*Iruka to kame ga nakayoshi*)
  4. かに は チョキチョキ たこ は にゅる (*Kani wa choki-choki tako wa nyuru*)
  5. さめ と ひとで も こんにちは (*Same to hitode mo konnichiwa*)
  6. おはなばたけ に ちょうちょ ひらひら (*Ohanabatake ni choucho hira-hira*)
  7. はち は ブンブン てんとうむし (*Hachi wa bun-bun tentoumushi*)
  8. うみ も おか も たのしいね (*Umi mo oka mo tanoshii ne*)

#### 9. `ja_s09.mp3` — 「まる・さんかく・しかく の うた」 (Bài hát hình tròn, tam giác, vuông)
* **Suno Prompt:** `Catchy Japanese shapes Doyo song, toy piano, glockenspiel, hand claps, clear female vocal, 110 BPM`
* **Lyrics (8 dòng):**
  1. まる まる まる は おひさま (*Maru maru maru wa ohisama*)
  2. さんかく さんかく おにぎり (*Sankaku sankaku onigiri*)
  3. しかく しかく は ブロック (*Shikaku shikaku wa burokku*)
  4. ほし は キラキラ おそら だよ (*Hoshi wa kira-kira osora da yo*)
  5. ハート は だいすき の しるし (*Haato wa daisuki no shirushi*)
  6. ながしかく と だえん と ひしがた (*Nagashikaku to daen to hishigata*)
  7. にじ の せん を かいてみよう (*Niji no sen wo kaite miyou*)
  8. いろんな かたち みつけたよ (*Ironna katachi mitsuketa yo*)

#### 10. `ja_s10.mp3` — 「おおきい・ちいさい くらべよう！」 (Cùng so sánh to và nhỏ!)
* **Suno Prompt:** `Playful bouncy Japanese opposites kids song, bassoon, xylophone, ukulele, cheerful female vocal, 110 BPM`
* **Lyrics (8 dòng):**
  1. おおきい ぞうさん どっしり (*Ookii zousan dosshiri*)
  2. ちいさい ねずみ ちょろちょろ (*Chiisai nezumi choro-choro*)
  3. たかい きりん と ひくい いす (*Takai kirin to hikui isu*)
  4. ながい へび と みじかい えんぴつ (*Nagai hebi to mijikai enpitsu*)
  5. おもい いし よいしょ よいしょ (*Omoi ishi yoisho yoisho*)
  6. かるい はね は ふわふわ (*Karui hane wa fuwa-fuwa*)
  7. いっぱい あるよ すこし だけ (*Ippai aru yo sukoshi dake*)
  8. みんなで くらべて たのしいね (*Minna de kurabete tanoshii ne*)

#### 11. `ja_s11.mp3` — 「おいしい くだもの パレード」 (Đoàn diễu hành trái cây ngon)
* **Suno Prompt:** `Joyful Japanese fruit parade song, ukulele, flute, shaker percussion, happy female vocal, 114 BPM`
* **Lyrics (8 dòng):**
  1. りんご シャキシャキ あかいね (*Ringo shaki-shaki akai ne*)
  2. バナナ は きいろ あまいね (*Banana wa kiiro amai ne*)
  3. みかん と もも は いい におい (*Mikan to momo wa ii nioi*)
  4. すいか を ガブリ つめたいね (*Suika wo gaburi tsumetai ne*)
  5. ぶどう と いちご コロコロ (*Budou to ichigo koro-koro*)
  6. パイナップル と マンゴー (*Painappuru to mangoo*)
  7. メロン も あまくて おいしいよ (*Meron mo amakute oishii yo*)
  8. くだもの だいすき パレード (*Kudamono daisuki pareedo*)

#### 12. `ja_s12.mp3` — 「もぐもぐ！おにぎり と ごはん」 (Nhai nhai! Cơm nắm và bữa ăn)
* **Suno Prompt:** `Cheerful Japanese food & mealtime Doyo song, acoustic guitar, accordion, claps, bright female vocal, 112 BPM`
* **Lyrics (8 dòng):**
  1. いただきまーす げんき に たべよう (*Itadakimaasu genki ni tabeyou*)
  2. さんかく おにぎり にぎにぎ (*Sankaku onigiri nigi-nigi*)
  3. おいしい ごはん と みそしる (*Oishii gohan to misoshiru*)
  4. すし と ラーメン パン たまご (*Sushi to raamen pan tamago*)
  5. ケーキ と アイスクリーム あまいね (*Keeki to aisukuriimu amai ne*)
  6. ぎゅうにゅう みず ジュース ゴクゴク (*Gyuunyuu mizu juusu goku-goku*)
  7. もぐもぐ よく かんで たべよう (*Mogu-mogu yoku kande tabeyou*)
  8. ごちそうさま おいしかったね (*Gochisousama oishikatta ne*)

#### 13. `ja_s13.mp3` — 「おもちゃばこ が あくよ！」 (Hộp đồ chơi mở ra rồi!)
* **Suno Prompt:** `Whimsical Japanese toybox kids song, toy piano, music box, snare drum, cute female vocal, 114 BPM`
* **Lyrics (8 dòng):**
  1. おもちゃばこ が パカッと あくよ (*Omochabako ga pakatto aku yo*)
  2. ボール が ポーン と はねるよ (*Booru ga poon to haneru yo*)
  3. ミニカー ブーブー はしるよ (*Minikaa buu-buu hashiru yo*)
  4. ぬいぐるみ と にんぎょう にこにこ (*Nuigurumi to ningyou niko-niko*)
  5. つみき と パズル たかく つもう (*Tsumiki to pazuru takaku tsumou*)
  6. ロボット たいこ ドンドン (*Robotto taiko don-don*)
  7. ふうせん たこ は おそら へ (*Fuusen tako wa osora he*)
  8. あそんだら じょうず に おかたづけ (*Asondara jouzu ni okatazuke*)

#### 14. `ja_s14.mp3` — 「おきがえ できるかな？」 (Bé tự mặc quần áo được không?)
* **Suno Prompt:** `Upbeat Japanese getting-dressed Doyo song, ukulele, piano, light bells, cheerful female vocal, 110 BPM`
* **Lyrics (8 dòng):**
  1. パジャマ を ぬいで おきがえ しよう (*Pajama wo nuide okigae shiyou*)
  2. シャツ と Tシャツ すぽっと (*Shatsu to tiishatsu supotto*)
  3. ズボン と スカート はこうね (*Zubon to sukaato hakou ne*)
  4. ワンピース ひらひら かわいいね (*Wanpiisu hira-hira kawaii ne*)
  5. くつした はいて くつ はこう (*Kutsushita haite kutsu hakou*)
  6. ぼうし を かぶって コート きよう (*Boushi wo kabutte kooto kiyou*)
  7. ひとり で できたよ すごいね (*Hitori de dekita yo sugoi ne*)
  8. さあ おでかけ しよう いってきます (*Saa odekake shiyou ittekimasu*)

#### 15. `ja_s15.mp3` — 「たのしい おうち へ ようこそ」 (Chào mừng đến ngôi nhà vui vẻ)
* **Suno Prompt:** `Cozy happy Japanese home song, acoustic guitar, glockenspiel, soft bass, warm female vocal, 106 BPM`
* **Lyrics (8 dòng):**
  1. トントン ドア を あけよう (*Ton-ton doa wo akeyou*)
  2. たのしい おうち へ ようこそ (*Tanoshii ouchi he youkoso*)
  3. まど から ぽかぽか おひさま (*Mado kara poka-poka ohisama*)
  4. テーブル と いす と ふわふわ ソファ (*Teeburu to isu to fuwa-fuwa sofa*)
  5. キッチン から いい におい (*Kicchin kara ii nioi*)
  6. とけい が カチコチ でんき ピカッ (*Tokei ga kachi-kochi denki pika*)
  7. おふろ と トイレ も ピカピカ (*Ofuro to toire mo pika-pika*)
  8. ふわふわ ベッド で おやすみ (*Fuwa-fuwa beddo de oyasumi*)

#### 16. `ja_s16.mp3` — 「にこにこ・ぷんぷん どんな かお？」 (Mặt cười hay mặt giận nhỉ?)
* **Suno Prompt:** `Expressive Japanese emotions Doyo song, playful piano, pizzicato strings, clear cheerful female vocal, 108 BPM`
* **Lyrics (8 dòng):**
  1. うれしい とき は にこにこ (*Ureshii toki wa niko-niko*)
  2. たのしい とき は わっはっは (*Tanoshii toki wa wahhaha*)
  3. かなしい とき は しくしく (*Kanashii toki wa shiku-shiku*)
  4. おこる とき は ぷんぷんぷん (*Okoru toki wa pun-pun-pun*)
  5. びっくり したよ わあー (*Bikkuri shita yo waa*)
  6. こわい とき は ぎゅっと だっこ (*Kowai toki wa gyutto dakko*)
  7. おなかすいた のどかわいた ねむいよ (*Onaka suita nodo kawaita nemui yo*)
  8. どんな きもち も たいせつ だよ (*Donna kimochi mo taisetsu da yo*)

#### 17. `ja_s17.mp3` — 「ぴょんぴょん モモと うごこう！」 (Nhảy piong piong vận động cùng Momo!)
* **Suno Prompt:** `High-energy Japanese toddler workout song, acoustic guitar, claps, whistle, cheerful female vocal, 118 BPM`
* **Lyrics (8 dòng):**
  1. モモ と いっしょに うごこうよ (*Momo to issho ni ugokou yo*)
  2. てくてく あるいて ビューン はしる (*Teku-teku aruite byuun hashiru*)
  3. ぴょんぴょん たかく とぼうよ (*Pyon-pyon takaku tobou yo*)
  4. くるくる たのしく おどろうよ (*Kuru-kuru tanoshiku odorou yo*)
  5. すいすい およいで よいしょ のぼる (*Sui-sui oyoide yoisho noboru*)
  6. しゃきっと たって すわるよ (*Shakitto tatte suwaru yo*)
  7. ぱちぱち たたいて うたおうよ (*Pachi-pachi tataite utaou yo*)
  8. にこにこ わらって ぎゅっと だっこ (*Niko-niko waratte gyutto dakko*)

#### 18. `ja_s18.mp3` — 「ごしごし はみがき・あわあわ てあらい」 (Chà chà đánh răng, bọt bông rửa tay)
* **Suno Prompt:** `Rhythmic Japanese daily routine Doyo song, ukulele, woodblocks, bubbles sound, cheerful female vocal, 110 BPM`
* **Lyrics (8 dòng):**
  1. あさ だよ おきるよ おはよう (*Asa da yo okiru yo ohayou*)
  2. じゃぶじゃぶ かお を あらおう (*Jabu-jabu kao wo araou*)
  3. あさごはん たべて かみ を とかそう (*Asagohan tabete kami wo tokasou*)
  4. ごしごし はみがき ピカピカ (*Goshi-goshi hamigaki pika-pika*)
  5. あわあわ て を あらおうね (*Awa-awa te wo araou ne*)
  6. ぽかぽか おふろ に はいろう (*Poka-poka ofuro ni hairou*)
  7. だいすきな えほん を よもう (*Daisuki na ehon wo yomou*)
  8. ぐっすり ねるよ おやすみなさい (*Gussuri neru yo oyasuminasai*)

#### 19. `ja_s19.mp3` — 「おべんとう ばこ の うた」 (Bài hát hộp cơm Bento)
* **Suno Prompt:** `Playful Japanese picnic Bento song, accordion, ukulele, glockenspiel, bright female vocal, 112 BPM`
* **Lyrics (8 dòng):**
  1. わくわく おべんとう ひらこうよ (*Waku-waku obentou hirakou yo*)
  2. スプーン と フォーク を もとうね (*Supuun to fooku wo motou ne*)
  3. おはし も じょうず に つかえるよ (*Ohashi mo jouzu ni tsukaeru yo*)
  4. おちゃわん おさら に ごはん (*Ochawan osara ni gohan*)
  5. コップ と すいとう ゴクゴク (*Koppu to suitou goku-goku*)
  6. おなべ が グツグツ あたたかい (*Onabe ga gutsu-gutsu atatakai*)
  7. ナプキン で おくち を ふこうね (*Napukin de okuchi wo fukou ne*)
  8. みんな で たべると おいしいね (*Minna de taberu to oishii ne*)

#### 20. `ja_s20.mp3` — 「あつい・つめたい、うえ・した！」 (Nóng lạnh, trên dưới!)
* **Suno Prompt:** `Fun bouncy Japanese contrast song, marimba, piano, light percussion, cheerful female vocal, 112 BPM`
* **Lyrics (8 dòng):**
  1. ふうふう あついよ きをつけて (*Fuu-fuu atsui yo ki wo tsukete*)
  2. ひんやり つめたい アイスクリーム (*Hinyari tsumetai aisukuriimu*)
  3. うさぎ は はやいよ ビューン (*Usagi wa hayai yo byuun*)
  4. かめさん おそいよ てくてく (*Kamesan osoi yo teku-teku*)
  5. おそら は うえ じめん は した (*Osora wa ue jimen wa shita*)
  6. ドア を あける しめる トントン (*Doa wo akeru shimeru ton-ton*)
  7. きたない て を あらったら (*Kitanai te wo arattara*)
  8. ピカピカ きれい に なったよ (*Pika-pika kirei ni natta yo*)

#### 21. `ja_s21.mp3` — 「ぶーぶー・ガタンゴトン のりもの！」 (Bíp bíp xình xịch xe cộ!)
* **Suno Prompt:** `Exciting Japanese vehicles & Shinkansen Doyo song, train rhythm snare, brass, ukulele, energetic female vocal, 116 BPM`
* **Lyrics (8 dòng):**
  1. ぶーぶー くるま と おおきな バス (*Buu-buu kuruma to ookina basu*)
  2. チリンチリン じてんしゃ ブーン バイク (*Chirin-chirin jitensha buun baiku*)
  3. ガタンゴトン でんしゃ が はしるよ (*Gatan-goton densha ga hashiru yo*)
  4. ビューン しんかんせん とっても はやい (*Byuun shinkansen tottemo hayai*)
  5. そら を とぶ ひこうき ヘリコプター (*Sora wo tobu hikouki herikoputaa*)
  6. うみ の ふね と おおきな トラック (*Umi no fune to ookina torakku*)
  7. うーうー しょうぼうしゃ ぴーぽー パトカー (*Uu-uu shoubousha pii-poo patokaa*)
  8. みんな の のりもの しゅっぱつ だ (*Minna no norimono shuppatsu da*)

#### 22. `ja_s22.mp3` — 「さくら・あめ・ゆき、きせつ の うた」 (Hoa anh đào, mưa, tuyết — Bài hát bốn mùa)
* **Suno Prompt:** `Lyrical cheerful Japanese seasons & weather Doyo song, acoustic guitar, flute, glockenspiel, gentle female vocal, 106 BPM`
* **Lyrics (8 dòng):**
  1. はる は ぽかぽか さくら ひらひら (*Haru wa poka-poka sakura hira-hira*)
  2. き と おはな が にこにこ (*Ki to ohana ga niko-niko*)
  3. なつ は たいよう ギラギラ げんき (*Natsu wa taiyou gira-gira genki*)
  4. ふわふわ くも が うかぶよ (*Fuwa-fuwa kumo ga ukabu yo*)
  5. ぽつぽつ あめ と びゅうびゅう かぜ (*Potsu-potsu ame to byuu-byuu kaze*)
  6. よる は きいろい おつきさま (*Yoru wa kiiroi otsukisama*)
  7. ふゆ は こんこん ゆき が ふるよ (*Fuyu wa kon-kon yuki ga furu yo*)
  8. どの きせつ も すてき だね (*Dono kisetsu mo suteki da ne*)

#### 23. `ja_s23.mp3` — 「ルンルン ようちえん へ いこう！」 (Tung tăng đến trường mẫu giáo nào!)
* **Suno Prompt:** `Happy Japanese kindergarten marching song, piano, tambourine, glockenspiel, cheerful female vocal, 114 BPM`
* **Lyrics (8 dòng):**
  1. リュック を しょって ようちえん (*Ryukku wo shotte youchien*)
  2. せんせい おはよう ともだち (*Sensei ohayou tomodachi*)
  3. あかるい きょうしつ に あつまろう (*Akarui kyoushitsu ni atsumarou*)
  4. クレヨン えんぴつ で え を かこう (*Kureyon enpitsu de e wo kakou*)
  5. おりがみ パタパタ はさみ チョキチョキ (*Origami pata-pata hasami choki-choki*)
  6. えほん を いっしょに よもうよ (*Ehon wo issho ni yomou yo*)
  7. そと で シューッ と すべりだい (*Soto de shuu to suberidai*)
  8. ようちえん って たのしいね (*Youchien tte tanoshii ne*)

#### 24. `ja_s24.mp3` — 「おおきくなったら なに に なろう？」 (Lớn lên bé sẽ làm nghề gì?)
* **Suno Prompt:** `Inspiring playful Japanese dream jobs Doyo song, ukulele, xylophone, light marching beat, cheerful female vocal, 112 BPM`
* **Lyrics (8 dòng):**
  1. おおきくなったら なに に なろう (*Ookiku nattara nani ni narou*)
  2. おいしゃさん と かんごしさん (*Oishasan to kangoshisan*)
  3. しょうぼうし と けいさつかん (*Shouboushi to keisatsukan*)
  4. コックさん おいしい ごはん (*Kokkusan oishii gohan*)
  5. のうか と うんてんしゅ だいくさん (*Nouka to untenshu daikusan*)
  6. たのしく うたう かしゅ も いいな (*Tanoshiku utau kashu mo ii na*)
  7. うちゅうひこうし で ほし へ いこう (*Uchuuhikoushi de hoshi he ikou*)
  8. ゆめ が いっぱい わくわく (*Yume ga ippai waku-waku*)

#### 25. `ja_s25.mp3` — 「わっしょい！モモの たのしい おまつり」 (Wasshoi! Lễ hội vui vẻ của Momo)
* **Suno Prompt:** `Festive Japanese Matsuri kids celebration song, playful taiko drums, flute, ukulele, claps, joyful female vocal, 118 BPM`
* **Lyrics (8 dòng):**
  1. わっしょい わっしょい おまつり だよ (*Wasshoi wasshoi omatsuri da yo*)
  2. あかい ちょうちん ゆらゆら (*Akai chouchin yura-yura*)
  3. そら に ドーン と きれいな はなび (*Sora ni doon to kirei na hanabi*)
  4. こいのぼり が そら を およぐよ (*Koinobori ga sora wo oyogu yo*)
  5. ころころ ゆきだるま にこにこ (*Koro-koro yukidaruma niko-niko*)
  6. たんじょうび の ろうそく ふうー (*Tanjoubi no rousoku fuu*)
  7. おうかん プレゼント たのしい おんがく (*Oukan purezento tanoshii ongaku*)
  8. みんな おめでとう やったね (*Minna omedetou yatta ne*)

---

## 4. TỔNG KẾT KHỐI LƯỢNG TÀI NGUYÊN & ĐÓNG GÓI `.bvpack`

### 4.1. Bảng Tổng Hợp Tài Nguyên Gói Tiếng Nhật (`lang: "ja"`)

| Hạng mục | Số lượng tạo mới | Tái sử dụng từ kho Tiếng Anh | Tổng cộng | Công cụ đề xuất |
| :--- | :---: | :---: | :---: | :--- |
| **Ảnh từ vựng PNG (`512×512`)** | **28** | 236 | **264** | Image AI + tách nền PNG |
| **Ảnh đảo chủ đề (`512×512`)** | 0 | 25 | **25** | Map sang 25 ảnh đảo sẵn có |
| **Ảnh bìa bài hát (`512×512`)** | 0 | 25 | **25** | Map sang 25 ảnh bìa sẵn có |
| **Sticker phần thưởng** | 0 | 100 | **100** | Dùng chung kho Sticker |
| **Audio phát âm từ đơn (`ja-JP`)** | **264** | 0 | **264** | Edge-TTS (`ja-JP-MayuNeural`, `-10%`) |
| **Audio câu ví dụ (`ja-JP`)** | **264** | 0 | **264** | Edge-TTS (`ja-JP-NanamiNeural`, `-10%`) |
| **Audio Học cùng con (`ja-JP`)** | **50** | 0 | **50** | Edge-TTS (`ja-JP-NanamiNeural`, `-10%`) |
| **Audio Momo Hướng dẫn & TPR** | **28** | 0 | **28** | Edge-TTS (`ja-JP-MayuNeural`, `-8%`) |
| **Bài hát Karaoke (`ja_s01`..`ja_s25`)** | **25** | 0 | **25** | Suno AI + `integrate_song.js` v2.2 |
| **TỔNG CỘNG** | **659 file mới** | **386 file tái sử dụng** | **1.045 file** | |

### 4.2. Quy Chuẩn Đóng Gói `.bvpack` (Tương Thích Kiến Trúc Đa Ngôn Ngữ)

Mỗi chủ đề tiếng Nhật được đóng gói thành 1 file `ja_tXX_<slug>.bvpack` (ZIP) chứa:
```text
ja_t01_aisatsu.bvpack
├── manifest.json          # { "schemaVersion": 2, "packId": "ja_t01_aisatsu", "lang": "ja", "version": 1 }
├── topic.json             # Metadata chủ đề (title, reading, titleVi, level, order, isFree)
├── words.json             # Danh sách từ vựng có thêm field "reading" (Romaji) & "phoneticVi"
├── song.json              # Lời bài hát (Hiragana/Katakana + Romaji) & timestamps căn chỉnh Karaoke
├── parent_sentences.json  # 2 câu giao tiếp Bố/Mẹ học cùng con (kèm reading & pron_vi)
├── images/                # Ảnh từ vựng + ảnh đảo + ảnh bìa bài hát
└── audio/                 # Audio từ đơn + câu ví dụ + câu Học cùng con + bài hát MP3
```

> **Ghi chú:** Toàn bộ `id` trong gói tiếng Nhật bắt buộc có tiền tố `ja_` (`ja_t01_aisatsu`, `ja_t01_ohayou`, `ja_s01_aisatsu_song`) và khai báo `"lang": "ja"` trong `manifest.json` cũng như `index.json` trên Google Drive, đảm bảo tách biệt hoàn toàn tiến độ học, sao thưởng và lịch ôn tập thông minh (Leitner) với gói Tiếng Anh.
