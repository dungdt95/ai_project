# Kế hoạch triển khai: Tự động cuộn dọc (Auto-Scroll) — App `doctruyen`

## 1. Mục tiêu & Yêu cầu

Bổ sung chức năng **tự động cuộn** cho màn hình đọc truyện (`ReaderScreen`) với các yêu cầu:
1. Chỉ hoạt động ở **chế độ cuộn dọc** (`settings.pageMode == false`).
2. Cho phép **tăng / giảm tốc độ cuộn** trực tiếp khi đang đọc (nút `-` / `+` và thanh trượt `Slider`), ghi nhớ tốc độ đã chọn giữa các phiên đọc.
3. **Giữ màn hình luôn sáng** trong suốt thời gian đang tự động cuộn (kể cả khi người dùng tắt tùy chọn *"Giữ màn hình sáng"* chung trong cài đặt giao diện).
4. Tương tác mượt mà với thao tác chạm/kéo tay của người dùng, TTS, đổi chương, chuyển chế độ lật trang và vòng đời ứng dụng.

---

## 2. Thiết kế chi tiết

### 2.1. Tầng Domain (Logic thuần — không import Flutter)

Tạo file mới: `lib/domain/reader/auto_scroll_logic.dart`

- **Hằng số cấu hình tốc độ (đơn vị: pixel/giây)**:
  - `minSpeed = 10.0` (tương ứng `0.2x`)
  - `maxSpeed = 200.0` (tương ứng `4.0x`)
  - `defaultSpeed = 50.0` (tương ứng `1.0x`)
  - `speedStep = 10.0` (tương ứng mỗi bước `0.2x`)
  - `baseSpeed = 50.0` (mốc chuẩn `1.0x`)
  - `stepDurationMs = 250` (nhịp cuộn tuyến tính mỗi 250ms)
- **Các hàm thuần**:
  - `double clampSpeed(double speed)`: giới hạn trong `[minSpeed, maxSpeed]`, xử lý an toàn `NaN`/`Infinity` về `defaultSpeed`.
  - `double increaseSpeed(double current)`: cộng `speedStep` và clamp về `maxSpeed`.
  - `double decreaseSpeed(double current)`: trừ `speedStep` và clamp về `minSpeed`.
  - `double stepOffsetPx(double speedPxPerSec, int durationMs)`: tính số pixel cần cuộn trong 1 nhịp `= clampSpeed(speedPxPerSec) * (durationMs / 1000.0)`.
  - `String formatSpeedLabel(double speedPxPerSec)`: định dạng hiển thị dạng `'1.0x'` (`(clampSpeed(speed) / baseSpeed).toStringAsFixed(1) + 'x'`).
  - `bool shouldKeepScreenOn({required bool settingKeepScreenOn, required bool autoScrolling})`: trả về `settingKeepScreenOn || autoScrolling`.

---

### 2.2. Cài đặt & Lưu trữ (`SharedPreferences`)

1. **`lib/domain/models/reading_settings.dart`**:
   - Thêm field `final double autoScrollSpeed;` (mặc định `AutoScrollLogic.defaultSpeed` = `50.0`).
   - Cập nhật constructor và `copyWith({..., double? autoScrollSpeed})`.
2. **`lib/features/settings/settings_provider.dart`**:
   - Key `SharedPreferences`: `'autoScrollSpeed'`.
   - Trong `build()`: đọc `_prefs.getDouble('autoScrollSpeed')`, chuẩn hóa qua `AutoScrollLogic.clampSpeed(...)` (fallback `d.autoScrollSpeed`).
   - Trong `update(ReadingSettings s)`: ghi `_prefs.setDouble('autoScrollSpeed', AutoScrollLogic.clampSpeed(s.autoScrollSpeed))`.

---

### 2.3. Cơ chế tự động cuộn trong `ReaderScreen`

File chỉnh sửa: `lib/features/reader/reader_screen.dart`

- **Controller cuộn**:
  - Thêm `ScrollOffsetController _scrollOffset = ScrollOffsetController();` (từ package `scrollable_positioned_list` có sẵn trong `pubspec.yaml`).
  - Truyền `scrollOffsetController: _scrollOffset` vào `ScrollablePositionedList.builder` trong `_scrollMode`.
  - Khởi tạo lại `_scrollOffset = ScrollOffsetController()` cùng lúc với `_scroll = ItemScrollController()` trong `_openChapter(...)` (vì list dùng `ValueKey('scroll-${_chapter?.id}')`).

- **Trạng thái Auto-Scroll trong `_ReaderScreenState`**:
  - `bool _autoScrollActive = false;` — đang bật chế độ tự động cuộn.
  - `bool _autoScrollPaused = false;` — người dùng chủ động bấm tạm dừng.
  - `bool _autoScrollTouchPaused = false;` — tạm ngưng trong lúc ngón tay chạm/kéo màn hình.
  - `bool _atBottomOfChapter = false;` — cập nhật từ `ScrollNotification` (`metrics.pixels >= metrics.maxScrollExtent - 1.0`).
  - `int _autoScrollRunId = 0;` — token thế hệ để hủy vòng lặp cũ ngay lập tức khi dừng/tạm dừng/đổi chương.
  - `Timer? _touchResumeTimer;` — bộ hẹn giờ `350ms` sau khi thả tay mới tiếp tục cuộn.
  - Getter trạng thái đang cuộn thực sự:
    ```dart
    bool get _isActivelyAutoScrolling =>
        _autoScrollActive &&
        !_autoScrollPaused &&
        !_autoScrollTouchPaused &&
        !ref.read(settingsProvider).pageMode;
    ```

- **Vòng lặp cuộn mượt `_runAutoScrollLoop(int runId)`**:
  1. Lặp `while (mounted && runId == _autoScrollRunId && _isActivelyAutoScrolling)`:
     - Nếu `!_scroll.isAttached`: dừng vòng lặp.
     - Nếu `_atBottomOfChapter`: gọi `_onAutoScrollReachedEnd()` (dừng auto-scroll, sync wakelock, hiện SnackBar nhẹ *"Đã cuộn hết chương"*).
     - Lấy `speed = ref.read(settingsProvider).autoScrollSpeed`.
     - Tính `delta = AutoScrollLogic.stepOffsetPx(speed, AutoScrollLogic.stepDurationMs)`.
     - Gọi `await _scrollOffset.animateScroll(offset: delta, duration: const Duration(milliseconds: AutoScrollLogic.stepDurationMs), curve: Curves.linear);` trong khối `try { ... } catch (_) { break; }`.
     - Kiểm tra lại `mounted && runId == _autoScrollRunId` sau `await`.
  2. Khi người dùng đổi tốc độ (`_setAutoScrollSpeed`): cập nhật `settingsProvider` (lưu ngay xuống `SharedPreferences`); nhịp 250ms kế tiếp tự áp dụng tốc độ mới mà không gây giật.
  3. Khi dừng / tạm dừng tức thì (`_haltScrollAnimation()`): tăng `_autoScrollRunId`, nếu `_scroll.isAttached` thì gọi `unawaited(_scrollOffset.animateScroll(offset: 0, duration: const Duration(milliseconds: 1)))` trong `try/catch` để ngắt ngay `DrivenScrollActivity` đang chạy.

- **Các thao tác điều khiển**:
  - `_startAutoScroll()`:
    - Bỏ qua nếu `ref.read(settingsProvider).pageMode` hoặc `_paras.isEmpty`.
    - Nếu TTS đang phát (`_ttsOwnsPosition`): tạm dừng TTS (`unawaited(ref.read(ttsHandlerProvider).pause())`).
    - Nếu đã ở cuối chương (`_atBottomOfChapter`): thông báo nhẹ *"Đã ở cuối chương"* và không chạy vòng lặp rỗng.
    - Set `_autoScrollActive = true`, `_autoScrollPaused = false`, `_autoScrollTouchPaused = false`, `_showBars = false` (tự ẩn thanh tiêu đề để đọc thoáng mắt).
    - Gọi `_syncWakelock()`, tăng `_autoScrollRunId`, chạy `_runAutoScrollLoop(_autoScrollRunId)`.
  - `_toggleAutoScrollPause()`:
    - Chuyển đổi `_autoScrollPaused`.
    - Nếu tạm dừng: hủy `_touchResumeTimer`, gọi `_haltScrollAnimation()`, `_syncWakelock()`.
    - Nếu tiếp tục: kiểm tra `_atBottomOfChapter`, `_syncWakelock()`, tăng `_autoScrollRunId`, chạy `_runAutoScrollLoop(_autoScrollRunId)`.
  - `_stopAutoScroll({bool notify = false})`:
    - Hủy `_touchResumeTimer`, tăng `_autoScrollRunId`, `_haltScrollAnimation()`.
    - Reset `_autoScrollActive = false`, `_autoScrollPaused = false`, `_autoScrollTouchPaused = false`.
    - Gọi `_syncWakelock()`.

---

### 2.4. Quản lý Giữ màn hình sáng (`WakelockPlus`)

File chỉnh sửa: `lib/features/reader/reader_screen.dart`

- Thay thế lời gọi `WakelockPlus.toggle(...)` nằm trực tiếp trong `build()` bằng một hàm tập trung `_syncWakelock([ReadingSettings? overrideSettings])`:
  ```dart
  void _syncWakelock([ReadingSettings? overrideSettings]) {
    final s = overrideSettings ?? ref.read(settingsProvider);
    final enable = AutoScrollLogic.shouldKeepScreenOn(
      settingKeepScreenOn: s.keepScreenOn,
      autoScrolling: _autoScrollActive && !_autoScrollPaused,
    );
    unawaited(WakelockPlus.toggle(enable: enable));
  }
  ```
- Thời điểm gọi `_syncWakelock()`:
  - Trong `initState()` (sau frame đầu hoặc ngay khi khởi tạo) để thiết lập trạng thái ban đầu theo `settings.keepScreenOn`.
  - Trong `ref.listen<ReadingSettings>(settingsProvider, ...)`: khi `keepScreenOn` đổi hoặc khi `pageMode` đổi sang `true` (dừng auto-scroll trước rồi sync).
  - Trong `_startAutoScroll()`, `_toggleAutoScrollPause()`, `_stopAutoScroll()`.
  - Trong `didChangeAppLifecycleState(AppLifecycleState state)`:
    - Khi `state != AppLifecycleState.resumed`: tạm dừng auto-scroll (nếu đang chạy) và gọi `WakelockPlus.disable()`.
    - Khi `state == AppLifecycleState.resumed`: gọi `_syncWakelock()`.
  - Trong `dispose()`: hủy `_touchResumeTimer`, dừng auto-scroll và gọi `WakelockPlus.disable()`.

---

### 2.5. Giao diện người dùng (UI/UX)

#### A. Nút kích hoạt trong `ReaderBottomBar`
File chỉnh sửa: `lib/features/reader/reader_controls.dart`

- Thêm các tham số tùy chọn (có giá trị mặc định an toàn để giữ tương thích test cũ):
  - `bool showAutoScroll = false` (chỉ truyền `true` khi `!settings.pageMode`)
  - `bool autoScrollActive = false`
  - `VoidCallback? onAutoScrollToggle`
- Khi `showAutoScroll == true` và không ở trạng thái TTS đang hoạt động (`!active`):
  - Hiển thị `IconButton` (icon `Icons.play_for_work` hoặc `Icons.unfold_more_double` / `Icons.slow_motion_video`, tooltip `'Tự động cuộn'`, tô màu `colorScheme.primary` khi `autoScrollActive == true`) trên hàng nút chính cạnh nút Chương trước / Nghe / Chương sau.
- Đảm bảo chiều cao `ReaderBottomBar` **không vượt quá** `ReaderBottomBar.maxContentHeight` (`112`).

#### B. Thanh điều khiển tự động cuộn `AutoScrollBar`
Tạo file mới: `lib/features/reader/auto_scroll_bar.dart`

- Widget hiển thị khi `_autoScrollActive == true`:
  - **Chế độ gọn (`expanded == false`, khi `_showBars == false`)**: thanh pill nổi căn giữa ở đáy màn hình (`SafeArea`), màu nền bán trong suốt dựa trên `ReaderPalette` (`background` có viền nhẹ `muted.withValues(alpha: 0.25)`, elevation nhẹ) đảm bảo đọc rõ trên cả 4 theme (`light`, `dark`, `sepia`, `black`), gồm:
    - Nút `-` (`Icons.remove`, tooltip `'Giảm tốc độ'`, disable khi đạt `minSpeed`)
    - Nhãn tốc độ (vd `1.0x`, `FontFeature.tabularFigures()` để không rung chiều ngang khi đổi số)
    - Nút `+` (`Icons.add`, tooltip `'Tăng tốc độ'`, disable khi đạt `maxSpeed`)
    - Nút Tạm dừng / Tiếp tục (`Icons.pause` / `Icons.play_arrow`)
    - Nút Đóng (`Icons.close`, tooltip `'Tắt tự động cuộn'`)
  - **Chế độ mở rộng (`expanded == true`, khi `_showBars == true`)**: hiện phía trên `ReaderBottomBar` (hoặc thay thế phần mở rộng), bổ sung thêm `Slider` (`min: 10, max: 200, divisions: 19`) để kéo chọn tốc độ nhanh.
- Đặt `AutoScrollBar` trong `Stack` của `ReaderScreen` ở phía trên `content` (tách khỏi `Listener` của nội dung), do đó bấm nút trên `AutoScrollBar` sẽ **không** bị hiểu nhầm là chạm vào vùng nội dung để tạm dừng cuộn.
- Kiểm tra không overflow trên màn hình nhỏ `360×640 dp`.

---

## 3. Xử lý các trường hợp biên (Edge Cases)

| Tình huống | Hành vi mong muốn |
| --- | --- |
| Người dùng chạm/kéo màn hình khi đang cuộn | `onPointerDown` dừng cuộn tức thì để kéo tay tự do; `onPointerUp`/`onPointerCancel` tiếp tục cuộn sau `350ms` (nếu chưa chạm đáy và không đang Pause). |
| Người dùng chạm 1 lần (tap) để hiện/ẩn thanh công cụ | Thanh AppBar/BottomBar ẩn/hiện bình thường; `AutoScrollBar` chuyển giữa dạng pill gọn và dạng có Slider. |
| Cuộn đến cuối chương | Phát hiện `pixels >= maxScrollExtent - 1.0`, tự động dừng cuộn, nhả wakelock (nếu `keepScreenOn == false`), hiện SnackBar *"Đã cuộn hết chương"*. |
| Chuyển sang chế độ Lật trang (`pageMode = true`) khi đang cuộn | `ref.listen(settingsProvider)` lập tức gọi `_stopAutoScroll()`. |
| Đang tự động cuộn và bấm "Nghe" (TTS) | Trong `_togglePlay()` / `_longPressParagraph` (chọn "Đọc từ đây"), gọi `_stopAutoScroll()` trước khi phát TTS. |
| Đang nghe TTS và bấm "Tự động cuộn" | Trong `_startAutoScroll()`, tạm dừng TTS trước khi bắt đầu cuộn. |
| Đổi chương / Nhảy mục lục / Mở tìm kiếm / Mở AI viết tiếp | Dừng auto-scroll gọn gàng, reset `_atBottomOfChapter = false`. |
| App xuống nền hoặc khóa màn hình thủ công | `didChangeAppLifecycleState` tạm dừng auto-scroll và tắt wakelock. |
| Cài đặt `keepScreenOn == false` nhưng đang auto-scroll | Wakelock vẫn bật (`true`); khi bấm Pause hoặc Stop thì tắt wakelock ngay. |
| Giá trị `autoScrollSpeed` lỗi/ngoài biên trong SharedPreferences | `AutoScrollLogic.clampSpeed` kẹp về `[10.0, 200.0]` hoặc `defaultSpeed = 50.0`. |

---

## 4. Danh sách file thay đổi

| File | Hành động | Mục đích |
| --- | --- | --- |
| `lib/domain/reader/auto_scroll_logic.dart` | Tạo mới | Logic thuần tính tốc độ, bước cuộn, format nhãn, wakelock policy. |
| `lib/domain/models/reading_settings.dart` | Sửa | Thêm `autoScrollSpeed` vào `ReadingSettings` và `copyWith`. |
| `lib/features/settings/settings_provider.dart` | Sửa | Đọc/ghi `autoScrollSpeed` trong `SharedPreferences`. |
| `lib/features/reader/auto_scroll_bar.dart` | Tạo mới | Widget thanh điều khiển tự động cuộn (dạng pill gọn & có Slider). |
| `lib/features/reader/reader_controls.dart` | Sửa | Thêm nút bật/tắt tự động cuộn khi ở chế độ cuộn dọc. |
| `lib/features/reader/reader_screen.dart` | Sửa | Tích hợp `ScrollOffsetController`, vòng lặp cuộn, xử lý chạm tay/biên, đồng bộ `WakelockPlus` và gắn `AutoScrollBar`. |
| `test/domain/auto_scroll_logic_test.dart` | Tạo mới | Unit test cho toàn bộ hàm thuần & ca biên của `AutoScrollLogic`. |
| `test/features/auto_scroll_bar_test.dart` | Tạo mới | Widget test cho `AutoScrollBar` (nút `+/-`, Pause/Resume, Stop, biên min/max, không overflow màn `360dp`). |
| `test/features/reader_bottom_bar_test.dart` | Sửa | Bổ sung kiểm tra hiển thị nút tự động cuộn theo `showAutoScroll` và đảm bảo chiều cao `<= maxContentHeight`. |

---

## 5. Kế hoạch kiểm thử & Nghiệm thu

### 5.1. Kiểm thử tự động
- `dart format` các file tạo/sửa.
- `flutter analyze` → **0 error, 0 warning**, không thêm `info` mới.
- `flutter test` → **100% pass**, bao gồm:
  - Unit test `auto_scroll_logic_test.dart`:
    - `clampSpeed`: giá trị hợp lệ, `< min`, `> max`, `NaN`, `Infinity`, `-Infinity`.
    - `increaseSpeed` / `decreaseSpeed`: tăng/giảm từng bước và dừng đúng biên `minSpeed`/`maxSpeed`.
    - `stepOffsetPx`: tính chính xác theo tốc độ & thời lượng, xử lý `durationMs <= 0`.
    - `formatSpeedLabel`: `10 -> 0.2x`, `50 -> 1.0x`, `200 -> 4.0x`.
    - `shouldKeepScreenOn`: đủ 4 tổ hợp `(settingKeepScreenOn, autoScrolling)`.
  - Widget test `auto_scroll_bar_test.dart` & `reader_bottom_bar_test.dart`:
    - Bấm `+`, `-`, Pause/Resume, Close gọi đúng callback.
    - Disable nút `-` tại `minSpeed` và nút `+` tại `maxSpeed`.
    - Không overflow ở chiều rộng `360 dp` cho cả dạng gọn và dạng có Slider.
    - Nút tự động cuộn chỉ hiện trên `ReaderBottomBar` khi `showAutoScroll: true`, và chiều cao bar vẫn `<= maxContentHeight`.

### 5.2. Kiểm thử thủ công trên máy thật (Android)
- Mở truyện ở chế độ **Cuộn dọc**, tắt tùy chọn *"Giữ màn hình sáng"* trong cài đặt giao diện → bật tự động cuộn → xác nhận màn hình **không tự tắt** trong suốt quá trình cuộn (vượt quá thời gian screen timeout của máy).
- Bấm Tạm dừng / Dừng tự động cuộn → xác nhận màn hình tự tắt lại bình thường theo cài đặt máy.
- Tăng/giảm tốc độ bằng nút `-` / `+` và kéo `Slider` → kiểm tra tốc độ đổi mượt, thoát app mở lại vẫn giữ tốc độ cũ.
- Đặt tay kéo ngược/xuôi khi đang cuộn → xác nhận không bị giật, thả tay ra sau ~0.35s tự cuộn tiếp.
- Cuộn đến hết chương → xác nhận tự dừng và hiện thông báo.
- Kiểm tra hiển thị trên cả 4 theme: Sáng, Tối, Sepia, Đen.

---

## 6. Quy trình triển khai, Phát hành (Auto-Update) & Git Workflow

1. **Tạo branch mới** từ `main`: `feature/doctruyen-auto-scroll`.
2. **Triển khai code**: giao `flutter-coder` (Model `flash`) thực hiện theo mục 2 & 4.
3. **Kiểm thử tự động**: giao `flutter-tester` (Model `flash`) viết và chạy bộ test + kiểm chứng `flutter analyze` & `flutter test`.
4. **Phát hành bản Release để app tự động nhận bản cập nhật (`app_updater`)**:
   - Đã kiểm tra sẵn: `doctruyen` đã đăng ký trong `tools/apps_registry.json` và đã có `doctruyen/android/key.properties` để ký APK bằng release keystore cố định.
   - Chạy script phát hành của workspace:
     ```powershell
     .\tools\release_app.cmd -AppId doctruyen -Bump minor -Changelog "- Thêm tính năng tự động cuộn ở chế độ cuộn dọc, cho phép tăng/giảm tốc độ và giữ sáng màn hình khi đang cuộn"
     ```
   - Script sẽ tự động thực hiện trọn gói:
     1. Tăng `version` trong `doctruyen/pubspec.yaml` (`1.0.0+1` → `1.1.0+2`, vì là tính năng mới nên dùng `-Bump minor`).
     2. Chạy `flutter test`.
     3. Build APK release tách ABI (`--split-per-abi`: `arm64-v8a` + `armeabi-v7a`).
     4. Copy bản APK mới nhất sang `E:\ai_project_apk`.
     5. Tính SHA-256, upload lên GitHub Releases (`dungdt95/ai_project_releases`) và cập nhật `manifest.json` để các máy đang cài app tự động nhận thông báo cập nhật qua `AppUpdateService`.
5. **Commit & Tạo Pull Request**:
   - Commit toàn bộ thay đổi (bao gồm cả `pubspec.yaml` đã nâng version đồng bộ với bản release) theo Conventional Commits: `feat(doctruyen): add vertical auto-scroll with speed control and wakelock`.
   - Push branch lên `origin` và tạo Pull Request vào `main`.
   - *(Lưu ý: `doctruyen/android/key.properties` và keystore nằm ngoài commit, tuyệt đối không stage).*
