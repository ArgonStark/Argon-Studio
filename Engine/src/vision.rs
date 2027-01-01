//! Small RGB proxy-frame statistics for the reference inspector, framing and QC.
pub const METRICS: usize = 11;
pub fn measure(images: &[u8], width: usize, height: usize, out: &mut [f64]) -> bool {
    if !(2..=16384).contains(&width) || !(2..=16384).contains(&height) {
        return false;
    }
    let n = width * height;
    if images.is_empty()
        || images.len() % (3 * n) != 0
        || out.len() != images.len() / (3 * n) * METRICS
    {
        return false;
    }
    let mut previous = vec![0_u8; n];
    for (k, frame) in images.chunks_exact(n * 3).enumerate() {
        let mut rgb = [0_u64; 3];
        let (mut sum, mut sq, mut saturation, mut dark, mut bright, mut difference) =
            (0u64, 0u64, 0u64, 0u64, 0u64, 0u64);
        let (mut edge, mut xmoment, mut ymoment) = (0u64, 0u64, 0u64);
        for (i, p) in frame.chunks_exact(3).enumerate() {
            let (r, g, b) = (p[0] as u32, p[1] as u32, p[2] as u32);
            let luminance = ((54 * r + 183 * g + 19 * b + 128) >> 8) as u8;
            let y = u64::from(luminance);
            rgb[0] += u64::from(r);
            rgb[1] += u64::from(g);
            rgb[2] += u64::from(b);
            sum += y;
            sq += y * y;
            saturation += u64::from(r.max(g).max(b) - r.min(g).min(b));
            dark += u64::from(y < 10);
            bright += u64::from(y > 245);
            difference += u64::from(luminance.abs_diff(previous[i]));
            let x = i % width;
            let row = i / width;
            if x > 0 && row > 0 {
                let dx = luminance.abs_diff(previous[i - 1]);
                let dy = luminance.abs_diff(previous[i - width]);
                let magnitude = u64::from(dx.max(dy).saturating_sub(10));
                let weight = magnitude * magnitude;
                edge += weight;
                xmoment += weight * x as u64;
                ymoment += weight * row as u64;
            }
            previous[i] = luminance;
        }
        let pixels = n as f64;
        let norm = 255.0 * pixels;
        let mean = sum as f64 / pixels;
        let focus = |moment: u64, extent: usize| {
            if edge == 0 {
                0.5
            } else {
                moment as f64 / edge as f64 / extent as f64
            }
        };
        out[k * METRICS..(k + 1) * METRICS].copy_from_slice(&[
            mean / 255.0,
            (sq as f64 / pixels - mean * mean).max(0.0).sqrt() / 255.0,
            saturation as f64 / norm,
            dark as f64 / pixels,
            bright as f64 / pixels,
            if k == 0 {
                0.0
            } else {
                difference as f64 / norm
            },
            focus(xmoment, width),
            focus(ymoment, height),
            rgb[0] as f64 / norm,
            rgb[1] as f64 / norm,
            rgb[2] as f64 / norm,
        ]);
    }
    true
}
pub fn palette(rgba: &mut [u8], colors: &[u8], strength: f64) {
    if colors.len() != 15 {
        return;
    }
    let weight = (strength.clamp(0.0, 1.0) * 256.0).round() as u32;
    let mut lut = [[0u32; 3]; 256];
    for (i, mapped) in lut.iter_mut().enumerate() {
        let x = i * 4;
        let bucket = (x / 255).min(3);
        let mix = x - 255 * bucket;
        for channel in 0..3 {
            let left = usize::from(colors[bucket * 3 + channel]);
            let right = usize::from(colors[(bucket + 1) * 3 + channel]);
            mapped[channel] = (((255 - mix) * left + mix * right + 127) / 255) as u32;
        }
    }
    for pixel in rgba.chunks_exact_mut(4) {
        let y = (54 * usize::from(pixel[0])
            + 183 * usize::from(pixel[1])
            + 19 * usize::from(pixel[2])
            + 128)
            >> 8;
        for c in 0..3 {
            pixel[c] =
                ((u32::from(pixel[c]) * (256 - weight) + lut[y][c] * weight + 128) >> 8) as u8;
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn change_and_exposure() {
        let mut input = vec![0_u8; 48];
        input[24..].fill(255);
        let mut result = [0.0; 22];
        assert!(measure(&input, 4, 2, &mut result));
        assert_eq!(result[0], 0.0);
        assert_eq!(result[5], 0.0);
        assert_eq!(result[6], 0.5);
        assert_eq!(result[11], 1.0);
        assert_eq!(result[16], 1.0);
        assert_eq!(result[15], 1.0);
        assert!(!measure(&input, 0, 4, &mut result));
    }
    #[test]
    fn gradient_preserves_alpha() {
        let mut img = [0, 0, 0, 253, 255, 255, 255, 99];
        palette(
            &mut img,
            &[10, 20, 30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 200, 210, 220],
            1.0,
        );
        assert_eq!(img, [10, 20, 30, 253, 200, 210, 220, 99]);
    }
}

/// Count thumbnail pixels near each reference swatch in RGB space. Swatches
/// can overlap and coverage is intentionally independent for each color.
pub fn swatch_coverage(rgb: &[u8], swatches: &[u8], coverage: &mut [f64]) -> bool {
    if rgb.is_empty()
        || rgb.len() % 3 != 0
        || !(1..=12).contains(&coverage.len())
        || swatches.len() != 3 * coverage.len()
    {
        return false;
    }
    let count = (rgb.len() / 3) as f64;
    for (color, result) in swatches.chunks_exact(3).zip(coverage) {
        let mut near = 0usize;
        for pixel in rgb.chunks_exact(3) {
            let dr = i32::from(pixel[0]) - i32::from(color[0]);
            let dg = i32::from(pixel[1]) - i32::from(color[1]);
            let db = i32::from(pixel[2]) - i32::from(color[2]);
            if dr * dr + dg * dg + db * db <= 44 * 44 {
                near += 1;
            }
        }
        *result = near as f64 / count;
    }
    true
}

#[cfg(test)]
mod swatch_tests {
    use super::*;
    #[test]
    fn approximate_colors_are_counted_independently() {
        let mut result = [0.0; 2];
        let colors = [0, 0, 0, 255, 200, 70];
        assert!(swatch_coverage(
            &[0, 0, 0, 44, 0, 0, 45, 0, 0, 255, 198, 78],
            &colors,
            &mut result
        ));
        assert_eq!(result, [0.5, 0.25]);
        assert!(!swatch_coverage(&[], &colors, &mut result));
        assert!(!swatch_coverage(&[0, 0], &colors, &mut result));
        assert!(!swatch_coverage(&[0, 0, 0], &colors[..3], &mut result));
    }
}
