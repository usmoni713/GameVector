#!/usr/bin/env python3
"""Remove white backgrounds, split 3x3 sprite sheets, and build a grid atlas."""

from __future__ import annotations

import argparse
import json
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw


@dataclass
class Sprite:
    name: str
    source: str
    image: Image.Image
    source_rect: dict[str, int]
    trim_offset: dict[str, int]


def remove_white_background(image: Image.Image, threshold: int) -> Image.Image:
    """Make near-white pixels transparent only when connected to the image edge."""
    rgba = image.convert("RGBA")
    red, green, blue, alpha = rgba.split()

    def at_least(value: int) -> int:
        return 255 if value >= threshold else 0

    white = ImageChops.darker(
        ImageChops.darker(red.point(at_least), green.point(at_least)),
        ImageChops.darker(
            blue.point(at_least),
            alpha.point(lambda value: 255 if value else 0),
        ),
    )

    width, height = rgba.size
    for x in range(width):
        if white.getpixel((x, 0)):
            ImageDraw.floodfill(white, (x, 0), 128, thresh=0)
        if white.getpixel((x, height - 1)):
            ImageDraw.floodfill(white, (x, height - 1), 128, thresh=0)
    for y in range(height):
        if white.getpixel((0, y)):
            ImageDraw.floodfill(white, (0, y), 128, thresh=0)
        if white.getpixel((width - 1, y)):
            ImageDraw.floodfill(white, (width - 1, y), 128, thresh=0)

    background = white.point(lambda value: 255 if value == 128 else 0)
    alpha.paste(0, mask=background)
    rgba.putalpha(alpha)
    return rgba


def extract_sprites(
    image: Image.Image,
    source: str,
    stem: str,
    threshold: int,
) -> list[Sprite]:
    width, height = image.size
    if width % 3 == 0 and height % 3 == 0:
        cell_width, cell_height = width // 3, height // 3
        cells = []
        for row in range(3):
            for column in range(3):
                box = (
                    column * cell_width,
                    row * cell_height,
                    (column + 1) * cell_width,
                    (row + 1) * cell_height,
                )
                cell = remove_white_background(image.crop(box), threshold)
                cells.append((row, column, box, cell, cell.getchannel("A").getbbox()))

        if sum(bbox is not None for _, _, _, _, bbox in cells) > 1:
            sprites = []
            for row, column, box, cell, bbox in cells:
                if bbox is None:
                    continue
                trimmed = cell.crop(bbox)
                sprites.append(
                    Sprite(
                        name=f"{stem}_r{row + 1:02d}_c{column + 1:02d}",
                        source=source,
                        image=trimmed,
                        source_rect={
                            "x": box[0],
                            "y": box[1],
                            "width": cell_width,
                            "height": cell_height,
                        },
                        trim_offset={"x": bbox[0], "y": bbox[1]},
                    )
                )
            return sprites

    bbox = image.getchannel("A").getbbox()
    if bbox is None:
        return []
    return [
        Sprite(
            name=stem,
            source=source,
            image=image.crop(bbox),
            source_rect={"x": 0, "y": 0, "width": width, "height": height},
            trim_offset={"x": bbox[0], "y": bbox[1]},
        )
    ]


def build_atlas(
    input_dir: Path,
    output_path: Path,
    metadata_path: Path,
    threshold: int,
    columns: int,
    padding: int,
) -> int:
    sprites: list[Sprite] = []
    for path in sorted(input_dir.glob("*.png"), key=lambda item: item.name.casefold()):
        if path.resolve() == output_path.resolve():
            continue
        with Image.open(path) as source_image:
            processed = remove_white_background(source_image, threshold)
        sprites.extend(extract_sprites(processed, path.name, path.stem, threshold))

    if not sprites:
        raise RuntimeError(f"No non-empty sprites found in {input_dir}")

    slot_width = max(sprite.image.width for sprite in sprites) + 2 * padding
    slot_height = max(sprite.image.height for sprite in sprites) + 2 * padding
    rows = (len(sprites) + columns - 1) // columns
    atlas = Image.new("RGBA", (columns * slot_width, rows * slot_height), (0, 0, 0, 0))

    sprite_data = []
    for index, sprite in enumerate(sprites):
        column, row = index % columns, index // columns
        x, y = column * slot_width + padding, row * slot_height + padding
        atlas.alpha_composite(sprite.image, (x, y))
        sprite_data.append(
            {
                "name": sprite.name,
                "source": sprite.source,
                "x": x,
                "y": y,
                "width": sprite.image.width,
                "height": sprite.image.height,
                "grid": {"column": column, "row": row},
                "source_rect": sprite.source_rect,
                "trim_offset": sprite.trim_offset,
            }
        )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    metadata_path.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(output_path, format="PNG", optimize=True)
    metadata = {
        "format_version": 1,
        "atlas": output_path.name,
        "width": atlas.width,
        "height": atlas.height,
        "columns": columns,
        "rows": rows,
        "slot_width": slot_width,
        "slot_height": slot_height,
        "padding": padding,
        "sprites": sprite_data,
    }
    metadata_path.write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return len(sprites)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input-dir", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--output", type=Path, default=None)
    parser.add_argument("--metadata", type=Path, default=None)
    parser.add_argument("--threshold", type=int, default=245)
    parser.add_argument("--columns", type=int, default=15)
    parser.add_argument("--padding", type=int, default=2)
    args = parser.parse_args()

    if not 0 <= args.threshold <= 255:
        parser.error("--threshold must be between 0 and 255")
    if args.columns < 1:
        parser.error("--columns must be at least 1")
    if args.padding < 0:
        parser.error("--padding cannot be negative")

    input_dir = args.input_dir.resolve()
    output_path = (args.output or input_dir / "buildings_atlas.png").resolve()
    metadata_path = (args.metadata or input_dir / "buildings_atlas.json").resolve()
    count = build_atlas(
        input_dir,
        output_path,
        metadata_path,
        args.threshold,
        args.columns,
        args.padding,
    )
    print(f"Packed {count} sprites into {output_path}")
    print(f"Metadata written to {metadata_path}")


if __name__ == "__main__":
    main()
