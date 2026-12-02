// Sinh các file audio MP3 còn thiếu cho thư mục nguồn của gói .jpack (theo các trường audio_ref).
//   - vocab.json:     word audio_ref            ← reading (kana)
//   - vocab/grammar:  examples[].audio_ref      ← jp đã bỏ ruby {漢字|かな} → 漢字
//   - grammar.json:   dialogue[].audio_ref      ← jp đã bỏ ruby; người nói thứ 1 (theo thứ tự xuất hiện) giọng nữ,
//                                                  người nói thứ 2 giọng nam, thứ 3 lại nữ… (xen kẽ theo `speaker`)
//   - questions.json: listening_mcq audio_ref   ← script_jp (dòng "男：" dùng giọng nam, "女：" hoặc không nhãn dùng giọng nữ)
// Chỉ tạo file CHƯA có (không bao giờ ghi đè). Định dạng MP3 24 kHz / 48 kbps mono.
//
// Cách dùng (trong thư mục này):
//   npm install
//   node gen_audio.mjs <thư_mục_nguồn_gói> [--dry-run]
//   vd: node gen_audio.mjs ../../sample_packs/n5_sample --dry-run
// Nên chạy `jpack_builder validate` trước để chắc ruby/audio_ref hợp lệ.
import fs from "node:fs";
import path from "node:path";
import { MsEdgeTTS, OUTPUT_FORMAT } from "msedge-tts";

// Edge chỉ có ja-JP-NanamiNeural (nữ) và ja-JP-KeitaNeural (nam). Rate âm = đọc chậm hơn, hợp người học.
const VOICES = {
  word: { voice: "ja-JP-NanamiNeural", rate: "-10%", pitch: "+0Hz" },
  sentence: { voice: "ja-JP-NanamiNeural", rate: "-10%", pitch: "+0Hz" },
  female: { voice: "ja-JP-NanamiNeural", rate: "-10%", pitch: "+0Hz" },
  male: { voice: "ja-JP-KeitaNeural", rate: "-10%", pitch: "+0Hz" },
};

const args = process.argv.slice(2);
const dryRun = args.includes("--dry-run");
const srcArg = args.find((a) => !a.startsWith("--"));
if (!srcArg) {
  console.error("Cách dùng: node gen_audio.mjs <thư_mục_nguồn_gói> [--dry-run]");
  process.exit(64);
}
const SRC = path.resolve(srcArg);

const stripRuby = (s) => s.replace(/\{([^{}|]*)\|[^{}|]*\}/g, "$1");
const readJson = (rel, fallback) => {
  const f = path.join(SRC, rel);
  return fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, "utf8").replace(/^﻿/, "")) : fallback;
};

/** Tách script nghe thành các đoạn {voice, text}. */
function parseScript(script) {
  const parts = [];
  for (const raw of script.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line) continue;
    const m = line.match(/^(男|女)[：:]\s*(.*)$/);
    if (m) parts.push({ kind: m[1] === "男" ? "male" : "female", text: m[2] });
    else parts.push({ kind: "female", text: line });
  }
  return parts.filter((p) => p.text);
}

const jobs = [];
const add = (rel, segments) => {
  if (!rel || jobs.some((j) => j.rel === rel)) return;
  const segs = segments.map((s) => ({ ...s, text: stripRuby(s.text).trim() })).filter((s) => s.text);
  if (segs.length === 0) return;
  jobs.push({ rel, segs, out: path.join(SRC, ...rel.split("/")) });
};

for (const v of readJson("data/vocab.json", [])) {
  add(v.audio_ref, [{ kind: "word", text: v.reading || v.word }]);
  for (const e of v.examples ?? []) add(e.audio_ref, [{ kind: "sentence", text: e.jp }]);
}
for (const g of readJson("data/grammar.json", [])) {
  for (const e of g.examples ?? []) add(e.audio_ref, [{ kind: "sentence", text: e.jp }]);
  const speakers = [];
  for (const d of g.dialogue ?? []) {
    if (!speakers.includes(d.speaker)) speakers.push(d.speaker);
    add(d.audio_ref, [{ kind: speakers.indexOf(d.speaker) % 2 === 0 ? "female" : "male", text: d.jp }]);
  }
}
for (const q of readJson("data/questions.json", { questions: [] }).questions ?? [])
  if (q.question_type === "listening_mcq") add(q.audio_ref, parseScript(q.script_jp ?? ""));

const todo = jobs.filter((j) => !fs.existsSync(j.out));
console.log(`Nguồn: ${SRC}`);
console.log(`Tổng audio_ref: ${jobs.length}, đã có: ${jobs.length - todo.length}, cần tạo: ${todo.length}`);

if (dryRun) {
  for (const j of todo) console.log(`  ${j.rel}  ← ${j.segs.map((s) => `[${s.kind}] ${s.text}`).join(" / ")}`);
  console.log("(--dry-run: không tạo file nào)");
  process.exit(0);
}

const escapeXml = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const tts = new MsEdgeTTS();
const current = { voice: null };

async function synth(seg) {
  const v = VOICES[seg.kind];
  if (current.voice !== v.voice) {
    await tts.setMetadata(v.voice, OUTPUT_FORMAT.AUDIO_24KHZ_48KBITRATE_MONO_MP3);
    current.voice = v.voice;
  }
  const { audioStream } = tts.toStream(escapeXml(seg.text), { rate: v.rate, pitch: v.pitch });
  const chunks = [];
  for await (const c of audioStream) chunks.push(c);
  const buf = Buffer.concat(chunks);
  if (buf.length < 1000) throw new Error(`âm thanh quá ngắn (${buf.length} byte) cho "${seg.text}"`);
  return buf;
}

const cache = new Map(); // cùng giọng + chữ → dùng lại
let made = 0, failed = 0;
for (const j of todo) {
  if (/[{}]/.test(j.segs.map((s) => s.text).join(""))) {
    failed++;
    console.error(`  LỖI ${j.rel}: ruby sai cú pháp, hãy chạy jpack_builder validate`);
    continue;
  }
  let ok = false;
  for (let attempt = 1; attempt <= 3 && !ok; attempt++) {
    try {
      const bufs = [];
      for (const s of j.segs) {
        const key = `${s.kind}|${s.text}`;
        let b = cache.get(key);
        if (!b) cache.set(key, (b = await synth(s)));
        bufs.push(b);
      }
      fs.mkdirSync(path.dirname(j.out), { recursive: true });
      // flag "wx": không bao giờ ghi đè file đã tồn tại, kể cả khi chạy song song.
      fs.writeFileSync(j.out, Buffer.concat(bufs), { flag: "wx" });
      made++;
      ok = true;
      if (made % 10 === 0) console.log(`  ... đã tạo ${made}/${todo.length}`);
    } catch (e) {
      if (attempt === 3) {
        failed++;
        console.error(`  LỖI ${j.rel}: ${e.message ?? e}`);
      } else {
        current.voice = null; // dựng lại kết nối ở lần thử sau
        await new Promise((r) => setTimeout(r, 1000 * attempt));
      }
    }
  }
}
tts.close?.();
console.log(`Xong: tạo mới ${made}, đã có ${jobs.length - todo.length}, lỗi ${failed}`);
process.exit(failed ? 1 : 0);
