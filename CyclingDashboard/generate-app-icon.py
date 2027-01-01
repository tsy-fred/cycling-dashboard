#!/usr/bin/env python3

from pathlib import Path
import sys

from PIL import Image


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: generate-app-icon.py MASTER_PNG ICONSET_DIR")

    master_path = Path(sys.argv[1])
    iconset_dir = Path(sys.argv[2])
    iconset_dir.mkdir(parents=True, exist_ok=True)

    image = Image.open(master_path).convert("RGBA")

    for size in (16, 32, 128, 256, 512):
        image.resize((size, size), Image.Resampling.LANCZOS).save(
            iconset_dir / f"icon_{size}x{size}.png"
        )
        image.resize((size * 2, size * 2), Image.Resampling.LANCZOS).save(
            iconset_dir / f"icon_{size}x{size}@2x.png"
        )


if __name__ == "__main__":
    main()
