use crate::{
    engines::{
        self, brush, colmap,
        colmap::{ColmapComputeMode, ColmapFeatureOptions, ColmapMatchingOptions},
        ffmpeg::extract_uniform_frames,
        ffprobe::probe_video,
        training::{self, TrainingBackend, TrainingRequest},
        ColmapBackend, EngineKind, EnginePaths, FfmpegHwAccel,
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
        select_useful_frames_parallel_with_progress, FramePlan, FrameSelectionReport,
        FrameSelectionStrategy, UniformRatioFrameSelection, VideoInfo,
    },
};
use chrono::Utc;
use serde::{Deserialize, Serialize};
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
    pub probe_ms: u64,
    pub extract_ms: u64,
    pub select_ms: u64,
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
    brush_training_preset: crate::presets::BrushTrainingPreset,
    gsplat_splat_cap: crate::presets::GsplatSplatCap,
    training_backend: TrainingBackend,
    process_manager: ProcessManager,
    events: EventSink,
}
impl PipelineRunner {
    pub fn new(
        engines: EnginePaths,
        colmap_backend: ColmapBackend,
        ffmpeg_hw_accel: FfmpegHwAccel,
        brush_training_preset: crate::presets::BrushTrainingPreset,
        gsplat_splat_cap: crate::presets::GsplatSplatCap,
        training_backend: TrainingBackend,
        emit: impl Fn(PipelineEvent) + Send + Sync + 'static,
    ) -> Self {
        Self {
            engines,
            colmap_backend,
            ffmpeg_hw_accel,
            brush_training_preset,
            gsplat_splat_cap,
            training_backend,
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
        if self.training_backend == TrainingBackend::Brush {
            brush::require_verified_cli(&self.engines.brush)
        } else if engines::training::gsplat_runtime_healthy(&self.engines.root).await {
            Ok(())
        } else {
            Err(SplatError::UnsupportedEngine(
                "gsplat CUDA 实验运行时尚未安装或未通过健康检查；请改用 Brush。".into(),
            ))
        }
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
        let probe_started = Instant::now();
        let video = probe_video(
            &self.engines.ffprobe,
            input,
            logs.map(|path| path.join("ffprobe.log")),
        )
        .await?;
        let probe_ms = probe_started.elapsed().as_millis() as u64;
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
        let extract_started = Instant::now();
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
        let extract_ms = extract_started.elapsed().as_millis() as u64;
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
        let select_started = Instant::now();
        let events = self.events.clone();
        let selection_directory = output.to_path_buf();
        let selection = tokio::task::spawn_blocking(move || {
            select_useful_frames_parallel_with_progress(&selection_directory, move |current, total| {
                let stage_progress = current as f32 / total.max(1) as f32;
                events.send(
                    PipelineStage::SelectingFrames,
                    Some(PipelineEngine::System),
                    EventKind::Progress,
                    EventLevel::Info,
                    Some(stage_progress),
                    false,
                    format!("正在并行筛选画面 {current} / {total}"),
                    Some(current),
                    Some(total),
                    Some("张"),
                );
            })
        })
        .await
        .map_err(|error| SplatError::Process(format!("帧筛选任务异常结束：{error}")))??;
        let select_ms = select_started.elapsed().as_millis() as u64;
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
            probe_ms,
            extract_ms,
            select_ms,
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
        state.training_backend = self.training_backend;
        metadata.training_backend = self.training_backend;
        metadata.brush_training_preset = self.brush_training_preset;
        metadata.gsplat_splat_cap = self.gsplat_splat_cap;
        let total_started = Instant::now();
        let prepared = self
            .prepare_frames(
                &metadata.source_path,
                quality,
                &paths.frames,
                Some(&paths.logs),
            )
            .await?;
        metadata.timings.probe_ms = prepared.probe_ms;
        metadata.timings.extract_ms = prepared.extract_ms;
        metadata.timings.select_ms = prepared.select_ms;
        state.video = Some(prepared.video);
        let mut frames = FrameState::from(&prepared.plan);
        frames.extracted_frames = Some(prepared.extracted_frames);
        frames.selected_frames = Some(prepared.selection.retained);
        frames.removed_near_duplicates = Some(prepared.selection.removed_near_duplicates);
        state.frames = Some(frames);
        state.stage = PipelineStage::SelectingFrames;
        project_manager.write_state(&paths.state, &state).await?;
        // Each backend owns its database and sparse output. This prevents a
        // failed CUDA feature/matching run from ever contaminating a later CPU
        // retry or a manually selected CPU run.
        let attempt_name = match self.colmap_backend {
            ColmapBackend::Cpu => "cpu",
            ColmapBackend::Cuda => "cuda",
        };
        let attempt_root = paths.project.join("work").join("colmap-attempts").join(attempt_name);
        tokio::fs::create_dir_all(&attempt_root).await?;
        let database = attempt_root.join("database.db");
        let sparse = attempt_root.join("sparse");
        let colmap_log = attempt_root.join("colmap.log");
        // COLMAP 4.1.x 的 OptionManager 无法用相对路径（如 ../frames）解析
        // --image_path，`ExistsDir` 校验会直接失败。这里传入绝对路径；
        // COLMAP 4.1.1 的 bitmap loader 已能正确处理 UTF-8/宽字符绝对路径。
        let colmap_images = paths.frames.as_path();
        let colmap_exe = self.colmap_executable().to_path_buf();
        let backend_label = match self.colmap_backend {
            ColmapBackend::Cpu => "CPU",
            ColmapBackend::Cuda => "CUDA",
        };
        let colmap_compute = match self.colmap_backend {
            ColmapBackend::Cpu => ColmapComputeMode::Cpu,
            ColmapBackend::Cuda => ColmapComputeMode::Cuda { gpu_index: -1 },
        };
        self.events.stage(
            PipelineStage::ExtractingFeatures,
            0.0,
            format!("COLMAP 正在使用 {backend_label} 提取特征"),
        );
        let phase_started = Instant::now();
        colmap::extract_features(
            &colmap_exe,
            &database,
            colmap_images,
            ColmapFeatureOptions { compute: colmap_compute },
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
        metadata.timings.colmap_features_ms = phase_started.elapsed().as_millis() as u64;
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
        let phase_started = Instant::now();
        colmap::match_sequential(
            &colmap_exe,
            &database,
            ColmapMatchingOptions { compute: colmap_compute, overlap: 10 },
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
        metadata.timings.colmap_matching_ms = phase_started.elapsed().as_millis() as u64;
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
        let phase_started = Instant::now();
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
        metadata.timings.colmap_mapping_ms = phase_started.elapsed().as_millis() as u64;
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
        let phase_started = Instant::now();
        training::prepare_standard_colmap_dataset(&paths.training_input, &paths.frames, &model)
            .await?;
        metadata.timings.training_input_ms = phase_started.elapsed().as_millis() as u64;
        state.training_input_complete = true;
        project_manager.write_state(&paths.state, &state).await?;
        let preset = match self.training_backend {
            TrainingBackend::Brush => self.brush_training_preset.apply(quality.preset()),
            TrainingBackend::Gsplat => quality.preset(),
        };
        let engine = match self.training_backend {
            TrainingBackend::Brush => PipelineEngine::Brush,
            TrainingBackend::Gsplat => PipelineEngine::Gsplat,
        };
        let backend_name = match self.training_backend {
            TrainingBackend::Brush => "Brush",
            TrainingBackend::Gsplat => "gsplat CUDA",
        };
        self.events.send(
            PipelineStage::TrainingSplats,
            Some(engine),
            EventKind::Stage,
            EventLevel::Info,
            None,
            true,
            format!(
                "{backend_name} 训练开始 · {} iterations · 最大分辨率 {}",
                preset.brush_iterations, preset.brush_max_resolution
            ),
            Some(0),
            Some(preset.brush_iterations as u64),
            Some("iterations"),
        );
        let phase_started = Instant::now();
        let training_output = training::train(
            self.training_backend,
            &self.engines.brush,
            &self.engines.root,
            TrainingRequest {
                dataset_root: paths.training_input.clone(),
                output_directory: match self.training_backend {
                    TrainingBackend::Brush => paths.brush.clone(),
                    TrainingBackend::Gsplat => paths.gsplat.clone(),
                },
                total_steps: preset.brush_iterations,
                max_resolution: preset.brush_max_resolution,
                max_splats: match self.training_backend {
                    TrainingBackend::Brush => preset.brush_max_splats,
                    TrainingBackend::Gsplat => self.gsplat_splat_cap.limit(preset.brush_max_splats),
                },
                seed: 42,
                log_path: paths.logs.join(match self.training_backend {
                    TrainingBackend::Brush => "brush.log",
                    TrainingBackend::Gsplat => "gsplat.log",
                }),
            },
            &self.process_manager,
            Some(self.process_observer(
                PipelineStage::TrainingSplats,
                engine,
                Some(preset.brush_iterations as u64),
                match self.training_backend {
                    TrainingBackend::Brush => ObserverMode::Brush,
                    TrainingBackend::Gsplat => ObserverMode::Gsplat,
                },
            )),
        )
        .await?;
        metadata.timings.training_ms = phase_started.elapsed().as_millis() as u64;
        let candidate = training_output.candidate_ply;
        state.stage = PipelineStage::TrainingSplats;
        // Keep the legacy field truthful for resumed projects; the selected
        // backend is recorded separately in `training_backend`.
        state.brush_complete = self.training_backend == TrainingBackend::Brush;
        project_manager.write_state(&paths.state, &state).await?;
        self.events.stage(
            PipelineStage::TrainingSplats,
            1.0,
            format!("{backend_name} 训练完成"),
        );
        self.events
            .stage(PipelineStage::Exporting, 0.0, "正在校验并发布 PLY");
        let phase_started = Instant::now();
        let ply = inspect_gaussian_ply(&candidate)?;
        metadata.timings.ply_validation_ms = phase_started.elapsed().as_millis() as u64;
        let output_stem = metadata
            .source_path
            .file_stem()
            .and_then(|value| value.to_str())
            .unwrap_or("splat");
        let final_ply = paths.project.join(format!("{output_stem}.ply"));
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
        metadata.timings.total_ms = total_started.elapsed().as_millis() as u64;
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
        self.events.stage(
            PipelineStage::Exporting,
            1.0,
            format!(
                "{} 已发布",
                final_ply
                    .file_name()
                    .and_then(|name| name.to_str())
                    .unwrap_or("PLY")
            ),
        );
        self.events.stage(PipelineStage::Completed, 1.0, "任务完成");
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
        let events = self.events.clone();
        let stage_progress = Arc::new(std::sync::Mutex::new((
            0.0_f32,
            None::<u64>,
            total,
            None::<String>,
        )));
        Arc::new(move |update| match update {
            ProcessUpdate::Line { stream, line } => {
                if let Some(progress) = parse_progress(&line, mode, total) {
                    *stage_progress.lock().unwrap_or_else(|p| p.into_inner()) =
                        (progress.0, Some(progress.2), progress.3, progress.4.clone());
                    events.send(
                        stage,
                        Some(engine),
                        EventKind::Progress,
                        EventLevel::Info,
                        Some(progress.0),
                        false,
                        progress.1,
                        Some(progress.2),
                        progress.3,
                        progress.4.as_deref(),
                    );
                } else if is_user_visible_diagnostic(&line) {
                    // External tools (especially COLMAP) emit verbose INFO lines
                    // such as focal length and camera parameters. They remain in
                    // the per-project log file, but the live UI is reserved for
                    // meaningful progress and actionable failures.
                    let (progress, current, total, unit) = stage_progress
                        .lock()
                        .unwrap_or_else(|p| p.into_inner())
                        .clone();
                    events.send(
                        stage,
                        Some(engine),
                        EventKind::Log,
                        match stream {
                            crate::process::ProcessStream::Stderr => EventLevel::Warning,
                            crate::process::ProcessStream::Stdout => EventLevel::Info,
                        },
                        Some(progress),
                        true,
                        line,
                        current,
                        total,
                        unit.as_deref(),
                    );
                }
            }
            ProcessUpdate::Heartbeat { elapsed_ms } => {
                let (progress, current, total, unit) = stage_progress
                    .lock()
                    .unwrap_or_else(|p| p.into_inner())
                    .clone();
                events.send(
                    stage,
                    Some(engine),
                    EventKind::Heartbeat,
                    EventLevel::Info,
                    Some(progress),
                    true,
                    format!("仍在运行（已耗时 {} 秒）", elapsed_ms / 1000),
                    current,
                    total,
                    unit.as_deref(),
                );
            }
            ProcessUpdate::Started { .. } => {}
        })
    }
}

fn is_user_visible_diagnostic(line: &str) -> bool {
    let line = line.trim_start();
    line.starts_with("ERROR")
        || line.starts_with("Error")
        || line.starts_with("error:")
        || line.starts_with("fatal:")
        // COLMAP/GLOG uses `Eyyyymmdd ...` for failures and `I...` for
        // informational diagnostics. Never surface the latter in real time.
        || (line.starts_with('E')
            && line.as_bytes().get(1).is_some_and(|byte| byte.is_ascii_digit()))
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
    Gsplat,
}
type ProgressSample = (f32, String, u64, Option<u64>, Option<String>);

#[derive(Deserialize)]
struct GsplatProgressEvent {
    event: String,
    step: Option<u64>,
    total: Option<u64>,
    loss: Option<f64>,
    splats: Option<u64>,
}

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
        ObserverMode::Gsplat => {
            let event = serde_json::from_str::<GsplatProgressEvent>(line).ok()?;
            if event.event != "progress" {
                return None;
            }
            let (step, event_total) = (event.step?, event.total?);
            if event_total == 0 || step > event_total {
                return None;
            }
            let loss = event.loss.map(|value| format!(" · loss {value:.5}")).unwrap_or_default();
            let splats = event.splats.map(|value| format!(" · {value} splats")).unwrap_or_default();
            Some((
                step as f32 / event_total as f32,
                format!("gsplat 训练 {step}/{event_total}{loss}{splats}"),
                step,
                Some(event_total),
                Some("iterations".into()),
            ))
        }
    }
}

#[cfg(test)]
mod progress_tests {
    use super::*;

    #[test]
    fn parses_gsplat_jsonl_progress_for_live_ui() {
        let line = r#"{"event":"progress","step":13700,"total":15000,"loss":0.01941635087132454,"splats":5920}"#;
        let sample = parse_progress(line, ObserverMode::Gsplat, None).unwrap();
        assert_eq!(sample.2, 13_700);
        assert_eq!(sample.3, Some(15_000));
        assert!(sample.1.contains("loss 0.01942"));
        assert!(sample.1.contains("5920 splats"));
    }

    #[test]
    fn hides_colmap_info_but_keeps_actionable_errors() {
        assert!(!is_user_visible_diagnostic(
            "I20260822 15:26:11.953427 24288 feature_extraction.cc:289] Focal Length: 2304.00px"
        ));
        assert!(is_user_visible_diagnostic("E20260822 15:26:12.0 mapper.cc:1] reconstruction failed"));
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
