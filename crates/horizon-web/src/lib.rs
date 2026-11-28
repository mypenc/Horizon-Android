//! Horizon in the browser. The Rust game core, built for `wasm32-unknown-unknown`.
//!
//! Milestone 1: the shared crates (core, world, assets, items, client-render, client-input)
//! compile for the web, and wgpu opens a WebGPU (or WebGL2) device on a canvas.
#![cfg(target_arch = "wasm32")]
use wasm_bindgen::prelude::*;
use web_sys::HtmlCanvasElement;

#[wasm_bindgen(start)]
pub fn start() {
    console_error_panic_hook::set_once();
    let _ = console_log::init_with_level(log::Level::Info);
    log::info!("Horizon web: core loaded");
}

/// What the page shows about the engine build.
#[wasm_bindgen]
pub fn engine_info() -> String {
    format!(
        "horizon-web {} · wasm32 · wgpu 30",
        env!("CARGO_PKG_VERSION")
    )
}

thread_local! {
    static STEP: std::cell::RefCell<String> = const { std::cell::RefCell::new(String::new()) };
}
fn step(name: &str) {
    log::info!("boot_gpu: {name}");
    STEP.with(|s| *s.borrow_mut() = name.to_owned());
}

/// The last `boot_gpu` step reached: what a stalled boot was waiting on.
#[wasm_bindgen]
pub fn boot_step() -> String {
    STEP.with(|s| s.borrow().clone())
}

/// Opens a GPU device on `canvas` and clears it. `backend` is "webgpu" or "webgl".
/// Returns the backend and adapter name.
#[wasm_bindgen]
pub async fn boot_gpu(canvas: HtmlCanvasElement, backend: String) -> Result<String, JsValue> {
    let err = |what: &str, e: &dyn std::fmt::Display| JsValue::from_str(&format!("{what}: {e}"));
    let (w, h) = (canvas.width().max(1), canvas.height().max(1));
    step("instance");
    let backends = if backend == "webgl" {
        wgpu::Backends::GL
    } else {
        wgpu::Backends::BROWSER_WEBGPU
    };
    let mut desc = wgpu::InstanceDescriptor::new_without_display_handle();
    desc.backends = backends;
    let instance = wgpu::Instance::new(desc);
    step("surface");
    let surface = instance
        .create_surface(wgpu::SurfaceTarget::Canvas(canvas))
        .map_err(|e| err("surface", &e))?;
    step("request_adapter");
    let adapter = instance
        .request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::HighPerformance,
            compatible_surface: Some(&surface),
            force_fallback_adapter: false,
            ..Default::default()
        })
        .await
        .map_err(|e| err("adapter", &e))?;
    step("request_device");
    let (device, queue) = adapter
        .request_device(&wgpu::DeviceDescriptor::default())
        .await
        .map_err(|e| err("device", &e))?;
    step("configure");
    let mut config = surface
        .get_default_config(&adapter, w, h)
        .ok_or_else(|| JsValue::from_str("surface not supported by adapter"))?;
    config.present_mode = wgpu::PresentMode::AutoVsync;
    surface.configure(&device, &config);
    step("frame");
    let frame = match surface.get_current_texture() {
        wgpu::CurrentSurfaceTexture::Success(f) | wgpu::CurrentSurfaceTexture::Suboptimal(f) => f,
        other => return Err(JsValue::from_str(&format!("frame: {other:?}"))),
    };
    let view = frame.texture.create_view(&Default::default());
    let mut encoder = device.create_command_encoder(&Default::default());
    drop(encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
        color_attachments: &[Some(wgpu::RenderPassColorAttachment {
            view: &view,
            depth_slice: None,
            resolve_target: None,
            ops: wgpu::Operations {
                load: wgpu::LoadOp::Clear(wgpu::Color { r: 0.05, g: 0.04, b: 0.12, a: 1.0 }),
                store: wgpu::StoreOp::Store,
            },
        })],
        ..Default::default()
    }));
    queue.submit([encoder.finish()]);
    queue.present(frame);
    step("done");
    let info = adapter.get_info();
    Ok(format!("{:?} · {}", info.backend, info.name))
}
