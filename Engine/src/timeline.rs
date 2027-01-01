//! Linear prefix table and logarithmic nearest-onset searches.
pub fn offsets(durations: &[f64], out: &mut [f64]) -> bool {
    if out.len() != durations.len() + 1 {
        return false;
    }
    out[0] = 0.0;
    let mut total = 0.0;
    for (i, &seconds) in durations.iter().enumerate() {
        if !seconds.is_finite() || seconds < 0.0 {
            return false;
        }
        total += seconds;
        if !total.is_finite() {
            return false;
        }
        out[i + 1] = total;
    }
    true
}

pub fn snap(
    duration: &[f64],
    maxima: &[f64],
    grid: &[f64],
    tolerance: f64,
    out: &mut [f64],
) -> bool {
    if duration.len() != maxima.len()
        || out.len() != duration.len()
        || !tolerance.is_finite()
        || tolerance < 0.0
        || grid.iter().any(|v| !v.is_finite())
        || grid.windows(2).any(|a| a[0] > a[1])
    {
        return false;
    }
    let mut time = 0.0;
    for (i, &seconds) in duration.iter().enumerate() {
        if !seconds.is_finite() || seconds <= 0.0 || !maxima[i].is_finite() || maxima[i] <= 0.0 {
            return false;
        }
        let end = time + seconds;
        let hi = grid.partition_point(|v| *v < end);
        let near = grid[hi.saturating_sub(1)..(hi + 1).min(grid.len())]
            .iter()
            .min_by(|a, b| (**a - end).abs().total_cmp(&(**b - end).abs()));
        let mut target = seconds;
        if let Some(&beat) = near {
            if (beat - end).abs() < tolerance && beat - time > 0.2 && beat - time <= maxima[i] {
                target = beat - time;
            }
        }
        out[i] = target;
        time += target;
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn exact_prefix() {
        let mut out = [0.0; 4];
        assert!(offsets(&[0.25, 1.0, 3.5], &mut out));
        assert_eq!(out, [0.0, 0.25, 1.25, 4.75]);
        assert!(!offsets(&[f64::NAN], &mut out[..2]));
    }
    #[test]
    fn honors_trim_and_propagated_time() {
        let mut out = [0.0; 3];
        assert!(snap(
            &[1.1, 0.95, 1.2],
            &[2.0, 1.0, 1.2],
            &[1.0, 2.0, 3.4],
            0.35,
            &mut out
        ));
        assert_eq!(out, [1.0, 1.0, 1.2]);
        assert!(!snap(&[1.1], &[3.0], &[2.0, 1.0], 0.35, &mut out[..1]));
    }
}
