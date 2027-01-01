//! Both editors must point to the same control after reframing.
//! Coordinates refer to the visible, upright source with origin at top left.

#[derive(Clone, Copy, Debug)]
pub struct Stage {
    pub screen: [f64; 4],
    pub inset: [f64; 4],
    pub point: [f64; 2],
}

pub fn stage(width: usize, height: usize, aspect: f64, x: f64, y: f64) -> Option<Stage> {
    if !(32..=32768).contains(&width)
        || !(32..=32768).contains(&height)
        || !(0.001..=1000.0).contains(&aspect)
        || !(0.0..=1.0).contains(&x)
        || !(0.0..=1.0).contains(&y)
    {
        return None;
    }
    let (w, h) = (width as f64, height as f64);
    let even = |n: f64| (n / 2.0).round() * 2.0;
    let pane = |x: f64, y: f64, a: f64, b: f64| {
        [
            even(w * x),
            even(h * y),
            even(w * a).max(2.0),
            even(h * b).max(2.0),
        ]
    };
    let (screen, inset) = if width > height {
        (
            pane(0.391, 0.196, 0.553, 0.553),
            pane(0.054, 0.52, 0.299, 0.229),
        )
    } else if h / w > 1.5 {
        (
            pane(0.063, 0.245, 0.745, 0.236),
            pane(0.063, 0.552, 0.745, 0.113),
        )
    } else {
        let a = (0.352 * 16.0 / 9.0 * h / w).min(0.80);
        (
            pane((1.0 - a) / 2.0, 0.233, a, a * 9.0 / 16.0 * w / h),
            pane((1.0 - a) / 2.0, 0.655, a, 0.132),
        )
    };
    let [left, top, pw, ph] = screen;
    let point = [
        (left + pw * 0.5 + (x - 0.5) * pw.min(ph * aspect)) / w,
        (top + ph * 0.5 + (y - 0.5) * ph.min(pw / aspect)) / h,
    ];
    Some(Stage {
        screen,
        inset,
        point,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn screen_control_centers_and_edges_are_shared() {
        let example = stage(1080, 1920, 16.0 / 9.0, 0.5, 0.5).unwrap();
        assert_eq!(example.screen, [68.0, 470.0, 804.0, 454.0]);
        assert_eq!(example.inset, [68.0, 1060.0, 804.0, 216.0]);
        for (w, h) in [
            (1920, 1080),
            (1080, 1920),
            (900, 900),
            (1080, 1350),
            (270, 480),
        ] {
            for aspect in [16.0 / 9.0, 1.0, 9.0 / 16.0, 4.0 / 3.0] {
                for v in [0.0, 0.2, 0.5, 0.83, 1.0] {
                    let m = stage(w, h, aspect, v, 1.0 - v).unwrap();
                    let [x, y, a, b] = m.screen;
                    let [u, v] = m.point;
                    assert!((x - 0.00001..=x + a + 0.00001).contains(&(u * w as f64)));
                    assert!((y - 0.00001..=y + b + 0.00001).contains(&(v * h as f64)));
                    for panel in [m.screen, m.inset] {
                        assert!(panel.iter().all(|t| t % 2.0 == 0.0));
                        assert!(panel[0] + panel[2] <= w as f64 && panel[1] + panel[3] <= h as f64);
                    }
                }
            }
        }
    }

    #[test]
    fn bad_geometry_never_reaches_the_renderer() {
        assert!(stage(1080, 0, 1.0, 0.0, 0.5).is_none());
        assert!(stage(1080, 1920, 0.0, 0.0, 0.5).is_none());
        assert!(stage(1080, 1920, 1.0, f64::NAN, 0.5).is_none());
        assert!(stage(1080, 1920, 1.0, 0.0, 1.01).is_none());
    }
}
