//! Horizon in the browser. The Rust game core, built for `wasm32-unknown-unknown`.
#![cfg(target_arch = "wasm32")]
use wasm_bindgen::prelude::*;

#[wasm_bindgen(start)]
pub fn start() {
    console_error_panic_hook::set_once();
    let _ = console_log::init_with_level(log::Level::Info);
    log::info!("Horizon web: core loaded");
}
