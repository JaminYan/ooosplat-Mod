use std::{io::Read, path::Path};

use serde::Serialize;

use crate::error::{Result, SplatError};

/// 注册率 >= 80% 视为质量良好。
pub const GOOD_REGISTERED_RATIO: f64 = 0.80;
/// 注册率 >= 50% 视为可接受（低于该值判定为失败）。
pub const WARNING_REGISTERED_RATIO: f64 = 0.50;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum ReconstructionQuality {
    Good,
    Warning,
    Failed,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ReconstructionReport {
    pub quality: ReconstructionQuality,
    pub input_images: u64,
    pub registered_images: u64,
    pub registered_ratio: f64,
    pub points_3d: u64,
}

pub struct ReconstructionValidator;

impl ReconstructionValidator {
    /// Inspect the COLMAP sparse model in `model_dir` and report how many of the input
    /// images in `frames_dir` were registered.
    ///
    /// COLMAP 4.1 的 mapper 默认输出二进制模型（cameras.bin / images.bin /
    /// points3D.bin），文件头部即记录数量（u64 LE）。注册率低于 50% 视为失败。
    pub fn validate(frames_dir: &Path, model_dir: &Path) -> Result<ReconstructionReport> {
        let cameras = model_dir.join("cameras.bin");
        let images = model_dir.join("images.bin");
        let points = model_dir.join("points3D.bin");
        for path in [&cameras, &images, &points] {
            if !path.is_file() || path.metadata()?.len() <= 8 {
                return Err(SplatError::Process(format!(
                    "稀疏重建输出不完整：{}",
                    path.display()
                )));
            }
        }
        let input_images = count_jpegs(frames_dir)?;
        let registered_images = read_colmap_count(&images)?;
        let points_3d = read_colmap_count(&points)?;
        if input_images == 0 || registered_images == 0 || points_3d == 0 {
            return Err(SplatError::Process(
                "稀疏重建没有可用的注册图像或三维点".into(),
            ));
        }
        let registered_ratio = registered_images as f64 / input_images as f64;
        let quality = if registered_ratio >= GOOD_REGISTERED_RATIO {
            ReconstructionQuality::Good
        } else if registered_ratio >= WARNING_REGISTERED_RATIO {
            ReconstructionQuality::Warning
        } else {
            ReconstructionQuality::Failed
        };
        Ok(ReconstructionReport {
            quality,
            input_images,
            registered_images,
            registered_ratio,
            points_3d,
        })
    }
}

fn count_jpegs(directory: &Path) -> Result<u64> {
    let mut count = 0u64;
    for entry in std::fs::read_dir(directory)? {
        let entry = entry?;
        let path = entry.path();
        if path
            .extension()
            .is_some_and(|ext| ext.eq_ignore_ascii_case("jpg") || ext.eq_ignore_ascii_case("jpeg"))
        {
            count += 1;
        }
    }
    Ok(count)
}

/// COLMAP 二进制模型文件头部即记录数量（u64 小端）。
fn read_colmap_count(path: &Path) -> Result<u64> {
    let mut file = std::fs::File::open(path)?;
    let mut bytes = [0_u8; 8];
    file.read_exact(&mut bytes)?;
    Ok(u64::from_le_bytes(bytes))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn write_jpegs(dir: &Path, count: usize) {
        std::fs::create_dir_all(dir).unwrap();
        for index in 0..count {
            let path = dir.join(format!("frame_{index:06}.jpg"));
            std::fs::write(path, [0u8; 4]).unwrap();
        }
    }

    /// 写入与 COLMAP 二进制输出一致的最小模型（头部数量 + 非空 cameras 文件）。
    fn write_bin_model(dir: &Path, images: u64, points: u64) {
        std::fs::create_dir_all(dir).unwrap();
        std::fs::write(dir.join("cameras.bin"), vec![0u8; 16]).unwrap();
        let mut image_bytes = images.to_le_bytes().to_vec();
        image_bytes.extend_from_slice(&[0u8; 16]); // 真实文件头部之后还有数据
        std::fs::write(dir.join("images.bin"), image_bytes).unwrap();
        let mut point_bytes = points.to_le_bytes().to_vec();
        point_bytes.extend_from_slice(&[0u8; 16]);
        std::fs::write(dir.join("points3D.bin"), point_bytes).unwrap();
    }

    #[test]
    fn good_quality_when_registration_is_high() {
        let temp = tempfile::tempdir().unwrap();
        let frames = temp.path().join("frames");
        let model = temp.path().join("model");
        write_jpegs(&frames, 10);
        write_bin_model(&model, 9, 5);
        let report = ReconstructionValidator::validate(&frames, &model).unwrap();
        assert_eq!(report.quality, ReconstructionQuality::Good);
        assert_eq!(report.input_images, 10);
        assert_eq!(report.registered_images, 9);
        assert_eq!(report.points_3d, 5);
    }

    #[test]
    fn failed_when_registration_below_half() {
        let temp = tempfile::tempdir().unwrap();
        let frames = temp.path().join("frames");
        let model = temp.path().join("model");
        write_jpegs(&frames, 10);
        write_bin_model(&model, 1, 1);
        let report = ReconstructionValidator::validate(&frames, &model).unwrap();
        assert_eq!(report.quality, ReconstructionQuality::Failed);
    }

    #[test]
    fn rejects_incomplete_binary_model() {
        let temp = tempfile::tempdir().unwrap();
        let frames = temp.path().join("frames");
        let model = temp.path().join("model");
        write_jpegs(&frames, 10);
        std::fs::create_dir_all(&model).unwrap();
        // 缺少 cameras.bin，应判为输出不完整。
        std::fs::write(model.join("images.bin"), 9u64.to_le_bytes()).unwrap();
        std::fs::write(model.join("points3D.bin"), 5u64.to_le_bytes()).unwrap();
        assert!(ReconstructionValidator::validate(&frames, &model).is_err());
    }
}
