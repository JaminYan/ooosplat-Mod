# OOOSplat 抽帧筛选与 COLMAP 加速详细实施文档

> 文档状态：部分实施（里程碑 1–4 已完成代码与单元验收；CASPAR 的真实大样本性能/质量基准仍待完成）  
> 制定日期：2026-08-22  
> 依赖报告：`COLMAP_PIPELINE_PERFORMANCE_REPORT.md`  
> 范围约束：本期不实施 GLOMAP 自动质量回退，不实施预置 ONNX/LightGlue 恢复模式

## 1. 实施目标

本期在不改变 OOOSplat 输入/输出契约、帧时间顺序和训练输入布局的前提下，完成以下能力：

1. 将候选帧 pHash/Laplacian 指标计算改为确定性的受控 CPU 并行。
2. 让 CPU 与 CUDA COLMAP 后端真正控制 SIFT 特征提取和匹配设备。
3. 将 Windows CUDA COLMAP 固定到经过验证的 4.1.1 发行物及完整依赖清单。
4. 为中大型任务增加增量 Mapper + Caspar，并在能力或结果失败时回退到增量 Ceres。
5. 为每个阶段建立可复现的性能、质量、回退和打包验收证据。

最终流水线保持为：

```text
视频
  -> FFmpeg 有界候选抽帧
  -> CPU 并行 pHash + Laplacian 筛选
  -> CUDA SIFT 特征提取（CUDA 可用时）
  -> CUDA SIFT_BRUTEFORCE 顺序匹配（CUDA 可用时）
  -> 小任务：增量 Mapper + Ceres
  -> 中/大任务：增量 Mapper + Caspar
  -> Caspar 失败：增量 Mapper + Ceres
  -> 稀疏模型质量门禁
  -> Brush 或独立训练后端
  -> PLY 校验与导出
```

## 2. 本期不做的内容

以下内容只记录接口预留和触发条件，不编写运行代码、不下载模型、不改变安装包：

- 独立 `global_mapper`/GLOMAP 实验路线。
- GLOMAP 前置 `view_graph_calibrator`、数据库副本和自动质量回退。
- SIFT-LightGlue 或 ALIKED-LightGlue 匹配。
- LightGlue/ALIKED ONNX 模型预置、下载、哈希和许可集成。
- nvJPEG、NPP 或自研 CUDA pHash/Laplacian 后端。
- 用 GLOMAP、LightGlue 或 CUDA 去重的预计倍数替代真实基准。

## 3. 不得破坏的现有契约

### 3.1 帧筛选契约

- 快速/均衡/高质量继续使用当前 1/2/4 FPS 有界候选采样。
- 输入 JPEG 按 `frame_%06d.jpg` 排序，源时间顺序不变。
- pHash 汉明距离阈值本期保持 `8`。
- 连续近重复组只保留 Laplacian 方差最大的一张。
- 清晰度相同时保留前一张，避免结果漂移。
- 继续报告 `candidates`、`retained`、`removed_near_duplicates`。
- 筛选仍属于独立 `SelectingFrames` 阶段。
- 在所有候选指标成功计算前不得删除任何 JPEG。

### 3.2 COLMAP 输入输出契约

- 相机模型继续使用 `SIMPLE_RADIAL`。
- 同一视频继续使用 `ImageReader.single_camera=1`。
- 默认匹配仍是 `SIFT_BRUTEFORCE + sequential_matcher`。
- 默认顺序重叠继续为 `10`，本期不顺带调整 loop detection 或 quadratic overlap。
- 下游继续消费已验证的最佳稀疏模型，并整理为训练输入的 `sparse/0`。
- CUDA、Caspar 或回退尝试不得共享可能部分写入的输出目录。

### 3.3 产品和运行契约

- CPU-only 机器必须继续可完整生成 PLY。
- 用户取消任务后必须终止当前子进程并清理该次尝试的临时目录。
- UI 显示的设备和后端必须来自实际生效配置，不能只来自用户选择。
- 任何回退必须写入事件、项目状态和日志，不允许静默回退。
- Brush 保持稳定默认训练后端，本期不把 COLMAP 改造与 gsplat 改造耦合。

## 4. 里程碑 0：冻结基线与建立可恢复边界

### 4.0 实施记录（2026-08-22）

- 已建立可恢复备份：`.backup/20260822-142556-colmap-acceleration/`。
- 本机基线：NVIDIA GeForce RTX 5090 D v2、驱动 610.88、24455 MiB 显存；CUDA COLMAP `4.1.1`（commit `a0d785f`）已确认可启动并暴露 GPU 参数。
- 尚未取得计划要求的 45/84/631 帧三组真实样本三次运行中位数；因此本文不宣称任何实际加速倍数。

### 4.1 目标

在改动算法或命令行前，固定代码、引擎和样本证据，确保后续每项收益可以单独归因。

### 4.2 操作

1. 创建带时间戳的 `.backup/<timestamp>-colmap-acceleration/`。
2. 备份计划修改的 Rust 文件、`Cargo.toml`、`Cargo.lock`、`engines/manifest.json` 和相关测试。
3. 记录当前 CPU/CUDA COLMAP 的：
   - `colmap -h` 版本、提交、CUDA 状态；
   - `feature_extractor -h`、`sequential_matcher -h`、`mapper -h` 关键参数；
   - 所有直接依赖 DLL 的文件名、大小和 SHA-256；
   - NVIDIA 驱动、GPU 名称和可用显存。
4. 固定三个代表数据集：
   - 小：约 42 张保留帧；
   - 中：约 64 张保留帧、84 张候选帧；
   - 大：约 631 张保留帧。
5. 将三个数据集的抽帧结果复制为只读基准输入。COLMAP 对比全部从同一帧目录开始，避免把筛选变化混入 COLMAP 比较。
6. 预热一次后，每个配置运行三次，记录中位数和最慢一次。

### 4.3 需要记录的指标

```text
probe_ms
extract_ms
select_ms
colmap_process_start_ms
colmap_features_ms
colmap_matching_ms
colmap_mapping_ms
reconstruction_validation_ms
training_ms
export_ms
total_ms
candidate_frames
retained_frames
registered_images
registered_ratio
model_count
points3d
mean_reprojection_error
peak_ram_mb
peak_vram_mb
effective_colmap_backend
effective_feature_device
effective_matching_device
effective_ba_backend
fallback_reason
```

### 4.4 完成标准

- 三个样本均有可复现的基线记录。
- 能从日志区分进程启动、特征、匹配、映射和训练时间。
- 基线没有使用新的并行筛选或 Caspar。
- 备份目录可以恢复所有准备修改的源文件和 manifest。

## 5. 里程碑 1：确定性 CPU 并行帧筛选

### 5.1 设计原则

每张候选图片的 `hash` 和 `sharpness` 可独立计算；近重复分组与“保留更清晰帧”的决策必须串行按源顺序执行。实现分为两个阶段：

```text
阶段 A：并行只读计算
paths.par_iter() -> Result<CandidateMetrics>

阶段 B：顺序决策与提交
sorted metrics -> duplicate grouping -> deletion plan -> delete discarded files
```

这样既能使用多核，又保留当前相邻分组语义。

### 5.2 数据结构

建议新增：

```rust
struct CandidateMetrics {
    path: PathBuf,
    hash: u64,
    sharpness: f64,
}

struct FrameSelectionPlan {
    candidates: u64,
    keep: Vec<PathBuf>,
    discard: Vec<PathBuf>,
}
```

`compute_candidate_metrics` 只能读取文件，不得删除。`build_selection_plan` 是纯顺序逻辑。`commit_selection_plan` 最后执行删除并生成报告。

### 5.3 并行度

- 使用 Rayon 有界线程池或等价实现。
- 默认线程数为 `min(物理核心数, 8)`，以后再根据内存证据调整。
- 不直接使用无限制的全局线程数，因为同时解码 1920 像素 JPEG 会放大内存峰值。
- 在已有 Tokio 异步管线中通过 `spawn_blocking` 运行整个 CPU 筛选任务，避免阻塞异步运行时工作线程。
- 并行任务完成数使用原子计数器生成单调进度；不能假设候选会按文件顺序完成。

### 5.4 数学优化分两步实施

第一步只做低风险变更：

- 将 32×8 的余弦表放入 `OnceLock` 或等价静态缓存。
- 复用每张图已解码的 `DynamicImage`。
- 并行计算当前完全相同的 pHash 和 Laplacian 实现。

第二步只有在黄金测试证明 hash 和选择结果不变时才启用：

- 将二维直接 DCT 改为两遍可分离 DCT。
- 或使用固定版本的成熟 DCT 库。
- 浮点实现若导致边界 hash 漂移，保留旧 DCT，只使用并行与静态缓存。

本期不把 32×32 pHash 输入改为从 256×256 灰度图二次缩放，因为这会改变像素插值路径，可能要求重新标定汉明距离阈值。

### 5.5 错误与删除策略

- 任一图片解码或指标计算失败：整个筛选失败，不删除任何候选文件。
- 全部指标成功后才生成 discard 列表。
- 删除时若失败：报告具体文件，任务失败，并保留其余未删除文件；项目目录仍可诊断。
- 不使用通配符删除，只删除计划中经过规范化、确认位于当前项目 `frames` 目录的明确路径。

### 5.6 测试

- 固定图片集的每张 pHash 值黄金测试。
- 固定图片集的 Laplacian 排序测试。
- 连续相似组三张图只保留最清晰帧。
- 清晰度相等时保留前一张。
- 并行完成顺序变化时输出文件集合不变。
- 中途解码失败时零删除。
- 删除失败时错误包含目标路径且不越出项目目录。
- 候选为空、单张、全部相似、全部不同。
- 完整 Rust 测试套件，而不只是筛选模块定向测试。

### 5.7 性能门禁

- 45 张和 84 张样本的保留文件名必须与基线完全一致。
- 84 张目标中位数 5–15 秒；即使未达到目标，也必须比基线 58 秒至少改善 2 倍，才允许默认启用。
- 峰值 RAM 不超过串行基线增加 1.5 GB；超过时降低默认线程数。

### 5.8 实施状态（已完成）

- 已引入 Rayon，并使用 `min(available_parallelism, 8)` 的受控线程池。
- `CandidateMetrics` 的解码、pHash 与 Laplacian 计算并行执行；选择计划与删除提交串行执行。
- DCT 余弦表使用 `OnceLock` 缓存；清晰度相等时仍保留前一帧。
- 失败时先终止指标计算，未进入提交阶段的 JPEG 不会被删除；已有单元测试覆盖。
- `PipelineRunner` 通过 `tokio::task::spawn_blocking` 调度该 CPU 密集步骤。

## 6. 里程碑 2：真正启用 CUDA SIFT 和 CUDA 匹配

### 6.1 配置模型

不要继续根据 executable 路径推断行为。建议引入明确配置：

```rust
enum ColmapComputeMode {
    Cpu,
    Cuda { gpu_index: i32 },
}

struct ColmapFeatureOptions {
    compute: ColmapComputeMode,
    feature_type: Sift,
}

struct ColmapMatchingOptions {
    compute: ColmapComputeMode,
    matching_type: SiftBruteforce,
    overlap: u32,
}
```

本期枚举中只实现 SIFT 和 SIFT_BRUTEFORCE，避免为暂不实施的 LightGlue 暴露无效选项。

### 6.2 命令行映射

CPU：

```text
--FeatureExtraction.type SIFT
--FeatureExtraction.use_gpu 0
--FeatureMatching.type SIFT_BRUTEFORCE
--FeatureMatching.use_gpu 0
```

CUDA：

```text
--FeatureExtraction.type SIFT
--FeatureExtraction.use_gpu 1
--FeatureExtraction.gpu_index -1
--FeatureMatching.type SIFT_BRUTEFORCE
--FeatureMatching.use_gpu 1
--FeatureMatching.gpu_index -1
```

参数名必须以本地固定的 COLMAP 4.1.1 `-h` 输出为准；实施时不得根据记忆填写未验证参数。

### 6.3 尝试目录与回退边界

CUDA 运行可能在数据库中部分写入特征或匹配，因此不能在同一数据库上原地切换 CPU。建议目录：

```text
work/colmap-attempts/cuda/
  database.db
  sparse/
  logs/

work/colmap-attempts/cpu-fallback/
  database.db
  sparse/
  logs/

work/colmap/
  database.db      # 验收后提升或复制
  sparse/0/        # 验收后规范化输出
```

回退只在以下能力/运行错误发生：

- 无兼容 CUDA 设备或驱动。
- CUDA DLL/运行时加载失败。
- COLMAP 报告 CUDA 不可用。
- 显存不足。
- CUDA 子进程非零退出且错误被分类为设备/运行时错误。

图片不足、匹配图差、注册率低等数据质量问题不能伪装成 CUDA 能力问题。此类失败应进入正常重建诊断，不自动声称 CPU 可以修复。

### 6.4 生效状态与事件

项目状态新增或补齐：

```text
requested_colmap_backend
effective_colmap_backend
feature_compute_device
matching_compute_device
feature_gpu_index
matching_gpu_index
cuda_fallback_used
cuda_fallback_reason
colmap_version
```

UI 只有在进程参数确定且 CUDA 健康检查通过后才能显示“CUDA 特征提取/匹配”。回退时发送一次清晰事件，例如：“CUDA SIFT 因显存不足失败，正在使用独立 CPU 数据库重试”。

### 6.5 测试

- CPU 后端参数固定为 `use_gpu=0`。
- CUDA 后端参数固定为 `use_gpu=1`，并传递验证过的 GPU index。
- 事件显示值与实际 ProcessSpec 一致。
- CUDA 尝试失败不会污染 CPU fallback 数据库。
- 非 CUDA 数据质量失败不触发错误的 CPU 回退。
- 取消发生在特征或匹配阶段时，当前子进程和尝试目录正确收口。
- 真实机器日志必须包含 GPU SIFT/匹配证据；仅 `exitCode=0` 不算 CUDA 功能验收。

### 6.6 验收

- 与相同帧输入的 CPU 基线相比，注册率下降不超过 2 个百分点。
- 平均重投影误差不高于基线 10%。
- 三维点数不低于基线 90%，除非有明确证据表明基线含大量离群点。
- 特征和匹配阶段中位数必须改善；若小任务受进程启动影响没有改善，仍需保证大任务明显改善。

### 6.7 实施状态（部分完成）

- 已实现 `ColmapComputeMode`、`ColmapFeatureOptions` 与 `ColmapMatchingOptions`。
- CPU 命令明确传递 `SIFT` / `SIFT_BRUTEFORCE` 与 `use_gpu=0`；CUDA 明确传递 `use_gpu=1`、`gpu_index=-1`。参数来自本机 4.1.1 帮助输出。
- CPU/CUDA 输出分别写入 `work/colmap-attempts/cpu/` 与 `work/colmap-attempts/cuda/`，不共享数据库或稀疏输出。
- 已实现仅针对 CUDA 运行时错误的 CPU fallback，并写入 `requested/effective` 设备字段与原因；数据质量失败不会触发该回退。CUDA 真实设备日志与端到端质量基准仍需单独验收。

## 7. 里程碑 3：固定 COLMAP 4.1.1 发行物和 manifest

### 7.1 目的

确保开发目录中验证的 CUDA 行为与安装包一致，避免 manifest 声明、缓存归档和实际 executable 漂移。

### 7.2 固定内容

- 官方 release tag：`4.1.1`。
- `colmap -h` 实际版本、提交和 `with CUDA` 状态。
- CPU/no-CUDA 与 CUDA 包分别固定，不能共享错误的 `actualVersion`。
- 下载归档 URL 和完整 64 位 SHA-256。
- 所有直接打包的 executable/DLL SHA-256。
- COLMAP BSD-3-Clause 许可文件。
- CUDA、ONNX Runtime、Caspar/cuDSS 等随包组件的许可证和再分发说明。
- 可选 CUDA 包的安装策略和磁盘体积。

### 7.3 健康检查

安装后执行只读检查：

1. executable 存在且哈希匹配。
2. `colmap -h` 返回预期版本和 CUDA 状态。
3. `feature_extractor -h` 暴露 CUDA 参数。
4. `sequential_matcher -h` 暴露 SIFT GPU 参数。
5. `mapper -h` 暴露 `CASPAR` 可选后端参数。
6. 使用小型自带测试集完成 CUDA SIFT smoke test。
7. 使用已知稀疏问题完成 Caspar BA smoke test；只检查帮助文本不算运行验收。

### 7.4 打包门禁

- `verify-engines`、license verifier、schema 校验全部通过。
- 安装包解包后的文件哈希与 manifest 一致。
- 在没有开发目录和系统 Python/CUDA Toolkit 的干净机器上运行 smoke test。
- CPU-only 安装不包含意外 CUDA/cuDNN DLL。
- CUDA 包缺失时 UI 明确显示可安装/不可用，而不是静默使用 CPU executable 并显示 CUDA。

### 7.5 实施状态（部分完成）

- `manifest.json` 已固定到官方 `4.1.1` Windows CPU/CUDA URL 与 64 位 SHA-256。
- CUDA 可执行文件 SHA-256 已列入 `optionalFiles[]`；校验脚本检查 CUDA 宣告、特征/匹配 GPU 参数、Mapper BA 参数与主程序哈希。
- CPU 归档的实际帮助文本仍报告 `4.1.0.dev0 ... without CUDA`，manifest 以实际输出记录该差异，不能把 release tag 当作 binary version 伪报。
- CUDA SIFT smoke test、Caspar smoke test、所有 DLL 哈希与干净机器打包验收仍待后续里程碑。

## 8. 里程碑 4：中大型任务启用增量 Mapper + Caspar

### 8.1 路由策略

初始策略按保留帧数路由，阈值在基准后可调整：

| 保留帧数 | 默认 Mapper | BA 后端 |
|---:|---|---|
| 1–150 | incremental `mapper` | Ceres |
| 151 及以上，Caspar 健康 | incremental `mapper` | Ceres local + Caspar global |
| 151 及以上，Caspar 不健康 | incremental `mapper` | Ceres |

不根据候选帧数路由，因为真正影响 COLMAP 的是筛选后保留帧数。

**实施状态：** 已按该阈值路由。CASPAR 和 Ceres 分别输出至 `incremental-caspar/sparse/`、`incremental-ceres/sparse/`；CASPAR 的进程、模型解析或低于 50% 注册率失败均会回退 Ceres，取消不会触发回退。该路径已通过参数和单元测试，但还没有 151+ 帧真实重建的 CASPAR 成功证据，故继续标记为实验。

设置已提供 `Mapper BA = 自动 / 强制 Ceres / 强制 CASPAR`。公平基准应在两次运行中均选择 CUDA，仅切换此设置；CPU 下即使选择强制 CASPAR，实际也会使用 Ceres，项目记录会保留请求值和实际值。

### 8.2 配置结构

建议增加：

```rust
enum IncrementalBaBackend {
    Ceres { use_gpu: bool, gpu_index: i32 },
    Caspar { gpu_index: i32 },
}

struct IncrementalMapperOptions {
    ba_backend: IncrementalBaBackend,
}
```

Caspar 路径使用本地 4.1.1 已验证的：

```text
--Mapper.ba_local_backend CERES
--Mapper.ba_global_backend CASPAR
--Mapper.ba_gpu_index -1
```

COLMAP 4.1.1 会拒绝 `ba_local_backend=CASPAR`；CASPAR 仅用于 global BA。不要把 `Mapper.ba_use_gpu=1` 当作 Caspar 开关；该参数属于 Ceres GPU 路径。最终参数组合以固定二进制帮助文本和 smoke test 为准。

### 8.3 独立尝试目录

```text
work/colmap-attempts/incremental-caspar/sparse/
work/colmap-attempts/incremental-ceres/sparse/
```

两条路线可以读取同一份已经完成并只读使用的 `database.db`，但不能共享 `sparse` 输出目录。验收后只提升被选中的模型。

### 8.4 Caspar 自动回退条件

本期允许的自动回退仅限增量 Caspar -> 增量 Ceres：

- Caspar 未编译或运行时依赖缺失。
- GPU/驱动/cuDSS 初始化失败。
- 显存不足。
- Mapper 非零退出。
- 没有生成可解析模型。
- 最佳模型 `registered_images == 0` 或 `points3d == 0`。
- 注册比例低于现有硬失败门禁 50%。

注册率 50%–90% 不立即双跑 Ceres，因为每次都双跑会抵消 Caspar 加速。该区间沿用现有质量报告并记录警告；如果后续真实样本证明 Caspar 在此区间存在系统性退化，再调整门禁。

### 8.5 结果提升

1. 对尝试目录运行现有 `best_sparse_model`。
2. 验证模型文件、图片注册数、三维点数和注册比例。
3. 将通过门禁的最佳模型规范化到正式 `work/colmap/sparse/0`。
4. 写入 `effective_ba_backend`、是否回退、尝试耗时和回退原因。
5. 训练后端只能读取正式规范化目录，不能扫描 attempt 目录猜测结果。

### 8.6 测试与验收

- 150/151 张边界路由测试。
- Caspar 参数和 Ceres 参数互斥测试。
- Caspar 运行失败触发 Ceres，且两个 sparse 目录互不污染。
- Caspar 输出空模型触发 Ceres。
- Caspar 成功且通过门禁时不额外运行 Ceres。
- 取消 Caspar 后不应未经用户请求自动开始 Ceres。
- 631 张样本比较 Caspar 与原增量 Ceres：注册率差不超过 2 个百分点、重投影误差不高于 10%、三维点数不低于 90%。
- 只有在 Mapper 中位数明确改善且未增加异常失败率时，才把 151+ 默认路由设为 Caspar。

## 9. 里程碑 5：综合基准、发布和回滚

### 9.1 基准矩阵

| 配置 | 串行筛选 | 并行筛选 | CPU SIFT | CUDA SIFT | Ceres | Caspar |
|---|---:|---:|---:|---:|---:|---:|
| 原始基线 | 是 | 否 | 是 | 否 | 是 | 否 |
| 仅筛选优化 | 否 | 是 | 是 | 否 | 是 | 否 |
| CUDA COLMAP | 否 | 是 | 否 | 是 | 是 | 否 |
| 本期最终 | 否 | 是 | 否 | 是 | 小任务 | 中/大任务 |

每个配置对固定小、中、大帧目录执行一次预热和三次正式运行。COLMAP 微基准不运行 Brush；端到端基准另行运行 Brush，避免训练噪声掩盖 SfM 变化。

### 9.2 统一质量门禁

- 输入帧文件名和文件内容一致。
- 筛选改造后的保留帧列表与基线一致。
- 注册比例相对基线下降不超过 2 个百分点。
- 三维点数不低于基线 90%。
- 平均重投影误差不高于基线 10%。
- 输出至少包含一个可解析稀疏模型；不能产生额外碎片模型而不报告。
- 相同训练后端能够消费规范化 `sparse/0` 并生成合法 PLY。
- PLY header、vertex count、文件大小和查看器加载均通过现有校验。

### 9.3 性能门禁

- 84 张筛选中位数至少提升 2 倍，目标 5–15 秒。
- CUDA 特征/匹配在 631 张样本上必须明显快于 CPU 基线。
- Caspar Mapper 在 631 张样本上必须明显快于 Ceres，同时通过质量门禁。
- 报告每项的绝对秒数和端到端占比，不只报告倍数。
- CUDA、Caspar 初始化和进程启动时间计入阶段时间。
- 回退运行的总时间单独报告，不能只报告失败前或回退后的局部时间。

### 9.4 功能开关与回滚

建议保留内部配置：

```text
frameSelectionParallel = true/false
colmapGpuFeatures = auto/off
incrementalBaBackend = auto/ceres/caspar
casparMinImages = 151
```

发布策略：

1. 并行筛选在黄金测试完全一致后默认开启，可一键回串行。
2. CUDA 特征/匹配在健康检查通过时默认开启，设备失败自动使用独立 CPU 尝试。
3. Caspar 首个版本保留实验标识；收集代表样本后再默认用于 151+。
4. 任一阶段发现质量回归，可以单独关闭对应开关，不回退其他已验证优化。

## 10. 文件级改造清单

预计涉及文件如下，实施前以实际调用关系复核：

| 文件 | 计划变更 |
|---|---|
| `src-tauri/Cargo.toml` | 增加固定版本的并行依赖（若选择 Rayon） |
| `src-tauri/Cargo.lock` | 锁定依赖 |
| `src-tauri/src/video/select.rs` | 拆分并行指标、顺序决策、删除提交；缓存 DCT 表 |
| `src-tauri/src/engines/colmap.rs` | 接收显式 feature/matching/mapper 配置，移除硬编码 CPU |
| `src-tauri/src/engines/health.rs` | CUDA、版本和 Caspar smoke 状态 |
| `src-tauri/src/pipeline/runner.rs` | 后端路由、attempt 目录、回退、事件、计时和结果提升 |
| `src-tauri/src/pipeline/mod.rs` | 状态和计时字段 |
| `src-tauri/src/project/*` | 新字段序列化默认值和旧项目兼容 |
| `engines/manifest.json` | 固定真实 4.1.1 包、哈希、运行时和许可 |
| `README.md` / `CODE_WIKI.md` | 用户可见能力、限制、回退和诊断说明 |
| Rust 集成/单元测试 | 参数、确定性、错误分类、回退、质量门禁 |

如果工作区不是可靠 Git 仓库，备份目录是恢复依据；不得使用 `git reset --hard` 或删除现有未归属改动。

## 11. 备选方案：独立 GLOMAP 路线与自动质量回退

**状态：本期暂不实施。**

未来只有在以下前置条件满足后才启动：

- 500+ 张任务仍由增量 Mapper 主导耗时。
- 已有可靠的环拍闭环匹配图。
- 可以从标定信息提供焦距，或验证 `view_graph_calibrator` 的稳定性。
- 可以在数据库副本上运行校准，绝不原地破坏增量路线数据库。
- 本地固定 COLMAP 版本明确支持所需 global mapper 参数。

预备设计：

```text
已完成的 feature/matches 数据库
  -> copy database for global route
  -> optional view_graph_calibrator on copy
  -> global_mapper into isolated sparse-global/
  -> validate global result
  -> pass: promote global result
  -> fail: run or select incremental Caspar/Ceres result
```

未来质量门禁应至少包括：

- `global_mapper` 进程成功。
- 模型可解析且非空。
- 注册比例达到绝对门禁，并与增量基准相差不超过允许值。
- 三维点数、平均重投影误差和碎片模型数合格。
- 环拍首尾相机关系没有明显断裂。
- 下游训练能够消费该模型并生成合法 PLY。

由于当前 4.1.1 `global_mapper` 未暴露 Caspar BA 后端，本备选不能把“GLOMAP + Caspar”当作本地已具备的组合。未来若升级版本，必须重新做参数、依赖和许可证审计。

## 12. 备选方案：预置 ONNX 的 LightGlue 恢复模式

**状态：本期暂不实施，且排在 GLOMAP 评估之后。**

未来触发条件：

- CUDA SIFT brute-force 在困难素材上注册率持续不足。
- 失败可归因于匹配质量，而不是抽帧过疏、运动模糊、内参错误或闭环配对缺失。
- 产品允许增加 ONNX 模型和 CUDA Runtime 的安装体积。

优先顺序：

1. 保持 SIFT 特征，仅把匹配器切换为 `SIFT_LIGHTGLUE`。
2. 只有 SIFT-LightGlue 仍失败时，实验 `ALIKED + ALIKED_LIGHTGLUE`。
3. 不允许 SIFT 描述子配 ALIKED-LightGlue，反之亦然。

未来需要完成：

- 固定 ONNX 模型 URL、版本、SHA-256 和许可证。
- 将模型预置在引擎目录，禁止任务中途联网下载。
- 健康检查 ONNX Runtime CUDA provider 和模型可加载性。
- 每种 matcher 使用独立数据库，或在重匹配前明确清理旧 matches。
- 注册率不足时才触发恢复模式，并在日志中说明恢复原因。
- 对速度、显存、匹配数、inlier ratio、注册率和重投影误差做独立评测。

LightGlue 不能替代闭环候选对生成；即使未来启用，仍需单独解决环拍首尾应该匹配哪些图片的问题。

## 13. 备选方案：完整 CUDA 帧筛选

**状态：本期暂不实施。**

只有在 CPU 并行完成后，候选帧常态超过 500–1000 张且筛选仍占主要时间，才评估批量 nvJPEG 解码、CUDA 灰度/缩放、Laplacian 和 DCT 融合。仅把 32×32 DCT kernel 搬到 CUDA、而 JPEG 仍在 CPU 解码并逐帧传输，通常不会形成合理的端到端收益。

## 14. 最终完成定义

本期只有同时满足以下条件才算完成：

- 两份设计文档与实际实现保持一致。
- 修改前备份可恢复。
- 45/84 张筛选结果与基线完全一致。
- CPU-only 路线完整通过。
- 真实 NVIDIA 机器证明 SIFT 特征和匹配实际使用 CUDA。
- 631 张任务证明 Caspar 实际运行并改善 Mapper 时间。
- CUDA 与 Caspar 回退均使用隔离目录并留下明确证据。
- 相同输入、设备和质量预设下完成三次运行中位数比较。
- 注册率、三维点、重投影误差和 PLY 输出通过质量门禁。
- 完整 Rust 测试、引擎/许可证校验和桌面打包通过。
- GLOMAP 和 LightGlue 没有被误接入本期运行路径，只保留本文备选设计。
