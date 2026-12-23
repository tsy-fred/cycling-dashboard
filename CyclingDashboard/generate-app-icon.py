#!/usr/bin/env python3

from pathlib import Path
import sys

from PIL import Image


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: generate-app-icon.py MASTER_PNG ICONSET_DIR")

    master_path = Path(sys.argv[1])
    iconset_dir = Path(sys.argv[2])
    master_path.parent.mkdir(parents=True, exist_ok=True)
    iconset_dir.mkdir(parents=True, exist_ok=True)

    image = Image.open(Path(__file__).parent / "Assets" / "AppIcon.png").convert("RGBA")
    image.save(master_path)

    for size in (16, 32, 128, 256, 512):
        image.resize((size, size), Image.Resampling.LANCZOS).save(
            iconset_dir / f"icon_{size}x{size}.png"
        )
        image.resize((size * 2, size * 2), Image.Resampling.LANCZOS).save(
            iconset_dir / f"icon_{size}x{size}@2x.png"
        )


if __name__ == "__main__":
    main()
