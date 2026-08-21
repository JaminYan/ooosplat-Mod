pub mod catalog;
mod manager;

pub use manager::*;

pub use crate::pipeline::{
    FrameState, PipelineStateFile, ProjectMetadata, ProjectOutput, ProjectPaths, ProjectStatus,
    PROJECT_APP_ID,
};
