//! Nghe một câu hỏi tiếng Việt: âm thanh vào, chữ ra, tự biết khi nào người nói đã nói xong.
//!
//! Phần nhận giọng là tinyasr (Apache-2.0). Phần của mình là luật dừng: học sinh hay ngập ngừng giữa câu,
//! nên không dừng ngay khi vừa im tiếng.

mod android;

use tinyasr::{Event, Files, Models, Options, Session, Vad, VadState, Word};

pub const SAMPLE_RATE: usize = 16_000;
const CHUNK: usize = 512; // Silero VAD: 32 ms

/// Mô hình cho là đã hết câu: chờ thêm tới mức im lặng này rồi mới dừng.
const IM_HET_CAU: f32 = 0.9;
/// Mô hình cho là chưa hết câu (hoặc không chắc): kiên nhẫn hơn.
const IM_CHUA_HET: f32 = 2.0; // 1,6 s: cắt sớm 6/100 câu FLEURS; 2,0 s: 1/100
/// Mở micro mà không ai nói gì.
const KHONG_NOI: f32 = 8.0;

pub struct BoNhan {
    models: Models,
    vad: Vad,
}

impl BoNhan {
    pub fn nap(asr: &[u8], vad: &[u8], luong: usize) -> Result<BoNhan, String> {
        let mut models = Models::load(Files { asr, vad })?;
        models.set_threads(luong);
        Ok(BoNhan { models, vad: Vad::from_onnx(vad)? })
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum TrangThai {
    /// Chưa có gì mới.
    DangNghe,
    /// Chữ tạm thời vừa đổi.
    CoChu,
    /// Người nói đã xong (hoặc không nói gì): gọi [`LuotNghe::ket_thuc`].
    Xong,
}

pub struct LuotNghe<'m> {
    phien: Session<'m>,
    vad: &'m Vad,
    vad_st: VadState,
    du: Vec<f32>,
    dang_noi: bool,
    da_noi: bool,
    het_cau: bool,
    im: f32,
    tong: f32,
    chot: String,
    tam: String,
}

impl<'m> LuotNghe<'m> {
    /// `nhe`: bớt tính lại chữ tạm thời, cho điện thoại.
    pub fn moi(b: &'m BoNhan, nhe: bool) -> Result<LuotNghe<'m>, String> {
        Ok(LuotNghe {
            phien: Session::new(&b.models, "vi", Options { low_cpu: nhe, ..Options::default() })?,
            vad: &b.vad,
            vad_st: VadState::new(),
            du: Vec::new(),
            dang_noi: false,
            da_noi: false,
            het_cau: false,
            im: 0.0,
            tong: 0.0,
            chot: String::new(),
            tam: String::new(),
        })
    }

    /// Thêm âm thanh 16 kHz mono trong [-1, 1].
    pub fn them(&mut self, pcm: &[f32]) -> TrangThai {
        let cu = self.chu();
        let ev = self.phien.push(pcm);
        self.nhan(ev);
        self.theo_doi_im_lang(pcm);
        let co_chu = !self.chu().is_empty();
        let cho = if self.het_cau { IM_HET_CAU } else { IM_CHUA_HET };
        if (self.da_noi && co_chu && self.im >= cho) || (!co_chu && self.im >= IM_CHUA_HET && self.tong >= KHONG_NOI) {
            TrangThai::Xong
        } else if self.chu() != cu {
            TrangThai::CoChu
        } else {
            TrangThai::DangNghe
        }
    }

    /// Chốt câu và trả về chữ (rỗng nếu không nghe được gì).
    pub fn ket_thuc(&mut self) -> String {
        let ev = self.phien.finish();
        self.tam.clear();
        self.nhan(ev);
        self.chu()
    }

    /// Chữ nghe được tới lúc này.
    pub fn chu(&self) -> String {
        format!("{} {}", self.chot, self.tam).trim().to_string()
    }

    fn nhan(&mut self, ev: Vec<Event>) {
        for e in ev {
            match e {
                Event::Commit(w) => noi(&mut self.chot, &w),
                Event::Replace(w) => {
                    self.chot.clear();
                    noi(&mut self.chot, &w);
                }
                Event::Partial { open, tail } => {
                    self.tam.clear();
                    noi(&mut self.tam, &open);
                    noi(&mut self.tam, &tail);
                }
                Event::Eou { p, .. } => self.het_cau = p > 0.5,
            }
        }
    }

    fn theo_doi_im_lang(&mut self, pcm: &[f32]) {
        self.du.extend_from_slice(pcm);
        let n = self.du.len() / CHUNK * CHUNK;
        for c in self.du[..n].chunks_exact(CHUNK) {
            let p = self.vad.chunk(&mut self.vad_st, c);
            self.dang_noi = p > 0.5 || (self.dang_noi && p > 0.35);
            let dt = CHUNK as f32 / SAMPLE_RATE as f32;
            self.tong += dt;
            if self.dang_noi {
                self.da_noi = true;
                self.het_cau = false;
                self.im = 0.0;
            } else {
                self.im += dt;
            }
        }
        self.du.drain(..n);
    }
}

fn noi(s: &mut String, words: &[Word]) {
    for w in words {
        let t = w.text.trim();
        if t.is_empty() {
            continue;
        }
        if !s.is_empty() && !w.join {
            s.push(' ');
        }
        s.push_str(t);
    }
}
