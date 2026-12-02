# KHẢO SÁT & THIẾT KẾ CHƯƠNG TRÌNH 25 CHỦ ĐỀ TIẾNG NHẬT (`ja_t01` → `ja_t25`)
## Ứng dụng "Bé Vui Ngoại Ngữ" (Độ tuổi 3.5 – 6 tuổi)

> **Ngày lập:** 25/11/2026
> **Tài liệu liên quan:**
> - Kiến trúc Đa ngôn ngữ: [KE_HOACH_DA_NGON_NGU.md](file:///d:/workspace/ai_project/kids_english_app/docs/KE_HOACH_DA_NGON_NGU.md)
> - Kế hoạch 20 chủ đề Tiếng Anh mở rộng: [KE_HOACH_MO_RONG_20_CHU_DE.md](file:///d:/workspace/ai_project/kids_english_app/docs/KE_HOACH_MO_RONG_20_CHU_DE.md)

---

## 1. Khảo Sát Sư Phạm & Đặc Thù Dạy Tiếng Nhật Cho Trẻ 3.5 – 6 Tuổi

Khác với tiếng Anh, việc thiết kế giáo trình tiếng Nhật cho trẻ mầm non Việt Nam dựa trên mô hình giáo dục mầm non Nhật Bản (**幼稚園・保育園**, *Shimajiro / Kodomo Challenge*, *NHK Okaasan to Issho*) có **4 nguyên tắc đặc thù**:

1. **Chỉ dùng Hiragana & Katakana (Không dùng Kanji phức tạp):**
   * Trẻ mầm non tại Nhật học hoàn toàn bằng **Hiragana** (từ thuần Nhật: `いぬ`, `りんご`, `おはよう`) và **Katakana** (từ ngoại lai/tên động vật quen thuộc: `バナナ`, `ライオン`, `パトカー`).
   * Luôn đi kèm dòng **`reading` (Romaji)** tinh tế và **nghĩa Tiếng Việt (`vi`)** để bố mẹ Việt dễ đọc cùng con.
2. **Tận dụng sức mạnh Từ tượng thanh – tượng hình (オノマトペ – Onomatopoeia):**
   * Tiếng Nhật cực kỳ giàu âm thanh vui tai cho trẻ 4 tuổi: `わんわん` (chó sủa), `にゃーにゃー` (mèo kêu), `ぶーぶー` (ô tô), `ぴょんぴょん` (nhảy bật), `きらきら` (lấp lánh), `ごしごし` (đánh răng). Lồng ghép vào câu ví dụ giúp bé nhớ từ nhanh gấp đôi!
3. **Văn hóa lễ phép & đời sống Nhật Bản ngay từ Level 1:**
   * Đưa sớm các "từ phép màu" của trẻ em Nhật: `おはよう` (chào sáng), `ありがとう` (cảm ơn), `ごめんね` (xin lỗi), `いただきます` (mời cơm trước khi ăn), `ごちそうさま` (cảm ơn sau khi ăn).
   * Bổ sung các từ vựng đặc trưng văn hóa Nhật mà trẻ em cực thích: `おにぎり` (cơm nắm), `すし` (sushi), `ラーメン` (mì ramen), `しんかんせん` (tàu siêu tốc Shinkansen), `さくら` (hoa anh đào), `おりがみ` (gấp giấy origami), `こいのぼり` (cờ cá chép), `おべんとう` (hộp cơm bento).
4. **Tối ưu tái sử dụng kho ảnh PNG sẵn có:**
   * Trong tổng số **264 từ vựng của 25 chủ đề tiếng Nhật**, có tới **~230 từ (~87%) tái sử dụng được 100% ảnh PNG** từ bộ 25 chủ đề tiếng Anh. Chỉ khoảng **~34 từ đặc trưng Nhật Bản** (được đánh dấu `🆕` trong danh sách dưới đây) cần tạo thêm ảnh PNG mới.

---

## 2. Bảng Tổng Quan Lộ Trình 25 Chủ Đề Tiếng Nhật (`ja_t01` → `ja_t25`)

| STT | Mã Chủ Đề (`id`) | Level | Tên Tiếng Nhật (`title`) | Romaji | Tên Tiếng Việt (`title_vi`) | Số từ |
|---|---|---|---|---|---|---|
| 01 | `ja_t01_aisatsu` | Level 1 | **あいさつ** | Aisatsu | Chào hỏi & Phép lịch sự | 10 |
| 02 | `ja_t02_iro` | Level 1 | **いろ** | Iro | Màu sắc quanh bé | 10 |
| 03 | `ja_t03_kazu` | Level 1 | **かず 1–10** | Kazu 1–10 | Số đếm 1–10 | 10 |
| 04 | `ja_t04_doubutsu` | Level 1 | **どうぶつ** | Doubutsu | Thú cưng & Nông trại | 12 |
| 05 | `ja_t05_karada` | Level 1 | **からだ** | Karada | Cơ thể của bé | 12 |
| 06 | `ja_t06_kazoku` | Level 2 | **かぞく** | Kazoku | Gia đình yêu thương | 10 |
| 07 | `ja_t07_doubutsuen` | Level 2 | **どうぶつえん** | Doubutsuen | Động vật sở thú | 12 |
| 08 | `ja_t08_umi_mushi` | Level 2 | **うみと むし** | Umi to Mushi | Sinh vật biển & Côn trùng | 10 |
| 09 | `ja_t09_katachi` | Level 2 | **かたち** | Katachi | Hình khối vui nhộn | 10 |
| 10 | `ja_t10_ookisa` | Level 2 | **おおきさ** | Ookisa | Kích thước & So sánh | 10 |
| 11 | `ja_t11_kudamono` | Level 3 | **くだもの** | Kudamono | Trái cây tươi ngon | 10 |
| 12 | `ja_t12_tabemono` | Level 3 | **たべもの** | Tabemono | Ẩm thực Nhật & Đồ uống | 12 |
| 13 | `ja_t13_omocha` | Level 3 | **おもちゃ** | Omocha | Đồ chơi của bé | 10 |
| 14 | `ja_t14_fuku` | Level 3 | **ようふく** | Youfuku | Quần áo & Trang phục | 10 |
| 15 | `ja_t15_ouchi` | Level 3 | **おうち** | Ouchi | Ngôi nhà thân yêu | 12 |
| 16 | `ja_t16_kimochi` | Level 4 | **きもち** | Kimochi | Cảm xúc của bé | 10 |
| 17 | `ja_t17_ugoki` | Level 4 | **うごき** | Ugoki | Hành động & Vận động | 12 |
| 18 | `ja_t18_seikatsu` | Level 4 | **せいかつ** | Seikatsu | Thói quen hằng ngày | 10 |
| 19 | `ja_t19_shokki` | Level 4 | **しょっき** | Shokki | Đồ dùng bàn ăn Nhật | 10 |
| 20 | `ja_t20_hantai` | Level 4 | **はんたい** | Hantai | Cặp từ trái nghĩa | 10 |
| 21 | `ja_t21_norimono` | Level 5 | **のりもの** | Norimono | Giao thông & Shinkansen | 12 |
| 22 | `ja_t22_tenki_shizen` | Level 5 | **てんきと しぜん** | Tenki to Shizen | Thời tiết, Bốn mùa & Hoa anh đào | 12 |
| 23 | `ja_t23_youchien` | Level 5 | **ようちえん** | Youchien | Trường mẫu giáo Nhật Bản | 10 |
| 24 | `ja_t24_oshigoto` | Level 5 | **おしごと** | Oshigoto | Nghề nghiệp quanh bé | 10 |
| 25 | `ja_t25_matsuri` | Level 5 | **おまつり** | Omatsuri | Sinh nhật & Lễ hội Nhật Bản | 10 |

> **Tổng quy mô:** **25 chủ đề Tiếng Nhật** = **264 từ vựng** + **100 bài học** + **50 mẫu câu Học cùng con** + **25 bài hát Suno AI tiếng Nhật**.

---

## 3. Chi Tiết Nội Dung 25 Chủ Đề Tiếng Nhật

*(Ký hiệu `🆕` = từ mới mang nét văn hóa Nhật cần vẽ thêm ảnh PNG; các từ còn lại dùng lại được 100% ảnh PNG đã có)*

### 🟦 LEVEL 1: はじめまして！ (Nền tảng – `ja_t01` → `ja_t05`)

#### 1. `ja_t01_aisatsu` – あいさつ (Chào hỏi & Phép lịch sự)
* **Từ vựng (10):**
  1. `おはよう` (*ohayou* – Chào buổi sáng)
  2. `こんにちは` (*konnichiwa* – Xin chào ban ngày)
  3. `さようなら` (*sayounara* – Tạm biệt)
  4. `おやすみ` (*oyasumi* – Chúc ngủ ngon)
  5. `ありがとう` (*arigatou* – Cảm ơn) `🆕`
  6. `ごめんね` (*gomen ne* – Xin lỗi) `🆕`
  7. `はい` (*hai* – Vâng / Có ạ) `🆕`
  8. `いいえ` (*iie* – Không ạ) `🆕`
  9. `いただきます` (*itadakimasu* – Con xin mời cơm) `🆕`
  10. `ごちそうさま` (*gochisousama* – Cảm ơn vì bữa ăn ngon) `🆕`
* **Câu Học cùng con:**
  * `おはよう！げんき？` (*Ô-ha-dô! Gên-ki?* – Chào buổi sáng! Con khỏe không?)
  * `ありがとう！どういたしまして！` (*A-ri-ga-tô! Đô-i-ta-si-ma-si-tê!* – Cảm ơn! Không có gì!)
* **Bài hát (`ja_s01`):** *「おはよう！モモの あいさつ」* (Chào buổi sáng cùng Momo)

#### 2. `ja_t02_iro` – いろ (Màu sắc quanh bé)
* **Từ vựng (10):** `あか` (*aka* – Đỏ), `あお` (*ao* – Xanh dương), `きいろ` (*kiiro* – Vàng), `みどり` (*midori* – Xanh lá), `オレンジ` (*orenji* – Cam), `ピンク` (*pinku* – Hồng), `むらさき` (*murasaki* – Tím), `くろ` (*kuro* – Đen), `しろ` (*shiro* – Trắng), `ちゃいろ` (*chairo* – Nâu).
* **Câu Học cùng con:**
  * `なにいろ？ あか だよ！` (*Na-ni i-rô? A-ka đa-dô!* – Màu gì đây? Màu đỏ đấy!)
  * `あお が すき！` (*A-ô ga xư-ki!* – Con thích màu xanh dương!)
* **Bài hát (`ja_s02`):** *「にじの いろ うたおう！」* (Hát bài sắc màu cầu vồng)

#### 3. `ja_t03_kazu` – かず 1–10 (Số đếm 1–10)
* **Từ vựng (10):** `いち` (*ichi* – 1), `に` (*ni* – 2), `さん` (*san* – 3), `よん` (*yon* – 4), `ご` (*go* – 5), `ろく` (*roku* – 6), `なな` (*nana* – 7), `はち` (*hachi* – 8), `きゅう` (*kyuu* – 9), `じゅう` (*juu* – 10).
* **Câu Học cùng con:**
  * `いっしょに かぞえよう！ いち、に、さん！` (*Ít-sô-ni ka-dô-ê-dô! I-chi, ni, xan!* – Cùng đếm nào! Một, hai, ba!)
  * `いくつ あるかな？ ご！` (*I-kư-tsư a-rư ka-na? Gô!* – Có mấy cái nhỉ? Năm!)
* **Bài hát (`ja_s03`):** *「いち に さん！キラキラ ほし」* (Một hai ba! Những ngôi sao lấp lánh)

#### 4. `ja_t04_doubutsu` – どうぶつ (Thú cưng & Nông trại)
* **Từ vựng (12):** `いぬ` (*inu* – Chó / わんわん), `ねこ` (*neko* – Mèo / にゃーにゃー), `とり` (*tori* – Chim / ちゅんちゅん), `さかな` (*sakana* – Cá), `あひる` (*ahiru* – Vịt / がーがー), `にわとり` (*niwatori* – Gà / こけこっこー), `うし` (*ushi* – Bò / もーもー), `ぶた` (*buta* – Heo / ぶーぶー), `うま` (*uma* – Ngựa), `うさぎ` (*usagi* – Thỏ / ぴょんぴょん), `ねずみ` (*nezumi* – Chuột / ちゅーちゅー), `ひつじ` (*hitsuji* – Cừu / めーめー).
* **Câu Học cùng con:**
  * `これ なに？ いぬ だよ！` (*Kô-rê na-ni? I-nư đa-dô!* – Con gì đây? Là con chó đấy!)
  * `ねこ は にゃーにゃー！` (*Nê-kô oa nha-nha!* – Con mèo kêu meo meo!)
* **Bài hát (`ja_s04`):** *「モモの たのしい まきば」* (Nông trại vui vẻ của Momo)

#### 5. `ja_t05_karada` – からだ (Cơ thể của bé)
* **Từ vựng (12):** `あたま` (*atama* – Đầu), `め` (*me* – Mắt), `みみ` (*mimi* – Tai), `はな` (*hana* – Mũi), `くち` (*kuchi* – Miệng), `かみ` (*kami* – Tóc), `て` (*te* – Bàn tay), `ゆび` (*yubi* – Ngón tay), `うで` (*ude* – Cánh tay), `あし` (*ashi* – Chân), `おなか` (*onaka* – Bụng), `は` (*ha* – Răng) `🆕`.
* **Câu Học cùng con:**
  * `はな に さわって！` (*Ha-na ni xa-oa-tê!* – Chạm vào mũi nào!)
  * `て を たたこう！ぱちぱち！` (*Tê ô ta-ta-kô! Pa-chi pa-chi!* – Vỗ tay nào!)
* **Bài hát (`ja_s05`):** *「あたま・おなか・てと あし」* (Đầu, bụng, tay và chân)

---

### 🟩 LEVEL 2: わたしの せかい (Gia đình & Mở rộng – `ja_t06` → `ja_t10`)

#### 6. `ja_t06_kazoku` – かぞく (Gia đình yêu thương)
* **Từ vựng (10):** `かぞく` (*kazoku* – Gia đình), `ママ` (*mama* – Mẹ), `パパ` (*papa* – Bố), `あかちゃん` (*akachan* – Em bé), `おにいちゃん` (*oniichan* – Anh trai), `おねえちゃん` (*oneechan* – Chị gái), `おばあちゃん` (*obaachan* – Bà), `おじいちゃん` (*ojiichan* – Ông), `ともだち` (*tomodachi* – Bạn bè), `だいすき` (*daisuki* – Yêu lắm!).
* **Câu Học cùng con:**
  * `だれ かな？ おばあちゃん だよ！` (*Đa-rê ka-na? Ô-ba-chan đa-dô!* – Ai đây nhỉ? Là bà đấy!)
  * `ママ、だいすき！` (*Ma-ma, đai-xư-ki!* – Con yêu mẹ lắm!)
* **Bài hát (`ja_s06`):** *「だいすき！わたし の かぞく」*

#### 7. `ja_t07_doubutsuen` – どうぶつえん (Động vật sở thú)
* **Từ vựng (12):** `ライオン` (*raion* – Sư tử), `とら` (*tora* – Hổ), `ぞう` (*zou* – Voi), `さる` (*saru* – Khỉ), `くま` (*kuma* – Gấu), `きりん` (*kirin* – Hươu cao cổ), `しまうま` (*shimauma* – Ngựa vằn), `かば` (*kaba* – Hà mã), `わに` (*wani* – Cá sấu), `へび` (*hebi* – Rắn), `パンダ` (*panda* – Gấu trúc), `コアラ` (*koara* – Gấu túi Koala) `🆕`.
* **Câu Học cùng con:**
  * `どうぶつえん に いこう！` (*Đô-bư-tsư-ên ni i-kô!* – Cùng đi sở thú nào!)
  * `おおきい ぞう だよ！` (*Ô-ki dô đa-dô!* – Chú voi to quá!)
* **Bài hát (`ja_s07`):** *「どうぶつえん へ いこう！」*

#### 8. `ja_t08_umi_mushi` – うみと むし (Sinh vật biển & Côn trùng)
* **Từ vựng (10):** `さめ` (*same* – Cá mập), `くじら` (*kujira* – Cá voi), `いるか` (*iruka* – Cá heo), `かめ` (*kame* – Rùa), `かに` (*kani* – Cua), `たこ` (*tako* – Bạch tuộc), `ひとで` (*hitode* – Sao biển), `はち` (*hachi* – Ong), `ちょうちょ` (*choucho* – Bướm), `てんとうむし` (*tentoumushi* – Bọ rùa).
* **Câu Học cùng con:**
  * `うみ に いるか が いるよ！` (*Ư-mi ni i-rư-ka ga i-rư dô!* – Có cá heo ở dưới biển kìa!)
  * `ちょうちょ が ひらひら！` (*Chô-chô ga hi-ra hi-ra!* – Chú bướm bay dập dờn!)
* **Bài hát (`ja_s08`):** *「うみ の なか で およごう！」*

#### 9. `ja_t09_katachi` – かたち (Hình khối vui nhộn)
* **Từ vựng (10):** `まる` (*maru* – Hình tròn), `しかく` (*shikaku* – Hình vuông), `さんかく` (*sankaku* – Hình tam giác), `ほし` (*hoshi* – Ngôi sao), `ハート` (*haato* – Trái tim), `ながしかく` (*nagashikaku* – Hình chữ nhật), `だえん` (*daen* – Hình bầu dục), `ひしがた` (*hishigata* – Hình thoi), `にじ` (*niji* – Cầu vồng), `せん` (*sen* – Đường thẳng).
* **Câu Học cùng con:**
  * `どんな かたち？ まる だよ！` (*Đôn-na ka-ta-chi? Ma-rư đa-dô!* – Hình gì đây? Hình tròn!)
* **Bài hát (`ja_s09`):** *「まる・さんかく・しかく の うた」*

#### 10. `ja_t10_ookisa` – おおきさ (Kích thước & So sánh)
* **Từ vựng (10):** `おおきい` (*ookii* – To), `ちいさい` (*chiisai* – Nhỏ), `たかい` (*takai* – Cao), `ひくい` (*hikui* – Thấp), `ながい` (*nagai* – Dài), `みじかい` (*mijikai* – Ngắn) `🆕`, `おもい` (*omoi* – Nặng), `かるい` (*karui* – Nhẹ) `🆕`, `いっぱい` (*ippai* – Nhiều) `🆕`, `すこし` (*sukoshi* – Ít) `🆕`.
* **Câu Học cùng con:**
  * `おおきい かな？ ちいさい かな？` (*Ô-ki ka-na? Chi-xai ka-na?* – To hay nhỏ nhỉ?)
* **Bài hát (`ja_s10`):** *「おおきい・ちいさい くらべよう！」*

---

### 🟨 LEVEL 3: まいにちの くらし (Đời sống hằng ngày – `ja_t11` → `ja_t15`)

#### 11. `ja_t11_kudamono` – くだもの (Trái cây tươi ngon)
* **Từ vựng (10):** `りんご` (*ringo* – Táo), `バナナ` (*banana* – Chuối), `みかん` (*mikan* – Quýt Nhật), `もも` (*momo* – Đào), `すいか` (*suika* – Dưa hấu), `ぶどう` (*budou* – Nho), `いちご` (*ichigo* – Dâu tây), `パイナップル` (*painappuru* – Dứa), `メロン` (*meron* – Dưa lưới) `🆕`, `マンゴー` (*mangoo* – Xoài).
* **Câu Học cùng con:**
  * `りんご すき？ うん、おいしい！` (*Rin-gô xư-ki? Ưn, ôi-si!* – Con thích táo không? Dạ ngon lắm!)
* **Bài hát (`ja_s11`):** *「おいしい くだもの パレード」*

#### 12. `ja_t12_tabemono` – たべもの (Ẩm thực Nhật & Đồ uống)
* **Từ vựng (12):** `ごはん` (*gohan* – Cơm), `おにぎり` (*onigiri* – Cơm nắm Nhật) `🆕`, `すし` (*sushi* – Sushi) `🆕`, `ラーメン` (*raamen* – Mì Ramen), `パン` (*pan* – Bánh mì), `たまご` (*tamago* – Trứng), `みそしる` (*misoshiru* – Súp Miso) `🆕`, `ケーキ` (*keeki* – Bánh kem), `アイスクリーム` (*aisukuriimu* – Kem), `ぎゅうにゅう` (*gyuunyuu* – Sữa), `みず` (*mizu* – Nước), `ジュース` (*juusu* – Nước ép).
* **Câu Học cùng con:**
  * `おなか すいた！ おにぎり ちょうだい！` (*Ô-na-ka xưi-ta! Ô-ni-gi-ri chô-đai!* – Con đói bụng! Cho con cơm nắm ạ!)
  * `いただきます！ おいしいね！` (*I-ta-đa-ki-ma-xư! Ôi-si nê!* – Mời cơm! Ngon quá!)
* **Bài hát (`ja_s12`):** *「もぐもぐ！おにぎり と ごはん」*

#### 13. `ja_t13_omocha` – おもちゃ (Đồ chơi của bé)
* **Từ vựng (10):** `ボール` (*booru* – Bóng), `にんぎょう` (*ningyou* – Búp bê), `ぬいぐるみ` (*nuigurumi* – Gấu bông), `ミニカー` (*minikaa* – Xe đồ chơi), `つみき` (*tsumiki* – Khối xếp gỗ), `たこ` (*tako* – Cánh diều), `ロボット` (*robotto* – Người máy), `ふうせん` (*fuusen* – Bóng bay), `パズル` (*pazuru* – Xếp hình), `たいこ` (*taiko* – Cái trống).
* **Câu Học cùng con:**
  * `いっしょに あそぼう！` (*Ít-sô-ni a-xô-bô!* – Cùng chơi nào!)
  * `おかたづけ しようね！` (*Ô-ka-ta-dư-kê si-dô nê!* – Dọn đồ chơi gọn gàng nhé!)
* **Bài hát (`ja_s13`):** *「おもちゃばこ が あくよ！」*

#### 14. `ja_t14_fuku` – ようふく (Quần áo & Trang phục)
* **Từ vựng (10):** `シャツ` (*shatsu* – Áo sơ mi), `Tシャツ` (*tiishatsu* – Áo thun), `ズボン` (*zubon* – Quần dài), `スカート` (*sukaato* – Chân váy), `ワンピース` (*wanpiisu* – Váy liền), `くつ` (*kutsu* – Giày), `くつした` (*kutsushita* – Tất/vớ), `ぼうし` (*boushi* – Mũ/nón), `コート` (*kooto* – Áo khoác), `パジャマ` (*pajama* – Đồ ngủ) `🆕`.
* **Câu Học cùng con:**
  * `くつ を はこうね！` (*Kư-tsư ô ha-kô nê!* – Đi giày vào nào con!)
  * `ぼうし を かぶろう！` (*Bô-si ô ka-bư-rô!* – Đội mũ lên nào!)
* **Bài hát (`ja_s14`):** *「おきがえ できるかな？」*

#### 15. `ja_t15_ouchi` – おうち (Ngôi nhà thân yêu)
* **Từ vựng (12):** `いえ` (*ie* – Nhà), `ドア` (*doa* – Cửa), `まど` (*mado* – Cửa sổ), `ベッド` (*beddo* – Giường), `テーブル` (*teeburu* – Bàn), `いす` (*isu* – Ghế), `ソファ` (*sofa* – Ghế sô-pha), `でんき` (*denki* – Đèn), `とけい` (*tokei* – Đồng hồ), `キッチン` (*kicchin* – Bếp), `おふろ` (*ofuro* – Phòng tắm/Bồn tắm), `トイレ` (*toire* – Nhà vệ sinh) `🆕`.
* **Câu Học cùng con:**
  * `ドア を あけて！ しめて！` (*Đô-a ô a-kê-tê! Si-mê-tê!* – Mở cửa nào! Đóng cửa nào!)
* **Bài hát (`ja_s15`):** *「たのしい おうち へ ようこそ」*

---

### 🟧 LEVEL 4: きもち・うごき・せいかつ (Cảm xúc & Sinh hoạt – `ja_t16` → `ja_t20`)

#### 16. `ja_t16_kimochi` – きもち (Cảm xúc của bé)
* **Từ vựng (10):** `うれしい` (*ureshii* – Vui), `かなしい` (*kanashii* – Buồn), `おこる` (*okoru* – Giận), `こわい` (*kowai* – Sợ), `ねむい` (*nemui* – Buồn ngủ), `つかれた` (*tsukareta* – Mệt), `おなかすいた` (*onaka suita* – Đói bụng), `のどかわいた` (*nodo kawaita* – Khát nước), `びっくり` (*bikkuri* – Ngạc nhiên), `たのしい` (*tanoshii* – Vui vẻ/Hào hứng).
* **Câu Học cùng con:**
  * `きょうは どんな きもち？ うれしい！` (*Kiô-oa đôn-na ki-mô-chi? Ư-rê-si!* – Hôm nay con thấy thế nào? Con vui lắm!)
* **Bài hát (`ja_s16`):** *「にこにこ・ぷんぷん どんな かお？」*

#### 17. `ja_t17_ugoki` – うごき (Hành động & Vận động TPR)
* **Từ vựng (12):** `はしる` (*hashiru* – Chạy), `とぶ` (*tobu* – Nhảy/Bay), `あるく` (*aruku* – Đi bộ), `おどる` (*odoru* – Nhảy múa), `うたう` (*utau* – Ca hát), `およぐ` (*oyogu* – Bơi), `のぼる` (*noboru* – Leo trèo), `すわる` (*suwaru* – Ngồi), `たつ` (*tatsu* – Đứng), `わらう` (*warau* – Cười), `だっこ` (*dakko* – Ôm/Bế), `たたく` (*tataku* – Vỗ) `🆕`.
* **Câu Học cùng con:**
  * `いっしょに ジャンプ！ ぴょんぴょん！` (*Ít-sô-ni chăm-pư! Piông-piông!* – Cùng nhảy lên nào!)
* **Bài hát (`ja_s17`):** *「ぴょんぴょん モモと うごこう！」*

#### 18. `ja_t18_seikatsu` – せいかつ (Thói quen hằng ngày)
* **Từ vựng (10):** `おきる` (*okiru* – Thức dậy), `はみがき` (*hamigaki* – Đánh răng / ごしごし), `かおをあらう` (*kao wo arau* – Rửa mặt), `てをあらう` (*te wo arau* – Rửa tay), `かみをとかす` (*kami wo tokasu* – Chải tóc), `おふろにはいる` (*ofuro ni hairu* – Tắm), `あさごはん` (*asagohan* – Ăn sáng), `えほんをよむ` (*ehon wo yomu* – Đọc sách tranh), `ねる` (*neru* – Đi ngủ), `おやすみなさい` (*oyasuminasai* – Chúc ngủ ngon).
* **Câu Học cùng con:**
  * `はみがき しよう！ ごしごし！` (*Ha-mi-ga-ki si-dô! Gô-si gô-si!* – Đánh răng nào! Chà chà!)
* **Bài hát (`ja_s18`):** *「ごしごし はみがき・あわあわ てあらい」*

#### 19. `ja_t19_shokki` – しょっき (Đồ dùng bàn ăn Nhật)
* **Từ vựng (10):** `スプーン` (*supuun* – Thìa), `フォーク` (*fooku* – Nĩa), `おはし` (*ohashi* – Đôi đũa), `おちゃわん` (*ochawan* – Bát cơm), `おさら` (*osara* – Cái đĩa), `コップ` (*koppu* – Cái cốc), `すいとう` (*suitou* – Bình nước), `ナプキン` (*napukin* – Khăn ăn), `おなべ` (*onabe* – Cái nồi), `おべんとう` (*obentou* – Hộp cơm Bento) `🆕`.
* **Câu Học cùng con:**
  * `スプーン を もってね！` (*Xư-pưn ô mốt-tê nê!* – Cầm thìa lên nhé con!)
* **Bài hát (`ja_s19`):** *「おべんとう ばこ の うた」*

#### 20. `ja_t20_hantai` – はんたい (Cặp từ trái nghĩa)
* **Từ vựng (10):** `あつい` (*atsui* – Nóng), `つめたい` (*tsumetai* – Lạnh), `はやい` (*hayai* – Nhanh), `おそい` (*osoi* – Chậm), `うえ` (*ue* – Trên), `した` (*shita* – Dưới), `あける` (*akeru* – Mở), `しめる` (*shimeru* – Đóng), `きれい` (*kirei* – Sạch sẽ), `きたない` (*kitanai* – Bẩn).
* **Câu Học cùng con:**
  * `あつい から きをつけて！` (*A-tsưi ka-ra ki-ô tsư-kê-tê!* – Nóng đấy, cẩn thận nhé!)
* **Bài hát (`ja_s20`):** *「あつい・つめたい、うえ・した！」*

---

### 🟪 LEVEL 5: そとの せかい・にほんの ぶんか (Thế giới & Văn hóa Nhật – `ja_t21` → `ja_t25`)

#### 21. `ja_t21_norimono` – のりもの (Giao thông & Shinkansen)
* **Từ vựng (12):** `くるま` (*kuruma* – Ô tô / ぶーぶー), `バス` (*basu* – Xe buýt), `じてんしゃ` (*jitensha* – Xe đạp), `バイク` (*baiku* – Xe máy), `でんしゃ` (*densha* – Tàu điện), `しんかんせん` (*shinkansen* – Tàu siêu tốc Shinkansen) `🆕`, `ひこうき` (*hikouki* – Máy bay), `ヘリコプター` (*herikoputaa* – Trực thăng), `ふね` (*fune* – Tàu thuyền), `トラック` (*torakku* – Xe tải), `しょうぼうしゃ` (*shoubousha* – Xe cứu hỏa / うーうー), `パトカー` (*patokaa* – Xe cảnh sát / ぴーぽー).
* **Câu Học cùng con:**
  * `あっ！しんかんせん だ！はやいね！` (*Át! Sin-kan-xên đa! Ha-dai nê!* – Ôi! Tàu Shinkansen kìa! Nhanh quá!)
* **Bài hát (`ja_s21`):** *「ぶーぶー・ガタンゴトン のりもの！」*

#### 22. `ja_t22_tenki_shizen` – てんきと しぜん (Thời tiết, Bốn mùa & Thiên nhiên Nhật)
* **Từ vựng (12):** `たいよう` (*taiyou* – Mặt trời), `つき` (*tsuki* – Mặt trăng), `くも` (*kumo* – Đám mây), `あめ` (*ame* – Mưa), `かぜ` (*kaze* – Gió), `ゆき` (*yuki* – Tuyết), `き` (*ki* – Cây), `はな` (*hana* – Hoa), `さくら` (*sakura* – Hoa anh đào) `🆕`, `はる` (*haru* – Mùa xuân) `🆕`, `なつ` (*natsu* – Mùa hè) `🆕`, `ふゆ` (*fuyu* – Mùa đông) `🆕`.
* **Câu Học cùng con:**
  * `きょうの てんきは？ はれ だよ！` (*Kiô nô tên-ki oa? Ha-rê đa-dô!* – Thời tiết hôm nay thế nào? Trời nắng đẹp!)
* **Bài hát (`ja_s22`):** *「さくら・あめ・ゆき、きせつ の うた」*

#### 23. `ja_t23_youchien` – ようちえん (Trường mẫu giáo Nhật Bản)
* **Từ vựng (10):** `ようちえん` (*youchien* – Trường mẫu giáo), `せんせい` (*sensei* – Cô/Thầy giáo), `きょうしつ` (*kyoushitsu* – Lớp học), `えほん` (*ehon* – Sách tranh), `クレヨン` (*kureyon* – Bút sáp màu), `えんぴつ` (*enpitsu* – Bút chì), `おりがみ` (*origami* – Giấy gấp Origami) `🆕`, `リュック` (*ryukku* – Ba lô), `はさみ` (*hasami* – Cái kéo), `すべりだい` (*suberidai* – Cầu trượt).
* **Câu Học cùng con:**
  * `ようちえん たのしいね！` (*Dô-chi-ên ta-nô-si nê!* – Trường mẫu giáo vui quá!)
* **Bài hát (`ja_s23`):** *「ルンルン ようちえん へ いこう！」*

#### 24. `ja_t24_oshigoto` – おしごと (Nghề nghiệp quanh bé)
* **Từ vựng (10):** `おいしゃさん` (*oishasan* – Bác sĩ), `かんごしさん` (*kangoshisan* – Y tá), `しょうぼうし` (*shouboushi* – Lính cứu hỏa), `けいさつかん` (*keisatsukan* – Cảnh sát), `コックさん` (*kokkusan* – Đầu bếp), `のうか` (*nouka* – Nông dân), `うんてんしゅ` (*untenshu* – Tài xế), `だいくさん` (*daikusan* – Thợ mộc/Thợ xây), `かしゅ` (*kashu* – Ca sĩ), `うちゅうひこうし` (*uchuuhikoushi* – Phi hành gia).
* **Câu Học cùng con:**
  * `おおきくなったら なに に なりたい？` (*Ô-ki-kư nát-ta-ra na-ni ni na-ri-tai?* – Lớn lên con muốn làm gì?)
* **Bài hát (`ja_s24`):** *「おおきくなったら なに に なろう？」*

#### 25. `ja_t25_matsuri` – おまつり (Sinh nhật & Lễ hội Nhật Bản)
* **Từ vựng (10):** `たんじょうび` (*tanjoubi* – Sinh nhật), `プレゼント` (*purezento* – Hộp quà), `ろうそく` (*rousoku* – Ngọn nến), `おうかん` (*oukan* – Vương miện), `おんがく` (*ongaku* – Âm nhạc), `はなび` (*hanabi* – Pháo hoa), `ちょうちん` (*chouchin* – Đèn lồng Nhật), `こいのぼり` (*koinobori* – Cờ cá chép Nhật) `🆕`, `ゆきだるま` (*yukidaruma* – Người tuyết) `🆕`, `おめでとう` (*omedetou* – Chúc mừng!).
* **Câu Học cùng con:**
  * `おたんじょうび おめでとう！` (*Ô-tan-jô-bi ô-mê-đê-tô!* – Chúc mừng sinh nhật con!)
* **Bài hát (`ja_s25`):** *「わっしょい！モモの たのしい おまつり」*

---

## 4. Tóm Tắt Tài Nguyên Cần Chuẩn Bị (Khi Triển Khai Ở Nơi Khác)

* **Tổng số từ vựng:** `264 từ` (`~230` từ dùng lại ngay ảnh PNG có sẵn từ bản Tiếng Anh + chỉ khoảng `~22` từ mới gắn dấu `🆕` cần vẽ ảnh PNG bổ sung).
* **Giọng đọc tiếng Nhật (`ja-JP`):** Có thể sinh tự động bằng Edge-TTS giọng `ja-JP-MayuNeural` (giọng trẻ thơ dễ thương) hoặc `ja-JP-NanamiNeural` (giọng cô giáo ấm áp), tốc độ `-10%`.
* **Nhạc bài hát (`ja_s01` → `ja_s25`):** Tạo 25 bài trên **Suno AI** với lời sáng tác gốc bằng Hiragana/Katakana + căn chỉnh Karaoke `0.1s` bằng công cụ `integrate_song.js` v2.2.
* **Đóng gói phát hành:** Mỗi chủ đề đóng thành 1 file `ja_tXX_<slug>.bvpack` có `"lang": "ja"` và cập nhật vào `index.json` trên Google Drive.
