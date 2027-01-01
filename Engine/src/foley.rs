//! Short, non-musical sound effects at 48 kHz. Independent frame seeds keep
//! repeated renders stable. No system audio, files or downloaded samples.
use std::f64::consts::{PI, TAU};

fn strike(t: f64, start: f64, decay: f64) -> f64 {
    let dt = (t - start).max(0.0);
    (1.0 - (-dt * 3200.).exp()) * (-dt * decay).exp()
}

pub fn synthesize(preset: u32, seed: u32, out: &mut [i16]) -> bool {
    if preset >= 12 || !(5760..=1_440_000).contains(&out.len()) {
        return false;
    }
    let mut state = seed | 1;
    let mut random = || {
        state ^= state << 13;
        state ^= state >> 17;
        state ^= state << 5;
        state as f64 * 2.0 / u32::MAX as f64 - 1.0
    };
    let (mut bass, mut low, mut mid, mut high) = (0., 0., 0., 0.);
    let n = out.len();
    let mut drips = 0.0;
    let mut peak = 1.0f64;
    let mut smooth = 0.0;
    for (i, v) in out.iter_mut().enumerate() {
        let t = i as f64 / 48000.;
        let u = i as f64 / (n - 1) as f64;
        let fade = (PI * u).sin().max(0.);
        let w = random();
        let moving = if preset == 0 {
            0.018 + 0.48 * fade.powi(3)
        } else {
            0.32
        };
        bass += (w - bass) * 0.008;
        low += (w - low) * 0.048;
        mid += (w - mid) * moving;
        high += (w - high) * 0.77;
        let tick = high - mid;
        let air = mid - low;
        let vibration = low - bass;
        let breeze = 0.66 + 0.17 * (TAU * t * 0.34).sin() + 0.12 * (TAU * t * 0.7).cos();
        let x = match preset {
            0 => (air * 0.6 + vibration * 1.4 + bass) * fade.powf(2.7) * (1.25 - u),
            1 => {
                (0.85 * air + 0.25 * tick + 0.25 * (TAU * t * (278. - 200. * t)).sin())
                    * strike(t, 0.001, 52.)
            }
            2 => {
                (0.46 * (TAU * (39. * t + 4.3 * (1. - (-t * 16.).exp()))).sin() + 1.5 * bass)
                    * strike(t, 0., 6.)
                    + 0.5 * air * strike(t, 0., 42.)
            }
            3 => {
                (0.4 * w + air + vibration)
                    * (strike(u, 0.04, 86.)
                        + 0.7 * strike(u, 0.135, 87.)
                        + 0.8 * strike(u, 0.33, 65.)
                        + 0.38 * strike(u, 0.45, 35.))
            }
            4 => {
                (0.3 * air + tick * 0.6 + vibration)
                    * fade
                    * (0.45 + 0.24 * (33. * u).sin() + 0.2 * (u * u * 41.).cos() + 0.13 * random())
            }
            5 => {
                if w > 0.993 {
                    drips = random() * 0.5
                }
                drips *= 0.985;
                (0.11 * air + 0.04 * tick + 0.09 * low + tick * drips) * breeze
            }
            6 => (bass * 2.6 + vibration * 0.38 + air * 0.045) * breeze * (0.7 + fade * 0.3),
            7 => {
                bass * (1.3 * strike(u, 0., 2.6)
                    + 0.55 * strike(u, 0.24, 3.6)
                    + 0.38 * strike(u, 0.42, 4.))
                    + vibration * 0.13 * fade
            }
            8 => (low * 0.26 + air * 0.03 + bass * 0.44) * breeze,
            9 => {
                ((TAU * (480. * t + 1820. * t * t)).sin() * 0.3 + low) * strike(t, 0., 15.)
                    + air * strike(t, 0., 70.) * 0.25
            }
            10 => {
                (tick * 0.34 + air + vibration)
                    * (strike(t, 0.002, 97.) + 0.68 * strike(t, 0.055, 74.))
            }
            _ => {
                (0.24 * tick + air + vibration * 0.6)
                    * fade.powf(1.6)
                    * (0.42 + 0.28 * (u * 19.).sin().abs() + random() * 0.12)
            }
        };
        smooth += (x - smooth) * 0.0016;
        let lead = if matches!(preset, 5..=8) { 4800. } else { 96. };
        let gate = (i as f64 / lead).min(1.) * ((n - 1 - i) as f64 / (lead * 2.)).min(1.);
        let level = ((x - smooth) * gate * 17500.)
            .round()
            .clamp(-32500., 32500.);
        *v = level as i16;
        peak = peak.max(level.abs());
    }
    for sample in out.iter_mut() {
        *sample = (*sample as f64 * (23600. / peak)).round() as i16;
    }
    true
}
#[cfg(test)]
mod tests {
    use super::synthesize;
    #[test]
    fn controlled_effects() {
        let mut all = Vec::new();
        for style in 0..12 {
            let mut samples = vec![0; 24000];
            assert!(synthesize(style, 189, &mut samples));
            assert_eq!(samples[0], 0);
            assert_eq!(*samples.last().unwrap(), 0);
            assert!(samples.iter().all(|x| x.abs() <= 23600));
            assert!(samples.iter().filter(|s| s.abs() > 500).count() > 100);
            assert!(!all.contains(&samples));
            let mut again = vec![0; 24000];
            assert!(synthesize(style, 189, &mut again));
            assert_eq!(samples, again);
            all.push(samples);
        }
        assert!(!synthesize(12, 1, &mut all[0]));
        assert!(!synthesize(1, 1, &mut [0; 30]));
    }
}
