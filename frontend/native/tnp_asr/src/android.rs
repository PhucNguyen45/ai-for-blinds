//! Cầu nối JNI cho lớp Kotlin `vn.nckh.tnpvision.TinyAsr`.
//!
//! Con trỏ trả sang Kotlin dạng `long`. Kotlin gọi mọi hàm của một lượt nghe trên cùng một luồng
//! và luôn gọi `xoa` đúng một lần.

use jni::JNIEnv;
use jni::objects::{JByteArray, JClass, JShortArray};
use jni::sys::{jint, jlong, jstring};

use crate::{BoNhan, LuotNghe, TrangThai};

fn nem(env: &mut JNIEnv, e: &str) {
    let _ = env.throw_new("java/lang/IllegalStateException", e);
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_nckh_tnpvision_TinyAsr_nap(mut env: JNIEnv, _: JClass, asr: JByteArray, vad: JByteArray, luong: jint) -> jlong {
    let doc = (env.convert_byte_array(&asr), env.convert_byte_array(&vad));
    let (Ok(asr), Ok(vad)) = doc else {
        nem(&mut env, "không đọc được tệp mô hình");
        return 0;
    };
    match BoNhan::nap(&asr, &vad, luong.max(1) as usize) {
        // Mô hình sống suốt đời ứng dụng nên không có hàm giải phóng.
        Ok(b) => Box::into_raw(Box::new(b)) as jlong,
        Err(e) => {
            nem(&mut env, &e);
            0
        }
    }
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_nckh_tnpvision_TinyAsr_moi(mut env: JNIEnv, _: JClass, bo: jlong) -> jlong {
    // SAFETY: `bo` do `nap` trả về và không bao giờ bị giải phóng.
    let Some(b) = (unsafe { (bo as *const BoNhan).as_ref::<'static>() }) else { return 0 };
    match LuotNghe::moi(b, true) {
        Ok(l) => Box::into_raw(Box::new(l)) as jlong,
        Err(e) => {
            nem(&mut env, &e);
            0
        }
    }
}

/// 0 đang nghe, 1 có chữ mới, 2 đã nói xong.
#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_nckh_tnpvision_TinyAsr_them(mut env: JNIEnv, _: JClass, luot: jlong, pcm: JShortArray, n: jint) -> jint {
    // SAFETY: `luot` do `moi` trả về, chưa `xoa`, chỉ dùng trên một luồng.
    let Some(l) = (unsafe { (luot as *mut LuotNghe<'static>).as_mut() }) else { return 0 };
    let mut b = vec![0i16; n.max(0) as usize];
    if let Err(e) = env.get_short_array_region(&pcm, 0, &mut b) {
        if !env.exception_check().unwrap_or(false) {
            nem(&mut env, &e.to_string());
        }
        return 0;
    }
    let f: Vec<f32> = b.iter().map(|&s| s as f32 / 32768.0).collect();
    match l.them(&f) {
        TrangThai::DangNghe => 0,
        TrangThai::CoChu => 1,
        TrangThai::Xong => 2,
    }
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_nckh_tnpvision_TinyAsr_chu(env: JNIEnv, _: JClass, luot: jlong) -> jstring {
    // SAFETY: như `them`.
    let s = unsafe { (luot as *const LuotNghe<'static>).as_ref() }.map(|l| l.chu()).unwrap_or_default();
    env.new_string(s).map_or(std::ptr::null_mut(), |s| s.into_raw())
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_nckh_tnpvision_TinyAsr_ketThuc(env: JNIEnv, _: JClass, luot: jlong) -> jstring {
    // SAFETY: như `them`.
    let s = unsafe { (luot as *mut LuotNghe<'static>).as_mut() }.map(|l| l.ket_thuc()).unwrap_or_default();
    env.new_string(s).map_or(std::ptr::null_mut(), |s| s.into_raw())
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_nckh_tnpvision_TinyAsr_xoa(_: JNIEnv, _: JClass, luot: jlong) {
    if luot != 0 {
        // SAFETY: `luot` do `moi` trả về và Kotlin chỉ gọi `xoa` một lần.
        drop(unsafe { Box::from_raw(luot as *mut LuotNghe<'static>) });
    }
}
