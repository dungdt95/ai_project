#!/usr/bin/env python3
"""Đóng gói một chủ đề của kids_english_app thành gói .kvpack (schema v1, PLAN 9.2/9.5).

Chỉ dùng thư viện chuẩn. Quy tắc validate khớp TopicValidator của app.
"""
import argparse
import json
import os
import re
import sys
import tempfile
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
SAFE_ID = re.compile(r"^[a-z0-9_]{1,40}$")
DRIVE = re.compile(r"^[A-Za-z]:")
MIN_WORDS, MAX_WORDS, MAX_STICKERS = 4, 30, 4
MAX_UNCOMPRESSED = 200 * 1024 * 1024
MAX_ENTRIES = 2000


class PackError(Exception):
    pass


def safe_rel(path):
    if not isinstance(path, str) or not path.strip():
        return False
    if "\0" in path or "\\" in path or path.startswith("/") or DRIVE.match(path):
        return False
    return all(s not in ("", ".", "..") for s in path.split("/"))


def validate_topic(t):
    """Trả danh sách lỗi (cùng quy tắc TopicValidator.validate)."""
    errs = []
    if t.get("schema_version") != 1:
        errs.append("schema_version phải là 1.")
    if not SAFE_ID.match(str(t.get("id", ""))):
        errs.append(f'Mã chủ đề "{t.get("id")}" không hợp lệ (a-z, 0-9, _, tối đa 40 ký tự).')
    if not str(t.get("title_en", "")).strip():
        errs.append("Thiếu title_en.")

    def chk(label, p):
        if not safe_rel(p):
            errs.append(f'Đường dẫn {label} không an toàn: "{p}".')

    chk("icon", t.get("icon"))
    if t.get("video") is not None:
        chk("video", t["video"])
    stickers = t.get("stickers") or []
    if not 1 <= len(stickers) <= MAX_STICKERS:
        errs.append(f"Số sticker phải từ 1 đến {MAX_STICKERS} (hiện có {len(stickers)}).")
    for s in stickers:
        chk("sticker", s)
    words = t.get("words") or []
    if not MIN_WORDS <= len(words) <= MAX_WORDS:
        errs.append(f"Số từ vựng phải từ {MIN_WORDS} đến {MAX_WORDS} (hiện có {len(words)}).")
    seen = set()
    for w in words:
        wid = w.get("id", "")
        if not wid:
            errs.append("Có từ vựng thiếu id.")
        elif wid in seen:
            errs.append(f'Mã từ vựng bị trùng: "{wid}".')
        seen.add(wid)
        if not str(w.get("text", "")).strip():
            errs.append(f'Từ "{wid}" có text trống.')
        chk(f'ảnh của "{wid}"', w.get("image"))
        if w.get("audio") is not None:
            chk(f'audio của "{wid}"', w["audio"])
    return errs


def declared_files(t):
    files = [t["icon"], *t["stickers"]]
    if t.get("video"):
        files.append(t["video"])
    for w in t["words"]:
        files.append(w["image"])
        if w.get("audio"):
            files.append(w["audio"])
    return files


def build(args):
    assets = Path(args.source_assets)
    topic_id = args.topic
    src_json = assets / "content" / "topics" / f"{topic_id}.json"
    if not src_json.is_file():
        raise PackError(f"Không tìm thấy JSON nguồn: {src_json}")
    try:
        src = json.loads(src_json.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise PackError(f"JSON nguồn lỗi: {e}")

    # map: đường dẫn trong gói -> file nguồn
    mapping = {}
    errors = []

    def need(rel_in_pack, src_rel):
        p = assets / src_rel
        if not p.is_file():
            errors.append(f"Thiếu tệp nguồn: {p}")
        mapping[rel_in_pack] = p

    if not isinstance(src.get("words"), list):
        raise PackError("JSON nguồn thiếu danh sách words.")
    words = []
    for w in src["words"]:
        img = str(w.get("image", ""))
        name = img.rsplit("/", 1)[-1]
        nw = {"id": w.get("id", ""), "text": w.get("text", ""), "vi": w.get("vi", ""),
              "image": f"images/words/{name}"}
        if not safe_rel(img):
            errors.append(f'Đường dẫn ảnh nguồn không an toàn: "{img}"')
        else:
            need(nw["image"], img)
        a = w.get("audio")
        if a and safe_rel(a) and (assets / a).is_file():
            nw["audio"] = a
            need(a, a)
        words.append(nw)

    icon_src = src.get("map_icon", "")
    if not safe_rel(icon_src):
        errors.append(f'map_icon không an toàn/thiếu: "{icon_src}"')
    else:
        need("icon.png", icon_src)

    m = re.match(r"^t(\d+)_", topic_id)
    stickers = []
    if m:
        tt = f"t{m.group(1)}"
        for i in range(1, MAX_STICKERS + 1):
            sp = f"images/stickers/stk_{tt}_{i}.png"
            if (assets / sp).is_file():
                n = len(stickers) + 1
                stickers.append(f"images/stickers/stk_{n}.png")
                need(stickers[-1], sp)

    video_src = None
    if not args.no_video and args.video:
        video_src = Path(args.video)
        if not video_src.is_file():
            errors.append(f"Thiếu file video: {video_src}")
        mapping["video.mp4"] = video_src

    order = args.order if args.order is not None else src.get("order", 0)
    topic = {
        "schema_version": 1,
        "id": src.get("id", topic_id),
        "order": order,
        "title_en": src.get("title_en", ""),
        "title_vi": src.get("title_vi", ""),
        "icon": "icon.png",
        "video": "video.mp4" if video_src else None,
        "stickers": stickers,
        "words": words,
    }
    if topic["id"] != topic_id:
        errors.append(f'id trong JSON ("{topic["id"]}") khác --topic ("{topic_id}").')
    errors += validate_topic(topic)
    for f in declared_files(topic):
        if f not in mapping:
            errors.append(f"Thiếu tệp khai báo: {f}")
    if errors:
        raise PackError("\n".join(dict.fromkeys(errors)))

    out = Path(args.out) if args.out else REPO / "kids_video_english_app" / "docs" / "packs" / f"{topic_id}.kvpack"
    out.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(suffix=".tmp", dir=out.parent)
    os.close(fd)
    try:
        with zipfile.ZipFile(tmp, "w") as z:
            z.writestr(zipfile.ZipInfo("topic.json"),
                       json.dumps(topic, ensure_ascii=False, indent=2).encode("utf-8"),
                       compress_type=zipfile.ZIP_DEFLATED)
            for rel, p in sorted(mapping.items()):
                z.write(p, rel, compress_type=zipfile.ZIP_STORED)
        verify(tmp)
        os.replace(tmp, out)
    except BaseException:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise
    print(f"OK: {out}")
    print(f"  Chủ đề: {topic['id']} | từ: {len(words)} | sticker: {len(stickers)} | "
          f"video: {'có' if video_src else 'không'} | "
          f"kích thước: {out.stat().st_size / 1048576:.2f} MB")


def verify(path):
    """Mở lại zip và kiểm tra cùng quy tắc với PackInstaller."""
    try:
        z = zipfile.ZipFile(path)
    except zipfile.BadZipFile as e:
        raise PackError(f"Zip hỏng: {e}")
    with z:
        infos = z.infolist()
        if len(infos) > MAX_ENTRIES:
            raise PackError(f"Quá {MAX_ENTRIES} entry ({len(infos)}).")
        total = sum(i.file_size for i in infos)
        if total > MAX_UNCOMPRESSED:
            raise PackError(f"Dung lượng giải nén {total} vượt 200 MB.")
        names = set()
        for i in infos:
            if not safe_rel(i.filename):
                raise PackError(f"Entry không an toàn (zip-slip): {i.filename}")
            names.add(i.filename)
        if "topic.json" not in names:
            raise PackError("Thiếu topic.json ở gốc gói.")
        t = json.loads(z.read("topic.json").decode("utf-8"))
        errs = validate_topic(t)
        errs += [f"Thiếu tệp trong gói: {f}" for f in declared_files(t) if f not in names]
        if errs:
            raise PackError("Tự kiểm tra gói thất bại:\n" + "\n".join(errs))


def main():
    default_assets = REPO / "kids_english_app" / "app" / "assets"
    ap = argparse.ArgumentParser(description="Đóng gói chủ đề thành .kvpack (schema v1).")
    ap.add_argument("--source-assets", default=str(default_assets))
    ap.add_argument("--topic", required=True)
    ap.add_argument("--video", default=None)
    ap.add_argument("--no-video", action="store_true")
    ap.add_argument("--out", default=None)
    ap.add_argument("--order", type=int, default=None)
    args = ap.parse_args()
    try:
        build(args)
    except PackError as e:
        print(f"LỖI:\n{e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    sys.exit(main())
