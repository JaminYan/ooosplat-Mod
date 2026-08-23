"""Minimal, self-contained gsplat trainer for OOOSplat's COLMAP contract.

stdout is deliberately reserved for JSONL events; diagnostics use stderr.
"""
import argparse
from collections import OrderedDict
import json
import math
import struct
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image
import torch
from gsplat import rasterization
from gsplat.losses import opacity_reg_loss, scale_reg_loss
from gsplat.strategy import MCMCStrategy


def emit(event, **fields):
    print(json.dumps({"event": event, **fields}, ensure_ascii=False), flush=True)


def fail(code, message):
    emit("error", code=code, message=message)
    raise RuntimeError(message)


def read_cameras(path):
    models = {
        0: ("SIMPLE_PINHOLE", 3), 1: ("PINHOLE", 4),
        2: ("SIMPLE_RADIAL", 4), 3: ("RADIAL", 5),
        4: ("OPENCV", 8), 5: ("OPENCV_FISHEYE", 8),
    }
    cameras = {}
    with path.open("rb") as stream:
        count = struct.unpack("<Q", stream.read(8))[0]
        for _ in range(count):
            camera_id, model_id, width, height = struct.unpack("<iiQQ", stream.read(24))
            if model_id not in models:
                fail("unsupported_camera_model", f"COLMAP camera model {model_id} is unsupported")
            _, parameter_count = models[model_id]
            parameters = struct.unpack("<" + "d" * parameter_count, stream.read(8 * parameter_count))
            if model_id in (0, 2, 3):
                fx = fy = parameters[0]; cx, cy = parameters[1:3]
            else:
                fx, fy, cx, cy = parameters[:4]
            cameras[camera_id] = (int(width), int(height), float(fx), float(fy), float(cx), float(cy))
    return cameras


def read_images(path):
    images = []
    with path.open("rb") as stream:
        count = struct.unpack("<Q", stream.read(8))[0]
        for _ in range(count):
            image_id = struct.unpack("<i", stream.read(4))[0]
            qvec = struct.unpack("<dddd", stream.read(32))
            tvec = struct.unpack("<ddd", stream.read(24))
            camera_id = struct.unpack("<i", stream.read(4))[0]
            name = bytearray()
            while (char := stream.read(1)) != b"\x00":
                name.extend(char)
            point_count = struct.unpack("<Q", stream.read(8))[0]
            stream.seek(point_count * 24, 1)
            images.append((image_id, qvec, tvec, camera_id, name.decode("utf-8")))
    return images


def read_points(path, maximum):
    points = []
    with path.open("rb") as stream:
        count = struct.unpack("<Q", stream.read(8))[0]
        stride = max(1, math.ceil(count / maximum))
        for index in range(count):
            point_id, x, y, z, r, g, b, error, track = struct.unpack("<QdddBBBdQ", stream.read(51))
            stream.seek(track * 8, 1)
            if index % stride == 0:
                points.append(((x, y, z), (r / 255.0, g / 255.0, b / 255.0)))
    if not points:
        fail("empty_sparse_model", "COLMAP points3D.bin contains no points")
    return points


def qvec_rotation(q):
    w, x, y, z = q
    return torch.tensor([
        [1 - 2 * (y*y + z*z), 2 * (x*y - z*w), 2 * (x*z + y*w)],
        [2 * (x*y + z*w), 1 - 2 * (x*x + z*z), 2 * (y*z - x*w)],
        [2 * (x*z - y*w), 2 * (y*z + x*w), 1 - 2 * (x*x + y*y)],
    ], dtype=torch.float32)


def export_ply(path, means, colors, opacities, scales, quats, min_opacity):
    active = opacities.sigmoid().reshape(-1) > min_opacity
    if not bool(active.any()):
        active[opacities.reshape(-1).argmax()] = True
    means, colors, opacities, scales, quats = (
        means[active], colors[active], opacities[active], scales[active], quats[active]
    )
    means, colors = means.detach().cpu().numpy(), colors.detach().cpu().numpy()
    opacity = opacities.detach().cpu().numpy().reshape(-1)
    scales, quats = scales.detach().cpu().numpy(), quats.detach().cpu().numpy()
    header = "\n".join([
        "ply", "format binary_little_endian 1.0", f"element vertex {len(means)}",
        "property float x", "property float y", "property float z",
        "property float nx", "property float ny", "property float nz",
        "property float f_dc_0", "property float f_dc_1", "property float f_dc_2",
        "property float opacity", "property float scale_0", "property float scale_1", "property float scale_2",
        "property float rot_0", "property float rot_1", "property float rot_2", "property float rot_3", "end_header\n",
    ]).encode("ascii")
    with path.open("wb") as stream:
        stream.write(header)
        for index in range(len(means)):
            dc = (colors[index] - 0.5) / 0.28209479177387814
            values = (*means[index], 0., 0., 0., *dc, opacity[index], *scales[index], *quats[index])
            stream.write(struct.pack("<17f", *values))
    return len(means)


def safe_splat_cap(requested, total_vram_mb):
    """Reserve most VRAM for optimizer and rasterization buffers, not points."""
    if total_vram_mb < 10_000:
        budget = 750_000
    elif total_vram_mb < 14_000:
        budget = 1_250_000
    elif total_vram_mb < 20_000:
        budget = 1_750_000
    elif total_vram_mb < 30_000:
        budget = 3_000_000
    else:
        budget = 4_000_000
    return min(int(requested), budget)


def image_cache_budget_mb(total_vram_mb):
    """Limit decoded-image residency so 8--24 GB cards retain training headroom."""
    return max(256, min(1024, total_vram_mb // 12))


def main(config_path):
    config = json.loads(Path(config_path).read_text(encoding="utf-8"))
    if config.get("schemaVersion") != 1:
        fail("invalid_config", "schemaVersion must be 1")
    data = Path(config["dataDir"])
    result = Path(config["resultDir"]); result.mkdir(parents=True, exist_ok=True)
    output = Path(config["outputPly"])
    images_dir, model_dir = data / "images", data / "sparse" / "0"
    if not torch.cuda.is_available():
        fail("cuda_unavailable", "CUDA is unavailable in the gsplat runtime")
    cameras = read_cameras(model_dir / "cameras.bin")
    images = [entry for entry in read_images(model_dir / "images.bin") if (images_dir / entry[4]).is_file()]
    if not images:
        fail("no_images", "training input has no readable COLMAP image")
    points = read_points(model_dir / "points3D.bin", int(config.get("maxSplats", 1_000_000)))
    device = torch.device("cuda")
    total_vram_mb = torch.cuda.get_device_properties(0).total_memory // 1048576
    torch.manual_seed(int(config.get("seed", 42)))
    params = torch.nn.ParameterDict({
        "means": torch.nn.Parameter(torch.tensor([item[0] for item in points], device=device, dtype=torch.float32)),
        "colors": torch.nn.Parameter(torch.logit(torch.tensor([item[1] for item in points], device=device).clamp(.01, .99))),
        "opacities": torch.nn.Parameter(torch.zeros((len(points),), device=device)),
        "scales": torch.nn.Parameter(torch.full((len(points), 3), -3.0, device=device)),
        "quats": torch.nn.Parameter(torch.tensor([[1., 0., 0., 0.]], device=device).repeat(len(points), 1)),
    })
    learning_rates = {"means": 0.002, "colors": 0.002, "opacities": 0.02, "scales": 0.005, "quats": 0.001}
    optimizers = {name: torch.optim.Adam([parameter], lr=learning_rates[name]) for name, parameter in params.items()}
    total = int(config["maxSteps"]); max_resolution = int(config["maxResolution"])
    batch_size = max(1, int(config.get("batchSize", 4)))
    configured_cap = int(config["maxSplats"])
    effective_cap = safe_splat_cap(configured_cap, total_vram_mb)
    min_opacity = float(config.get("mcmcMinOpacity", 0.005))
    opacity_regularization = float(config.get("mcmcOpacityReg", 0.01))
    scale_regularization = float(config.get("mcmcScaleReg", 0.01))
    refine_stop = max(501, int(total * 0.8))
    # MCMC uses a strict `< refine_stop_iter` comparison, so include the final
    # requested step instead of silently suppressing its last refine cycle.
    strategy = MCMCStrategy(
        cap_max=effective_cap, refine_start_iter=500, refine_stop_iter=refine_stop,
        noise_injection_stop_iter=refine_stop, refine_every=100, min_opacity=min_opacity,
    )
    strategy.check_sanity(params, optimizers)
    strategy_state = strategy.initialize_state()
    # Keep the complete decoded set in system RAM, then retain only a bounded
    # LRU window on the GPU.  The previous all-GPU approach could consume an
    # arbitrary part of an 8 GB card before the model itself started growing.
    cpu_samples, shape = [], None
    skipped_shapes = 0
    for _, qvec, tvec, camera_id, name in images:
        image = np.asarray(Image.open(images_dir / name).convert("RGB"), dtype=np.float32) / 255.0
        height, width = image.shape[:2]; scale = min(1.0, max_resolution / max(width, height))
        if scale < 1:
            image = np.asarray(Image.fromarray((image * 255).astype(np.uint8)).resize((round(width*scale), round(height*scale)), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0
        height, width = image.shape[:2]
        if shape is None:
            shape = (height, width)
        if (height, width) != shape:
            skipped_shapes += 1
            continue
        _, _, fx, fy, cx, cy = cameras[camera_id]
        view = torch.eye(4).unsqueeze(0)
        view[0, :3, :3] = qvec_rotation(qvec)
        view[0, :3, 3] = torch.tensor(tvec)
        K = torch.tensor([[[fx*scale, 0., cx*scale], [0., fy*scale, cy*scale], [0., 0., 1.]]])
        cpu_samples.append((torch.from_numpy(image), view, K))
    if not cpu_samples:
        fail("no_uniform_images", "no COLMAP images share a trainable raster size")
    if skipped_shapes:
        print(f"gsplat: skipped {skipped_shapes} non-uniform images", file=sys.stderr, flush=True)
    image_cache_mb = image_cache_budget_mb(total_vram_mb)
    image_bytes = shape[0] * shape[1] * 3 * 4
    resident_limit = max(batch_size, min(len(cpu_samples), (image_cache_mb * 1048576) // max(1, image_bytes)))
    gpu_samples = OrderedDict()

    def get_gpu_sample(index):
        if index in gpu_samples:
            gpu_samples.move_to_end(index)
            return gpu_samples[index]
        target, view, K = cpu_samples[index]
        sample = (
            target.to(device, non_blocking=True),
            view.to(device, non_blocking=True),
            K.to(device, non_blocking=True),
        )
        gpu_samples[index] = sample
        if len(gpu_samples) > resident_limit:
            gpu_samples.popitem(last=False)
        return sample

    emit(
        "ready", backend="gsplat", device=torch.cuda.get_device_name(0),
        vramMb=total_vram_mb, imageCacheMb=image_cache_mb,
        configuredMaxSplats=configured_cap, maxSplats=effective_cap,
        mcmcOpacityReg=opacity_regularization, mcmcScaleReg=scale_regularization,
        densifyStopStep=refine_stop,
    )
    started = time.monotonic()
    validation_index = len(cpu_samples) - 1 if len(cpu_samples) >= 3 else None
    training_count = len(cpu_samples) - 1 if validation_index is not None else len(cpu_samples)
    validation_every = 500
    best_validation, stale_validation_checks, densify_frozen = float("inf"), 0, False
    for step in range(1, total + 1):
        batch = [get_gpu_sample(((step - 1) * batch_size + index) % training_count) for index in range(batch_size)]
        target = torch.stack([item[0] for item in batch])
        view = torch.cat([item[1] for item in batch])
        K = torch.cat([item[2] for item in batch])
        height, width = shape
        render, _, info = rasterization(params["means"], params["quats"] / params["quats"].norm(dim=-1, keepdim=True).clamp_min(1e-6), params["scales"].exp(), params["opacities"].sigmoid(), params["colors"].sigmoid(), view, K, width, height, packed=False)
        reconstruction_loss = torch.nn.functional.l1_loss(render, target)
        loss = reconstruction_loss
        if opacity_regularization > 0:
            loss = loss + opacity_regularization * opacity_reg_loss(params["opacities"])
        if scale_regularization > 0:
            loss = loss + scale_regularization * scale_reg_loss(params["scales"])
        for optimizer in optimizers.values(): optimizer.zero_grad(set_to_none=True)
        loss.backward()
        for optimizer in optimizers.values(): optimizer.step()
        strategy.step_post_backward(params, optimizers, strategy_state, step, info, lr=learning_rates["means"])
        if validation_index is not None and step >= refine_stop // 4 and step % validation_every == 0:
            with torch.no_grad():
                validation_target, validation_view, validation_K = get_gpu_sample(validation_index)
                validation_render, _, _ = rasterization(params["means"], params["quats"] / params["quats"].norm(dim=-1, keepdim=True).clamp_min(1e-6), params["scales"].exp(), params["opacities"].sigmoid(), params["colors"].sigmoid(), validation_view, validation_K, width, height, packed=False)
                validation_loss = float(torch.nn.functional.l1_loss(validation_render, validation_target.unsqueeze(0)))
            if validation_loss < best_validation * 0.995:
                best_validation, stale_validation_checks = validation_loss, 0
            else:
                stale_validation_checks += 1
            emit("metric", name="validationL1", value=validation_loss)
            if not densify_frozen and stale_validation_checks >= 4:
                strategy.refine_stop_iter = step
                strategy.noise_injection_stop_iter = step
                densify_frozen = True
                emit("metric", name="densifyFrozenAtStep", value=step)
        if step == 1 or step == total or step % 100 == 0:
            emit("progress", step=step, total=total, loss=float(reconstruction_loss.detach()), splats=len(params["means"]))
    torch.cuda.synchronize()
    exported_splats = export_ply(output, params["means"], params["colors"].sigmoid(), params["opacities"], params["scales"], params["quats"] / params["quats"].norm(dim=-1, keepdim=True).clamp_min(1e-6), min_opacity)
    emit("metric", name="peakVramMb", value=torch.cuda.max_memory_allocated() // 1048576)
    emit("export", path=str(output), splats=exported_splats, logicalSplats=len(params["means"]))
    emit("completed", elapsedMs=round((time.monotonic() - started) * 1000))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(); parser.add_argument("--config", required=True)
    try:
        main(parser.parse_args().config)
    except Exception as error:
        if not isinstance(error, RuntimeError):
            emit("error", code="adapter_failure", message=str(error))
        sys.exit(1)
