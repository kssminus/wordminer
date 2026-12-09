#!/usr/bin/env python3
"""Bake the expanded roster's painted walk cycles for Godot, offline.

Install numpy, pillow and opencv-python-headless. Run with no arguments to
bake all sheets, or pass the IDs to bake. Each rig records landmarks on its
256×288 neutral portrait, from the cut at the hips to the knee, ankle and sole.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
ARENA = ROOT / "assets" / "arena"
WIDTH, HEIGHT = 256, 288
GROUND = 278
FRAMES, GRID = 36, 6
STANCE = 0.54  # a short double-support interval at each transfer
Y, X = np.indices((HEIGHT, WIDTH), dtype=np.float32)
ROWS = np.arange(HEIGHT, dtype=np.float32)


def load_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def travel(phase):
    """Horizontal foot travel in strides. Stance velocity cancels world travel."""
    phase %= 1.0
    if phase <= STANCE:
        return phase - STANCE / 2, 0.0
    t = (phase - STANCE) / (1 - STANCE)
    # Cubic return meets planted velocity at both ends of the loop.
    return STANCE / 2 + (1 - STANCE) * t - t * t * (3 - 2 * t), math.sin(math.pi * t) ** 2


def remap(image, x, y):
    return cv2.remap(image, np.float32(x), np.float32(y),
                     cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)


def alpha_over(above, below):
    return above + below * (1 - above[:, :, 3:4])


def prepare_layers(source, rig):
    rgba = np.array(source, dtype=np.float32) / 255
    rgba[:, :, :3] *= rgba[:, :, 3:4]
    # Hands, canes and trailing cloth sometimes extend past the leg cut. Keep
    # their painted contours with the torso instead of stamping a third foot.
    keep = np.zeros((HEIGHT, WIDTH), np.uint8)
    for polygon in rig.get("keep", []):
        cv2.fillPoly(keep, [np.array(polygon, np.int32)], 1)
    left, right = np.array(rig["legs"], np.float32)
    middle = (left + right) / 2
    if "divider" in rig:
        middle = np.array(rig["divider"], np.float32)
    dividing_x = np.interp(ROWS, middle[:, 1], middle[:, 0])[:, None]
    lower = (Y >= rig["cut"]) & (keep == 0)
    leg_masks = [lower & (X <= dividing_x), lower & (X > dividing_x)]
    # A dangling strip of skirt can cross the leg divider without belonging
    # to the boot. Attach disconnected painted islands to the body instead.
    for index, mask in enumerate(leg_masks):
        visible = np.uint8(mask & (rgba[:, :, 3] > 0.04))
        count, labels, stats, _ = cv2.connectedComponentsWithStats(visible)
        if count > 2:
            main = int(np.argmax(stats[1:, cv2.CC_STAT_AREA])) + 1
            connected = cv2.dilate(np.uint8(labels == main), np.ones((3, 3), np.uint8))
            leg_masks[index] = mask & connected.astype(bool)
    legs = [rgba * mask[:, :, None] for mask in leg_masks]
    body = rgba * (~(leg_masks[0] | leg_masks[1]))[:, :, None]
    return body, legs


def leg_pose(leg, bones, center, phase, profile, cut, hip_dx, hip_dy):
    hip, knee, ankle, sole = bones
    stride = profile["stride"] * WIDTH
    run, raised = travel(phase)
    target_ground = GROUND - profile["lift"] * HEIGHT * raised
    ankle_dx = center + run * stride - sole[0]
    ankle_dy = target_ground - sole[1]

    new_hip = hip + [hip_dx, hip_dy]
    new_ankle = ankle + [ankle_dx, ankle_dy]
    axis = new_ankle - new_hip
    distance = np.linalg.norm(axis)
    axis /= max(1.0, distance)
    upper, lower = np.linalg.norm(knee - hip), np.linalg.norm(ankle - knee)
    mid = np.clip((upper**2 - lower**2 + distance**2) / (2 * max(distance, 1)), 0, upper)
    bend = np.sqrt(max(0, upper**2 - mid**2))
    solved_knee = new_hip + mid * axis + bend * np.array([-axis[1], axis[0]])
    knee_dx, knee_dy = solved_knee - knee

    # Lock a few painted rows just below the seam to the moving torso. Below
    # them each shin follows its own knee and each boot follows its own sole.
    source_y = [cut, cut + 3, knee[1], ankle[1], HEIGHT + 4]
    deformed_y = [cut + hip_dy, cut + 3 + hip_dy, knee[1] + knee_dy,
                  ankle[1] + ankle_dy, HEIGHT + 4 + ankle_dy]
    sy = np.interp(ROWS, deformed_y, source_y, left=-2, right=HEIGHT + 1)[:, None]
    dx = np.interp(sy[:, 0], source_y, [hip_dx, hip_dx, knee_dx, ankle_dx, ankle_dx])[:, None]

    # Roll from heel to toe. Pin the visible sole rather than an ankle pivot,
    # including in frames where the painter gave the boots different heights.
    pitch = 0.12 * math.cos(2 * math.pi * phase)
    boot = np.clip((sy - knee[1]) / max(1, ankle[1] - knee[1]), 0, 1) ** 2
    toe_y = (X - (sole[0] + ankle_dx)) * pitch * boot
    part = remap(leg, X - dx, sy - toe_y)
    occupied = np.flatnonzero(np.max(part[:, :, 3], axis=1) > 0.21)
    if not occupied.size:
        raise ValueError("Leg mask or landmarks miss the character")
    adjust = target_ground - occupied[-1]
    # Stretch only below the knee to keep the source seam and stance intact.
    knee_y = deformed_y[2]
    weight = np.clip((Y - knee_y) / max(1, target_ground - knee_y), 0, 1)
    return remap(part, X, Y - adjust * weight)


def body_pose(body, phase, profile, rig, hip_dx, hip_dy):
    angle = phase * math.tau
    cut = rig["cut"]
    cut_x = np.mean([leg[0][0] for leg in rig["legs"]])
    upper = np.clip((cut - Y) / max(cut - 12, 1), 0, 1)
    counter = math.sin(angle - 0.42)
    dx = hip_dx - upper * WIDTH * profile["sway"] * counter
    dy = np.full_like(X, hip_dy)
    # Hand and tool swing counter to the near foot. Fade toward the body core
    # and hip seam so the shoulders and attached equipment stay joined.
    reach = np.clip((cut_x - X) / 72, 0, 1)
    height_mask = np.clip((Y - 55) / 48, 0, 1) * np.clip((cut - Y) / 20, 0, 1)
    dx += reach * height_mask * WIDTH * profile["swing"] * math.sin(angle + 0.25)
    dy += reach * height_mask * HEIGHT * profile["swing"] * 0.36 * math.cos(angle)
    # A satchel, train or trailing hair settles just after the shoulder.
    trailing = np.clip((X - cut_x - 17) / 72, 0, 1)
    dx += trailing * height_mask * WIDTH * profile["sway"] * math.sin(angle - 0.90)
    hem = np.clip((Y - cut) / 62, 0, 1)
    dx += hem * WIDTH * profile["sway"] * 0.65 * math.sin(angle - 0.95)
    return remap(body, X - dx, Y - dy)


def render_frame(body, legs, bones, profile, rig, phase):
    angle = phase * math.tau
    hip_dx = WIDTH * profile["sway"] * 0.32 * math.sin(angle)
    hip_dy = HEIGHT * profile["bob"] * math.cos(2 * angle)
    center = np.mean(bones[:, 3, 0])
    parts = [leg_pose(leg, points, center, (phase + offset) % 1.0, profile,
                      rig["cut"], hip_dx, hip_dy)
             for leg, points, offset in zip(legs, bones, (0, 0.5))]
    near = rig["near"]
    lower = alpha_over(parts[near], parts[1 - near])
    return alpha_over(body_pose(body, phase, profile, rig, hip_dx, hip_dy), lower)


def to_rgba(premul, cell):
    resized = cv2.resize(premul, cell, interpolation=cv2.INTER_AREA)
    alpha = resized[:, :, 3:4]
    resized[:, :, :3] /= np.maximum(alpha, 1 / 65535)
    rgba = np.round(np.clip(resized, 0, 1) * 255).astype(np.uint8)
    rgba[rgba[:, :, 3] == 0] = 0
    return rgba


def bake(kind, profile, rig, output):
    source_path = ARENA / "roster" / f"{kind}.png"
    with Image.open(source_path) as source:
        if source.size != (WIDTH, HEIGHT):
            raise ValueError(f"{kind}: expected {(WIDTH, HEIGHT)}, found {source.size}")
        body, legs = prepare_layers(source.convert("RGBA"), rig)
    bones = np.array(rig["legs"], np.float32)
    cell = tuple(rig["cell"])
    sheet = Image.new("RGBA", (cell[0] * GRID, cell[1] * GRID))
    unique = set()
    for index in range(FRAMES):
        frame = render_frame(body, legs, bones, profile, rig, (index + 0.5) / FRAMES)
        rgba = to_rgba(frame, cell)
        occupied = np.argwhere(rgba[:, :, 3] > 45)
        if not occupied.size:
            raise ValueError(f"{kind}: empty frame {index}")
        sole = (occupied[:, 0].max() + 1) * HEIGHT / cell[1]
        if abs(sole - GROUND) > 4:
            raise ValueError(f"{kind}: frame {index} reaches {sole:g} instead of {GROUND}")
        if occupied[:, 1].min() == 0 or occupied[:, 1].max() >= cell[0] - 1:
            raise ValueError(f"{kind}: artwork clips the side of frame {index}")
        unique.add(rgba.tobytes())
        sheet.paste(Image.fromarray(rgba), ((index % GRID) * cell[0], (index // GRID) * cell[1]))
    if len(unique) != FRAMES:
        raise ValueError(f"{kind}: expected {FRAMES} unique poses, got {len(unique)}")
    output.mkdir(parents=True, exist_ok=True)
    sheet.save(output / f"{kind}.png", optimize=True)
    print(f"{kind}: {FRAMES} distinct poses, {cell[0]}×{cell[1]} each", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kinds", nargs="*")
    parser.add_argument("--output", type=Path, default=ARENA / "roster_walk")
    args = parser.parse_args()
    profiles = load_json(ROOT / "content" / "roster_gaits.json")
    rigs = load_json(Path(__file__).with_name("roster_rigs.json"))
    for kind in args.kinds or profiles:
        bake(kind, profiles[kind], rigs[kind], args.output)


if __name__ == "__main__":
    main()
