#!/usr/bin/env python3
"""Remove the first 32,256 bytes from a DA0 image."""

import argparse
import os
import shutil
import stat
import tempfile
from pathlib import Path


HEADER_SIZE = 32_256


def repair_image(input_path: Path, fix_in_place: bool) -> Path:
    if fix_in_place:
        input_path = input_path.resolve(strict=True)

    output_path = input_path.with_name(f"{input_path.stem}.repaired{input_path.suffix}")
    pending_path = None
    try:
        with input_path.open("rb") as source:
            info = os.fstat(source.fileno())
            if not stat.S_ISREG(info.st_mode):
                raise ValueError(f"{input_path}: expected a regular file")
            if info.st_size < HEADER_SIZE:
                raise ValueError(f"{input_path}: file is smaller than {HEADER_SIZE:,} bytes")
            source.seek(HEADER_SIZE)

            if fix_in_place:
                target = tempfile.NamedTemporaryFile(
                    mode="wb", dir=input_path.parent, delete=False
                )
            else:
                target = output_path.open("xb")

            with target:
                pending_path = Path(target.name)
                shutil.copyfileobj(source, target, length=1024 * 1024)

        if fix_in_place:
            pending_path.chmod(stat.S_IMODE(info.st_mode))
            pending_path.replace(input_path)
            output_path = input_path
        pending_path = None
        return output_path
    finally:
        if pending_path is not None:
            pending_path.unlink(missing_ok=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input_file", type=Path, help="Input DA0 image")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--fix-in-place", action="store_true", help="Replace the input image")
    modes.add_argument("--backup-copy", action="store_true", help="Write a repaired copy (default)")
    args = parser.parse_args()

    try:
        output_path = repair_image(args.input_file, args.fix_in_place)
    except (OSError, ValueError) as exc:
        parser.exit(1, f"{parser.prog}: {exc}\n")
    print(f"Repaired image: {output_path}")


if __name__ == "__main__":
    main()
