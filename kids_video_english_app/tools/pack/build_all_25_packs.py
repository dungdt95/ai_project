#!/usr/bin/env python3
"""Batch render 720p videos and build all 25 English .kvpack topic packs (t01..t25).

Sources:
- t01_hello .. t05_body: d:/workspace/ai_project/kids_english_app/app/assets/
- t06_family .. t25_party_holidays: d:/workspace/ai_project/kids_english_app/docs/packs/tXX_*.bvpack

Outputs:
- Videos: kids_video_english_app/docs/video_outputs/<topic_id>_video.mp4
- Packs:  kids_video_english_app/docs/packs/<topic_id>.kvpack
"""

import argparse
import concurrent.futures
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
OLD_APP_ASSETS = REPO / "kids_english_app" / "app" / "assets"
OLD_APP_BVPACKS = REPO / "kids_english_app" / "docs" / "packs"

NEW_APP = REPO / "kids_video_english_app"
RENDER_SCRIPT = NEW_APP / "tools" / "video" / "render_topic_video.py"
PACK_SCRIPT = NEW_APP / "tools" / "pack" / "build_topic_pack.py"
SHARED_VEO_DIR = NEW_APP / "docs" / "video_inputs" / "_shared"
VIDEO_OUT_DIR = NEW_APP / "docs" / "video_outputs"
PACK_OUT_DIR = NEW_APP / "docs" / "packs"
BUILTIN_T01_VIDEO = NEW_APP / "app" / "assets" / "videos" / "t01_hello_video.mp4"

BUILTIN_TOPICS = [
    "t01_hello",
    "t02_colors",
    "t03_numbers",
    "t04_animals",
    "t05_body",
]

SHARED_AUDIO_FILES = [
    "audio/sfx/tap_pop.mp3",
    "audio/sentences/p_my_name.mp3",
    "audio/sentences/p_hello_name.mp3",
    "audio/sentences/p_how_are_you.mp3",
    "audio/sentences/t01_goodbye_s.mp3",
    "audio/instructions/warmup_start.mp3",
    "audio/instructions/tap_find_intro.mp3",
    "audio/instructions/where_is.mp3",
    "audio/instructions/celebrate_sticker.mp3",
    "audio/instructions/praise_1.mp3",
    "audio/instructions/praise_2.mp3",
    "audio/instructions/praise_3.mp3",
    "audio/instructions/praise_4.mp3",
]

SHARED_IMAGE_FILES = [
    "images/common/momo_wave.png",
    "images/common/momo_cheer.png",
    "images/common/momo_idle.png",
]


def prepare_bvpack_assets(bvpack_path: Path, topic_id: str, staging_dir: Path):
    """Extract .bvpack and overlay shared Momo/SFX/instruction assets for rendering & packing."""
    with zipfile.ZipFile(bvpack_path, "r") as z:
        z.extractall(staging_dir)

    # render_topic_video.py & build_topic_pack.py expect content/topics/<topic_id>.json
    src_json = staging_dir / "topic.json"
    dst_json = staging_dir / "content" / "topics" / f"{topic_id}.json"
    dst_json.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src_json, dst_json)

    # Copy shared assets needed by render_topic_video.py
    for rel in SHARED_AUDIO_FILES + SHARED_IMAGE_FILES:
        src = OLD_APP_ASSETS / rel
        dst = staging_dir / rel
        if src.is_file() and not dst.exists():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)


def process_one_topic(task: tuple[str, Path | None, str, int, bool]) -> tuple[str, bool, str]:
    topic_id, bvpack_path, res, fps, force = task
    t0 = time.time()
    VIDEO_OUT_DIR.mkdir(parents=True, exist_ok=True)
    PACK_OUT_DIR.mkdir(parents=True, exist_ok=True)

    video_out = VIDEO_OUT_DIR / f"{topic_id}_video.mp4"
    pack_out = PACK_OUT_DIR / f"{topic_id}.kvpack"

    # Special case: reuse already-transcoded 720p t01_hello video if present
    if topic_id == "t01_hello" and not video_out.is_file() and BUILTIN_T01_VIDEO.is_file():
        shutil.copy2(BUILTIN_T01_VIDEO, video_out)

    # Skip if both valid pack (with video) and video exist and not forced
    if not force and pack_out.is_file() and video_out.is_file() and video_out.stat().st_size > 500_000:
        try:
            with zipfile.ZipFile(pack_out, "r") as z:
                if "video.mp4" in z.namelist() and "topic.json" in z.namelist():
                    mb = pack_out.stat().st_size / 1048576
                    return (topic_id, True, f"SKIP (đã có đủ video, {mb:.2f} MB)")
        except zipfile.BadZipFile:
            pass

    tmp_dir = None
    try:
        if bvpack_path is not None:
            tmp_dir = Path(tempfile.mkdtemp(prefix=f"stage_{topic_id}_"))
            prepare_bvpack_assets(bvpack_path, topic_id, tmp_dir)
            assets_dir = tmp_dir
        else:
            assets_dir = OLD_APP_ASSETS

        # Step 1: Render video if missing or forced
        if force or not video_out.is_file() or video_out.stat().st_size < 500_000:
            cmd_v = [
                sys.executable, "-u", str(RENDER_SCRIPT),
                "--topic", topic_id,
                "--res", res,
                "--fps", str(fps),
                "--assets-dir", str(assets_dir),
                "--veo-dir", str(SHARED_VEO_DIR),
                "--out", str(video_out),
            ]
            p1 = subprocess.run(cmd_v, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
            if p1.returncode != 0:
                return (topic_id, False, f"Render lỗi:\n{p1.stdout[-800:]}")

        # Step 2: Build & self-verify .kvpack
        cmd_p = [
            sys.executable, "-u", str(PACK_SCRIPT),
            "--source-assets", str(assets_dir),
            "--topic", topic_id,
            "--video", str(video_out),
            "--out", str(pack_out),
        ]
        p2 = subprocess.run(cmd_p, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
        if p2.returncode != 0:
            return (topic_id, False, f"Pack lỗi:\n{p2.stdout[-800:]}")

        mb = pack_out.stat().st_size / 1048576
        dt = time.time() - t0
        return (topic_id, True, f"OK ({mb:.2f} MB, {dt:.1f}s)")
    except Exception as e:
        return (topic_id, False, f"Exception: {e}")
    finally:
        if tmp_dir and tmp_dir.exists():
            shutil.rmtree(tmp_dir, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description="Build all 25 English .kvpack topic packs with 720p videos.")
    ap.add_argument("--res", default="1280x720", help="Video resolution (default: 1280x720)")
    ap.add_argument("--fps", type=int, default=24, help="Video FPS (default: 24)")
    ap.add_argument("--workers", type=int, default=4, help="Parallel worker processes (default: 4)")
    ap.add_argument("--force", action="store_true", help="Re-render videos and rebuild packs even if present")
    args = ap.parse_args()

    tasks: list[tuple[str, Path | None, str, int, bool]] = []
    for tid in BUILTIN_TOPICS:
        tasks.append((tid, None, args.res, args.fps, args.force))

    for bp in sorted(OLD_APP_BVPACKS.glob("t*.bvpack")):
        tid = bp.stem
        tasks.append((tid, bp, args.res, args.fps, args.force))

    print(f"[BATCH] Building {len(tasks)} topics ({args.res} @ {args.fps}fps, workers={args.workers})...", flush=True)
    t_start = time.time()
    ok_count = 0
    failed = []

    with concurrent.futures.ProcessPoolExecutor(max_workers=args.workers) as ex:
        futures = {ex.submit(process_one_topic, t): t[0] for t in tasks}
        for fut in concurrent.futures.as_completed(futures):
            tid, ok, msg = fut.result()
            status = "PASS" if ok else "FAIL"
            print(f"  [{status}] {tid:22s} -> {msg}", flush=True)
            if ok:
                ok_count += 1
            else:
                failed.append((tid, msg))

    total_time = time.time() - t_start
    print(f"\n[SUMMARY] {ok_count}/{len(tasks)} packs succeeded in {total_time:.1f}s.", flush=True)
    if failed:
        print("[FAILED TOPICS]", flush=True)
        for tid, msg in failed:
            print(f" - {tid}: {msg}", flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    sys.exit(main())
