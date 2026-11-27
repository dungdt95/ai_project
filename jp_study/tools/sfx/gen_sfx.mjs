// Tổng hợp 3 âm hiệu ứng ngắn (WAV PCM 16-bit mono) bằng sóng sin, không dùng âm thanh bên ngoài (DEV_RULES §8.8).
// Chạy: node tools/sfx/gen_sfx.mjs   -> ghi vào app/assets/sfx/{ting,bup,fanfare}.wav
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const RATE = 16000;
const here = dirname(fileURLToPath(import.meta.url));
const outDir = join(here, '..', '..', 'app', 'assets', 'sfx');

/** Một nốt: sin + hoạ âm nhẹ, đường bao tấn công nhanh rồi tắt dần. */
function note(freq, seconds, { gain = 0.5, decay = 6, glideTo = null, harmonics = [[1, 1], [2, 0.3]] } = {}) {
  const n = Math.floor(RATE * seconds);
  const out = new Float32Array(n);
  let phase = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    const f = glideTo == null ? freq : freq + (glideTo - freq) * (i / n);
    phase += (2 * Math.PI * f) / RATE;
    let s = 0;
    for (const [h, a] of harmonics) s += Math.sin(phase * h) * a;
    const attack = Math.min(1, i / (RATE * 0.004));
    const release = Math.min(1, (n - i) / (RATE * 0.01));
    out[i] = s * gain * attack * release * Math.exp(-decay * t);
  }
  return out;
}

function concat(parts) {
  const total = parts.reduce((a, p) => a + p.length, 0);
  const out = new Float32Array(total);
  let o = 0;
  for (const p of parts) {
    out.set(p, o);
    o += p.length;
  }
  return out;
}

function toWav(samples) {
  const dataLen = samples.length * 2;
  const buf = Buffer.alloc(44 + dataLen);
  buf.write('RIFF', 0);
  buf.writeUInt32LE(36 + dataLen, 4);
  buf.write('WAVEfmt ', 8);
  buf.writeUInt32LE(16, 16);
  buf.writeUInt16LE(1, 20); // PCM
  buf.writeUInt16LE(1, 22); // mono
  buf.writeUInt32LE(RATE, 24);
  buf.writeUInt32LE(RATE * 2, 28);
  buf.writeUInt16LE(2, 32);
  buf.writeUInt16LE(16, 34);
  buf.write('data', 36);
  buf.writeUInt32LE(dataLen, 40);
  for (let i = 0; i < samples.length; i++) {
    const v = Math.max(-1, Math.min(1, samples[i]));
    buf.writeInt16LE(Math.round(v * 32767), 44 + i * 2);
  }
  return buf;
}

const sounds = {
  // "ting": hai nốt cao ngắn, sáng.
  ting: concat([note(1319, 0.09, { decay: 5 }), note(1976, 0.3, { decay: 9, gain: 0.45 })]),
  // "bup": nốt trầm trượt xuống, nhẹ nhàng (không gắt khi sai).
  bup: note(220, 0.22, { glideTo: 140, decay: 8, gain: 0.55, harmonics: [[1, 1], [2, 0.15]] }),
  // "fanfare": arpeggio C5-E5-G5-C6, nốt cuối ngân.
  fanfare: concat([
    note(523, 0.11, { decay: 3 }),
    note(659, 0.11, { decay: 3 }),
    note(784, 0.11, { decay: 3 }),
    note(1047, 0.45, { decay: 4, gain: 0.5, harmonics: [[1, 1], [2, 0.25], [3, 0.1]] }),
  ]),
};

mkdirSync(outDir, { recursive: true });
for (const [name, samples] of Object.entries(sounds)) {
  const wav = toWav(samples);
  writeFileSync(join(outDir, `${name}.wav`), wav);
  console.log(`${name}.wav  ${wav.length} bytes  ${(samples.length / RATE).toFixed(2)}s`);
}
