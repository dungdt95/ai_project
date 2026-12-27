#!/usr/bin/env python3
"""
Automated Preschool Vocabulary Video Renderer (1920x1080 MP4, 30fps)
App: Be Vui Tieng Anh (kids_english_app)

Usage:
    python tools/video/render_topic_video.py --topic t01_hello
    python tools/video/render_topic_video.py --topic t01_hello --res 1280x720 --fps 24

Features:
- Automatically detects and uses Veo intro clips (clip_01*.mp4, clip_02*.mp4, clip_03*.mp4)
  if placed in `docs/video_inputs/<topic>/`. Falls back smoothly to animated PNGs otherwise.
- Renders Intro, Vocabulary Cards (with 2.5s Listen & Repeat pause), Interactive "Where is...?"
  Mini-game (3-2-1 countdown), Synced Karaoke Song, and Sticker Outro.
- Uses exact app images, audio files, and topic JSON data with zero AI video quota cost.
"""

import argparse
import glob
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import imageio_ffmpeg
from PIL import Image, ImageDraw, ImageFont

# ---------------------------------------------------------------------------
# Palette (from docs/ASSET_SPEC.md)
# ---------------------------------------------------------------------------
COL_CREAM = (255, 248, 231)       # #FFF8E7
COL_SKY = (227, 244, 255)         # #E3F4FF
COL_BROWN = (61, 44, 46)          # #3D2C2E
COL_ORANGE = (255, 159, 28)       # #FF9F1C
COL_TURQUOISE = (46, 196, 182)    # #2EC4B6
COL_PINK = (255, 107, 154)        # #FF6B9A
COL_YELLOW = (255, 210, 63)       # #FFD23F
COL_WHITE = (255, 255, 255)
COL_CARD_BORDER = (232, 216, 188)

FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()


# ---------------------------------------------------------------------------
# Helpers: Fonts, Audio Probing, Audio Mixing, Video Normalization
# ---------------------------------------------------------------------------
def load_font(size: int, prefer_rounded: bool = True) -> ImageFont.FreeTypeFont:
    candidates = (
        [
            r"C:\Windows\Fonts\comicbd.ttf",
            r"C:\Windows\Fonts\segoeuib.ttf",
            r"C:\Windows\Fonts\arialbd.ttf",
        ]
        if prefer_rounded
        else [
            r"C:\Windows\Fonts\segoeuib.ttf",
            r"C:\Windows\Fonts\arialbd.ttf",
            r"C:\Windows\Fonts\comicbd.ttf",
        ]
    )
    for path in candidates:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def probe_duration(media_path: Path) -> float:
    """Get exact media duration in seconds via ffmpeg stderr parsing."""
    if not media_path.exists():
        return 0.0
    cmd = [FFMPEG, "-i", str(media_path)]
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    m = re.search(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", proc.stderr)
    if not m:
        return 0.0
    h, mi, s = int(m.group(1)), int(m.group(2)), float(m.group(3))
    return h * 3600 + mi * 60 + s


def build_audio_track(events: list[tuple[float, Path, float]], total_duration: float, out_wav: Path):
    """
    Mix multiple audio clips at exact timestamps (in seconds) onto a silent track.
    events: list of (start_sec, audio_path, volume)
    """
    valid = [(t, p, v) for (t, p, v) in events if p and p.exists()]
    if not valid:
        cmd = [
            FFMPEG, "-y", "-f", "lavfi",
            "-i", f"anullsrc=r=44100:cl=stereo:d={total_duration:.3f}",
            "-c:a", "pcm_s16le", str(out_wav),
        ]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return

    cmd = [FFMPEG, "-y", "-f", "lavfi", "-i", f"anullsrc=r=44100:cl=stereo:d={total_duration:.3f}"]
    filter_parts = []
    mix_labels = ["[0:a]"]

    for idx, (start_sec, path, vol) in enumerate(valid, start=1):
        cmd.extend(["-i", str(path)])
        delay_ms = max(0, int(round(start_sec * 1000)))
        label = f"[a{idx}]"
        filter_parts.append(
            f"[{idx}:a]aformat=sample_rates=44100:channel_layouts=stereo,"
            f"volume={vol:.2f},adelay={delay_ms}|{delay_ms}{label}"
        )
        mix_labels.append(label)

    filter_parts.append(
        f"{''.join(mix_labels)}amix=inputs={len(mix_labels)}:duration=first:dropout_transition=0:normalize=0,"
        f"alimiter=limit=0.95[aout]"
    )

    cmd.extend([
        "-filter_complex", ";".join(filter_parts),
        "-map", "[aout]",
        "-t", f"{total_duration:.3f}",
        "-ar", "44100", "-ac", "2",
        "-c:a", "pcm_s16le",
        str(out_wav),
    ])
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def normalize_external_clip(src_mp4: Path, out_mp4: Path, width: int, height: int, fps: int,
                            override_audio_wav: Path | None = None):
    """Normalize a user-provided Veo MP4 clip to match our exact resolution, fps, and codec."""
    vf = (
        f"scale={width}:{height}:force_original_aspect_ratio=increase,"
        f"crop={width}:{height},fps={fps},format=yuv420p"
    )
    if override_audio_wav and override_audio_wav.exists():
        cmd = [
            FFMPEG, "-y",
            "-i", str(src_mp4),
            "-i", str(override_audio_wav),
            "-vf", vf,
            "-map", "0:v:0", "-map", "1:a:0",
            "-shortest",
            "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "192k", "-ar", "44100", "-ac", "2",
            str(out_mp4),
        ]
    else:
        # Keep original audio if present, otherwise add silence
        probe = subprocess.run([FFMPEG, "-i", str(src_mp4)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        has_audio = "Audio:" in probe.stderr
        if has_audio:
            cmd = [
                FFMPEG, "-y", "-i", str(src_mp4),
                "-vf", vf,
                "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "192k", "-ar", "44100", "-ac", "2",
                str(out_mp4),
            ]
        else:
            dur = max(1.0, probe_duration(src_mp4))
            cmd = [
                FFMPEG, "-y", "-i", str(src_mp4),
                "-f", "lavfi", "-i", f"anullsrc=r=44100:cl=stereo:d={dur:.3f}",
                "-vf", vf, "-shortest",
                "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "192k", "-ar", "44100", "-ac", "2",
                str(out_mp4),
            ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def render_frames_to_mp4(frame_generator, num_frames: int, wav_path: Path, out_mp4: Path,
                         width: int, height: int, fps: int):
    """Pipe raw RGB frames from Pillow directly into ffmpeg and mux with WAV audio."""
    err_log = out_mp4.with_suffix(".ffmpeg.log")
    cmd = [
        FFMPEG, "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo",
        "-pix_fmt", "rgb24",
        "-s", f"{width}x{height}",
        "-r", str(fps),
        "-i", "-",
        "-i", str(wav_path),
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "192k", "-ar", "44100", "-ac", "2",
        "-shortest",
        str(out_mp4),
    ]
    with open(err_log, "wb") as ferr:
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=ferr)
        assert proc.stdin is not None
        try:
            for i in range(num_frames):
                frame_rgb = frame_generator(i)
                proc.stdin.write(frame_rgb.tobytes())
        finally:
            proc.stdin.close()
        ret = proc.wait()
    if ret != 0:
        stderr_out = err_log.read_text(encoding="utf-8", errors="ignore")
        raise RuntimeError(f"ffmpeg failed on {out_mp4.name}:\n{stderr_out[-1200:]}")
    err_log.unlink(missing_ok=True)


# ---------------------------------------------------------------------------
# Drawing Primitives (Pillow)
# ---------------------------------------------------------------------------
def ease_out_back(t: float) -> float:
    t = max(0.0, min(1.0, t))
    c1 = 1.70158
    c3 = c1 + 1.0
    return 1.0 + c3 * ((t - 1.0) ** 3) + c1 * ((t - 1.0) ** 2)


def ease_out_cubic(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 1.0 - (1.0 - t) ** 3


def load_rgba(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def load_bg(path: Path | None, width: int, height: int, fallback_color=COL_CREAM) -> Image.Image:
    if path and path.exists():
        img = Image.open(path).convert("RGB")
        # Cover crop
        scale = max(width / img.width, height / img.height)
        nw, nh = int(round(img.width * scale)), int(round(img.height * scale))
        img = img.resize((nw, nh), Image.Resampling.LANCZOS)
        left = (nw - width) // 2
        top = (nh - height) // 2
        return img.crop((left, top, left + width, top + height))
    return Image.new("RGB", (width, height), fallback_color)


def make_cream_bg(width: int, height: int) -> Image.Image:
    base = Image.new("RGBA", (width, height), COL_CREAM + (255,))
    draw = ImageDraw.Draw(base, "RGBA")
    # Soft pastel radial circles
    cx, cy = width // 2, height // 2
    for radius, alpha in [(int(height * 0.65), 40), (int(height * 0.48), 55), (int(height * 0.34), 70)]:
        draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=(255, 255, 255, alpha))
    return base.convert("RGB")


def paste_centered(canvas: Image.Image, sprite: Image.Image, cx: int, cy: int, size: int):
    if size <= 2:
        return
    if sprite.width == size and sprite.height == size:
        resized = sprite
    else:
        resized = sprite.resize((size, size), Image.Resampling.BILINEAR)
    canvas.paste(resized, (cx - size // 2, cy - size // 2), resized)


def draw_pill_text(canvas: Image.Image, text: str, cx: int, cy: int, font: ImageFont.FreeTypeFont,
                   fill_bg, text_color=COL_WHITE, border_color=COL_BROWN, border_w: int = 5,
                   pad_x: int = 44, pad_y: int = 18):
    draw = ImageDraw.Draw(canvas, "RGBA")
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    x0 = cx - tw // 2 - pad_x
    y0 = cy - th // 2 - pad_y
    x1 = cx + tw // 2 + pad_x
    y1 = cy + th // 2 + pad_y
    radius = (y1 - y0) // 2
    # Subtle drop shadow
    draw.rounded_rectangle((x0, y0 + 6, x1, y1 + 6), radius=radius, fill=(61, 44, 46, 55))
    draw.rounded_rectangle((x0, y0, x1, y1), radius=radius, fill=fill_bg, outline=border_color, width=border_w)
    draw.text((cx - tw // 2 - bbox[0], cy - th // 2 - bbox[1]), text, font=font, fill=text_color)


def draw_outlined_text(canvas: Image.Image, text: str, cx: int, cy: int, font: ImageFont.FreeTypeFont,
                       fill_color=COL_ORANGE, stroke_color=COL_BROWN, stroke_w: int = 7):
    draw = ImageDraw.Draw(canvas, "RGBA")
    bbox = draw.textbbox((0, 0), text, font=font, stroke_width=stroke_w)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    x = cx - tw // 2 - bbox[0]
    y = cy - th // 2 - bbox[1]
    draw.text((x, y + 6), text, font=font, fill=(61, 44, 46, 70), stroke_width=stroke_w, stroke_fill=(61, 44, 46, 70))
    draw.text((x, y), text, font=font, fill=fill_color, stroke_width=stroke_w, stroke_fill=stroke_color)


def apply_fade(img_rgb: Image.Image, alpha: float, fade_color=COL_CREAM) -> Image.Image:
    if alpha >= 0.999:
        return img_rgb
    bg = Image.new("RGB", img_rgb.size, fade_color)
    return Image.blend(bg, img_rgb, max(0.0, min(1.0, alpha)))


# ---------------------------------------------------------------------------
# Main Video Pipeline
# ---------------------------------------------------------------------------
def find_veo_clip(veo_dir: Path, prefix: str) -> Path | None:
    if not veo_dir.exists():
        return None
    matches = sorted(veo_dir.glob(f"{prefix}*.mp4"))
    return matches[0] if matches else None


def render_topic(topic_id: str, assets_dir: Path, out_path: Path, veo_dir: Path,
                 width: int, height: int, fps: int):
    topic_json_path = assets_dir / "content" / "topics" / f"{topic_id}.json"
    if not topic_json_path.exists():
        raise FileNotFoundError(f"Topic JSON not found: {topic_json_path}")

    topic = json.loads(topic_json_path.read_text(encoding="utf-8"))
    print(f"[INFO] Rendering topic: {topic['id']} - {topic['title_en']} ({width}x{height} @ {fps}fps)")

    scale_k = height / 1080.0
    s = lambda px: max(1, int(round(px * scale_k)))

    # Fonts
    font_title = load_font(s(76), prefer_rounded=True)
    font_word = load_font(s(96), prefer_rounded=True)
    font_sentence = load_font(s(46), prefer_rounded=True)
    font_pill = load_font(s(40), prefer_rounded=True)
    font_karaoke = load_font(s(54), prefer_rounded=True)
    font_karaoke_next = load_font(s(36), prefer_rounded=True)

    # Backgrounds
    bg_dir = veo_dir / "_bg"
    bg_ocean = load_bg(bg_dir / "bg_ocean_map.png", width, height, COL_SKY)
    bg_hills = load_bg(bg_dir / "bg_kid_default.png", width, height, COL_SKY)
    bg_rainbow = load_bg(bg_dir / "bg_rainbow_hills.png", width, height, COL_SKY)
    bg_cream = make_cream_bg(width, height)

    # Common sprites
    momo_wave = load_rgba(assets_dir / "images" / "common" / "momo_wave.png")
    momo_cheer = load_rgba(assets_dir / "images" / "common" / "momo_cheer.png")
    momo_idle = load_rgba(assets_dir / "images" / "common" / "momo_idle.png")
    island_img = load_rgba(assets_dir / topic["map_icon"])

    # Common audio
    sfx_pop = assets_dir / "audio" / "sfx" / "tap_pop.mp3"
    aud_p_my_name = assets_dir / "audio" / "sentences" / "p_my_name.mp3"
    aud_p_hello_name = assets_dir / "audio" / "sentences" / "p_hello_name.mp3"
    aud_p_how_are = assets_dir / "audio" / "sentences" / "p_how_are_you.mp3"
    aud_warmup = assets_dir / "audio" / "instructions" / "warmup_start.mp3"
    aud_tap_find = assets_dir / "audio" / "instructions" / "tap_find_intro.mp3"
    aud_where_is = assets_dir / "audio" / "instructions" / "where_is.mp3"
    aud_celebrate = assets_dir / "audio" / "instructions" / "celebrate_sticker.mp3"
    aud_praises = [
        assets_dir / "audio" / "instructions" / f"praise_{i}.mp3" for i in range(1, 5)
    ]

    tmp_dir = Path(tempfile.mkdtemp(prefix=f"render_{topic_id}_"))
    segment_files: list[Path] = []

    try:
        seg_idx = 0

        def next_seg(name: str) -> tuple[Path, Path]:
            nonlocal seg_idx
            seg_idx += 1
            return (
                tmp_dir / f"{seg_idx:02d}_{name}.wav",
                tmp_dir / f"{seg_idx:02d}_{name}.mp4",
            )

        # ===================================================================
        # PART 1: INTRO (Uses Veo MP4 clips if present, else animated PNGs)
        # ===================================================================
        veo_1 = find_veo_clip(veo_dir, "clip_01")
        veo_2 = find_veo_clip(veo_dir, "clip_02")
        veo_3 = find_veo_clip(veo_dir, "clip_03")

        # --- Scene 1: Island Map Intro ---
        print("[1/5] Rendering Intro...")
        wav1, mp4_1 = next_seg("intro_island")
        if veo_1:
            print(f"      -> Using Veo clip: {veo_1.name}")
            normalize_external_clip(veo_1, mp4_1, width, height, fps)
        else:
            dur1 = 5.0
            build_audio_track([(0.4, sfx_pop, 0.8)], dur1, wav1)
            n1 = int(round(dur1 * fps))

            def gen_intro_1(i: int) -> Image.Image:
                t = i / fps
                zoom = 1.0 + 0.08 * ease_out_cubic(t / dur1)
                frame = bg_ocean.copy()
                # Gentle floating island
                bob_y = int(math.sin(t * 2.2) * s(12))
                isl_size = int(s(700) * zoom)
                paste_centered(frame, island_img, width // 2, int(height * 0.50) + bob_y, isl_size)
                # Title banner
                title_alpha = ease_out_cubic(min(1.0, t / 0.7))
                if title_alpha > 0.05:
                    draw_pill_text(
                        frame,
                        f"Topic {topic['order']}: {topic['title_en']}",
                        width // 2, s(120), font_title,
                        fill_bg=COL_ORANGE + (255,), text_color=COL_WHITE,
                        border_color=COL_BROWN, border_w=s(6), pad_x=s(54), pad_y=s(20)
                    )
                rgb = frame.convert("RGB")
                if t < 0.5:
                    rgb = apply_fade(rgb, t / 0.5)
                return rgb

            render_frames_to_mp4(gen_intro_1, n1, wav1, mp4_1, width, height, fps)
        segment_files.append(mp4_1)

        # --- Scene 2: Momo Greeting & Listening ---
        wav2, mp4_2 = next_seg("intro_momo_wave")
        if veo_2:
            print(f"      -> Using Veo clip: {veo_2.name}")
            normalize_external_clip(veo_2, mp4_2, width, height, fps)
        else:
            d_my = probe_duration(aud_p_my_name) or 2.0
            d_he = probe_duration(aud_p_hello_name) or 2.2
            t_he = 0.4 + d_my + 0.35
            t_pause = t_he + d_he + 0.2
            dur2 = t_pause + 2.4
            build_audio_track(
                [(0.4, aud_p_my_name, 1.0), (t_he, aud_p_hello_name, 1.0)],
                dur2, wav2
            )
            n2 = int(round(dur2 * fps))

            def gen_intro_2(i: int) -> Image.Image:
                t = i / fps
                frame = bg_hills.copy()
                bob = int(math.sin(t * 3.0) * s(10))
                paste_centered(frame, momo_wave, width // 2, int(height * 0.57) + bob, s(620))
                if t >= t_pause:
                    dots = "." * (1 + int((t - t_pause) * 2.5) % 3)
                    draw_pill_text(
                        frame, f"Your turn! Say your name{dots}",
                        width // 2, s(125), font_pill,
                        fill_bg=COL_TURQUOISE + (255,), text_color=COL_WHITE,
                        border_w=s(5), pad_x=s(44), pad_y=s(16)
                    )
                else:
                    msg = "Hello! My name is Momo!" if t < t_he else "What's your name?"
                    draw_pill_text(
                        frame, msg, width // 2, s(125), font_sentence,
                        fill_bg=COL_WHITE + (245,), text_color=COL_BROWN,
                        border_w=s(5), pad_x=s(44), pad_y=s(16)
                    )
                return frame.convert("RGB")

            render_frames_to_mp4(gen_intro_2, n2, wav2, mp4_2, width, height, fps)
        segment_files.append(mp4_2)

        # --- Scene 3: Momo Cheer / Let's Start ---
        wav3, mp4_3 = next_seg("intro_momo_cheer")
        if veo_3:
            print(f"      -> Using Veo clip: {veo_3.name}")
            normalize_external_clip(veo_3, mp4_3, width, height, fps)
        else:
            d_how = probe_duration(aud_p_how_are) or 2.2
            d_warm = probe_duration(aud_warmup) or 2.4
            t_warm = 0.3 + d_how + 0.35
            dur3 = t_warm + d_warm + 0.6
            build_audio_track(
                [(0.3, aud_p_how_are, 1.0), (t_warm, aud_warmup, 1.0)],
                dur3, wav3
            )
            n3 = int(round(dur3 * fps))

            def gen_intro_3(i: int) -> Image.Image:
                t = i / fps
                frame = bg_hills.copy()
                jump = int(abs(math.sin(t * 4.2)) * s(28))
                paste_centered(frame, momo_cheer, width // 2, int(height * 0.56) - jump, s(630))
                msg = "How are you? I'm happy!" if t < t_warm else "Are you ready? Let's start!"
                draw_pill_text(
                    frame, msg, width // 2, s(125), font_sentence,
                    fill_bg=COL_YELLOW + (255,), text_color=COL_BROWN,
                    border_w=s(5), pad_x=s(44), pad_y=s(16)
                )
                return frame.convert("RGB")

            render_frames_to_mp4(gen_intro_3, n3, wav3, mp4_3, width, height, fps)
        segment_files.append(mp4_3)

        # ===================================================================
        # PART 2 & 3: VOCABULARY CARDS (with 2.5s Repeat Pause)
        # ===================================================================
        print("[2/5] Rendering Vocabulary Cards...")
        words = topic["words"]
        if topic_id == "t01_hello":
            # Pedagogical grouping matching VIDEO_SCRIPT_T01_HELLO.md
            order_ids = [
                "t01_hello", "t01_boy", "t01_girl", "t01_friend",
                "t01_mommy", "t01_daddy", "t01_baby", "t01_goodbye",
            ]
            by_id = {w["id"]: w for w in words}
            words = [by_id[wid] for wid in order_ids if wid in by_id]

        for idx_w, w in enumerate(words):
            w_img = load_rgba(assets_dir / w["image"])
            w_aud = assets_dir / w["audio"]
            s_aud = assets_dir / w["sentence_audio"]
            d_w = probe_duration(w_aud) or 1.2
            d_s = probe_duration(s_aud) or 2.2

            t_word = 0.45
            t_pause_start = t_word + d_w + 0.25
            t_pause_end = t_pause_start + 2.4
            t_sent = t_pause_end + 0.15
            dur_w = t_sent + d_s + 0.85

            events = [
                (0.1, sfx_pop, 0.7),
                (t_word, w_aud, 1.0),
                (t_sent, s_aud, 1.0),
            ]
            # Milestone praise after word 4 and last word
            show_praise = False
            if idx_w == 3 or idx_w == len(words) - 1:
                p_aud = aud_praises[0 if idx_w == 3 else 1]
                d_p = probe_duration(p_aud) or 1.6
                events.append((dur_w - 0.3, p_aud, 1.0))
                dur_w += d_p + 0.3
                show_praise = True

            wav_w, mp4_w = next_seg(f"word_{w['id']}")
            build_audio_track(events, dur_w, wav_w)
            n_w = int(round(dur_w * fps))

            word_upper = w["text"].upper()
            sentence_txt = w["sentence"]
            card_color = COL_ORANGE if idx_w % 2 == 0 else COL_TURQUOISE

            def make_word_gen(img_sprite, w_txt, s_txt, t_ps, t_pe, t_sn, total_d, col_accent, praise_flag):
                def gen_word(i: int) -> Image.Image:
                    t = i / fps
                    frame = bg_cream.copy()
                    draw = ImageDraw.Draw(frame, "RGBA")

                    # Rounded center card
                    cw, ch = s(860), s(650)
                    cx, cy = width // 2, int(height * 0.43)
                    x0, y0, x1, y1 = cx - cw // 2, cy - ch // 2, cx + cw // 2, cy + ch // 2
                    draw.rounded_rectangle((x0, y0 + s(10), x1, y1 + s(10)), radius=s(54), fill=(61, 44, 46, 30))
                    draw.rounded_rectangle((x0, y0, x1, y1), radius=s(54), fill=COL_WHITE + (255,),
                                           outline=COL_CARD_BORDER + (255,), width=s(8))

                    # Pop-in & gentle breathing animation
                    if t < 0.45:
                        sc = ease_out_back(t / 0.45)
                    else:
                        sc = 1.0 + 0.025 * math.sin((t - 0.45) * 3.0)
                    sp_size = int(s(540) * sc)
                    paste_centered(frame, img_sprite, cx, cy, sp_size)

                    # Big word title
                    draw_outlined_text(frame, w_txt, width // 2, int(height * 0.80), font_word,
                                       fill_color=col_accent, stroke_color=COL_BROWN, stroke_w=s(7))

                    # Interactive bottom prompt / sentence
                    if t_ps <= t < t_pe:
                        dots = "." * (1 + int((t - t_ps) * 2.5) % 3)
                        draw_pill_text(frame, f"Your turn! Say: {w_txt}{dots}",
                                       width // 2, int(height * 0.92), font_pill,
                                       fill_bg=COL_TURQUOISE + (255,), text_color=COL_WHITE,
                                       border_w=s(4), pad_x=s(40), pad_y=s(14))
                    elif t >= t_sn:
                        draw_pill_text(frame, s_txt,
                                       width // 2, int(height * 0.92), font_sentence,
                                       fill_bg=COL_YELLOW + (255,), text_color=COL_BROWN,
                                       border_w=s(4), pad_x=s(44), pad_y=s(14))

                    # Small Momo helper in bottom-left
                    momo_sp = momo_cheer if (praise_flag and t >= total_d - 1.8) else momo_idle
                    momo_bob = int(math.sin(t * 3.5) * s(8))
                    paste_centered(frame, momo_sp, s(210), height - s(190) + momo_bob, s(280))

                    return frame.convert("RGB")
                return gen_word

            render_frames_to_mp4(
                make_word_gen(w_img, word_upper, sentence_txt, t_pause_start, t_pause_end,
                              t_sent, dur_w, card_color, show_praise),
                n_w, wav_w, mp4_w, width, height, fps
            )
            segment_files.append(mp4_w)

        # ===================================================================
        # PART 4: MINI-GAME "WHERE IS...?" (3 interactive rounds)
        # ===================================================================
        print("[3/5] Rendering Interactive Mini-Game...")
        wav_g0, mp4_g0 = next_seg("game_intro")
        d_gi = probe_duration(aud_tap_find) or 2.6
        dur_gi = d_gi + 1.0
        build_audio_track([(0.3, aud_tap_find, 1.0)], dur_gi, wav_g0)
        n_gi = int(round(dur_gi * fps))

        def gen_game_intro(i: int) -> Image.Image:
            t = i / fps
            frame = bg_hills.copy()
            bob = int(math.sin(t * 4.0) * s(14))
            paste_centered(frame, momo_cheer, width // 2, int(height * 0.58) + bob, s(560))
            draw_pill_text(frame, "Play Time! Where is...?", width // 2, s(150), font_title,
                           fill_bg=COL_PINK + (255,), text_color=COL_WHITE,
                           border_w=s(6), pad_x=s(54), pad_y=s(20))
            return frame.convert("RGB")

        render_frames_to_mp4(gen_game_intro, n_gi, wav_g0, mp4_g0, width, height, fps)
        segment_files.append(mp4_g0)

        # Build 3 rounds (custom for t01_hello, auto-fallback for other topics)
        word_map = {w["id"]: w for w in topic["words"]}
        if topic_id == "t01_hello":
            rounds = [
                (["t01_mommy", "t01_daddy"], "t01_mommy", aud_praises[3]),
                (["t01_boy", "t01_girl"], "t01_girl", aud_praises[2]),
                (["t01_baby", "t01_friend", "t01_daddy"], "t01_baby", aud_praises[0]),
            ]
        else:
            ws = topic["words"]
            rounds = [
                ([ws[0]["id"], ws[1]["id"]], ws[0]["id"], aud_praises[3]),
                ([ws[2]["id"], ws[3]["id"]], ws[3]["id"], aud_praises[2]),
                ([ws[4]["id"], ws[5]["id"], ws[1]["id"]], ws[4]["id"], aud_praises[0]),
            ]

        for r_idx, (choice_ids, target_id, praise_aud) in enumerate(rounds, start=1):
            choices = [word_map[cid] for cid in choice_ids]
            sprites = [load_rgba(assets_dir / c["image"]) for c in choices]
            target_word = word_map[target_id]
            target_idx = choice_ids.index(target_id)

            t_aud = assets_dir / target_word["audio"]
            d_where = probe_duration(aud_where_is) or 1.1
            d_targ = probe_duration(t_aud) or 1.1
            d_pr = probe_duration(praise_aud) or 1.7

            t_target_say = 0.35 + d_where + 0.1
            t_count_start = t_target_say + d_targ + 0.2
            t_reveal = t_count_start + 3.0
            dur_r = t_reveal + d_pr + 1.0

            wav_r, mp4_r = next_seg(f"game_r{r_idx}")
            build_audio_track(
                [
                    (0.35, aud_where_is, 1.0),
                    (t_target_say, t_aud, 1.0),
                    (t_reveal, sfx_pop, 0.9),
                    (t_reveal + 0.15, praise_aud, 1.0),
                ],
                dur_r, wav_r,
            )
            n_r = int(round(dur_r * fps))

            def make_round_gen(ch_sprites, t_idx, t_name, t_cs, t_rev):
                count_n = len(ch_sprites)
                card_w = s(520) if count_n == 2 else s(460)
                card_h = s(520) if count_n == 2 else s(460)
                gap = s(120) if count_n == 2 else s(70)
                total_w = count_n * card_w + (count_n - 1) * gap
                start_x = (width - total_w) // 2 + card_w // 2
                cy = int(height * 0.54)

                def gen_round(i: int) -> Image.Image:
                    t = i / fps
                    frame = bg_cream.copy()
                    draw = ImageDraw.Draw(frame, "RGBA")

                    # Top Question Banner
                    if t < t_rev:
                        draw_pill_text(frame, f"Where is {t_name}?", width // 2, s(125), font_title,
                                       fill_bg=COL_ORANGE + (255,), text_color=COL_WHITE,
                                       border_w=s(5), pad_x=s(54), pad_y=s(18))
                    else:
                        draw_pill_text(frame, f"Here is {t_name}! Great job!", width // 2, s(125), font_title,
                                       fill_bg=COL_TURQUOISE + (255,), text_color=COL_WHITE,
                                       border_w=s(5), pad_x=s(54), pad_y=s(18))

                    # Draw choice cards
                    for idx_c, sp in enumerate(ch_sprites):
                        cx = start_x + idx_c * (card_w + gap)
                        is_winner = (idx_c == t_idx and t >= t_rev)
                        sc = 1.08 + 0.03 * math.sin((t - t_rev) * 7.0) if is_winner else 1.0
                        cw_i, ch_i = int(card_w * sc), int(card_h * sc)
                        x0, y0 = cx - cw_i // 2, cy - ch_i // 2
                        x1, y1 = cx + cw_i // 2, cy + ch_i // 2

                        border_col = COL_YELLOW + (255,) if is_winner else COL_CARD_BORDER + (255,)
                        border_w = s(16) if is_winner else s(8)
                        draw.rounded_rectangle((x0, y0 + s(10), x1, y1 + s(10)), radius=s(44), fill=(61, 44, 46, 35))
                        draw.rounded_rectangle((x0, y0, x1, y1), radius=s(44), fill=COL_WHITE + (255,),
                                               outline=border_col, width=border_w)
                        paste_centered(frame, sp, cx, cy, int(cw_i * 0.80))

                    # 3-2-1 Countdown dots during wait
                    if t_cs <= t < t_rev:
                        rem = 3 - int(t - t_cs)
                        dot_y = int(height * 0.90)
                        for d_i in range(3):
                            dx = width // 2 + (d_i - 1) * s(80)
                            active = d_i < rem
                            r = s(24) if active else s(18)
                            col = COL_PINK + (255,) if active else (215, 205, 190, 255)
                            draw.ellipse((dx - r, dot_y - r, dx + r, dot_y + r),
                                         fill=col, outline=COL_BROWN + (255,), width=s(4))
                    return frame.convert("RGB")
                return gen_round

            render_frames_to_mp4(
                make_round_gen(sprites, target_idx, target_word["text"], t_count_start, t_reveal),
                n_r, wav_r, mp4_r, width, height, fps
            )
            segment_files.append(mp4_r)

        # ===================================================================
        # PART 5: SONG & KARAOKE
        # ===================================================================
        print("[4/5] Rendering Song & Karaoke...")
        song = topic["song"]
        song_aud = assets_dir / song["audio"]
        song_dur = probe_duration(song_aud) or 32.0
        lyrics = song.get("lyrics", [])

        wav_s, mp4_s = next_seg("song_karaoke")
        build_audio_track([(0.0, song_aud, 1.0)], song_dur + 0.6, wav_s)
        n_s = int(round((song_dur + 0.6) * fps))

        # Cast for the song stage
        song_cast = []
        if topic_id == "t01_hello":
            for wid, cx_frac, sz in [
                ("t01_mommy", 0.16, 380),
                ("t01_daddy", 0.31, 400),
                ("t01_boy",   0.70, 350),
                ("t01_girl",  0.85, 350),
                ("t01_baby",  0.58, 270),
            ]:
                if wid in word_map:
                    song_cast.append((load_rgba(assets_dir / word_map[wid]["image"]), int(width * cx_frac), s(sz)))

        def gen_song(i: int) -> Image.Image:
            t = i / fps
            frame = bg_rainbow.copy()
            beat = abs(math.sin(t * math.pi * 1.66))  # ~100 BPM bounce

            # Top song title pill
            draw_pill_text(frame, f"Sing Along: {song['title']}", width // 2, s(82), font_pill,
                           fill_bg=COL_PINK + (255,), text_color=COL_WHITE,
                           border_w=s(4), pad_x=s(42), pad_y=s(12))

            # Draw cast swaying gently
            for idx_c, (sp, cx, sz) in enumerate(song_cast):
                phase = idx_c * 0.9
                bob = int(math.sin(t * 4.0 + phase) * s(12))
                paste_centered(frame, sp, cx, int(height * 0.60) + bob, sz)

            # Momo center dancing
            momo_sp = momo_cheer if int(t * 1.5) % 2 == 0 else momo_wave
            momo_jump = int(beat * s(26))
            paste_centered(frame, momo_sp, int(width * 0.46), int(height * 0.58) - momo_jump, s(450))

            # Karaoke bar at bottom
            active_idx = -1
            for li, item in enumerate(lyrics):
                if t >= float(item["t"]):
                    active_idx = li

            draw = ImageDraw.Draw(frame, "RGBA")
            bar_y0, bar_y1 = int(height * 0.79), int(height * 0.96)
            draw.rounded_rectangle(
                (s(140), bar_y0, width - s(140), bar_y1),
                radius=s(36), fill=(61, 44, 46, 215), outline=COL_YELLOW + (255,), width=s(5)
            )
            if active_idx >= 0:
                cur_line = lyrics[active_idx]["text"]
                draw_outlined_text(frame, cur_line, width // 2, bar_y0 + s(62), font_karaoke,
                                   fill_color=COL_YELLOW, stroke_color=COL_BROWN, stroke_w=s(4))
                if active_idx + 1 < len(lyrics):
                    nxt_line = lyrics[active_idx + 1]["text"]
                    bbox = draw.textbbox((0, 0), nxt_line, font=font_karaoke_next)
                    tw = bbox[2] - bbox[0]
                    draw.text((width // 2 - tw // 2, bar_y0 + s(118)), nxt_line,
                              font=font_karaoke_next, fill=(235, 235, 235, 200))
            else:
                draw_outlined_text(frame, "Get ready to sing!", width // 2, (bar_y0 + bar_y1) // 2,
                                   font_karaoke, fill_color=COL_WHITE, stroke_color=COL_BROWN, stroke_w=s(4))

            return frame.convert("RGB")

        render_frames_to_mp4(gen_song, n_s, wav_s, mp4_s, width, height, fps)
        segment_files.append(mp4_s)

        # ===================================================================
        # PART 6: OUTRO (Stickers + Goodbye)
        # ===================================================================
        print("[5/5] Rendering Outro...")
        stk_1_path = assets_dir / "images" / "stickers" / f"stk_{topic_id[:3]}_1.png"
        stk_3_path = assets_dir / "images" / "stickers" / f"stk_{topic_id[:3]}_3.png"
        stk_1 = load_rgba(stk_1_path) if stk_1_path.exists() else None
        stk_3 = load_rgba(stk_3_path) if stk_3_path.exists() else None
        aud_bye = assets_dir / "audio" / "sentences" / "t01_goodbye_s.mp3"

        d_cel = probe_duration(aud_celebrate) or 3.2
        d_bye = probe_duration(aud_bye) or 2.2
        t_bye = 0.35 + d_cel + 0.5
        dur_out = t_bye + d_bye + 1.5

        wav_o, mp4_o = next_seg("outro")
        build_audio_track(
            [(0.35, aud_celebrate, 1.0), (t_bye, aud_bye, 1.0)],
            dur_out, wav_o
        )
        n_o = int(round(dur_out * fps))

        def gen_outro(i: int) -> Image.Image:
            t = i / fps
            frame = bg_hills.copy()
            bob = int(math.sin(t * 3.2) * s(10))
            paste_centered(frame, momo_wave, int(width * 0.36), int(height * 0.58) + bob, s(600))

            # Stickers pop in on right
            if stk_1:
                sc1 = ease_out_back(min(1.0, max(0.0, (t - 0.3) / 0.6)))
                paste_centered(frame, stk_1, int(width * 0.68), int(height * 0.44), int(s(320) * sc1))
            if stk_3:
                sc3 = ease_out_back(min(1.0, max(0.0, (t - 0.9) / 0.6)))
                paste_centered(frame, stk_3, int(width * 0.80), int(height * 0.64), int(s(300) * sc3))

            banner = "Hooray! New Stickers for You!" if t < t_bye else "Goodbye! See you next time!"
            col_b = COL_ORANGE if t < t_bye else COL_TURQUOISE
            draw_pill_text(frame, banner, width // 2, s(125), font_title,
                           fill_bg=col_b + (255,), text_color=COL_WHITE,
                           border_w=s(5), pad_x=s(54), pad_y=s(18))

            rgb = frame.convert("RGB")
            if t > dur_out - 0.9:
                rgb = apply_fade(rgb, (dur_out - t) / 0.9)
            return rgb

        render_frames_to_mp4(gen_outro, n_o, wav_o, mp4_o, width, height, fps)
        segment_files.append(mp4_o)

        # ===================================================================
        # CONCAT ALL SEGMENTS INTO FINAL MP4
        # ===================================================================
        print(f"[FINAL] Concatenating {len(segment_files)} segments -> {out_path}")
        out_path.parent.mkdir(parents=True, exist_ok=True)
        concat_list = tmp_dir / "concat.txt"
        concat_list.write_text(
            "\n".join(f"file '{p.as_posix()}'" for p in segment_files),
            encoding="utf-8",
        )
        cmd = [
            FFMPEG, "-y",
            "-f", "concat", "-safe", "0", "-i", str(concat_list),
            "-c", "copy",
            "-movflags", "+faststart",
            str(out_path),
        ]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        final_dur = probe_duration(out_path)
        size_mb = out_path.stat().st_size / (1024 * 1024)
        print(f"[DONE] Saved {out_path} ({final_dur:.1f}s, {size_mb:.2f} MB)")

    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


def main():
    parser = argparse.ArgumentParser(description="Render vocabulary learning MP4 for Kids English App.")
    parser.add_argument("--topic", default="t01_hello", help="Topic ID (e.g., t01_hello)")
    parser.add_argument("--res", default="1920x1080", help="Resolution WxH (e.g., 1920x1080 or 1280x720)")
    parser.add_argument("--fps", type=int, default=30, help="Frames per second (default: 30)")
    parser.add_argument("--out", default="", help="Output MP4 path (optional)")
    parser.add_argument("--assets-dir", default="",
                        help="Source assets dir (default: <repo_root>/kids_english_app/app/assets)")
    parser.add_argument("--veo-dir", default="", help="Directory containing optional clip_01..03*.mp4 and _bg/")
    args = parser.parse_args()

    w_str, h_str = args.res.lower().split("x")
    width, height = int(w_str), int(h_str)

    project_root = Path(__file__).resolve().parents[1]
    repo_root = Path(__file__).resolve().parents[3]
    assets_dir = Path(args.assets_dir) if args.assets_dir else (repo_root / "kids_english_app" / "app" / "assets")
    veo_dir = Path(args.veo_dir) if args.veo_dir else (project_root.parent / "docs" / "video_inputs" / "_shared")
    out_path = Path(args.out) if args.out else (project_root.parent / "docs" / "video_outputs" / f"{args.topic}_video.mp4")

    render_topic(args.topic, assets_dir, out_path, veo_dir, width, height, args.fps)


if __name__ == "__main__":
    main()
