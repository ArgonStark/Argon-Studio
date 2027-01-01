//! Sample peak envelope, transient timing and approximate tempo, independent
//! of the codec and the platform. The caller owns downmixing and resampling.
pub struct Analysis {
    pub peaks: Vec<f64>,
    pub beats: Vec<f64>,
    pub bpm: f64,
}

const STEP: usize = 160;
pub fn analyze(pcm: &[i16], columns: usize) -> Option<Analysis> {
    if pcm.len() < STEP * 5 + 1 || columns == 0 {
        return None;
    }
    let levels: Vec<u32> = pcm
        .chunks(STEP)
        .map(|c| c.iter().map(|&x| x.unsigned_abs() as u32).sum())
        .collect();
    let peak = levels.iter().copied().max()?;
    if peak == 0 {
        return None;
    }
    let stride = levels.len().div_ceil(columns);
    let peaks = levels
        .chunks(stride)
        .map(|chunk| f64::from(chunk.iter().copied().max().unwrap_or(0)) / f64::from(peak))
        .collect();
    let mut beats = Vec::new();
    let mut counts = [0_u32; 256];
    let mut previous = None;
    let mut total = levels[0] + levels[1];
    for i in 2..levels.len() - 2 {
        let x = levels[i];
        let history = i.min(12);
        let above = x * 100 > peak * 8 && x * history as u32 * 20 > total * 31;
        if above && x >= levels[i + 1] && x > levels[i - 1] && previous.map_or(true, |j| i - j > 12)
        {
            beats.push(i as f64 / 50.0);
            if let Some(j) = previous {
                let interval = i - j;
                if interval < 80 {
                    let mut bpm = 3000.0 / interval as f64;
                    if bpm > 175.0 {
                        bpm *= 0.5
                    }
                    if bpm < 65.0 {
                        bpm *= 2.0
                    }
                    counts[(bpm.round() as usize).min(255)] += 1;
                }
            }
            previous = Some(i);
        }
        total += x;
        if i >= 12 {
            total -= levels[i - 12]
        }
    }
    let (mut tempo, mut votes) = (0, 0);
    for (i, count) in counts.iter().enumerate() {
        if *count > votes {
            votes = *count;
            tempo = i;
        }
    }
    Some(Analysis {
        peaks,
        beats,
        bpm: tempo as f64,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn empty_and_silent() {
        assert!(analyze(&[], 32).is_none());
        assert!(analyze(&vec![0; 8000], 100).is_none());
    }
    #[test]
    fn detects_a_regular_test_signal() {
        let mut pcm = vec![0_i16; 8000 * 8];
        for t in (1600..pcm.len()).step_by(4000) {
            pcm[t..t + 160].fill(i16::MIN);
        }
        let a = analyze(&pcm, 123).unwrap();
        assert_eq!(a.bpm, 120.0);
        assert_eq!(a.beats.len(), 16);
        assert_eq!(a.beats[0], 0.2);
        assert!(a.peaks.len() <= 123 && a.peaks.contains(&1.0));
    }
}
