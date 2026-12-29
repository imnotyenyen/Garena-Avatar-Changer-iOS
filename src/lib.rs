//! Garena Avatar Changer core.
//!
//! The Android app is a thin UI around this crate. The same API can be used
//! from a desktop CLI or tests:
//!
//! ```no_run
//! let image = std::fs::read("avatar.jpg").unwrap();
//! let result = garena_avatar_core::change_avatar("account", "password", &image, "Android");
//! println!("{}", result.to_json());
//! ```

pub mod api;
pub mod backend;
pub mod client;
pub mod error;
pub mod gxx;
pub mod http;
pub mod image_processing;
mod net;

#[cfg(target_os = "android")]
mod jni_bridge;

pub use api::{cancel, change_avatar, continue_captcha, ChangeResponse};
pub use error::{AvatarError, CoreResult};

pub const CORE_VERSION: &str = env!("CARGO_PKG_VERSION");

pub mod ffi;
