"""The data folder: what has to be in it, checked before any work starts."""

from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class DataFolder:
    """The body and the three recordings."""

    body: Path
    walking: Path
    waving: Path
    bending: Path


def open_data(folder):
    """The files of a data folder; leaves with one message if any is missing."""
    root = Path(folder)
    data = DataFolder(
        body=root / "body.npz",
        walking=root / "113_26.bvh",
        waving=root / "113_27.bvh",
        bending=root / "69_74.bvh",
    )
    files = (data.body, data.walking, data.waving, data.bending)
    missing = [path.name for path in files if not path.is_file()]
    if missing:
        raise SystemExit(f"Missing from {root}: {', '.join(missing)}")
    return data
