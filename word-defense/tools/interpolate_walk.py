#!/usr/bin/env python3
"""Double the 6-pose RGBA walk cycles with bidirectional optical-flow inbetweens.

Offline only: install numpy, pillow and opencv-python-headless in a virtualenv.
Run with no arguments to rebuild assets/arena/walk_smooth from assets/arena/walk.
"""
from __future__ import annotations

import argparse
from pathlib import Path

import cv2
import numpy as np
from PIL import Image


ARENA = Path(__file__).resolve().parents[1] / "assets" / "arena"
POSES = 6
KINDS = ("walker", "runner", "armor", "dog", "shield", "bear", "boss")


def remap(values: np.ndarray, points: np.ndarray) -> np.ndarray:
    return cv2.remap(values, points, None, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)


def flow_guide(rgba: np.ndarray) -> np.ndarray:
    # Ignore undefined RGB under full transparency. Contrast at the alpha
    # boundary keeps the limbs and drapery in the flow, even with dark paint.
    alpha = rgba[:, :, 3].astype(np.float32) / 255
    gray = cv2.cvtColor(rgba[:, :, :3], cv2.COLOR_RGB2GRAY).astype(np.float32)
    guide = (gray * 0.72 + 50) * alpha
    return cv2.GaussianBlur(np.uint8(np.round(guide)), (3, 3), 0.55)


def dis_flow(first: np.ndarray, second: np.ndarray) -> np.ndarray:
    dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    dis.setFinestScale(0)
    dis.setGradientDescentIterations(30)
    dis.setVariationalRefinementIterations(8)
    return dis.calc(first, second, None)


def midpoint_projection(
    rgba: np.ndarray, forward: np.ndarray, reverse: np.ndarray, grid: np.ndarray,
) -> tuple[np.ndarray, np.ndarray]:
    # Invert x_mid = x_src + 0.5 * flow(x_src) and sample premultiplied color.
    # Damping the inverse lookup avoids oscillations around fast-moving edges.
    origin = grid - forward * 0.5
    for _ in range(4):
        origin = origin * 0.40 + (grid - remap(forward, origin) * 0.5) * 0.60
    source = rgba.astype(np.float32) / 255
    source[:, :, :3] *= source[:, :, 3:4]
    reverse_at_target = remap(reverse, grid + forward)
    cycle_error = np.linalg.norm(forward + reverse_at_target, axis=2)
    confidence = remap(np.exp(-cycle_error / 8), origin)
    return remap(source, origin), confidence


def signed_shape(mask: np.ndarray) -> np.ndarray:
    inside = cv2.distanceTransform(np.uint8(mask), cv2.DIST_L2, 3)
    outside = cv2.distanceTransform(np.uint8(~mask), cv2.DIST_L2, 3)
    return inside - outside


def rgba_colors(premul: np.ndarray) -> np.ndarray:
    return premul[:, :, :3] / np.maximum(1e-6, premul[:, :, 3:4])


def foot_line(pose: np.ndarray) -> int:
    return int(np.nonzero(np.max(pose[:, :, 3], axis=1) >= 2)[0][-1])


def interpolate(first: np.ndarray, second: np.ndarray, airborne: bool) -> tuple[np.ndarray, float, bool]:
    # Enclose the poses in extra clear pixels so the flow sees complete shoes
    # at the original atlas borders. Only the original cell is written back.
    pad = 12
    A, B = [np.pad(pose, ((pad, pad), (pad, pad), (0, 0))) for pose in (first, second)]
    grid = np.indices(A.shape[:2], dtype=np.float32)[::-1].transpose(1, 2, 0).copy()
    a_guide, b_guide = flow_guide(A), flow_guide(B)
    a_to_b, b_to_a = dis_flow(a_guide, b_guide), dis_flow(b_guide, a_guide)
    a, conf_a = midpoint_projection(A, a_to_b, b_to_a, grid)
    b, conf_b = midpoint_projection(B, b_to_a, a_to_b, grid)
    mask_a, mask_b = a[:, :, 3] > 0.48, b[:, :, 3] > 0.48
    overlap = float((mask_a & mask_b).sum() * 2 / max(1, mask_a.sum() + mask_b.sum()))
    single_projection = overlap < 0.84
    if single_projection:
        # Different visibility at an occluded elbow or leg can leave two
        # copies of a limb. Prefer one directional motion projection rather
        # than overlaying two partially-transparent silhouettes.
        mean_a = float(conf_a[mask_a].mean()) if mask_a.any() else 0
        mean_b = float(conf_b[mask_b].mean()) if mask_b.any() else 0
        pose = a if mean_a >= mean_b else b
        color = rgba_colors(pose)
        alpha = pose[:, :, 3]
    else:
        # Compose a *single* silhouette via signed shapes, then draw colors
        # only from visible, cycle-consistent correspondence in either pose.
        shape_a, shape_b = signed_shape(mask_a), signed_shape(mask_b)
        shape = (shape_a + shape_b) * 0.5
        alpha = np.clip(0.5 + shape * 0.58, 0, 1)
        wa = a[:, :, 3] * (0.18 + conf_a) ** 2
        wb = b[:, :, 3] * (0.18 + conf_b) ** 2
        color = (rgba_colors(a) * wa[:, :, None] + rgba_colors(b) * wb[:, :, None])
        color /= np.maximum(1e-6, wa[:, :, None] + wb[:, :, None])
        alpha *= (a[:, :, 3] + b[:, :, 3]) > 0.04
    height, width = first.shape[:2]
    rgba = np.clip(np.dstack((color, alpha)), 0, 1)
    before = foot_line(np.uint8(np.round(rgba * 255)))
    ground = pad + round((foot_line(first) + foot_line(second)) / 2)
    # Pin contact by correcting only the lower legs, not by sliding the
    # whole character up and down. Fast gaits may keep a small airborne gap.
    desired = max(ground - 0.035 * height, before) if airborne and before < ground else ground
    if abs(before - desired) >= 1:
        knee = pad + 0.58 * height
        points = grid.copy()
        relative = np.clip((points[:, :, 1] - knee) / max(desired - knee, 1), 0, 1)
        points[:, :, 1] += (before - desired) * relative**1.5
        rgba[:, :, :3] *= rgba[:, :, 3:4]
        rgba = remap(rgba, points)
        rgba[:, :, :3] = rgba_colors(rgba)
    output = np.uint8(np.round(np.clip(rgba[pad : pad + height, pad : pad + width], 0, 1) * 255))
    output[ground - pad + 1 :] = 0
    output[output[:, :, 3] < 2] = 0
    return output, overlap, single_projection


def make_atlas(source: Path, destination: Path) -> None:
    with Image.open(source) as opened:
        rgba = np.array(opened.convert("RGBA"))
    if rgba.shape[1] % POSES:
        raise ValueError(f"{source.name} isn't a {POSES}-pose horizontal atlas.")
    poses = np.split(rgba, POSES, axis=1)
    result, quality, fallbacks = [], [], []
    for index, pose in enumerate(poses):
        midpoint, score, fallback = interpolate(pose, poses[(index + 1) % POSES], source.stem in {"dog", "runner"})
        if not midpoint[:, :, 3].any() or any(np.array_equal(midpoint, p) for p in poses):
            raise ValueError(f"{source.name} midpoint {index + 1} is empty or identical to a key pose.")
        result.extend((pose, midpoint))
        quality.append(score)
        if fallback:
            fallbacks.append(index + 1)
    atlas = np.concatenate(result, axis=1)
    destination.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(atlas).save(destination, optimize=True)
    scores = ", ".join(f"{score:.2f}" for score in quality)
    print(f"{destination.name}: {len(result)} poses, {atlas.shape[1]}x{atlas.shape[0]}, "
          f"flow mask agreement [{scores}], single-projection pairs {fallbacks}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input-dir", type=Path, default=ARENA / "walk")
    parser.add_argument("--output-dir", type=Path, default=ARENA / "walk_smooth")
    parser.add_argument("--kind", choices=KINDS, action="append")
    args = parser.parse_args()
    if args.input_dir.resolve() == args.output_dir.resolve():
        parser.error("input and output must be different directories")
    cv2.setNumThreads(1)
    for kind in args.kind or KINDS:
        make_atlas(args.input_dir / f"{kind}.png", args.output_dir / f"{kind}.png")


if __name__ == "__main__":
    main()
