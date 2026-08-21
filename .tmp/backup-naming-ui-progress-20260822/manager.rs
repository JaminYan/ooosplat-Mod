use std::{
    io::ErrorKind,
    path::{Path, PathBuf},
};

use chrono::Utc;
use uuid::Uuid;

use crate::{
    error::{Result, SplatError},
    pipeline::{ProjectMetadata, ProjectPaths, ProjectStatus},
    presets::Quality,
};

/// Write `value` as JSON to `path` atomically: write to a sibling `.tmp` file and rename it
/// over the destination so a partial write never leaves an invalid settings/project file.
pub async fn atomic_write_json<T: serde::Serialize>(
    path: &Path,
    value: &T,
) -> Result<()> {
    let serialized = serde_json::to_vec_pretty(value)?;
    let tmp = path.with_extension("tmp");
    tokio::fs::write(&tmp, &serialized).await?;
    match tokio::fs::rename(&tmp, path).await {
        Ok(()) => Ok(()),
        Err(error) if error.kind() == ErrorKind::NotFound => {
            if let Some(parent) = path.parent() {
                tokio::fs::create_dir_all(parent).await?;
            }
            tokio::fs::rename(&tmp, path).await?;
            Ok(())
        }
        Err(error) => Err(error.into()),
    }
}

#[derive(Debug, Clone)]
pub struct ProjectManager {
    root: PathBuf,
    diagnostic: bool,
}

impl ProjectManager {
    pub fn with_root(root: PathBuf) -> Self {
        Self {
            root,
            diagnostic: false,
        }
    }

    pub fn for_diagnostics(root: PathBuf) -> Self {
        Self {
            root,
            diagnostic: true,
        }
    }

    pub fn root(&self) -> &Path {
        &self.root
    }

    pub async fn validate_root(root: &Path) -> Result<()> {
        if !root.exists() {
            tokio::fs::create_dir_all(root).await?;
        }
        if !root.is_dir() {
            return Err(SplatError::InvalidPath(root.to_path_buf()));
        }
        Ok(())
    }

    pub async fn create(&self, input: &Path, quality: Quality) -> Result<(ProjectPaths, ProjectMetadata)> {
        Self::validate_root(&self.root).await?;
        let id = Uuid::new_v4();
        let folder_name = if self.diagnostic {
            format!("diag-{id}")
        } else {
            let stem = input
                .file_stem()
                .and_then(|value| value.to_str())
                .unwrap_or("video")
                .to_string();
            let timestamp = Utc::now().format("%Y%m%d-%H%M%S");
            format!("{stem}-{timestamp}-{id}")
        };
        let project = self.root.join(folder_name);
        let paths = ProjectPaths {
            frames: project.join("frames"),
            colmap: project.join("work").join("colmap"),
            brush: project.join("work").join("brush"),
            logs: project.join("logs"),
            project: project.clone(),
            metadata: project.join("project.json"),
            state: project.join("state.json"),
        };
        tokio::fs::create_dir_all(&paths.frames).await?;
        tokio::fs::create_dir_all(&paths.colmap).await?;
        tokio::fs::create_dir_all(&paths.brush).await?;
        tokio::fs::create_dir_all(&paths.logs).await?;
        let metadata = ProjectMetadata {
            id,
            name: project
                .file_name()
                .and_then(|value| value.to_str())
                .unwrap_or("项目")
                .to_string(),
            source_path: input.to_path_buf(),
            quality,
            status: ProjectStatus::Pending,
            created_at: Utc::now(),
            started_at: Some(Utc::now()),
            completed_at: None,
            duration_ms: None,
            output: None,
            failure_message: None,
            app_id: crate::pipeline::PROJECT_APP_ID.to_string(),
        };
        self.write_metadata(&paths.metadata, &metadata).await?;
        Ok((paths, metadata))
    }

    pub async fn write_metadata(&self, path: &Path, metadata: &ProjectMetadata) -> Result<()> {
        atomic_write_json(path, metadata).await
    }

    pub async fn write_state(&self, path: &Path, state: &crate::pipeline::PipelineStateFile) -> Result<()> {
        atomic_write_json(path, state).await
    }
}
