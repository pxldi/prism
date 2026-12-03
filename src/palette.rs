//! Picks the colors the UI tints itself with from an album cover.

use image::imageops::FilterType;

#[derive(Clone, Copy, Debug)]
pub struct Palette {
    /// Bright, saturated color for the play button and highlights.
    pub accent: [u8; 3],
    /// Dark color for the background gradient behind the content.
    pub tint: [u8; 3],
    /// The cover's main colors, strongest first, for the mesh backdrop.
    pub colors: [[u8; 3]; MESH_COLORS],
}

pub const MESH_COLORS: usize = 5;

impl Default for Palette {
    fn default() -> Self {
        Self {
            accent: [120, 140, 255],
            tint: [28, 30, 48],
            colors: [
                [70, 80, 170],
                [120, 60, 150],
                [40, 90, 140],
                [90, 70, 120],
                [50, 50, 90],
            ],
        }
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
        let idx = if s < 0.18 || v < 0.12 {
            18
        } else {
            ((h / 20.0) as usize).min(17)
        };
        let weight = if idx == 18 { 0.15 } else { 0.2 + s * v };
        let b = &mut buckets[idx];
        b.0 += weight;
        for (sum, c) in b.1.iter_mut().zip(rgb) {
            *sum += c * weight;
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
    Palette {
        accent: to_u8(accent),
        tint: to_u8(tint),
        colors: mesh_colors(&buckets),
    }
}

/// Up to five clearly different hues from the cover. Brightness is fixed so
/// a near-black cover still gives visible blobs and a bright one does not
/// drown the text; a cover with fewer hues gets lighter and darker variants.
fn mesh_colors(buckets: &[(f32, [f32; 3]); 19]) -> [[u8; 3]; MESH_COLORS] {
    // A hue needs 4% of the colored weight, so a few stray pixels do not get
    // a blob of their own.
    let total: f32 = buckets[..18].iter().map(|b| b.0).sum();
    let mut order: Vec<usize> = (0..18)
        .filter(|&i| buckets[i].0 > 0.8 && buckets[i].0 >= total * 0.04)
        .collect();
    order.sort_by(|&a, &b| buckets[b].0.total_cmp(&buckets[a].0));

    let mut picked: Vec<(f32, f32)> = Vec::new();
    for i in order {
        let (w, sum) = buckets[i];
        let (h, s, _) = rgb_to_hsv([sum[0] / w, sum[1] / w, sum[2] / w]);
        let far = picked.iter().all(|(ph, _)| {
            let d = (ph - h).abs();
            d.min(360.0 - d) >= 30.0
        });
        if far {
            picked.push((h, s));
        }
        if picked.len() == MESH_COLORS {
            break;
        }
    }
    if picked.is_empty() {
        // Greyscale cover: cool greys.
        let (w, sum) = buckets[18];
        let (h, s, _) = if w > 0.0 {
            rgb_to_hsv([sum[0] / w, sum[1] / w, sum[2] / w])
        } else {
            (230.0, 0.1, 0.0)
        };
        picked.push((h, s.min(0.15)));
    }

    let base = picked.len();
    let variants = [(0.0, 0.72), (14.0, 0.5), (-14.0, 0.86), (24.0, 0.6), (-24.0, 0.78)];
    let mut out = [[0u8; 3]; MESH_COLORS];
    for (n, slot) in out.iter_mut().enumerate() {
        let (h, s) = picked[n % base];
        let (shift, v) = if n < base {
            (0.0, 0.72)
        } else {
            variants[(n / base) % variants.len()]
        };
        // Washed-out hues get pushed to 0.4 saturation; greys stay grey.
        let s = if s > 0.18 { s.clamp(0.4, 0.85) } else { s };
        let rgb = hsv_to_rgb((h + shift).rem_euclid(360.0), s, v);
        *slot = to_u8(rgb);
    }
    out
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
    let lin = |x: f32| {
        if x <= 0.04045 {
            x / 12.92
        } else {
            ((x + 0.055) / 1.055).powf(2.4)
        }
    };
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
