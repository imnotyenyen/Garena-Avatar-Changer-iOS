//! JNI entry points used by the thin Android shell.
//!
//! All normal operation errors are returned as JSON. Only argument conversion
//! failures and unexpected panics are surfaced as Java exceptions.

use crate::image_processing;
use crate::{api, CORE_VERSION};
use jni::objects::{JByteArray, JClass, JString};
use jni::sys::{jbyteArray, jlong, jstring};
use jni::JNIEnv;
use std::panic::{catch_unwind, AssertUnwindSafe};

fn throw(env: &mut JNIEnv<'_>, class: &str, message: &str) {
    let _ = env.throw_new(class, message);
}

fn jni_string(env: &mut JNIEnv<'_>, value: &JString<'_>) -> Result<String, &'static str> {
    env.get_string(value)
        .map(Into::into)
        .map_err(|_| "invalid_argument")
}

fn return_string<'local>(
    env: &mut JNIEnv<'local>,
    result: Result<String, &'static str>,
) -> jstring {
    match result {
        Ok(json) => match env.new_string(json) {
            Ok(value) => value.into_raw(),
            Err(_) => {
                throw(env, "java/lang/RuntimeException", "internal_error");
                std::ptr::null_mut()
            }
        },
        Err(code) => {
            throw(env, "java/lang/IllegalArgumentException", code);
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_io_github_yakayna_garenaavatar_Native_prepareImage<'local>(
    mut env: JNIEnv<'local>,
    _class: JClass<'local>,
    input: JByteArray<'local>,
) -> jbyteArray {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Vec<u8>, &'static str> {
        let bytes = env
            .convert_byte_array(&input)
            .map_err(|_| "invalid_argument")?;
        image_processing::prepare_avatar(&bytes)
            .map(|prepared| prepared.bytes)
            .map_err(|error| error.code())
    }));
    match outcome {
        Ok(Ok(bytes)) => match env.byte_array_from_slice(&bytes) {
            Ok(array) => array.into_raw(),
            Err(_) => {
                throw(&mut env, "java/lang/RuntimeException", "internal_error");
                std::ptr::null_mut()
            }
        },
        Ok(Err(code)) => {
            throw(&mut env, "java/lang/IllegalArgumentException", code);
            std::ptr::null_mut()
        }
        Err(_) => {
            throw(&mut env, "java/lang/RuntimeException", "internal_error");
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_io_github_yakayna_garenaavatar_Native_changeAvatar<'local>(
    mut env: JNIEnv<'local>,
    _class: JClass<'local>,
    account: JString<'local>,
    password: JString<'local>,
    image: JByteArray<'local>,
    model: JString<'local>,
) -> jstring {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<String, &'static str> {
        let account = jni_string(&mut env, &account)?;
        let password = jni_string(&mut env, &password)?;
        let image = env
            .convert_byte_array(&image)
            .map_err(|_| "invalid_argument")?;
        let model = jni_string(&mut env, &model)?;
        Ok(api::change_avatar(&account, &password, &image, &model).to_json())
    }));
    match outcome {
        Ok(result) => return_string(&mut env, result),
        Err(_) => {
            throw(&mut env, "java/lang/RuntimeException", "internal_error");
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_io_github_yakayna_garenaavatar_Native_continueCaptcha<'local>(
    mut env: JNIEnv<'local>,
    _class: JClass<'local>,
    handle: jlong,
    answer: JString<'local>,
) -> jstring {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<String, &'static str> {
        if handle <= 0 {
            return Err("invalid_state");
        }
        let answer = jni_string(&mut env, &answer)?;
        Ok(api::continue_captcha(handle as u64, &answer).to_json())
    }));
    match outcome {
        Ok(result) => return_string(&mut env, result),
        Err(_) => {
            throw(&mut env, "java/lang/RuntimeException", "internal_error");
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_io_github_yakayna_garenaavatar_Native_cancel<'local>(
    _env: JNIEnv<'local>,
    _class: JClass<'local>,
    handle: jlong,
) {
    let _ = catch_unwind(AssertUnwindSafe(|| {
        if handle > 0 {
            api::cancel(handle as u64);
        }
    }));
}

#[no_mangle]
pub extern "system" fn Java_io_github_yakayna_garenaavatar_Native_version<'local>(
    mut env: JNIEnv<'local>,
    _class: JClass<'local>,
) -> jstring {
    return_string(&mut env, Ok(CORE_VERSION.to_string()))
}
