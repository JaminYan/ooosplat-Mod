use std::{
    ffi::OsString,
    path::{Path, PathBuf},
};

use crate::{
    engines::FfmpegHwAccel,
    error::{Result, SplatError},
    process::{ProcessManager, ProcessObserver, ProcessSpec},
    video::FramePlan,
};

pub async fn extract_uniform_frames(
    executable: &Path,
    input: &Path,
    output_directory: &Path,
    plan: &FramePlan,
    hw_accel: FfmpegHwAccel,
    log_path: Option<PathBuf>,
    process_manager: &ProcessManager,
    observer: Option<ProcessObserver>,
) -> Result<u64> {
    if !input.is_file() {
        return Err(SplatError::InvalidPath(input.to_path_buf()));
    }
    tokio::fs::create_dir_all(output_directory).await?;
    let mut entries = tokio::fs::read_dir(output_directory).await?;
    while let Some(entry) = entries.next_entry().await? {
        let is_jpeg = entry
            .path()
            .extension()
            .is_some_and(|ext| ext.eq_ignore_ascii_case("jpg"));
        if is_jpeg {
            return Err(SplatError::Process(
                "抽帧目录中已有 JPEG；为避免混用残缺结果，任务已停止".into(),
            ));
        }
    }
    let filter = format!(
        "fps={:.8},scale='min(1920,iw)':'min(1920,ih)':force_original_aspect_ratio=decrease",
        plan.sampling_fps,
    );
    let output_pattern = output_directory.join("frame_%06d.jpg");
    let mut args: Vec<OsString> = Vec::with_capacity(16);
    args.push(OsString::from("-hide_banner"));
    args.push(OsString::from("-nostdin"));
    args.push(OsString::from("-nostats"));
    // Hardware-accelerated decoding flags come before `-i` so the input is
    // decoded onto the GPU. Output encoding (`mjpeg`) always stays on the CPU
    // because FFmpeg does not expose GPU JPEG encoders.
    push_hwaccel_args(&mut args, hw_accel);
    args.push(OsString::from("-y"));
    args.push(OsString::from("-i"));
    args.push(input.as_os_str().to_owned());
    args.push(OsString::from("-vf"));
    args.push(OsString::from(filter));
    args.push(OsString::from("-q:v"));
    args.push(OsString::from("2"));
    args.push(OsString::from("-start_number"));
    args.push(OsString::from("1"));
    args.push(OsString::from("-progress"));
    args.push(OsString::from("pipe:1"));
    args.push(output_pattern.as_os_str().to_owned());
    let output = process_manager
        .run(ProcessSpec {
            executable: executable.to_path_buf(),
            args,
            working_directory: output_directory.parent().map(Path::to_path_buf),
            log_path,
            observer,
        })
        .await?;
    if output.cancelled {
        return Err(SplatError::Cancelled);
    }
    if !output.success {
        return Err(SplatError::Process(format!(
            "FFmpeg 退出码 {:?}",
            output.exit_code
        )));
    }
    let mut count = 0;
    let mut entries = tokio::fs::read_dir(output_directory).await?;
    while let Some(entry) = entries.next_entry().await? {
        if entry
            .path()
            .extension()
            .is_some_and(|ext| ext.eq_ignore_ascii_case("jpg"))
        {
            count += 1;
        }
    }
    if count == 0 {
        return Err(SplatError::Process("FFmpeg 未输出任何画面".into()));
    }
    Ok(count)
}

/// Inject hardware-acceleration decoding flags before the `-i` argument.
///
/// `Off` is the legacy CPU path (no extra args). `Auto` asks FFmpeg to pick
/// the best available runtime for the current system. `D3d11va` and `Cuda`
/// lock the choice to a specific Windows-friendly runtime. If the user's
/// hardware/runtime combination can't honour the requested mode the FFmpeg
/// invocation falls back to software decoding, so this never breaks
/// extraction outright.
fn push_hwaccel_args(args: &mut Vec<OsString>, mode: FfmpegHwAccel) {
    match mode {
        FfmpegHwAccel::Off => return,
        FfmpegHwAccel::Auto => {
            // Let FFmpeg pick the available runtime (d3d11va on Windows,
            // qsv on Intel, nvdec on NVIDIA, vaapi on Linux, etc.).
            args.push(OsString::from("-hwaccel"));
            args.push(OsString::from("auto"));
        }
        FfmpegHwAccel::D3d11va => {
            args.push(OsString::from("-hwaccel"));
            args.push(OsString::from("d3d11va"));
        }
        FfmpegHwAccel::Cuda => {
            args.push(OsString::from("-hwaccel"));
            args.push(OsString::from("cuda"));
            // Force the NVIDIA hardware decoder so FFmpeg does not silently
            // fall back to libavcodec if the input codec is not supported
            // by the generic `-hwaccel cuda` path.
            args.push(OsString::from("-c:v"));
            args.push(OsString::from("h264_cuvid"));
        }
    }
}