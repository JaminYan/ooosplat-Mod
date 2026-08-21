# OOOSplat 本地升级版

Windows 本地视频转 3D Gaussian Splatting 桌面应用。输入 MP4 或 MOV，输出可由 Brush 等查看器打开的 `final.ply`。

本工作区基于 [ooolabdev/ooosplat](https://github.com/ooolabdev/ooosplat) 的应用结构继续演进；原项目提供本地视频到 Gaussian Splatting 的基础桌面流水线，本版本重点改进了素材选择、COLMAP 后端选择、Brush 兼容性和运行可观测性。

## 与原项目相比的升级

| 能力 | 本地升级内容 |
| --- | --- |
| 高效候选抽帧 | 三档固定为快速 **1 FPS**、均衡 **2 FPS**、精细 **4 FPS**，不再随 30/60 FPS 源视频成比例放大。 |
| 有效视图选择 | 对候选帧计算 pHash，合并连续近重复画面；以 Laplacian 方差保留每簇更清晰的一帧，再交给 COLMAP。 |
| COLMAP 后端选择 | 支持 CPU/CUDA 后端切换；新安装默认 CUDA，CUDA 不可用时可切回随包提供的 CPU/no-CUDA 后端。 |
| Brush 兼容 | 训练前生成 `dataset.zip`，其中包含 `images/` 与 `sparse/0/` 下的 COLMAP 模型，避免把 JSON 描述文件误当作 Brush 输入。 |
| 可靠进度 | 后端事件有单调序号；无输出的外部进程会显示心跳；界面区分全任务总进度与当前阶段计数。 |
| 更好的桌面体验 | 日志刷新不再强制滚动左侧面板；设置抽屉更紧凑；历史任务可直接启动 Brush 3D 查看器。 |

## 流程

```text
视频
  → FFprobe 分析
  → FFmpeg 固定 FPS 候选抽帧
  → pHash 去近重复 + Laplacian 清晰帧选择
  → COLMAP 特征 / 匹配 / 稀疏重建
  → 生成 Brush dataset.zip
  → Brush 训练
  → 校验并发布 final.ply
```

COLMAP 注册率低于 50% 时任务停止；50%–80% 时继续但会提示质量风险。

## 使用

1. 启动应用，确认 FFmpeg、COLMAP 和 Brush 状态正常。
2. 在设置中确认 COLMAP CUDA 后端已就绪；没有 CUDA 时选择 CPU/no-CUDA。
3. 选择 MP4/MOV 视频、项目根目录和质量档位。
4. 点击“开始生成”。实时面板显示总进度、阶段进度和完整日志入口。
5. 完成后从历史任务打开项目目录、查看 3D，或取得 `final.ply`。

每次运行会创建独立项目目录：

```text
<projects-root>/<project>/
  frames/                 # 筛选后送入 COLMAP 的 JPEG
  work/colmap/sparse/0/   # COLMAP 稀疏模型
  work/brush/dataset.zip  # Brush 输入归档
  logs/                   # ffmpeg / colmap / brush 日志
  final.ply
  project.json
  state.json
```

## 开发

要求：Windows 10/11 x64、WebView2、Node.js 22+、Rust stable、Visual Studio 2022 Build Tools。

```powershell
npm install
npm run setup:engines
npm run setup:engines:optional   # 下载 CUDA COLMAP
npm run tauri -- dev
```

验证命令：

```powershell
npm run build
cargo test --manifest-path src-tauri\Cargo.toml
npm run verify:engines
npm run verify:licenses
```

## 限制与许可

- CUDA 是默认偏好，但并非必需条件；CPU 后端可用时可作为回退。具体的特征提取/匹配加速取决于当前 COLMAP 参数、显卡与驱动状态。
- 训练速度和质量取决于拍摄覆盖、纹理、显卡、驱动和 COLMAP 注册率。
- 本项目代码使用 Apache-2.0；FFmpeg、COLMAP、Brush 分别适用自身许可证。详见 [NOTICE](NOTICE)、[licenses/THIRD_PARTY_NOTICES.txt](licenses/THIRD_PARTY_NOTICES.txt) 与 [GENERATED_OUTPUTS.md](GENERATED_OUTPUTS.md)。
