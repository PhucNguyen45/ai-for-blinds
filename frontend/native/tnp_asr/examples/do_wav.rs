//! Đo trên máy tính: `cargo run --release --example do_wav -- vi.tzf silero_vad.onnx tep.wav ...`
//! In ra: tên tệp, độ dài (s), thời gian tính (s), giây âm thanh đã nghe khi tự dừng, chữ.
//! WAV mono 16 kHz, 16 bit hoặc float 32. Thêm 3 s im lặng (nhiễu rất nhỏ) ở cuối như khi nói thật.

use std::time::Instant;
use tnp_asr::{BoNhan, LuotNghe, TrangThai};

fn wav(p: &str) -> Vec<f32> {
    let b = std::fs::read(p).unwrap();
    let u32_ = |i: usize| u32::from_le_bytes(b[i..i + 4].try_into().unwrap()) as usize;
    let (mut i, mut dang) = (12, 1);
    while i + 8 <= b.len() {
        let (ten, n) = (&b[i..i + 4], u32_(i + 4));
        if ten == b"fmt " {
            dang = b[i + 8] as usize | (b[i + 9] as usize) << 8;
        }
        if ten == b"data" {
            let d = &b[i + 8..(i + 8 + n).min(b.len())];
            return if dang == 3 {
                d.chunks_exact(4).map(|c| f32::from_le_bytes(c.try_into().unwrap())).collect()
            } else {
                d.chunks_exact(2).map(|c| i16::from_le_bytes([c[0], c[1]]) as f32 / 32768.0).collect()
            };
        }
        i += 8 + n + n % 2;
    }
    panic!("{p}: không có khối data")
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let luong = std::env::var("LUONG").ok().and_then(|s| s.parse().ok()).unwrap_or(1);
    let bo = BoNhan::nap(&std::fs::read(&a[0]).unwrap(), &std::fs::read(&a[1]).unwrap(), luong).unwrap();
    let nhe = std::env::var_os("DAY_DU").is_none();
    for p in &a[2..] {
        let mut x = wav(p);
        let dai = x.len() as f32 / 16000.0;
        let mut r = 1u32;
        x.extend((0..48000).map(|_| {
            r = r.wrapping_mul(1664525).wrapping_add(1013904223);
            (r as f32 / u32::MAX as f32 - 0.5) * 1e-3
        }));
        let t = Instant::now();
        let mut l = LuotNghe::moi(&bo, nhe).unwrap();
        let mut nghe = 0;
        for c in x.chunks(1600) {
            nghe += c.len();
            if l.them(c) == TrangThai::Xong {
                break;
            }
        }
        let chu = l.ket_thuc();
        println!("{p}\t{dai:.2}\t{:.2}\t{:.2}\t{chu}", t.elapsed().as_secs_f32(), nghe as f32 / 16000.0);
    }
}
