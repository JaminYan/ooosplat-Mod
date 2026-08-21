use crate::{
    engines::{
        self, brush, colmap, ffmpeg::extract_uniform_frames, ffprobe::probe_video, ColmapBackend,
        EngineKind, EnginePaths, FfmpegHwAccel,
    },
    error::{Result, SplatError},
    pipeline::{
        progress::stage_progress_range, EventKind, EventLevel, PipelineEngine, PipelineEvent,
        PipelineStage,
    },
    presets::Quality,
    process::{ProcessManager, ProcessObserver, ProcessUpdate},
    project::{
        FrameState, PipelineStateFile, ProjectManager, ProjectMetadata, ProjectOutput,
        ProjectPaths, ProjectStatus,
    },
    reconstruction::{
        ply::inspect_gaussian_ply,
        validator::{ReconstructionQuality, ReconstructionReport, ReconstructionValidator},
    },
    video::{
        select_useful_frames, FramePlan, FrameSelectionReport, FrameSelectionStrategy,
        UniformRatioFrameSelection, VideoInfo,
    },
};
use chrono::Utc;
use serde::Serialize;
use std::{
    path::{Path, PathBuf},
    sync::{
        atomic::{AtomicU64, Ordering},
        Arc,
    },
    time::Instant,
};
pub struct PreparedFrames {
    pub video: VideoInfo,
    pub plan: FramePlan,
    pub extracted_frames: u64,
    pub selection: FrameSelectionReport,
}
#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PipelineResult {
    pub project_id: String,
    pub project_path: PathBuf,
    pub final_ply: PathBuf,
    pub file_size: u64,
    pub splat_count: u64,
    pub input_images: u64,
    pub registered_images: u64,
    pub registered_ratio: f64,
    pub points_3d: u64,
    pub duration_ms: u64,
    pub completed_at: chrono::DateTime<Utc>,
    pub warning: Option<String>,
    pub logs_directory: PathBuf,
    pub colmap_backend: ColmapBackend,
}
#[derive(Clone)]
struct EventSink {
    emit: Arc<dyn Fn(PipelineEvent) + Send + Sync>,
    sequence: Arc<AtomicU64>,
    dispatch: Arc<std::sync::Mutex<()>>,
    started: Instant,
}
impl EventSink {
    #[allow(clippy::too_many_arguments)]
    fn send(
        &self,
        stage: PipelineStage,
        engine: Option<PipelineEngine>,
        kind: EventKind,
        level: EventLevel,
        stage_progress: Option<f32>,
        indeterminate: bool,
        message: impl Into<String>,
        current: Option<u64>,
        total: Option<u64>,
        unit: Option<&str>,
    ) {
        let (start, end) = stage_progress_range(stage);
        let progress = stage_progress
            .map(|value| start + (end - start) * value.clamp(0.0, 1.0))
            .unwrap_or(start);
        let _dispatch = self
            .dispatch
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        (self.emit)(PipelineEvent {
            sequence: self.sequence.fetch_add(1, Ordering::Relaxed) + 1,
            timestamp: Utc::now(),
            kind,
            level,
            stage,
            engine,
            progress,
            stage_progress: stage_progress.map(|value| value.clamp(0.0, 1.0) * 100.0),
            indeterminate,
            message: message.into(),
            current,
            total,
            unit: unit.map(str::to_owned),
            elapsed_ms: self.started.elapsed().as_millis() as u64,
        });
    }
    fn stage(&self, stage: PipelineStage, progress: f32, message: impl Into<String>) {
        self.send(
            stage,
            Some(PipelineEngine::System),
            EventKind::Stage,
            EventLevel::Info,
            Some(progress),
            false,
            message,
            None,
            None,
            None,
        );
    }
}
pub struct PipelineRunner {
    engines: EnginePaths,
    colmap_backend: ColmapBackend,
    ffmpeg_hw_accel: FfmpegHwAccel,
    process_manager: ProcessManager,
    events: EventSink,
}
impl PipelineRunner {
    pub fn new(
        engines: EnginePaths,
        colmap_backend: ColmapBackend,
        ffmpeg_hw_accel: FfmpegHwAccel,
        emit: impl Fn(PipelineEvent) + Send + Sync + 'static,
    ) -> Self {
        Self {
            engines,
            colmap_backend,
            ffmpeg_hw_accel,
            process_manager: ProcessManager::new(),
            events: EventSink {
                emit: Arc::new(emit),
                sequence: Arc::new(AtomicU64::new(0)),
                dispatch: Arc::new(std::sync::Mutex::new(())),
                started: Instant::now(),
            },
        }
    }
    pub fn cancel(&self) {
        self.process_manager.cancel();
    }
    pub fn colmap_backend(&self) -> ColmapBackend {
        self.colmap_backend
    }
    fn colmap_executable(&self) -> &Path {
        self.engines.colmap_for(self.colmap_backend)
    }
    pub async fn verify_pipeline_engines(&self) -> Result<()> {
        let statuses = self.engines.check_all().await;
        for required in [
            EngineKind::Ffmpeg,
            EngineKind::Ffprobe,
            EngineKind::Colmap,
            EngineKind::Brush,
        ] {
            let status = statuses
                .iter()
                .find(|status| status.kind == required)
                .expect("all engine kinds returned");
            if !status.exists {
                return Err(SplatError::EngineMissing(status.path.display().to_string()));
            }
            if !status.can_start {
                return Err(SplatError::EngineStart {
                    engine: format!("{required:?}"),
                    detail: status.detail.clone(),
                });
            }
        }
        match self.colmap_backend {
            ColmapBackend::Cpu => engines::require_cpu_colmap(&self.engines).await?,
            ColmapBackend::Cuda => engines::require_cuda_colmap(&self.engines).await?,
        }
        colmap::require_verified_cli(self.colmap_executable())?;
        brush::require_verified_cli(&self.engines.brush)
    }
    pub async fn prepare_frames(
        &self,
        input: &Path,
        quality: Quality,
        output: &Path,
        logs: Option<&Path>,
    ) -> Result<PreparedFrames> {
        self.events
            .stage(PipelineStage::ProbingVideo, 0.0, "正在读取视频信息");
        let video = probe_video(
            &self.engines.ffprobe,
            input,
            logs.map(|path| path.join("ffprobe.log")),
        )
        .await?;
        self.events.stage(
            PipelineStage::ProbingVideo,
            1.0,
            format!(
                "视频 {:.1} 秒 · {:.2} FPS · {}×{}",
                video.duration, video.fps, video.width, video.height
            ),
        );
        self.events
            .stage(PipelineStage::PlanningFrames, 0.0, "正在规划均匀抽帧");
        let plan = UniformRatioFrameSelection.create_plan(&video, &quality.preset());
        self.events.stage(
            PipelineStage::PlanningFrames,
            1.0,
            format!("预计提取 {} 帧", plan.estimated_frames),
        );
        self.events
            .stage(PipelineStage::ExtractingFrames, 0.0, "FFmpeg 开始提取画面");
        let observer = self.process_observer(
            PipelineStage::ExtractingFrames,
            PipelineEngine::Ffmpeg,
            Some(plan.estimated_frames),
            ObserverMode::Ffmpeg,
        );
        let extracted_frames = extract_uniform_frames(
            &self.engines.ffmpeg,
            input,
            output,
            &plan,
            self.ffmpeg_hw_accel,
            logs.map(|path| path.join("ffmpeg.log")),
            &self.process_manager,
            Some(observer),
        )
        .await?;
        self.events.stage(
            PipelineStage::ExtractingFrames,
            1.0,
            format!("已提取 {extracted_frames} 帧"),
        );
        self.events.stage(
            PipelineStage::SelectingFrames,
            0.0,
            "正在用 pHash 合并近重复画面，并保留清晰帧",
        );
        let selection = select_useful_frames(output)?;
        self.events.stage(
            PipelineStage::SelectingFrames,
            1.0,
            format!(
                "保留 {} / {} 帧（移除 {} 张近重复）",
                selection.retained, selection.candidates, selection.removed_near_duplicates
            ),
        );
        Ok(PreparedFrames {
            video,
            plan,
            extracted_frames,
            selection,
        })
    }
    pub async fn generate(
        &self,
        input: &Path,
        quality: Quality,
        projects_root: &Path,
    ) -> Result<PipelineResult> {
        self.generate_with_manager(
            input,
            quality,
            ProjectManager::with_root(projects_root.to_path_buf()),
        )
        .await
    }
    pub async fn generate_for_diagnostics(
        &self,
        input: &Path,
        quality: Quality,
        projects_root: &Path,
    ) -> Result<PipelineResult> {
        self.generate_with_manager(
            input,
            quality,
            ProjectManager::for_diagnostics(projects_root.to_path_buf()),
        )
        .await
    }
    async fn generate_with_manager(
        &self,
        input: &Path,
        quality: Quality,
        project_manager: ProjectManager,
    ) -> Result<PipelineResult> {
        self.verify_pipeline_engines().await?;
        let (paths, mut metadata) = project_manager.create(input, quality).await?;
        let started = Instant::now();
        let result = self
            .run_project(&project_manager, &paths, &mut metadata, quality)
            .await;
        if let Err(error) = &result {
            let cancelled = matches!(error, SplatError::Cancelled);
            metadata.status = if cancelled {
                ProjectStatus::Cancelled
            } else {
                ProjectStatus::Failed
            };
            metadata.completed_at = Some(Utc::now());
            metadata.duration_ms = Some(started.elapsed().as_millis() as u64);
            metadata.failure_message = Some(error.to_string());
            let _ = project_manager
                .write_metadata(&paths.metadata, &metadata)
                .await;
            let mut state = PipelineStateFile::created(quality);
            state.stage = if cancelled {
                PipelineStage::Cancelled
            } else {
                PipelineStage::Failed
            };
            let _ = project_manager.write_state(&paths.state, &state).await;
        }
        result
    }
    async fn run_project(
        &self,
        project_manager: &ProjectManager,
        paths: &ProjectPaths,
        metadata: &mut ProjectMetadata,
        quality: Quality,
    ) -> Result<PipelineResult> {
        let mut state = PipelineStateFile::created(quality);
        let prepared = self
            .prepare_frames(
                &metadata.source_path,
                quality,
                &paths.frames,
                Some(&paths.logs),
            )
            .await?;
        state.video = Some(prepared.video);
        let mut frames = FrameState::from(&prepared.plan);
        frames.extracted_frames = Some(prepared.extracted_frames);
        frames.selected_frames = Some(prepared.selection.retained);
        frames.removed_near_duplicates = Some(prepared.selection.removed_near_duplicates);
        state.frames = Some(frames);
        state.stage = PipelineStage::SelectingFrames;
        project_manager.write_state(&paths.state, &state).await?;
        let database = paths.colmap.join("database.db");
        let sparse = paths.colmap.join("sparse");
        let colmap_log = paths.logs.join("colmap.log");
        // COLMAP 4.1.x 的 OptionManager 无法用相对路径（如 ../frames）解析
        // --image_path，`ExistsDir` 校验会直接失败。这里传入绝对路径；
        // COLMAP 4.1.1 的 bitmap loader 已能正确处理 UTF-8/宽字符绝对路径。
        let colmap_images = paths.frames.as_path();
        let colmap_exe = self.colmap_executable().to_path_buf();
        let backend_label = match self.colmap_backend {
            ColmapBackend::Cpu => "CPU",
            ColmapBackend::Cuda => "CUDA",
        };
        self.events.stage(
            PipelineStage::ExtractingFeatures,
            0.0,
            format!("COLMAP 正在使用 {backend_label} 提取特征"),
        );
        colmap::extract_features(
            &colmap_exe,
            &database,
            colmap_images,
            colmap_log.clone(),
            &self.process_manager,
            Some(self.process_observer(
                PipelineStage::ExtractingFeatures,
                PipelineEngine::Colmap,
                Some(prepared.selection.retained),
                ObserverMode::BracketProgress,
            )),
        )
        .await?;
        state.stage = PipelineStage::ExtractingFeatures;
        state.features_complete = true;
        project_manager.write_state(&paths.state, &state).await?;
        self.events.stage(
            PipelineStage::ExtractingFeatures,
            1.0,
            format!("{backend_label} 特征提取完成"),
        );
        self.events.stage(
            PipelineStage::Matching,
            0.0,
            format!("COLMAP 正在进行 {backend_label} 顺序匹配"),
        );
        colmap::match_sequential(
            &colmap_exe,
            &database,
            colmap_log.clone(),
            &self.process_manager,
            Some(self.process_observer(
                PipelineStage::Matching,
                PipelineEngine::Colmap,
                Some(prepared.selection.retained),
                ObserverMode::BracketProgress,
            )),
        )
        .await?;
        state.stage = PipelineStage::Matching;
        state.matching_complete = true;
        project_manager.write_state(&paths.state, &state).await?;
        self.events.stage(
            PipelineStage::Matching,
            1.0,
            format!("{backend_label} 顺序匹配完成"),
        );
        self.events
            .stage(PipelineStage::Reconstructing, 0.0, "正在增量重建相机轨迹");
        colmap::map(
            &colmap_exe,
            &database,
            colmap_images,
            &sparse,
            colmap_log,
            &self.process_manager,
            Some(self.process_observer(
                PipelineStage::Reconstructing,
                PipelineEngine::Colmap,
                Some(prepared.selection.retained),
                ObserverMode::Mapper,
            )),
        )
        .await?;
        state.stage = PipelineStage::Reconstructing;
        state.reconstruction_complete = true;
        project_manager.write_state(&paths.state, &state).await?;
        self.events
            .stage(PipelineStage::Reconstructing, 1.0, "增量重建完成");
        self.events.stage(
            PipelineStage::ValidatingReconstruction,
            0.0,
            "正在核验注册率和三维点",
        );
        let (model, report) = best_sparse_model(&paths.frames, &sparse)?;
        if report.quality == ReconstructionQuality::Failed {
            return Err(SplatError::Process(format!(
                "素材重建失败：注册 {}/{} 张（{:.1}%），低于 50% 阈值",
                report.registered_images,
                report.input_images,
                report.registered_ratio * 100.0
            )));
        }
        let warning = (report.quality == ReconstructionQuality::Warning).then(|| {
            format!(
                "注册率 {:.1}%：低于 80%，结果质量可能受影响",
                report.registered_ratio * 100.0
            )
        });
        self.events.stage(
            PipelineStage::ValidatingReconstruction,
            1.0,
            format!(
                "注册 {}/{} 张 · 三维点 {}",
                report.registered_images, report.input_images, report.points_3d
            ),
        );
        let dataset = prepare_brush_dataset(&paths.brush, &paths.frames, &model).await?;
        let preset = quality.preset();
        self.events.send(
            PipelineStage::TrainingSplats,
            Some(PipelineEngine::Brush),
            EventKind::Stage,
            EventLevel::Info,
            None,
            true,
            format!(
                "Brush GPU 训练开始 · {} iterations · 最大分辨率 {}",
                preset.brush_iterations, preset.brush_max_resolution
            ),
            Some(0),
            Some(preset.brush_iterations as u64),
            Some("iterations"),
        );
        let candidate = brush::train(
            &self.engines.brush,
            &dataset,
            &paths.brush,
            &preset,
            paths.logs.join("brush.log"),
            &self.process_manager,
            Some(self.process_observer(
                PipelineStage::TrainingSplats,
                PipelineEngine::Brush,
                Some(preset.brush_iterations as u64),
                ObserverMode::Brush,
            )),
        )
        .await?;
        state.stage = PipelineStage::TrainingSplats;
        state.brush_complete = true;
        project_manager.write_state(&paths.state, &state).await?;
        self.events
            .stage(PipelineStage::TrainingSplats, 1.0, "Brush 训练完成");
        self.events
            .stage(PipelineStage::Exporting, 0.0, "正在校验并发布 final.ply");
        let ply = inspect_gaussian_ply(&candidate)?;
        let final_ply = paths.project.join("final.ply");
        tokio::fs::rename(&candidate, &final_ply).await?;
        state.stage = PipelineStage::Completed;
        project_manager.write_state(&paths.state, &state).await?;
        let completed_at = Utc::now();
        let duration_ms = metadata
            .started_at
            .map(|started| (completed_at - started).num_milliseconds().max(0) as u64)
            .unwrap_or(0);
        metadata.status = ProjectStatus::Completed;
        metadata.completed_at = Some(completed_at);
        metadata.duration_ms = Some(duration_ms);
        let output = ProjectOutput {
            final_ply: final_ply.clone(),
            file_size: ply.file_size,
            splat_count: ply.splat_count,
            input_images: report.input_images,
            registered_images: report.registered_images,
            registered_ratio: report.registered_ratio,
            points_3d: report.points_3d,
        };
        metadata.output = Some(output.clone());
        project_manager
            .write_metadata(&paths.metadata, metadata)
            .await?;
        Ok(PipelineResult {
            project_id: metadata.id.to_string(),
            project_path: paths.project.clone(),
            final_ply,
            file_size: ply.file_size,
            splat_count: ply.splat_count,
            input_images: report.input_images,
            registered_images: report.registered_images,
            registered_ratio: report.registered_ratio,
            points_3d: report.points_3d,
            duration_ms,
            completed_at,
            warning,
            logs_directory: paths.logs.clone(),
            colmap_backend: self.colmap_backend,
        })
    }
    fn process_observer(
        &self,
        stage: PipelineStage,
        engine: PipelineEngine,
        total: Option<u64>,
        mode: ObserverMode,
    ) -> ProcessObserver {
        let started = self.events.started;
        let emit = self.events.emit.clone();
        let dispatcher = self.events.dispatch.clone();
        Arc::new(move |update| match update {
            ProcessUpdate::Line { stream, line } => {
                if let Some(progress) = parse_progress(&line, mode, total) {
                    let _guard = dispatcher.lock().unwrap_or_else(|p| p.into_inner());
                    (emit)(PipelineEvent {
                        sequence: 0,
                        timestamp: Utc::now(),
                        kind: EventKind::Progress,
                        level: EventLevel::Info,
                        stage,
                        engine: Some(engine),
                        progress: stage_progress_range(stage).0
                            + (stage_progress_range(stage).1 - stage_progress_range(stage).0)
                                * progress.0.clamp(0.0, 1.0),
                        stage_progress: Some(progress.0.clamp(0.0, 1.0) * 100.0),
                        indeterminate: false,
                        message: progress.1,
                        current: Some(progress.2),
                        total: progress.3,
                        unit: progress.4,
                        elapsed_ms: started.elapsed().as_millis() as u64,
                    });
                } else {
                    let _guard = dispatcher.lock().unwrap_or_else(|p| p.into_inner());
                    (emit)(PipelineEvent {
                        sequence: 0,
                        timestamp: Utc::now(),
                        kind: EventKind::Log,
                        level: match stream {
                            crate::process::ProcessStream::Stderr => EventLevel::Warning,
                            crate::process::ProcessStream::Stdout => EventLevel::Info,
                        },
                        stage,
                        engine: Some(engine),
                        progress: stage_progress_range(stage).0,
                        stage_progress: None,
                        indeterminate: false,
                        message: line,
                        current: None,
                        total: None,
                        unit: None,
                        elapsed_ms: started.elapsed().as_millis() as u64,
                    });
                }
            }
            ProcessUpdate::Heartbeat { elapsed_ms } => {
                let _guard = dispatcher.lock().unwrap_or_else(|p| p.into_inner());
                (emit)(PipelineEvent {
                    sequence: 0,
                    timestamp: Utc::now(),
                    kind: EventKind::Heartbeat,
                    level: EventLevel::Info,
                    stage,
                    engine: Some(engine),
                    progress: stage_progress_range(stage).0,
                    stage_progress: None,
                    indeterminate: true,
                    message: "仍在运行".into(),
                    current: None,
                    total: None,
                    unit: None,
                    elapsed_ms,
                });
            }
            ProcessUpdate::Started { .. } => {}
        })
    }
}
pub fn default_engine_paths(engine_dir: Option<PathBuf>) -> EnginePaths {
    match engine_dir {
        Some(path) => EnginePaths::from_root(path),
        None => EnginePaths::discover(None),
    }
}
#[derive(Copy, Clone)]
enum ObserverMode {
    Ffmpeg,
    BracketProgress,
    Mapper,
    Brush,
}
type ProgressSample = (f32, String, u64, Option<u64>, Option<String>);

fn parse_progress(line: &str, mode: ObserverMode, total: Option<u64>) -> Option<ProgressSample> {
    match mode {
        ObserverMode::Ffmpeg => {
            // FFmpeg writes `frame=42` lines.
            if let Some(rest) = line.strip_prefix("frame=") {
                if let Some(value) = rest.split_whitespace().next() {
                    if let Ok(parsed) = value.parse::<u64>() {
                        let ratio = total
                            .filter(|t| *t > 0)
                            .map(|t| parsed.min(t) as f32 / t as f32)
                            .unwrap_or(0.0);
                        return Some((
                            ratio,
                            format!("已处理 {parsed} 帧"),
                            parsed,
                            total,
                            Some("张".into()),
                        ));
                    }
                }
            }
            None
        }
        ObserverMode::BracketProgress => {
            // Generic `<X>/<Y>` bracket counter, e.g. `processed 12/100`.
            for token in line.split_whitespace() {
                if let Some((left, right)) = token.split_once('/') {
                    if let (Ok(current), Ok(total)) = (
                        left.trim_start_matches(|c: char| !c.is_ascii_digit())
                            .parse::<u64>(),
                        right
                            .trim_end_matches(|c: char| !c.is_ascii_digit())
                            .parse::<u64>(),
                    ) {
                        let ratio = if total > 0 {
                            current.min(total) as f32 / total as f32
                        } else {
                            0.0
                        };
                        return Some((
                            ratio,
                            line.to_string(),
                            current,
                            Some(total),
                            Some("步".into()),
                        ));
                    }
                }
            }
            None
        }
        ObserverMode::Mapper => {
            if let Some(rest) = line.strip_prefix("Registering image ") {
                if let Some((current, _)) = rest.split_once(" (") {
                    if let Ok(parsed) = current.trim().parse::<u64>() {
                        let ratio = total
                            .filter(|t| *t > 0)
                            .map(|t| parsed.min(t) as f32 / t as f32)
                            .unwrap_or(0.0);
                        return Some((
                            ratio,
                            format!("正在注册 {parsed}"),
                            parsed,
                            total,
                            Some("张".into()),
                        ));
                    }
                }
            }
            None
        }
        ObserverMode::Brush => {
            if let Some(rest) = line.strip_prefix("step=") {
                if let Some(value) = rest.split_whitespace().next() {
                    if let Ok(parsed) = value.parse::<u64>() {
                        let ratio = total
                            .filter(|t| *t > 0)
                            .map(|t| parsed.min(t) as f32 / t as f32)
                            .unwrap_or(0.0);
                        return Some((
                            ratio,
                            format!("Brush 训练 {parsed}"),
                            parsed,
                            total,
                            Some("iterations".into()),
                        ));
                    }
                }
            }
            None
        }
    }
}
fn best_sparse_model(frames: &Path, sparse_root: &Path) -> Result<(PathBuf, ReconstructionReport)> {
    let mut best: Option<(PathBuf, ReconstructionReport)> = None;
    let entries = std::fs::read_dir(sparse_root)
        .map_err(|error| SplatError::Process(format!("无法列出稀疏重建目录：{error}")))?;
    for entry in entries.flatten() {
        let candidate = entry.path();
        if !candidate.is_dir() {
            continue;
        }
        match ReconstructionValidator::validate(frames, &candidate) {
            Ok(report) => {
                let replace = match &best {
                    None => true,
                    Some((_, current)) => report.registered_images > current.registered_images,
                };
                if replace {
                    best = Some((candidate, report));
                }
            }
            Err(_) => continue,
        }
    }
    best.ok_or_else(|| SplatError::Process("稀疏重建没有可用子模型".into()))
}
async fn prepare_brush_dataset(
    brush_dir: &Path,
    frames_dir: &Path,
    sparse_model: &Path,
) -> Result<PathBuf> {
    tokio::fs::create_dir_all(brush_dir).await?;
    let dataset = brush_dir.join("dataset.json");
    // Brush picks up COLMAP's `images`/`cameras`/`points3D` files automatically when given
    // the sparse model directory. The dataset JSON just points to that root.
    let json = serde_json::json!({
        "colmap_path": sparse_model.to_string_lossy(),
        "frames_path": frames_dir.to_string_lossy(),
    });
    tokio::fs::write(&dataset, serde_json::to_vec_pretty(&json)?).await?;
    Ok(dataset)
}
