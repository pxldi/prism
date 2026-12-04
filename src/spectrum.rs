//! What the visualizer reacts to, worked out from the samples prism plays.
//! Six bands from sub-bass to air, each measured against its own recent
//! peak, so a quiet piano piece moves the visualizer as much as a loud club
//! track; onsets (a drum hit, a new note) found from the rise of the
//! spectrum; and the sound's brightness, from its spectral centroid. Two
//! finer spectra feed the ring styles: one over the mids and highs, one
//! over the bass alone, both on a squared dB scale, so they stay flat between
//! hits and jump on them, as the channels' visualizers do.

use std::sync::Arc;

use realfft::num_complex::Complex;
use realfft::{RealFftPlanner, RealToComplex};

const SIZE: usize = 2048;
/// The depth of the ring spectra's dB scale; see `shaped`.
const RING_DB: f32 = 30.0;
/// How much of each window lies after its peak; see `lean`.
const TAIL: f32 = 0.12;
/// The bass spectrum needs finer bins: 30 to 160 Hz spans only six of
/// SIZE's.
const LOW_SIZE: usize = 4096;
pub const HOP: usize = 256;
/// Band edges in Hz: sub, bass, low mids, mids, high mids, air.
const EDGES: [f32; 7] = [25.0, 60.0, 250.0, 500.0, 2000.0, 6000.0, 16000.0];
pub const BANDS: usize = 6;
/// Log-spaced bands, 100 Hz to 8 kHz, measured against one shared peak so
/// their shape stays the spectrum's.
pub const FINE: usize = 32;
const FINE_HZ: (f32, f32) = (100.0, 8000.0);
/// Log-spaced points of the bass, 30 to 160 Hz, the range Trap Nation's
/// shape follows.
pub const LOW: usize = 32;
const LOW_HZ: (f32, f32) = (30.0, 160.0);
/// A band reads 0 this many dB below its recent peak.
const RANGE_DB: f32 = 30.0;
/// Below this a band counts as silence, however its peak has decayed.
const FLOOR_DB: f32 = -75.0;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Frame {
    /// 0..1 each, smoothed: quick to rise, slower to fall.
    pub bands: [f32; BANDS],
    /// 1 on an onset, falling back to 0 within a quarter second.
    pub onset: f32,
    /// 0 for a dark sound, 1 for a bright one.
    pub brightness: f32,
    /// Overall loudness against its recent peak, 0..1.
    pub level: f32,
    pub fine: [f32; FINE],
    pub low: [f32; LOW],
}

impl Frame {
    /// "b0,…,b5,onset,brightness,level,f0,…,f31,l0,…,l31", the form QML
    /// reads.
    pub fn encode(&self) -> String {
        let mut parts: Vec<String> = self.bands.iter().map(|v| format!("{v:.3}")).collect();
        parts.extend(
            [self.onset, self.brightness, self.level]
                .iter()
                .map(|v| format!("{v:.3}")),
        );
        parts.extend(self.fine.iter().chain(&self.low).map(|v| format!("{v:.3}")));
        parts.join(",")
    }
}

/// Follows a value's recent peak in dB: jumps up to it, decays slowly.
#[derive(Clone, Copy)]
struct Peak {
    db: f32,
}

impl Peak {
    fn follow(&mut self, db: f32, dt: f32, half_life: f32) -> f32 {
        // Falls by RANGE_DB in about `half_life` seconds' worth of silence.
        self.db = (self.db - RANGE_DB * dt / half_life / 4.0)
            .max(db)
            .max(FLOOR_DB + RANGE_DB);
        self.db
    }
}

pub struct Analyzer {
    rate: f32,
    fft: Arc<dyn RealToComplex<f32>>,
    window: Vec<f32>,
    lean_window: Vec<f32>,
    low_fft: Arc<dyn RealToComplex<f32>>,
    low_window: Vec<f32>,
    low_input: Vec<f32>,
    low_output: Vec<Complex<f32>>,
    low_peak: Peak,
    ring: Vec<f32>,
    write: usize,
    pending: usize,
    input: Vec<f32>,
    output: Vec<Complex<f32>>,
    peaks: [Peak; BANDS],
    level_peak: Peak,
    fine_peak: Peak,
    prev_log: Vec<f32>,
    flux_mean: f32,
    flux_var: f32,
    since_onset: f32,
    frame: Frame,
}

impl Analyzer {
    pub fn new(rate: f32) -> Self {
        let mut planner = RealFftPlanner::<f32>::new();
        let fft = planner.plan_fft_forward(SIZE);
        let low_fft = planner.plan_fft_forward(LOW_SIZE);
        let input = fft.make_input_vec();
        let output = fft.make_output_vec();
        Self {
            rate,
            window: lean(SIZE, 0.5),
            lean_window: lean(SIZE, TAIL),
            low_window: lean(LOW_SIZE, TAIL),
            low_input: low_fft.make_input_vec(),
            low_output: low_fft.make_output_vec(),
            low_peak: Peak { db: FLOOR_DB },
            fft,
            low_fft,
            ring: vec![0.0; LOW_SIZE],
            write: 0,
            pending: 0,
            input,
            output,
            peaks: [Peak { db: FLOOR_DB }; BANDS],
            level_peak: Peak { db: FLOOR_DB },
            fine_peak: Peak { db: FLOOR_DB },
            prev_log: vec![0.0; SIZE / 2 + 1],
            flux_mean: 0.0,
            flux_var: 0.0,
            since_onset: 1.0,
            frame: Frame::default(),
        }
    }

    pub fn set_rate(&mut self, rate: f32) {
        if rate > 0.0 {
            self.rate = rate;
        }
    }

    /// Takes mono samples; returns the newest frame if a step was analysed.
    pub fn push(&mut self, samples: &[f32]) -> Option<Frame> {
        let mut analysed = false;
        for &s in samples {
            self.ring[self.write] = s;
            self.write = (self.write + 1) % LOW_SIZE;
            self.pending += 1;
            if self.pending >= HOP {
                self.pending = 0;
                self.analyse();
                analysed = true;
            }
        }
        analysed.then_some(self.frame)
    }

    fn analyse(&mut self) {
        let dt = HOP as f32 / self.rate;
        // The newest SIZE samples of the ring.
        for i in 0..SIZE {
            self.input[i] = self.ring[(self.write + LOW_SIZE - SIZE + i) % LOW_SIZE] * self.window[i];
        }
        if self.fft.process(&mut self.input, &mut self.output).is_err() {
            return;
        }
        // Amplitude 1.0 of a sine reads 0 dB: the windows halve it.
        let norm = 4.0 / SIZE as f32;
        let bin_hz = self.rate / SIZE as f32;
        let power: Vec<f32> = self.output.iter().map(|c| c.norm_sqr() * norm * norm).collect();

        // The same samples through the lean window, for the fine bands,
        // which must not lag. The bands, onsets and brightness keep the
        // symmetric window: the lean one's steep edge makes a steady tone
        // flicker, which reads as onsets.
        for i in 0..SIZE {
            self.input[i] = self.ring[(self.write + LOW_SIZE - SIZE + i) % LOW_SIZE] * self.lean_window[i];
        }
        if self.fft.process(&mut self.input, &mut self.output).is_err() {
            return;
        }
        let lean_power: Vec<f32> = self.output.iter().map(|c| c.norm_sqr() * norm * norm).collect();

        let mut bands = [0.0f32; BANDS];
        for (b, band) in bands.iter_mut().enumerate() {
            let lo = ((EDGES[b] / bin_hz).floor() as usize).max(1);
            let hi = ((EDGES[b + 1] / bin_hz).ceil() as usize).clamp(lo + 1, power.len());
            let p: f32 = power[lo..hi].iter().sum();
            let db = 10.0 * (p + 1e-12).log10();
            let peak = self.peaks[b].follow(db, dt, 3.0);
            *band = if db < FLOOR_DB {
                0.0
            } else {
                ((db - peak) / RANGE_DB + 1.0).clamp(0.0, 1.0)
            };
        }

        // The fine bands, tilted up 3 dB an octave: music has far more
        // energy low than high, and the ring should show both.
        let mut fine_db = [FLOOR_DB; FINE];
        let span = (FINE_HZ.1 / FINE_HZ.0).log2();
        for (b, db) in fine_db.iter_mut().enumerate() {
            let f0 = FINE_HZ.0 * 2f32.powf(span * b as f32 / FINE as f32);
            let f1 = FINE_HZ.0 * 2f32.powf(span * (b + 1) as f32 / FINE as f32);
            let lo = ((f0 / bin_hz).floor() as usize).max(1);
            let hi = ((f1 / bin_hz).ceil() as usize).clamp(lo + 1, power.len());
            let p = lean_power[lo..hi].iter().sum::<f32>() / (hi - lo) as f32;
            *db = 10.0 * (p + 1e-12).log10() + 3.0 * (f0.sqrt() * f1.sqrt() / 1000.0).log2();
        }
        let fine = shaped(&fine_db, &mut self.fine_peak, dt, RING_DB);

        // The bass, from the longer window, read between its bins.
        for i in 0..LOW_SIZE {
            self.low_input[i] = self.ring[(self.write + i) % LOW_SIZE] * self.low_window[i];
        }
        let mut low_db = [FLOOR_DB; LOW];
        if self.low_fft.process(&mut self.low_input, &mut self.low_output).is_ok() {
            let norm = 4.0 / LOW_SIZE as f32;
            let low_bin = self.rate / LOW_SIZE as f32;
            let span = (LOW_HZ.1 / LOW_HZ.0).log2();
            for (b, db) in low_db.iter_mut().enumerate() {
                let hz = LOW_HZ.0 * 2f32.powf(span * b as f32 / (LOW - 1) as f32);
                let x = hz / low_bin;
                let i = (x.floor() as usize).min(self.low_output.len() - 2);
                let t = x - i as f32;
                let amp = (self.low_output[i].norm() * (1.0 - t) + self.low_output[i + 1].norm() * t) * norm;
                *db = 20.0 * (amp + 1e-9).log10();
            }
        }
        // The lean window smears a kick over the whole bass range, which
        // swelled the shape into an oval; raising each point against the
        // loudest brings back the lobes the channel shows.
        let low = sharpen(shaped(&low_db, &mut self.low_peak, dt, RING_DB), 3.0);

        let total: f32 = power[1..].iter().sum();
        let total_db = 10.0 * (total + 1e-12).log10();
        let peak = self.level_peak.follow(total_db, dt, 6.0);
        let level = if total_db < FLOOR_DB {
            0.0
        } else {
            ((total_db - peak) / RANGE_DB + 1.0).clamp(0.0, 1.0)
        };

        // Spectral centroid between 200 Hz and 6 kHz, on a log scale.
        let weighted: f32 = power
            .iter()
            .enumerate()
            .skip(1)
            .map(|(i, p)| i as f32 * bin_hz * p)
            .sum();
        let centroid = if total > 0.0 { weighted / total } else { 0.0 };
        let bright = ((centroid.max(1.0).log2() - 200f32.log2()) / (6000f32.log2() - 200f32.log2())).clamp(0.0, 1.0);

        // Onsets: the rise of the log spectrum against its running mean and
        // spread; at most one every 120 ms.
        let top = ((8000.0 / bin_hz) as usize).min(power.len());
        let mut flux = 0.0;
        for (p, prev) in power[1..top].iter().zip(&mut self.prev_log[1..top]) {
            let l = (p + 1e-10).log10();
            flux += (l - *prev).max(0.0);
            *prev = l;
        }
        flux /= top as f32;
        let k = 1.0 - (-dt / 1.0f32).exp();
        let deviation = flux - self.flux_mean;
        self.flux_mean += k * deviation;
        self.flux_var += k * (deviation * deviation - self.flux_var);
        self.since_onset += dt;
        let threshold = self.flux_mean + 1.5 * self.flux_var.sqrt();
        let onset = flux > threshold && self.since_onset > 0.12 && level > 0.1;
        if onset {
            self.since_onset = 0.0;
        }

        let f = &mut self.frame;
        let attack = 1.0 - (-dt / 0.01f32).exp();
        let release = 1.0 - (-dt / 0.25f32).exp();
        for (smooth, &v) in f.bands.iter_mut().zip(&bands) {
            *smooth += (v - *smooth) * if v > *smooth { attack } else { release };
        }
        // The ring spectra rise at once and fall within about 60 ms: the
        // channels' shapes change completely within 100 ms.
        let fall = 1.0 - (-dt / 0.06f32).exp();
        for (smooth, &v) in f.fine.iter_mut().zip(&fine).chain(f.low.iter_mut().zip(&low)) {
            *smooth = if v > *smooth { v } else { *smooth + (v - *smooth) * fall };
        }
        f.level += (level - f.level) * if level > f.level { attack } else { release };
        f.brightness += (bright - f.brightness) * (1.0 - (-dt / 0.5f32).exp());
        f.onset = if onset { 1.0 } else { f.onset * (-dt / 0.25f32).exp() };
    }
}

/// A window that rises slowly and falls fast at its newest end. A Hann
/// window weighs the newest samples near zero, so a kick only counted fully
/// once it reached the middle: 43 ms late in the bass window. This one puts
/// the weight `tail` of the window from the end; `lean(n, 0.5)` is Hann.
fn lean(n: usize, tail: f32) -> Vec<f32> {
    let fall = ((n as f32 * tail) as usize).max(1);
    let rise = n - fall;
    let w: Vec<f32> = (0..n)
        .map(|i| {
            let x = if i < rise {
                std::f32::consts::FRAC_PI_2 * i as f32 / rise as f32
            } else {
                std::f32::consts::FRAC_PI_2 * (1.0 + (i - rise) as f32 / fall as f32)
            };
            x.sin().powi(2)
        })
        .collect();
    // Scaled so a sine of amplitude 1 reads 0 dB, as with the Hann window.
    let sum: f32 = w.iter().sum();
    w.iter().map(|v| v * n as f32 / 2.0 / sum).collect()
}

/// Levels in dB against their shared recent peak, read on a dB scale
/// `range` deep and then squared. A dB scale rises as soon as a hit starts:
/// a kick a quarter of the way in (-12 dB) already reads about half, where a
/// linear scale read a quarter and looked late (Feishin draws in dB too).
/// The square keeps what lies 25 dB or more under the peak near zero, so
/// the shapes still rest between hits.
fn shaped<const N: usize>(db: &[f32; N], peak: &mut Peak, dt: f32, range: f32) -> [f32; N] {
    let loudest = db.iter().copied().fold(FLOOR_DB, f32::max);
    let top = peak.follow(loudest, dt, 3.0);
    db.map(|d| {
        if d < FLOOR_DB {
            return 0.0;
        }
        ((d - top) / range + 1.0).clamp(0.0, 1.0).powi(2)
    })
}

/// Scales each value by its share of the loudest, raised to `power`: the
/// loudest stays, the rest fall back.
fn sharpen<const N: usize>(v: [f32; N], power: f32) -> [f32; N] {
    let top = v.iter().copied().fold(0.0, f32::max);
    if top <= 0.0 {
        return v;
    }
    v.map(|x| x * (x / top).powf(power))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tone(hz: f32, seconds: f32, amp: f32) -> Vec<f32> {
        (0..(48000.0 * seconds) as usize)
            .map(|i| amp * (2.0 * std::f32::consts::PI * hz * i as f32 / 48000.0).sin())
            .collect()
    }

    fn loudest(f: &Frame) -> usize {
        (0..BANDS).max_by(|a, b| f.bands[*a].total_cmp(&f.bands[*b])).unwrap()
    }

    #[test]
    fn a_tone_lights_its_band() {
        for (hz, band) in [
            (40.0, 0),
            (120.0, 1),
            (350.0, 2),
            (1000.0, 3),
            (3000.0, 4),
            (10000.0, 5),
        ] {
            let mut a = Analyzer::new(48000.0);
            let f = a.push(&tone(hz, 1.0, 0.5)).unwrap();
            // A neighbour may tie: each band is measured against its own peak.
            assert!(f.bands[band] >= f.bands[loudest(&f)] - 0.01, "{hz} Hz: {:?}", f.bands);
            assert!(f.bands[band] > 0.9, "{hz} Hz: {:?}", f.bands);
        }
    }

    #[test]
    fn quiet_music_reads_as_loud_as_loud_music() {
        let mut loud = Analyzer::new(48000.0);
        let mut quiet = Analyzer::new(48000.0);
        let l = loud.push(&tone(1000.0, 2.0, 0.8)).unwrap();
        let q = quiet.push(&tone(1000.0, 2.0, 0.02)).unwrap();
        assert!((l.bands[3] - q.bands[3]).abs() < 0.05, "{:?} vs {:?}", l.bands, q.bands);
    }

    #[test]
    fn silence_settles_to_nothing() {
        let mut a = Analyzer::new(48000.0);
        a.push(&tone(1000.0, 1.0, 0.5));
        let f = a.push(&vec![0.0; 96000]).unwrap();
        assert!(f.bands.iter().all(|&b| b < 0.01) && f.level < 0.01, "{f:?}");
    }

    #[test]
    fn hits_are_onsets_and_a_steady_tone_is_not() {
        let mut a = Analyzer::new(48000.0);
        let steady = tone(440.0, 2.0, 0.3);
        a.push(&steady[..48000]);
        let mut onsets = 0;
        for chunk in steady[48000..].chunks(HOP) {
            if a.push(chunk).is_some_and(|f| f.onset == 1.0) {
                onsets += 1;
            }
        }
        assert_eq!(onsets, 0, "a steady tone has no onsets");

        // A click track: short noise bursts every half second over quiet.
        let mut a = Analyzer::new(48000.0);
        let mut seed = 1u32;
        let mut clicks = vec![0.0f32; 48000 * 3];
        for start in (0..clicks.len()).step_by(24000) {
            for s in clicks.iter_mut().skip(start).take(1200) {
                seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                *s = (seed >> 9) as f32 / (1u32 << 23) as f32 - 0.5;
            }
        }
        let mut onsets = 0;
        for chunk in clicks.chunks(HOP) {
            if a.push(chunk).is_some_and(|f| f.onset == 1.0) {
                onsets += 1;
            }
        }
        assert!((5..=7).contains(&onsets), "6 clicks, {onsets} onsets");
    }

    #[test]
    fn the_ring_peaks_where_the_tone_is() {
        let mut a = Analyzer::new(48000.0);
        let f = a.push(&tone(1000.0, 1.0, 0.5)).unwrap();
        let top = (0..FINE).max_by(|x, y| f.fine[*x].total_cmp(&f.fine[*y])).unwrap();
        // 1 kHz lies 3.3 of 6.3 octaves above 100 Hz.
        assert!((15..=18).contains(&top), "band {top}: {:?}", f.fine);
        assert!(f.fine[2] < 0.2 && f.fine[30] < 0.2, "{:?}", f.fine);
        assert_eq!(f.encode().split(',').count(), BANDS + 3 + FINE + LOW);
    }

    #[test]
    fn the_bass_spectrum_peaks_at_the_bass_note() {
        let mut a = Analyzer::new(48000.0);
        let f = a.push(&tone(80.0, 1.0, 0.5)).unwrap();
        let top = (0..LOW).max_by(|x, y| f.low[*x].total_cmp(&f.low[*y])).unwrap();
        // 80 Hz lies 1.4 of 2.4 octaves above 30 Hz.
        assert!((16..=20).contains(&top), "point {top}: {:?}", f.low);
        assert!(f.low[0] < 0.1 && f.low[31] < 0.1, "{:?}", f.low);
    }

    #[test]
    fn brightness_follows_the_pitch() {
        let mut low = Analyzer::new(48000.0);
        let mut high = Analyzer::new(48000.0);
        let l = low.push(&tone(150.0, 2.0, 0.5)).unwrap();
        let h = high.push(&tone(5000.0, 2.0, 0.5)).unwrap();
        assert!(
            l.brightness < 0.15 && h.brightness > 0.85,
            "{} {}",
            l.brightness,
            h.brightness
        );
    }

    /// Prints every frame of a raw mono f32 48 kHz file (PRISM_DUMP), for
    /// tuning against reference videos.
    #[test]
    #[ignore]
    fn dump() {
        let path = std::env::var("PRISM_DUMP").unwrap();
        let bytes = std::fs::read(path).unwrap();
        let samples: Vec<f32> = bytes
            .as_chunks::<4>()
            .0
            .iter()
            .map(|b| f32::from_le_bytes(*b))
            .collect();
        let mut a = Analyzer::new(48000.0);
        for (n, chunk) in samples.chunks(HOP).enumerate() {
            if let Some(f) = a.push(chunk) {
                println!("{:.4},{}", ((n + 1) * HOP) as f32 / 48000.0, f.encode());
            }
        }
    }

    /// How long after a kick starts the bass spectrum shows it, in ms.
    fn kick_delay(threshold: f32) -> f32 {
        let mut a = Analyzer::new(48000.0);
        // A second of steady music first, so the peak follower is settled.
        // Two seconds of the same kick every half second, so the peak
        // follower knows how loud a kick is.
        let kick = |x: f32| (2.0 * std::f32::consts::PI * 60.0 * x).sin() * (-x * 8.0).exp() * 0.9;
        let song: Vec<f32> = (0..96000).map(|i| kick((i % 24000) as f32 / 48000.0)).collect();
        a.push(&song);
        let start = 96000;
        let mut t = start;
        loop {
            let chunk: Vec<f32> = (t..t + HOP).map(|i| kick((i - start) as f32 / 48000.0)).collect();
            t += HOP;
            let f = a.push(&chunk).unwrap();
            let top = f.low.iter().copied().fold(0.0, f32::max);
            if top >= threshold || t - start > 48000 {
                return (t - start) as f32 / 48.0;
            }
        }
    }

    #[test]
    #[ignore]
    fn print_kick_delay() {
        for th in [0.25, 0.5, 0.8] {
            println!("kick reaches {th}: {} ms", kick_delay(th));
        }
    }
}
