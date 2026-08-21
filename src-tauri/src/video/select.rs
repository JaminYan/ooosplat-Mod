use std::{fs, path::Path};

use image::{imageops::FilterType, DynamicImage, GrayImage};

use crate::error::{Result, SplatError};

const PHASH_SIZE: u32 = 32;
const PHASH_LOW_FREQUENCIES: usize = 8;
const PHASH_DISTANCE_THRESHOLD: u32 = 8;
const SHARPNESS_SIZE: u32 = 256;

#[derive(Debug, Clone, Copy, Default)]
pub struct FrameSelectionReport {
    pub candidates: u64,
    pub retained: u64,
    pub removed_near_duplicates: u64,
}

#[derive(Debug)]
struct Candidate {
    path: std::path::PathBuf,
    hash: u64,
    sharpness: f64,
}

/// Keep one sharp representative from every contiguous near-duplicate run.
/// Files are named sequentially by FFmpeg, so source order is preserved.
pub fn select_useful_frames(directory: &Path) -> Result<FrameSelectionReport> {
    select_useful_frames_with_progress(directory, |_, _| {})
}

/// Same selection algorithm as [`select_useful_frames`], with a callback for
/// candidate-level progress reporting.
pub fn select_useful_frames_with_progress(
    directory: &Path,
    mut on_progress: impl FnMut(u64, u64),
) -> Result<FrameSelectionReport> {
    let mut paths = fs::read_dir(directory)?
        .filter_map(|entry| entry.ok().map(|entry| entry.path()))
        .filter(|path| {
            path.extension()
                .is_some_and(|ext| ext.eq_ignore_ascii_case("jpg"))
        })
        .collect::<Vec<_>>();
    paths.sort();
    if paths.is_empty() {
        return Err(SplatError::Process("没有可供筛选的 JPEG 画面".into()));
    }

    let candidates = paths.len() as u64;
    let mut retained: Option<Candidate> = None;
    let mut removed = 0;
    for (index, path) in paths.into_iter().enumerate() {
        let image = image::open(&path).map_err(|error| {
            SplatError::Process(format!("无法读取抽帧 {}：{error}", path.display()))
        })?;
        let candidate = Candidate {
            hash: perceptual_hash(&image),
            sharpness: laplacian_variance(&image),
            path,
        };
        match retained.take() {
            None => retained = Some(candidate),
            Some(previous)
                if hamming_distance(previous.hash, candidate.hash) <= PHASH_DISTANCE_THRESHOLD =>
            {
                let (keep, discard) = if candidate.sharpness > previous.sharpness {
                    (candidate, previous)
                } else {
                    (previous, candidate)
                };
                fs::remove_file(&discard.path)?;
                removed += 1;
                retained = Some(keep);
            }
            Some(_previous) => retained = Some(candidate),
        }
        on_progress(index as u64 + 1, candidates);
    }
    Ok(FrameSelectionReport {
        candidates,
        retained: candidates - removed,
        removed_near_duplicates: removed,
    })
}

fn perceptual_hash(image: &DynamicImage) -> u64 {
    let gray = image
        .resize_exact(PHASH_SIZE, PHASH_SIZE, FilterType::Triangle)
        .to_luma8();
    let mut coefficients = [0.0; PHASH_LOW_FREQUENCIES * PHASH_LOW_FREQUENCIES];
    let mut cosine = [[0.0; PHASH_LOW_FREQUENCIES]; PHASH_SIZE as usize];
    for (x, row) in cosine.iter_mut().enumerate() {
        for (frequency, value) in row.iter_mut().enumerate() {
            *value = (std::f64::consts::PI * (2.0 * x as f64 + 1.0) * frequency as f64
                / (2.0 * f64::from(PHASH_SIZE)))
            .cos();
        }
    }
    for v in 0..PHASH_LOW_FREQUENCIES {
        for u in 0..PHASH_LOW_FREQUENCIES {
            let mut sum = 0.0;
            for y in 0..PHASH_SIZE {
                for x in 0..PHASH_SIZE {
                    let pixel = f64::from(gray.get_pixel(x, y)[0]);
                    sum += pixel * cosine[x as usize][u] * cosine[y as usize][v];
                }
            }
            coefficients[v * PHASH_LOW_FREQUENCIES + u] = sum;
        }
    }
    let mut frequencies = coefficients[1..].to_vec();
    frequencies.sort_by(|left, right| left.total_cmp(right));
    let median = frequencies[frequencies.len() / 2];
    coefficients
        .iter()
        .enumerate()
        .skip(1)
        .fold(0_u64, |hash, (bit, value)| {
            hash | (u64::from(*value > median) << (bit - 1))
        })
}

fn laplacian_variance(image: &DynamicImage) -> f64 {
    let gray = image
        .resize(SHARPNESS_SIZE, SHARPNESS_SIZE, FilterType::Triangle)
        .to_luma8();
    variance_of_laplacian(&gray)
}

fn variance_of_laplacian(gray: &GrayImage) -> f64 {
    if gray.width() < 3 || gray.height() < 3 {
        return 0.0;
    }
    let mut count = 0.0;
    let mut sum = 0.0;
    let mut squared_sum = 0.0;
    for y in 1..gray.height() - 1 {
        for x in 1..gray.width() - 1 {
            let center = f64::from(gray.get_pixel(x, y)[0]);
            let value = f64::from(gray.get_pixel(x - 1, y)[0])
                + f64::from(gray.get_pixel(x + 1, y)[0])
                + f64::from(gray.get_pixel(x, y - 1)[0])
                + f64::from(gray.get_pixel(x, y + 1)[0])
                - 4.0 * center;
            count += 1.0;
            sum += value;
            squared_sum += value * value;
        }
    }
    squared_sum / count - (sum / count).powi(2)
}

fn hamming_distance(left: u64, right: u64) -> u32 {
    (left ^ right).count_ones()
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn laplacian_prefers_edges_over_a_flat_image() {
        let flat = GrayImage::from_pixel(16, 16, image::Luma([128]));
        let detailed = GrayImage::from_fn(16, 16, |x, _| {
            image::Luma([if x % 2 == 0 { 0 } else { 255 }])
        });
        assert!(variance_of_laplacian(&detailed) > variance_of_laplacian(&flat));
    }
    #[test]
    fn hamming_distance_counts_changed_bits() {
        assert_eq!(hamming_distance(0b1010, 0b0011), 2);
    }
}
