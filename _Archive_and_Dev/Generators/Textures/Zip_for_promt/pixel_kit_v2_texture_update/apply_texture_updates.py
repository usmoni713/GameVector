from __future__ import annotations

import argparse
import shutil
from pathlib import Path


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def safe_path(root: Path, relative_path: Path) -> Path:
    resolved_root = root.resolve()
    resolved_path = (resolved_root / relative_path).resolve()
    if resolved_path == resolved_root or resolved_root not in resolved_path.parents:
        raise ValueError(f"Path escapes destination root: {relative_path}")
    return resolved_path


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Back up and replace the matching pixel_kit_v2 PNG textures."
    )
    parser.add_argument("target_root", type=Path, help="Extracted kit root directory")
    parser.add_argument("backup_root", type=Path, help="Directory for original PNG files")
    args = parser.parse_args()

    script_root = Path(__file__).resolve().parent
    texture_root = script_root / "textures"
    target_root = args.target_root.resolve()
    backup_root = args.backup_root.resolve()
    if not target_root.is_dir():
        raise FileNotFoundError(f"Target directory does not exist: {target_root}")
    if target_root == backup_root:
        raise ValueError("Target and backup directories must be different")

    sources = sorted(texture_root.rglob("*.png"))
    if not sources:
        raise FileNotFoundError(f"No PNG updates found under: {texture_root}")

    jobs = []
    for source in sources:
        relative_path = source.relative_to(texture_root)
        if source.read_bytes()[: len(PNG_SIGNATURE)] != PNG_SIGNATURE:
            raise ValueError(f"Invalid PNG update: {source}")
        target = safe_path(target_root, relative_path)
        backup = safe_path(backup_root, relative_path)
        if not target.is_file():
            raise FileNotFoundError(f"Target texture does not exist: {target}")
        if backup.exists():
            raise FileExistsError(f"Refusing to overwrite backup: {backup}")
        if target.read_bytes()[: len(PNG_SIGNATURE)] != PNG_SIGNATURE:
            raise ValueError(f"Target is not a PNG image: {target}")
        jobs.append((source, target, backup))

    for _, _, backup in jobs:
        backup.parent.mkdir(parents=True, exist_ok=True)
    for _, target, backup in jobs:
        shutil.copy2(target, backup)
    for source, target, _ in jobs:
        shutil.copy2(source, target)
        print(f"Updated {target}")


if __name__ == "__main__":
    main()
