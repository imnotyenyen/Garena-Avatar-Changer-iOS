//! C entry points used by the iOS app (see ios/Sources/Core.h).
use crate::{api, image_processing};
use std::ffi::{c_char, CStr, CString};
use std::{ptr, slice};

unsafe fn text<'a>(p: *const c_char) -> &'a str {
    if p.is_null() { return ""; }
    CStr::from_ptr(p).to_str().unwrap_or("")
}

fn json(r: api::ChangeResponse) -> *mut c_char {
    CString::new(r.to_json()).map(CString::into_raw).unwrap_or(ptr::null_mut())
}

/// # Safety
/// `data` must hold `len` bytes; `out_len` must be writable.
#[no_mangle]
pub unsafe extern "C" fn gat_prepare(data: *const u8, len: usize, out_len: *mut usize) -> *mut u8 {
    match image_processing::prepare_avatar(slice::from_raw_parts(data, len)) {
        Ok(p) => {
            let b = p.bytes.into_boxed_slice();
            *out_len = b.len();
            Box::into_raw(b) as *mut u8
        }
        Err(_) => ptr::null_mut(),
    }
}

/// # Safety
/// `p`/`len` must come from `gat_prepare`.
#[no_mangle]
pub unsafe extern "C" fn gat_free_bytes(p: *mut u8, len: usize) {
    drop(Box::from_raw(ptr::slice_from_raw_parts_mut(p, len)));
}

/// # Safety
/// Strings must be NUL-terminated; `image` must hold `len` bytes.
#[no_mangle]
pub unsafe extern "C" fn gat_change(account: *const c_char, password: *const c_char, image: *const u8, len: usize) -> *mut c_char {
    json(api::change_avatar(text(account), text(password), slice::from_raw_parts(image, len), "iPhone"))
}

/// # Safety
/// `answer` must be NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn gat_captcha(handle: u64, answer: *const c_char) -> *mut c_char {
    json(api::continue_captcha(handle, text(answer)))
}

#[no_mangle]
pub extern "C" fn gat_cancel(handle: u64) {
    api::cancel(handle);
}

/// # Safety
/// `p` must come from `gat_change` or `gat_captcha`.
#[no_mangle]
pub unsafe extern "C" fn gat_free_string(p: *mut c_char) {
    if !p.is_null() { drop(CString::from_raw(p)); }
}
