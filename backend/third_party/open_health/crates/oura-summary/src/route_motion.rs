//! Compact, private index for local matching to manually shared Routes summaries.
//! UTC minutes avoid relying on the current offset for older recordings.
use super::movement::Movement;
#[cfg(test)]
use std::collections::BTreeMap;

/// Consecutive runs of [first Unix minute, length, estimated steps per minute].
/// Preserve observed rest as zero, leaving gaps for missing/nonwear minutes.
pub(super) fn runs(movement: &Movement, latest: i64, single_ring: bool) -> Vec<[i64; 3]> {
    let mut out: Vec<[i64; 3]> = vec![];
    if !single_ring || latest <= 0 {
        return out;
    }
    let end = latest.div_euclid(60);
    for (&minute, &met) in movement.met.range(end - 14400 + 1..=end) {
        if !(0.5..=38.2).contains(&met) {
            continue;
        }
        let rate = i64::from(movement.steps(minute, met));
        if let Some(last) = out.last_mut() {
            if last[0] + last[1] == minute && last[2] == rate {
                last[1] += 1;
                continue;
            }
        }
        out.push([minute, 1, rate]);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn bounded_windows_preserve_missing_minutes_and_skip_mixed_sources() {
        let minutes = BTreeMap::from([
            (0, 3.0),
            (1, 1.0),
            (2, 1.0),
            (3, 0.1),
            (4, 1.0),
            (6, 3.0),
            (7, 5.0),
            (8, 8.0),
            (14401, 4.0),
        ]);
        let minutes = Movement { met: minutes, ..Default::default() };
        assert_eq!(
            runs(&minutes, 14400 * 60, true),
            vec![[1, 2, 0], [4, 1, 0], [6, 2, 105], [8, 1, 150]]
        );
        assert!(runs(&minutes, 14400 * 60, false).is_empty());
    }
}
