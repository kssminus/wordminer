#!/usr/bin/env python3
"""Slice a transparent 3x2 gait sheet into six evenly spaced horizontal frames.

Use ImageMagick 7 (the 'magick' command). All poses share one scale and a
bottom baseline. A source cell touching its boundary is rejected instead of
silently chopping a character in half.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


COLS = 3
ROWS = 2
FRAMES = COLS * ROWS


class SheetError(Exception):
    """The sheet or an imaging command could not be validated."""


@dataclass(frozen=True)
class Rect:
    x: int
    y: int
    w: int
    h: int

    @property
    def right(self) -> int:
        return self.x + self.w

    @property
    def bottom(self) -> int:
        return self.y + self.h

    def geometry(self) -> str:
        return f"{self.w}x{self.h}+{self.x}+{self.y}"


def invoke(magick: str, *args: str) -> bytes:
    result = subprocess.run([magick, *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode:
        detail = result.stderr.decode(errors="replace").strip()
        raise SheetError(detail or f"ImageMagick exited with status {result.returncode}.")
    return result.stdout


def image_size(magick: str, path: Path) -> tuple[int, int]:
    rows = invoke(magick, "identify", "-format", "%w %h\n", str(path)).decode().splitlines()
    if len(rows) != 1:
        raise SheetError(f"Expected one image, got {len(rows)} in {path.name}.")
    width, height = map(int, rows[0].split())
    return width, height


def alpha_bytes(magick: str, path: Path, width: int, height: int) -> bytes:
    alpha = invoke(magick, str(path), "-alpha", "extract", "-depth", "8", "gray:-")
    if len(alpha) != width * height:
        raise SheetError(f"Could not read a single 8-bit alpha plane from {path.name}.")
    return alpha


def alpha_bounds(alpha: bytes, stride: int, region: Rect, threshold: int) -> Rect | None:
    min_x, min_y = region.right, region.bottom
    max_x, max_y = region.x - 1, region.y - 1
    for y in range(region.y, region.bottom):
        offset = y * stride + region.x
        scan = alpha[offset : offset + region.w]
        for column, opacity in enumerate(scan):
            if opacity >= threshold:
                x = column + region.x
                min_x = min(min_x, x)
                max_x = max(max_x, x)
                min_y = min(min_y, y)
                max_y = y
    if max_x < min_x:
        return None
    return Rect(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


def cells_of(sheet_box: Rect) -> list[Rect]:
    cells: list[Rect] = []
    for row in range(ROWS):
        y0 = sheet_box.y + (sheet_box.h * row) // ROWS
        y1 = sheet_box.y + (sheet_box.h * (row + 1)) // ROWS
        for column in range(COLS):
            x0 = sheet_box.x + (sheet_box.w * column) // COLS
            x1 = sheet_box.x + (sheet_box.w * (column + 1)) // COLS
            cells.append(Rect(x0, y0, x1 - x0, y1 - y0))
    return cells


def inspect(
    alpha: bytes, stride: int, cells: list[Rect], threshold: int, source_margin: int, height_ratio: float
) -> list[Rect]:
    boxes: list[Rect] = []
    for index, cell in enumerate(cells, 1):
        box = alpha_bounds(alpha, stride, cell, threshold)
        if box is None:
            raise SheetError(f"Frame {index} (row {(index - 1) // COLS + 1}, column {(index - 1) % COLS + 1}) is empty.")
        border = min(
            box.x - cell.x, cell.right - box.right, box.y - cell.y, cell.bottom - box.bottom
        )
        if border < source_margin:
            raise SheetError(
                f"Frame {index} has only {border}px of transparent space at its source cell edge "
                f"(need {source_margin}px). Possible cropped foot/head or frame overlap. "
                "Check the source grid or use --sheet-box to correct its bounds."
            )
        boxes.append(box)
    ordered = sorted(box.h for box in boxes)
    median = (ordered[2] + ordered[3]) / 2
    for index, box in enumerate(boxes, 1):
        if height_ratio and not height_ratio <= box.h / median <= 1 / height_ratio:
            raise SheetError(
                f"Frame {index} height {box.h}px differs sharply from the median {median:g}px. "
                "Check which pose is cropped or contains stray opaque pixels."
            )
    return boxes


def make_atlas(args: argparse.Namespace, magick: str) -> None:
    source = args.source.resolve()
    output = args.output.resolve()
    if source == output:
        raise SheetError("Input and output must be different files.")
    if output.suffix.lower() != ".png":
        raise SheetError("Output filename must end with .png.")
    width, height = image_size(magick, source)
    sheet_box = args.sheet_box or Rect(0, 0, width, height)
    if sheet_box.right > width or sheet_box.bottom > height:
        raise SheetError(f"--sheet-box falls outside the {width}x{height} source.")
    alpha = alpha_bytes(magick, source, width, height)
    if min(alpha) == 255:
        raise SheetError("The input has no transparent pixels. A drawn checkerboard is not an alpha channel.")
    boxes = inspect(
        alpha, width, cells_of(sheet_box), args.alpha_threshold,
        args.source_margin + args.gutter, args.min_height_ratio,
    )

    # One scale for all poses. Fitting the tallest avoids pumping individual frames.
    scale = args.height / max(box.h for box in boxes)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="gait-atlas-", dir=output.parent) as directory:
        scratch = Path(directory)
        poses: list[tuple[Path, Rect]] = []
        for index, box in enumerate(boxes, 1):
            scaled_width = max(1, round(box.w * scale))
            scaled_height = max(1, round(box.h * scale))
            pose = scratch / f"pose-{index}.png"
            invoke(
                magick, str(source), "-crop", box.geometry(), "+repage",
                "-filter", "Lanczos", "-resize", f"{scaled_width}x{scaled_height}!",
                f"PNG32:{pose}",
            )
            pose_box = alpha_bounds(
                alpha_bytes(magick, pose, scaled_width, scaled_height), scaled_width,
                Rect(0, 0, scaled_width, scaled_height), args.alpha_threshold,
            )
            if pose_box is None:
                raise SheetError(f"Frame {index} lost all visible pixels after resizing.")
            poses.append((pose, pose_box))

        minimum_size = (
            max(box.w for _, box in poses) + 2 * args.padding,
            max(box.h for _, box in poses) + 2 * args.padding,
        )
        frame_w, frame_h = args.frame_size or minimum_size
        if frame_w < minimum_size[0] or frame_h < minimum_size[1]:
            raise SheetError(f"--frame-size is too small; need at least {minimum_size[0]}x{minimum_size[1]}.")
        baseline = frame_h - args.padding - 1

        frames: list[Path] = []
        for index, (pose, box) in enumerate(poses, 1):
            sprite = scratch / f"sprite-{index}.png"
            frame = scratch / f"frame-{index}.png"
            invoke(magick, str(pose), "-crop", box.geometry(), "+repage", f"PNG32:{sprite}")
            x = (frame_w - box.w) // 2
            y = baseline + 1 - box.h
            invoke(
                magick, "-size", f"{frame_w}x{frame_h}", "canvas:none", str(sprite),
                "-gravity", "NorthWest", "-geometry", f"+{x}+{y}",
                "-compose", "over", "-composite", f"PNG32:{frame}",
            )
            frames.append(frame)

        atlas = scratch / "atlas.png"
        invoke(magick, *(str(frame) for frame in frames), "+append", f"PNG32:{atlas}")
        verify_atlas(magick, atlas, frame_w, frame_h, baseline, args.padding)
        atlas.replace(output)

    print(
        f"{output}: {FRAMES} frames, {frame_w}x{frame_h} each, "
        f"{frame_w * FRAMES}x{frame_h} atlas, foot baseline row {baseline}, scale {scale:.3f}"
    )


def verify_atlas(magick: str, atlas: Path, frame_w: int, frame_h: int, baseline: int, padding: int) -> None:
    width, height = image_size(magick, atlas)
    if (width, height) != (frame_w * FRAMES, frame_h):
        raise SheetError("Output atlas has unexpected dimensions.")
    alpha = alpha_bytes(magick, atlas, width, height)
    for index in range(FRAMES):
        x = index * frame_w
        box = alpha_bounds(alpha, width, Rect(x, 0, frame_w, frame_h), 1)
        if box is None:
            raise SheetError(f"Output frame {index + 1} is empty.")
        if box.x < x + padding or box.right > x + frame_w - padding or box.y < padding:
            raise SheetError(f"Output frame {index + 1} lost its transparent margin.")
        if box.bottom != baseline + 1:
            raise SheetError(f"Output frame {index + 1} does not share the foot baseline.")


def parse_sheet_box(value: str) -> Rect:
    match = re.fullmatch(r"(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)", value)
    if not match:
        raise argparse.ArgumentTypeError("expected X,Y,W,H (e.g. 8,10,1488,980)")
    x, y, w, h = map(int, match.groups())
    if w < COLS or h < ROWS:
        raise argparse.ArgumentTypeError("sheet box is too small for 3x2 cells")
    return Rect(x, y, w, h)


def parse_frame_size(value: str) -> tuple[int, int]:
    match = re.fullmatch(r"(\d+)[xX](\d+)", value)
    if not match:
        raise argparse.ArgumentTypeError("expected WIDTHxHEIGHT (e.g. 224x224)")
    width, height = map(int, match.groups())
    if width < 1 or height < 1:
        raise argparse.ArgumentTypeError("frame dimensions must be positive")
    return width, height


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="transparent 3-column, 2-row source PNG")
    parser.add_argument("output", type=Path, help="one-row output atlas PNG")
    parser.add_argument("--height", type=int, default=210, help="target height in pixels of the tallest pose")
    parser.add_argument("--padding", type=int, default=2, help="transparent padding within each output frame")
    parser.add_argument("--source-margin", type=int, default=1, help="required transparent pixels at each source cell edge")
    parser.add_argument("--gutter", type=int, default=0, help="additional required transparent source spacing per edge")
    parser.add_argument("--sheet-box", type=parse_sheet_box, help="grid bounds as X,Y,W,H, defaulting to entire sheet")
    parser.add_argument("--frame-size", type=parse_frame_size, help="explicit common output size WIDTHxHEIGHT")
    parser.add_argument("--alpha-threshold", type=int, default=12, help="minimum visible alpha (1–255)")
    parser.add_argument("--min-height-ratio", type=float, default=0.60, help="minimum height relative to median, 0 disables")
    args = parser.parse_args()
    if args.height <= 0 or args.padding < 1 or args.source_margin < 1 or args.gutter < 0:
        parser.error("height, padding and source margin must be positive; gutter cannot be negative.")
    if not 1 <= args.alpha_threshold <= 255 or not 0 <= args.min_height_ratio <= 1:
        parser.error("alpha threshold must be 1–255 and minimum height ratio must be 0–1.")
    magick = shutil.which("magick")
    if not magick:
        parser.error("ImageMagick 7's 'magick' command is not on PATH.")
    try:
        make_atlas(args, magick)
    except (SheetError, OSError) as error:
        print(f"gait atlas: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
