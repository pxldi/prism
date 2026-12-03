//! Picks the colors the UI tints itself with from an album cover.

use image::imageops::FilterType;

#[derive(Clone, Copy, Debug)]
pub struct Palette {
    /// Bright, saturated color for the play button and highlights.
    pub accent: [u8; 3],
    /// Dark color for the background gradient behind the content.
    pub tint: [u8; 3],
}

impl Default for Palette {
    fn default() -> Self {
        Self { accent: [120, 140, 255], tint: [28, 30, 48] }
    }
}

pub fn from_image(bytes: &[u8]) -> Palette {
    let Ok(img) = image::load_from_memory(bytes) else {
        return Palette::default();
    };
    let small = img.resize_exact(48, 48, FilterType::Triangle).to_rgb8();

    // 18 hue buckets; grey pixels go to their own bucket so a mostly black
    // cover with a red logo still yields red as the accent.
    let mut buckets = [(0f32, [0f32; 3]); 19];
    for p in small.pixels() {
        let rgb = [p[0] as f32 / 255.0, p[1] as f32 / 255.0, p[2] as f32 / 255.0];
        let (h, s, v) = rgb_to_hsv(rgb);
        let idx = if s < 0.18 || v < 0.12 { 18 } else { ((h / 20.0) as usize).min(17) };
        let weight = if idx == 18 { 0.15 } else { 0.2 + s * v };
        let b = &mut buckets[idx];
        b.0 += weight;
        for i in 0..3 {
            b.1[i] += rgb[i] * weight;
        }
    }

    let (weight, sum) = buckets[..18]
        .iter()
        .copied()
        .max_by(|a, b| a.0.total_cmp(&b.0))
        .filter(|(w, _)| *w > 1.5)
        .unwrap_or(buckets[18]);
    let mean = [sum[0] / weight, sum[1] / weight, sum[2] / weight];
    let (h, s, _) = rgb_to_hsv(mean);

    // The accent has to read on a dark background; the tint has to keep white
    // text readable, so both get fixed values and keep only hue and saturation.
    let accent = with_min_luminance(hsv_to_rgb(h, (s * 1.1).clamp(0.0, 0.8), 1.0), 0.42);
    let tint = hsv_to_rgb(h, (s * 0.9).clamp(0.0, 0.7), 0.24);
    Palette { accent: to_u8(accent), tint: to_u8(tint) }
}

/// Blue at full value is still dark to the eye, so mix in white until the
/// color is bright enough to read as text on the dark glass.
fn with_min_luminance(mut c: [f32; 3], min: f32) -> [f32; 3] {
    for _ in 0..20 {
        if luminance(c) >= min {
            break;
        }
        c = c.map(|x| x + (1.0 - x) * 0.08);
    }
    c
}

fn luminance([r, g, b]: [f32; 3]) -> f32 {
    let lin = |x: f32| if x <= 0.04045 { x / 12.92 } else { ((x + 0.055) / 1.055).powf(2.4) };
    0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
}

fn to_u8(c: [f32; 3]) -> [u8; 3] {
    c.map(|x| (x.clamp(0.0, 1.0) * 255.0).round() as u8)
}

fn rgb_to_hsv([r, g, b]: [f32; 3]) -> (f32, f32, f32) {
    let max = r.max(g).max(b);
    let min = r.min(g).min(b);
    let d = max - min;
    let h = if d == 0.0 {
        0.0
    } else if max == r {
        60.0 * (((g - b) / d).rem_euclid(6.0))
    } else if max == g {
        60.0 * ((b - r) / d + 2.0)
    } else {
        60.0 * ((r - g) / d + 4.0)
    };
    let s = if max == 0.0 { 0.0 } else { d / max };
    (h, s, max)
}

fn hsv_to_rgb(h: f32, s: f32, v: f32) -> [f32; 3] {
    let c = v * s;
    let x = c * (1.0 - ((h / 60.0).rem_euclid(2.0) - 1.0).abs());
    let m = v - c;
    let (r, g, b) = match (h / 60.0) as u32 {
        0 => (c, x, 0.0),
        1 => (x, c, 0.0),
        2 => (0.0, c, x),
        3 => (0.0, x, c),
        4 => (x, 0.0, c),
        _ => (c, 0.0, x),
    };
    [r + m, g + m, b + m]
}
