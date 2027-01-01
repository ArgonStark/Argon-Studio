//! Screen-space review hints for repeated light or saturated-red changes.
//! This is an SDR thumbnail heuristic, not a flash-safety certification.

fn linear(v: u8) -> f32 {
    let x = v as f32 / 255.0;
    if x <= 0.04045 {
        x / 12.92
    } else {
        ((x + 0.055) / 1.055).powf(2.4)
    }
}

#[derive(Clone, Default)]
struct Changes {
    high: f32,
    low: f32,
    direction: i8,
    transitions: [usize; 8],
    next: usize,
    used: u8,
}

impl Changes {
    // Remember direction changes rather than scoring every frame in a fade.
    fn update(&mut self, value: f32, at: usize, fps: usize, red: bool) -> bool {
        if at == 0 {
            self.high = value;
            self.low = value;
            return false;
        }
        self.high = self.high.max(value);
        self.low = self.low.min(value);
        let threshold = if red { 0.12 } else { 0.10 };
        let up = self.direction <= 0 && value - self.low >= threshold && (red || self.low < 0.80);
        let down = self.direction >= 0 && self.high - value >= threshold && (red || value < 0.80);
        if up || down {
            self.direction = if up { 1 } else { -1 };
            self.high = value;
            self.low = value;
            self.transitions[self.next] = at;
            self.used = (self.used + 1).min(8);
            self.next = (self.next + 1) % self.transitions.len();
        }
        self.used == 8 && at - self.transitions[self.next] < fps
    }
}

/// Return one flags byte per frame. Bit 0 marks repeated light changes and
/// bit 1 marks repeated red changes. Areas are measured in thumbnail pixels.
pub fn rapid(rgb: &[u8], cells: usize, fps: usize, out: &mut [u8]) -> bool {
    if !(1..=4096).contains(&cells)
        || !(8..=120).contains(&fps)
        || out.is_empty()
        || out.len() > 100_000
        || rgb.len() != out.len() * cells * 3
    {
        return false;
    }
    let convert: Vec<f32> = (0..=255).map(linear).collect();
    let mut brightness = vec![Changes::default(); cells];
    let mut red = vec![Changes::default(); cells];
    for (at, frame) in rgb.chunks_exact(cells * 3).enumerate() {
        let (mut light_cells, mut red_cells) = (0, 0);
        for (i, pixel) in frame.chunks_exact(3).enumerate() {
            let r = convert[pixel[0] as usize];
            let g = convert[pixel[1] as usize];
            let b = convert[pixel[2] as usize];
            let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;
            let saturation = if r >= 0.8 * (r + g + b) {
                r - g - b
            } else {
                0.0
            };
            if brightness[i].update(luminance, at, fps, false) {
                light_cells += 1;
            }
            if red[i].update(saturation, at, fps, true) {
                red_cells += 1;
            }
        }
        // Use a conservative fraction as a review trigger. Viewing distance
        // and the visual angle of the display are unknown.
        out[at] = u8::from(light_cells * 10 >= cells) | (u8::from(red_cells * 10 >= cells) << 1);
    }
    true
}

#[cfg(test)]
mod tests {
    use super::rapid;
    fn flags(sequence: &[[u8; 3]]) -> u8 {
        let mut output = vec![0; sequence.len()];
        assert!(rapid(sequence.as_flattened(), 1, 24, &mut output));
        output.into_iter().fold(0, |a, b| a | b)
    }
    #[test]
    fn slow_changes_and_fades() {
        let fade: Vec<_> = (0..=255).map(|v| [v; 3]).collect();
        assert_eq!(flags(&fade), 0);
        let slow: Vec<_> = (0..120)
            .map(|n| if n % 12 < 6 { [255; 3] } else { [0; 3] })
            .collect();
        assert_eq!(flags(&slow), 0);
        assert_eq!(flags(&[[0; 3]; 100]), 0);
    }
    #[test]
    fn light_and_red_channels_are_independent() {
        let gray: Vec<_> = (0..30)
            .map(|n| if n % 4 < 2 { [255; 3] } else { [0; 3] })
            .collect();
        assert_eq!(flags(&gray), 1);
        let red: Vec<_> = (0..30)
            .map(|n| if n % 4 < 2 { [255, 0, 0] } else { [127; 3] })
            .collect();
        assert_eq!(flags(&red), 2);
        let gray_small: Vec<_> = (0..600)
            .map(|n| {
                if n % 20 == 0 && n % 80 < 40 {
                    [255; 3]
                } else {
                    [0; 3]
                }
            })
            .collect();
        let mut out = [0; 30];
        assert!(rapid(gray_small.as_flattened(), 20, 24, &mut out));
        assert!(out.iter().all(|v| *v == 0));
        assert!(!rapid(&[0; 3], 0, 24, &mut out));
        assert!(!rapid(&[0; 3], 1, 0, &mut out));
        assert!(!rapid(&[0; 3], 1, 30, &mut out));
    }
}
