use std::{
    ffi::OsString,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

use crate::{
    error::{Result, SplatError},
    presets::QualityPreset,
    process::{ProcessManager, ProcessObserver, ProcessSpec},
    reconstruction::ply::inspect_gaussian_ply,
};

pub fn require_verified_cli(executable: &Path) -> Result<()> {
    if executable.is_file() {
        Ok(())
    } else {
        Err(SplatError::EngineMissing(executable.display().to_string()))
    }
}

fn viewer_command(executable: &Path, ply: &Path) -> Command {
    let mut command = Command::new(executable);
    command
        .arg("--with-viewer")
        .arg(ply)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null());
    if let Some(directory) = executable.parent() {
        command.current_dir(directory);
    }
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        command.creation_flags(CREATE_NO_WINDOW);
    }
    command
}

/// 启动 Brush 内置的 3D 查看器并加载指定 PLY。
///
/// 调用 `brush_app --with-viewer <ply>`，独立于训练流程之外，使用本地 `tokio::task::spawn_blocking`
/// 派发以避免阻塞主线程。
pub fn open_viewer(executable: &Path, ply: &Path) -> Result<()> {
    require_verified_cli(executable)?;
    // 先校验 PLY 文件结构，确保不会让查看器加载非法内容。
    inspect_gaussian_ply(ply)?;
    viewer_command(executable, ply)
        .spawn()
        .map(|_| ())
        .map_err(|error| SplatError::EngineStart {
            engine: "Brush 3D 查看器".into(),
            detail: error.to_string(),
        })
}

pub async fn train(
    executable: &Path,
    dataset: &Path,
    output_directory: &Path,
    preset: &QualityPreset,
    log_path: PathBuf,
    manager: &ProcessManager,
    observer: Option<ProcessObserver>,
) -> Result<PathBuf> {
    tokio::fs::create_dir_all(output_directory).await?;
    let candidate = output_directory.join("final.ply.tmp");
    if candidate.exists() {
        tokio::fs::remove_file(&candidate).await?;
    }
    let output = manager
        .run(ProcessSpec {
            executable: executable.to_path_buf(),
            args: vec![
                OsString::from("--total-steps"),
                preset.brush_iterations.to_string().into(),
                OsString::from("--max-resolution"),
                preset.brush_max_resolution.to_string().into(),
                OsString::from("--export-every"),
                preset.brush_iterations.to_string().into(),
                OsString::from("--export-path"),
                output_directory.into(),
                OsString::from("--export-name"),
                OsString::from("final.ply.tmp"),
                dataset.into(),
            ],
            working_directory: Some(output_directory.to_path_buf()),
            log_path: Some(log_path),
            observer,
        })
        .await?;
    if output.cancelled {
        return Err(SplatError::Cancelled);
    }
    if !output.success {
        return Err(SplatError::Process(format!(
            "Brush 退出码 {:?}",
            output.exit_code
        )));
    }
    let candidate = if candidate.is_file() {
        candidate
    } else {
        let alternate = output_directory.join("final.ply.tmp.ply");
        if alternate.is_file() {
            alternate
        } else {
            candidate
        }
    };
    if !candidate.is_file() {
        return Err(SplatError::Process(format!(
            "Brush 未生成预期文件：{}",
            candidate.display()
        )));
    }
    Ok(candidate)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn viewer_command_passes_the_ply_as_one_unicode_argument() {
        let executable = Path::new(r"C:\引擎 目录\brush_app.exe");
        let ply = Path::new(r"D:\项目 甲\最终模型.ply");
        let command = viewer_command(executable, ply);

        assert_eq!(command.get_program(), executable.as_os_str());
        assert_eq!(
            command.get_args().collect::<Vec<_>>(),
            vec![std::ffi::OsStr::new("--with-viewer"), ply.as_os_str()]
        );
        assert_eq!(command.get_current_dir(), executable.parent());
    }
}