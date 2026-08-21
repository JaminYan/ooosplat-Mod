# OOOSplat 本地升级版 0.3

Windows 本地视频转 3D Gaussian Splatting 桌面应用。选择 MP4/MOV 视频后，应用在本机完成抽帧、COLMAP 稀疏重建与 Brush 训练，并生成可由 Brush 查看器打开的 PLY。

> MOD By Jamin。项目基于 [ooolabdev/ooosplat](https://github.com/ooolabdev/ooosplat) 的桌面流水线继续演进；不会上传视频或训练数据。

## 相对原项目的升级

| 能力 | 本地升级内容 |
| --- | --- |
| 有界候选抽帧 | 不再按源视频的每一帧抽取。质量档位固定为快速 **1 FPS**、均衡 **2 FPS**、精细 **4 FPS**，避免 30/60 FPS 视频产生过量候选帧。 |
| 有效视图筛选 | 对候选帧计算 pHash，将连续近重复画面合并；在每组中以 Laplacian 方差保留更清晰的画面。 |
| COLMAP 双后端 | 同时提供 CPU/no-CUDA 与可选 CUDA COLMAP。桌面应用默认选择 CUDA；CUDA 未安装或不可用时可在设置中切换回 CPU。 |
| Brush 训练预设 | A/B/C 三档独立于抽帧质量：A 稳定均衡、B 显存优先、C 质量优先；训练时会传入对应的步数、最大分辨率与 splat 上限。 |
| Brush 数据集与查看 | 自动创建含 `images/`、`sparse/0/` COLMAP 二进制模型的 `dataset.zip`；历史任务可通过“查看 3D”启动 Brush 内置查看器。 |
| 可观测性 | 总任务进度和阶段进度区分显示；外部进程无日志输出时仍有心跳；完成阶段明确写入 100%，不再停留在 97%。 |
| 任务产物 | 项目目录采用 `YYYYMMDD_视频文件名`；最终 PLY 使用原视频文件名，例如 `20260822_walkthrough/walkthrough.ply`。 |

## 流程

```text
视频
  → FFprobe 验证视频流并读取元数据
  → FFmpeg 按 1 / 2 / 4 FPS 生成候选帧
  → pHash 去连续近重复 + Laplacian 清晰帧选择
  → COLMAP 特征提取 / 匹配 / 稀疏重建
  → 打包 Brush dataset.zip
  → Brush 训练（A / B / C 预设）
  → 校验并发布 <视频文件名>.ply
```

COLMAP 注册率低于 50% 时任务停止；50%–80% 时继续完成，但会提示质量风险。

## 使用

1. 启动应用，确认 FFmpeg、COLMAP 和 Brush 状态正常。
2. 打开设置：默认选择 **COLMAP CUDA**。若状态未就绪，可下载可选 CUDA 引擎，或改选 CPU/no-CUDA。
3. 选择视频、项目根目录和画质档位（快速 1 FPS / 均衡 2 FPS / 精细 4 FPS）。
4. 在设置中按显存与质量需求选择 Brush 训练预设；鼠标悬停在选项上可查看说明。
5. 点击“开始生成”。左侧显示整体进度，任务日志在右侧历史/详情中查看。
6. 完成后在历史任务中打开项目目录、点击“查看 3D”，或直接取得同名 PLY。

### Brush 训练预设

| 预设 | 适用场景 | 训练参数取舍 |
| --- | --- | --- |
| A（默认） | 大多数设备 | 稳定均衡；按画质使用 7k / 15k / 30k 步，splat 上限为 1.5M / 3M / 5M。 |
| B | 6–8 GB 显存或希望减少中断 | 保持步数，降低最大分辨率与 splat 上限为 1M / 2M / 3M。 |
| C | 建议 12 GB 以上显存、优先质量 | 步数提升至 1.5 倍，splat 上限为 2M / 5M / 8M；耗时与显存需求更高。 |

这些预设只影响 Brush 训练，不改变 1 / 2 / 4 FPS 候选抽帧档位。

### 项目目录

```text
<projects-root>/20260822_<视频文件名>/
  frames/                       # 经过 pHash / 清晰度筛选后送入 COLMAP 的 JPEG
  work/colmap/sparse/0/         # COLMAP 稀疏模型
  work/brush/dataset.zip        # Brush 输入归档
  work/brush/                   # Brush 训练过程及临时输出
  logs/                         # ffmpeg / colmap / brush 日志
  <视频文件名>.ply              # 最终产物
  project.json                  # 项目元数据与最终 PLY 路径
  state.json                    # 可恢复的流水线状态
```

## 安装与开发

环境要求：Windows 10/11 x64、WebView2、Node.js 22+、Rust stable、Visual Studio 2022 Build Tools。

```powershell
npm install
npm run setup:engines
# 需要 COLMAP CUDA 时执行；默认安装只部署 CPU/no-CUDA 版本
npm run setup:engines:optional
npm run tauri -- dev
```

常用校验与构建命令：

```powershell
npm test
cargo test --manifest-path src-tauri\Cargo.toml
npm run verify:engines
npm run verify:licenses
npm run build:bundle             # 打包前完整校验：引擎 + 许可 + 前端构建
npm run tauri -- build
```

`engines/manifest.json` 使用 schemaVersion 3。它列出 FFmpeg、CPU COLMAP、可选 CUDA COLMAP 和 Brush；请不要手工修改归档 SHA-256。更新引擎包后，请重新计算 SHA-256 并同时运行 `npm run verify:engines` 与 `npm run verify:licenses`。

## 限制与许可

- CUDA 是默认偏好，不是必需条件。实际的 COLMAP 加速效果取决于显卡、驱动与 COLMAP 参数；CPU/no-CUDA 可作为回退。
- FFmpeg 硬件加速可在设置中选择关闭、自动、D3D11VA 或 CUDA。若驱动或运行时不支持，应切换为“自动”或“关闭”。
- 重建质量受拍摄覆盖、纹理、运动模糊、显卡、驱动及 COLMAP 注册率影响。建议围绕目标物体缓慢移动，并保持充足视角重叠。
- 项目代码采用 Apache-2.0；FFmpeg、COLMAP、Brush 分别适用其自身许可证。详见 [NOTICE](NOTICE)、[licenses/THIRD_PARTY_NOTICES.txt](licenses/THIRD_PARTY_NOTICES.txt) 与 [GENERATED_OUTPUTS.md](GENERATED_OUTPUTS.md)。
