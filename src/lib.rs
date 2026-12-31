//! Platform-independent input rules. Coordinates are unscaled AppKit points.
#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct Rect {
    x: f64,
    y: f64,
    w: f64,
    h: f64,
}

const FULL: u8 = 0;
const MINI: u8 = 1;
const COMMUTE: u8 = 2;

const fn layout(i: i32, mode: u8) -> Rect {
    let (x, y, w, h) = match (mode, i) {
        (MINI, 14) => (68, 1, 64, 44),
        (MINI, 19) => (134, 1, 62, 44),
        (COMMUTE, 20) => (184, 1, 56, 44),
        (COMMUTE, 21) => (242, 1, 56, 44),
        (COMMUTE, 14) => (300, 1, 56, 44),
        (COMMUTE, 19) => (358, 1, 56, 44),
        (COMMUTE, 5) => (12, 47, 94, 68),
        (COMMUTE, 9) => (114, 47, 110, 68),
        (COMMUTE, 10) => (232, 47, 92, 68),
        (COMMUTE, 18) => (332, 47, 80, 68),
        (FULL, 0..=4) => (12 + 110 * i, 195, if i == 4 { 104 } else { 102 }, 68),
        (FULL, 5) => (244, 47, 88, 68),
        (FULL, 6..=10) => {
            let (x, w) = [(12, 64), (84, 64), (156, 80), (340, 112), (460, 96)][(i - 6) as usize];
            (x, 47, w, 68)
        }
        (FULL, 11) => (216, 1, 46, 44),
        (FULL, 12) => (262, 1, 74, 44),
        (FULL, 13) => (336, 1, 46, 44),
        (FULL, 14) => (442, 1, 56, 44),
        (FULL, 15..=18) => (12 + 138 * (i - 15), 123, 130, 64),
        (FULL, 19) => (500, 1, 56, 44),
        (FULL, 20) => (384, 1, 56, 44),
        // -3 is the window itself. A hidden key has an empty rectangle.
        (MINI, -3) => (0, 0, 202, 46),
        (COMMUTE, -3) => (0, 0, 424, 127),
        (FULL, -3) => (0, 0, 568, 275),
        _ => (0, 0, 0, 0),
    };
    Rect {
        x: x as f64,
        y: y as f64,
        w: w as f64,
        h: h as f64,
    }
}

// Compute the three fixed layouts once, outside drawing and touch dispatch.
const fn keys(mode: u8) -> [Rect; 22] {
    let mut result = [layout(0, mode); 22];
    let mut i = 1;
    while i < result.len() {
        result[i] = layout(i as i32, mode);
        i += 1;
    }
    result
}
static KEYS: [[Rect; 22]; 3] = [keys(FULL), keys(MINI), keys(COMMUTE)];

#[no_mangle]
pub extern "C" fn pad_rect(i: i32, mode: u8) -> Rect {
    if i == -3 {
        return layout(i, mode);
    }
    KEYS.get(mode as usize)
        .and_then(|row| row.get(i as usize))
        .copied()
        .unwrap_or(layout(-1, FULL))
}

#[no_mangle]
pub extern "C" fn pad_hit(x: f64, y: f64, mode: u8) -> i32 {
    let bounds = pad_rect(-3, mode);
    if !(0.0..bounds.w).contains(&x) || !(0.0..bounds.h).contains(&y) {
        return -1;
    }
    for (i, r) in KEYS[mode as usize].iter().enumerate() {
        if (r.x..r.x + r.w).contains(&x) && (r.y..r.y + r.h).contains(&y) {
            return i as i32;
        }
    }
    if y < 47.0 {
        -2
    } else {
        -1
    }
}

#[no_mangle]
pub extern "C" fn pad_code(i: i32) -> i32 {
    [
        53, 123, 124, 126, 125, 51, 16, 45, 49, 59, 36, -1, -1, -1, -1, -1, 0, 8, 9,
    ]
    .get(i as usize)
    .copied()
    .unwrap_or(-1)
}

// Use UTF-16 offsets to match NSRange, including selections next to emoji.
fn inserted(old: &[u16], new: &[u16], start: usize, len: usize) -> usize {
    let Some(end) = start.checked_add(len) else {
        return 0;
    };
    if end > old.len() || new.len() <= old.len() - len || old == new {
        return 0;
    }
    if !new.starts_with(&old[..start]) || !new.ends_with(&old[end..]) {
        return 0;
    }
    let count = new.len() - (old.len() - len);
    let part = &new[start..start + count];
    if (0xdc00..=0xdfff).contains(&part[0]) || (0xd800..=0xdbff).contains(&part[count - 1]) {
        return 0;
    }
    count
}

/// # Safety
/// Both buffers must be readable for their specified lengths during this call.
#[no_mangle]
pub unsafe extern "C" fn pad_inserted(
    a: *const u16,
    n: usize,
    b: *const u16,
    m: usize,
    start: usize,
    len: usize,
) -> usize {
    if a.is_null() || b.is_null() || n > 100000 || m > 1000000 {
        return 0;
    }
    inserted(
        std::slice::from_raw_parts(a, n),
        std::slice::from_raw_parts(b, m),
        start,
        len,
    )
}

#[no_mangle]
pub extern "C" fn pad_samples(previous: u32, unchanged: bool, committed: bool) -> u32 {
    if unchanged && committed {
        previous.saturating_add(1)
    } else {
        0
    }
}

// A drift into the gutter is harmless. Never transfer a touch to another key.
#[no_mangle]
pub extern "C" fn pad_tracks(key: i32, x: f64, y: f64, mode: u8) -> bool {
    if pad_rect(key, mode).w == 0.0 || key < 0 {
        return false;
    }
    let hit = pad_hit(x, y, mode);
    if hit >= 0 {
        return hit == key;
    }
    let r = pad_rect(key, mode);
    (r.x - 4.0..r.x + r.w + 4.0).contains(&x) && (r.y - 4.0..r.y + r.h + 4.0).contains(&y)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn voice_cluster() {
        let [del, mic, enter] = [5, 9, 10].map(|i| pad_rect(i, FULL));
        assert_eq!(del.y, mic.y);
        assert_eq!(enter.y, mic.y);
        assert_eq!(mic.x - del.x - del.w, 8.0);
        assert_eq!(enter.x - mic.x - mic.w, 8.0);
    }
    #[test]
    fn centers() {
        for i in 0..21 {
            let r = pad_rect(i, FULL);
            assert_eq!(pad_hit(r.x + r.w / 2., r.y + r.h / 2., FULL), i)
        }
        assert_eq!(pad_hit(20., 10., MINI), -2);
        assert_eq!(pad_hit(150., 20., MINI), 19);
        assert_eq!(pad_code(-1), -1);
    }
    #[test]
    fn changes() {
        let u = |s: &str| s.encode_utf16().collect::<Vec<_>>();
        let a = u("🌊旧文");
        let b = u("🌊新话文");
        assert_eq!(inserted(&a, &b, 2, 1), 2);
        assert_eq!(inserted(&a, &b, usize::MAX, 1), 0);
        assert_eq!(inserted(&a, &a, 2, 1), 0);
        assert_eq!(inserted(&a, &b, 3, 0), 0);
        assert_eq!(inserted(&[], &b, 0, 0), 5);
        assert_eq!(pad_samples(3, true, false), 0);
    }
}

#[test]
fn drift() {
    assert!(pad_tracks(9, 338., 80., FULL));
    assert!(!pad_tracks(9, 463., 80., FULL));
    assert!(!pad_tracks(5, 350., 80., FULL));
    assert!(!pad_tracks(14, 160., 15., MINI));
}

#[test]
fn touch_targets() {
    for mode in [FULL, MINI, COMMUTE] {
        let win = pad_rect(-3, mode);
        let visible: Vec<_> = (0..22).filter(|&i| pad_rect(i, mode).w > 0.).collect();
        assert_eq!(visible.len(), [21, 2, 8][mode as usize]);
        for &i in &visible {
            let r = pad_rect(i, mode);
            assert!(r.x + r.w <= win.w && r.y + r.h <= win.h && r.w >= 44. && r.h >= 44.);
            for x in [r.x, r.x + r.w - 0.1] {
                for y in [r.y, r.y + r.h - 0.1] {
                    assert_eq!(pad_hit(x, y, mode), i);
                    for &k in &visible {
                        assert_eq!(pad_tracks(k, x, y, mode), i == k)
                    }
                }
            }
        }
        assert_eq!(pad_hit(f64::NAN, 0., mode), -1);
        assert_eq!(pad_hit(15., 15., mode), -2);
    }
    assert_eq!(pad_hit(10., 10., 255), -1);
    assert_eq!(pad_rect(99, 99).w, 0.);
    assert_eq!(pad_hit(88., 80., COMMUTE), 5);
    assert_eq!(pad_hit(173., 80., COMMUTE), 9);
    assert_eq!(pad_hit(275., 80., COMMUTE), 10);
    assert_eq!(pad_hit(352., 80., COMMUTE), 18);
}
