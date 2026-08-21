use std::{
    fs::File,
    io::{BufRead, BufReader, Read, Seek, SeekFrom},
    path::Path,
};

use serde::Serialize;

use crate::error::{Result, SplatError};

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct GaussianPlyInfo {
    pub file_size: u64,
    pub splat_count: u64,
    pub header: String,
}

/// Parse the binary PLY header that Brush writes. We only need the splat count and the
/// total file size to populate project metadata; we don't decode the Gaussian attributes.
pub fn inspect_gaussian_ply(path: &Path) -> Result<GaussianPlyInfo> {
    if !path.is_file() {
        return Err(SplatError::InvalidPath(path.to_path_buf()));
    }
    let file = File::open(path)?;
    let file_size = file.metadata()?.len();
    let mut reader = BufReader::new(file);
    let mut header = String::new();
    loop {
        let mut line = String::new();
        let bytes = reader.read_line(&mut line)?;
        if bytes == 0 {
            return Err(SplatError::Process(
                "PLY 文件在读取到 end_header 前结束".into(),
            ));
        }
        if line.trim_end() == "end_header" {
            header.push_str(&line);
            break;
        }
        header.push_str(&line);
        if header.len() > 64 * 1024 {
            return Err(SplatError::Process("PLY 头部超过 64KB，疑似格式异常".into()));
        }
    }
    let splat_count = header
        .lines()
        .find_map(|line| {
            let trimmed = line.trim();
            trimmed
                .strip_prefix("element ")
                .and_then(|rest| rest.strip_suffix(" vertex").or_else(|| rest.strip_suffix(" vertex ")))
                .and_then(|rest| rest.split_whitespace().last())
                .and_then(|value| value.parse::<u64>().ok())
                .or_else(|| {
                    if let Some(rest) = trimmed.strip_prefix("element ") {
                        if let Some(value) = rest.split_whitespace().nth(1) {
                            if let Some(next) = rest.split_whitespace().nth(2) {
                                if next.eq_ignore_ascii_case("vertex") {
                                    return value.parse::<u64>().ok();
                                }
                            }
                        }
                    }
                    None
                })
        })
        .unwrap_or(0);
    Ok(GaussianPlyInfo {
        file_size,
        splat_count,
        header,
    })
}

/// Confirm the file begins with `ply\n` magic before opening it elsewhere (e.g. in the Brush
/// viewer). Returns the file size as a side-effect so callers can fail fast on tiny files.
pub fn verify_ply_magic(path: &Path) -> Result<u64> {
    let mut file = File::open(path)?;
    file.seek(SeekFrom::Start(0))?;
    let mut buf = [0u8; 4];
    file.read_exact(&mut buf)?;
    if &buf != b"ply\n" && &buf[..3] != b"ply" {
        return Err(SplatError::Process("文件不是合法 PLY：缺少 ply 魔数".into()));
    }
    Ok(file.metadata()?.len())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    fn write_ply(dir: &Path) -> std::path::PathBuf {
        let path = dir.join("sample.ply");
        let mut file = File::create(&path).unwrap();
        writeln!(file, "ply").unwrap();
        writeln!(file, "format binary_little_endian 1.0").unwrap();
        writeln!(file, "element vertex 42").unwrap();
        writeln!(file, "property float x").unwrap();
        writeln!(file, "end_header").unwrap();
        file.write_all(&[0u8; 16]).unwrap();
        path
    }

    #[test]
    fn inspects_splat_count_and_size() {
        let temp = tempfile::tempdir().unwrap();
        let path = write_ply(temp.path());
        let info = inspect_gaussian_ply(&path).unwrap();
        assert_eq!(info.splat_count, 42);
        assert!(info.file_size > 0);
        assert!(info.header.starts_with("ply"));
    }

    #[test]
    fn rejects_missing_file() {
        let path = std::path::PathBuf::from("C:\\does-not-exist.ply");
        assert!(inspect_gaussian_ply(&path).is_err());
    }
}
