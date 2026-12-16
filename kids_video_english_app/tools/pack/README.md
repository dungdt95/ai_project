# Công cụ đóng gói chủ đề (.kvpack)

## Cài đặt
- Python 3.10+ (đóng gói chỉ dùng thư viện chuẩn).
- Render video cần thêm các thư viện của `tools/video/render_topic_video.py` (Pillow, moviepy/imageio-ffmpeg...).

## Render video 720p
```powershell
python -u kids_video_english_app/tools/video/render_topic_video.py `
  --topic t02_colors --res 1280x720 --fps 24 `
  --assets-dir kids_english_app/app/assets `
  --veo-dir kids_video_english_app/docs/video_inputs/_shared `
  --out kids_video_english_app/docs/video_outputs/t02_colors_video.mp4
```

## Đóng gói
```powershell
# Có video
python -u kids_video_english_app/tools/pack/build_topic_pack.py `
  --topic t02_colors `
  --video kids_video_english_app/docs/video_outputs/t02_colors_video.mp4

# Không video
python -u kids_video_english_app/tools/pack/build_topic_pack.py --topic t03_numbers --no-video
```
Tham số: `--source-assets` (mặc định `kids_english_app/app/assets`), `--out` (mặc định
`kids_video_english_app/docs/packs/<topic>.kvpack`), `--order` (mặc định lấy từ JSON nguồn).
Lỗi validate -> in lỗi, exit code 1, không tạo file.

## Cấu trúc gói
```
topic.json                    (schema v1, DEFLATED)
icon.png
video.mp4                     (tùy chọn)
images/words/<tên>.png
images/stickers/stk_1..n.png  (1..4)
audio/words/<id>.mp3          (tùy chọn, giữ nguyên đường dẫn nguồn)
```
Ảnh/âm thanh/video dùng ZIP_STORED. Giới hạn khi cài: 200 MB giải nén, 2000 entry.
