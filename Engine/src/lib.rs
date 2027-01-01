//! The shared rendering and analysis core. All public APIs use caller-owned
//! buffers. The library reads no files, keys or network resources.
#![deny(unsafe_op_in_unsafe_fn)]
use std::slice;

pub mod audio;
pub mod changes;
pub mod layout;
pub mod timeline;
pub mod vision;

#[no_mangle]
pub extern "C" fn argon_core_abi() -> u32 {
    3
}

/// Analyze native-endian mono 8 kHz PCM in 20 ms windows.
/// # Safety
/// The caller supplies n i16 samples, and writable, non-overlapping buffers
/// for wave_len and marker_len doubles. The three output scalars must be valid.
#[no_mangle]
pub unsafe extern "C" fn argon_audio_analyze(
    samples: *const i16,
    n: usize,
    wave: *mut f64,
    wave_len: usize,
    markers: *mut f64,
    marker_len: usize,
    used: *mut usize,
    events: *mut usize,
    bpm: *mut f64,
) -> i32 {
    if samples.is_null()
        || wave.is_null()
        || markers.is_null()
        || used.is_null()
        || events.is_null()
        || bpm.is_null()
        || n > 8_000 * 86_400
        || wave_len == 0
        || wave_len > 1_000_000
        || marker_len > 1_000_000
    {
        return -1;
    }
    let input = unsafe { slice::from_raw_parts(samples, n) };
    let Some(result) = audio::analyze(input, wave_len) else {
        return 1;
    };
    if result.beats.len() > marker_len || result.peaks.len() > wave_len {
        return -2;
    }
    unsafe {
        std::ptr::copy_nonoverlapping(result.peaks.as_ptr(), wave, result.peaks.len());
        std::ptr::copy_nonoverlapping(result.beats.as_ptr(), markers, result.beats.len());
        *used = result.peaks.len();
        *events = result.beats.len();
        *bpm = result.bpm;
    }
    0
}

/// # Safety
/// seconds must hold n doubles and output must hold n+1 exclusive doubles.
#[no_mangle]
pub unsafe extern "C" fn argon_offsets(seconds: *const f64, n: usize, output: *mut f64) -> i32 {
    if n > 10_000_000 || seconds.is_null() || output.is_null() {
        return -1;
    }
    let lengths = unsafe { slice::from_raw_parts(seconds, n) };
    let position = unsafe { slice::from_raw_parts_mut(output, n + 1) };
    if timeline::offsets(lengths, position) {
        0
    } else {
        1
    }
}

/// # Safety
/// Provide compatible non-overlapping buffers for n durations, n maximum
/// durations, count sorted beat positions, and n output durations.
#[no_mangle]
pub unsafe extern "C" fn argon_snap(
    duration: *const f64,
    limits: *const f64,
    n: usize,
    beats: *const f64,
    count: usize,
    tolerance: f64,
    out: *mut f64,
) -> i32 {
    if n > 1_000_000
        || count > 10_000_000
        || duration.is_null()
        || limits.is_null()
        || beats.is_null()
        || out.is_null()
    {
        return -1;
    }
    let lengths = unsafe { slice::from_raw_parts(duration, n) };
    let ceiling = unsafe { slice::from_raw_parts(limits, n) };
    let grid = unsafe { slice::from_raw_parts(beats, count) };
    let result = unsafe { slice::from_raw_parts_mut(out, n) };
    if timeline::snap(lengths, ceiling, grid, tolerance, result) {
        0
    } else {
        1
    }
}

/// # Safety
/// input must be width * height * frames RGB24 pixels. output must hold
/// frames * METRICS f64 numbers and must not alias input.
#[no_mangle]
pub unsafe extern "C" fn argon_measure(
    input: *const u8,
    len: usize,
    width: usize,
    height: usize,
    output: *mut f64,
    capacity: usize,
) -> i32 {
    if input.is_null() || output.is_null() || len > 1_000_000_000 || capacity > 100_000_000 {
        return -1;
    }
    let img = unsafe { slice::from_raw_parts(input, len) };
    let out = unsafe { slice::from_raw_parts_mut(output, capacity) };
    if vision::measure(img, width, height, out) {
        0
    } else {
        1
    }
}

/// # Safety
/// pixels is a mutable RGBA byte slice, palette is an independent 15-byte RGB array.
#[no_mangle]
pub unsafe extern "C" fn argon_palette_rgba(
    pixels: *mut u8,
    len: usize,
    palette: *const u8,
    strength: f64,
) -> i32 {
    if pixels.is_null()
        || palette.is_null()
        || len > 1_000_000_000
        || len % 4 != 0
        || !strength.is_finite()
    {
        return -1;
    }
    let image = unsafe { slice::from_raw_parts_mut(pixels, len) };
    let colors = unsafe { std::slice::from_raw_parts(palette, 15) };
    vision::palette(image, colors, strength);
    0
}

pub mod motion;

/// # Safety
/// Read-only palette and sample buffers have lengths of 15 bytes and count
/// doubles. Output is an exclusive width * height * 4 byte allocation.
#[no_mangle]
pub unsafe extern "C" fn argon_paint(
    width: usize,
    height: usize,
    phase: f64,
    style: u32,
    colors: *const u8,
    samples: *const f64,
    count: usize,
    out: *mut u8,
    len: usize,
) -> i32 {
    if colors.is_null()
        || samples.is_null()
        || out.is_null()
        || count > 1024
        || len > 8192 * 8192 * 4
    {
        return -1;
    }
    let palette = unsafe { slice::from_raw_parts(colors, 15) };
    let values = unsafe { slice::from_raw_parts(samples, count) };
    let output = unsafe { slice::from_raw_parts_mut(out, len) };
    if motion::paint(width, height, phase, style, palette, values, output) {
        0
    } else {
        1
    }
}

pub mod foley;

/// Render one mono, 48 kHz non-musical sound effect.
/// # Safety
/// The caller supplies a unique, writable buffer of count aligned i16 samples.
#[no_mangle]
pub unsafe extern "C" fn argon_foley(
    preset: u32,
    seed: u32,
    samples: *mut i16,
    count: usize,
) -> i32 {
    if samples.is_null() || !(5760..=1_440_000).contains(&count) {
        return -1;
    }
    let out = unsafe { slice::from_raw_parts_mut(samples, count) };
    if foley::synthesize(preset, seed, out) {
        0
    } else {
        1
    }
}

/// Find large repeated temporal changes in a sequence of RGB thumbnails.
/// # Safety
/// rgb must hold len bytes. out must hold count non-overlapping writable bytes.
#[no_mangle]
pub unsafe extern "C" fn argon_rapid_changes(
    rgb: *const u8,
    len: usize,
    cells: usize,
    fps: usize,
    out: *mut u8,
    count: usize,
) -> i32 {
    if rgb.is_null() || out.is_null() || len > 128 * 1024 * 1024 || count > 100_000 || count == 0 {
        return -1;
    }
    let frames = unsafe { slice::from_raw_parts(rgb, len) };
    let flags = unsafe { slice::from_raw_parts_mut(out, count) };
    if changes::rapid(frames, cells, fps, flags) {
        0
    } else {
        1
    }
}

/// # Safety
/// rgb contains len readable bytes. swatches contains 3 * count bytes.
/// coverage is a disjoint writable array of count f64 values.
#[no_mangle]
pub unsafe extern "C" fn argon_swatch_coverage(
    rgb: *const u8,
    len: usize,
    swatches: *const u8,
    count: usize,
    coverage: *mut f64,
) -> i32 {
    if rgb.is_null()
        || swatches.is_null()
        || coverage.is_null()
        || len > 3 * 16384 * 16384
        || !(1..=12).contains(&count)
    {
        return -1;
    }
    let input = unsafe { slice::from_raw_parts(rgb, len) };
    let palette = unsafe { slice::from_raw_parts(swatches, count * 3) };
    let shares = unsafe { slice::from_raw_parts_mut(coverage, count) };
    if vision::swatch_coverage(input, palette, shares) {
        0
    } else {
        1
    }
}

/// Compute two even-pixel product panels and a normalized pointer position.
/// # Safety
/// The caller must supply an aligned output buffer for ten doubles.
#[no_mangle]
pub unsafe extern "C" fn argon_screen_layout(
    width: usize,
    height: usize,
    aspect: f64,
    x: f64,
    y: f64,
    out: *mut f64,
    count: usize,
) -> i32 {
    if out.is_null() || count != 10 {
        return -1;
    }
    let Some(stage) = layout::stage(width, height, aspect, x, y) else {
        return -2;
    };
    let dest = unsafe { slice::from_raw_parts_mut(out, 10) };
    dest[0..4].copy_from_slice(&stage.screen);
    dest[4..8].copy_from_slice(&stage.inset);
    dest[8..10].copy_from_slice(&stage.point);
    0
}
