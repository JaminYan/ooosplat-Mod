use std::path::PathBuf;

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

use crate::{presets::Quality, video::VideoInfo};

pub mod event;
pub mod progress;
pub mod runner;
pub mod state;

pub use event::*;
pub use progress::*;
pub use runner::*;

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub enum PipelineStage {
    ProbingVideo,
    PlanningFrames,
    ExtractingFrames,
    SelectingFrames,
    ExtractingFeatures,
    Matching,
    Reconstructing,
    ValidatingReconstruction,
    TrainingSplats,
    Exporting,
    Completed,
    Cancelled,
    Failed,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub enum PipelineEngine {
    System,
    Ffmpeg,
    Colmap,
    Brush,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FrameState {
    pub sampling_fps: f64,
    pub source_fps: f64,
    pub source_duration: f64,
    pub estimated_frames: u64,
    pub extracted_frames: Option<u64>,
    #[serde(default)]
    pub selected_frames: Option<u64>,
    #[serde(default)]
    pub removed_near_duplicates: Option<u64>,
}

impl FrameState {
    pub fn from(plan: &crate::video::FramePlan) -> Self {
        Self {
            sampling_fps: plan.sampling_fps,
            source_fps: plan.source_fps,
            source_duration: plan.source_duration,
            estimated_frames: plan.estimated_frames,
            extracted_frames: None,
            selected_frames: None,
            removed_near_duplicates: None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProjectMetadata {
    pub id: uuid::Uuid,
    pub name: String,
    pub source_path: PathBuf,
    pub quality: Quality,
    pub status: ProjectStatus,
    pub created_at: DateTime<Utc>,
    pub started_at: Option<DateTime<Utc>>,
    pub completed_at: Option<DateTime<Utc>>,
    pub duration_ms: Option<u64>,
    pub output: Option<ProjectOutput>,
    pub failure_message: Option<String>,
    pub app_id: String,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum ProjectStatus {
    Pending,
    Running,
    Completed,
    Failed,
    Cancelled,
    Interrupted,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProjectOutput {
    pub final_ply: PathBuf,
    pub file_size: u64,
    pub splat_count: u64,
    pub input_images: u64,
    pub registered_images: u64,
    pub registered_ratio: f64,
    pub points_3d: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PipelineStateFile {
    pub schema_version: u32,
    pub stage: PipelineStage,
    pub quality: Quality,
    pub video: Option<VideoInfo>,
    pub frames: Option<FrameState>,
    pub features_complete: bool,
    pub matching_complete: bool,
    pub reconstruction_complete: bool,
    pub brush_complete: bool,
}

impl PipelineStateFile {
    pub fn created(quality: Quality) -> Self {
        Self {
            schema_version: 1,
            stage: PipelineStage::ProbingVideo,
            quality,
            video: None,
            frames: None,
            features_complete: false,
            matching_complete: false,
            reconstruction_complete: false,
            brush_complete: false,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProjectPaths {
    pub project: PathBuf,
    pub frames: PathBuf,
    pub colmap: PathBuf,
    pub brush: PathBuf,
    pub logs: PathBuf,
    pub metadata: PathBuf,
    pub state: PathBuf,
}

pub const PROJECT_APP_ID: &str = "studio.ooo.splat";
