"""The bridge hands previews to an engine that can make them, and only then."""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Scripts"))

from extract_bridge import preview_arguments


def test_an_engine_that_renders_previews_is_told_where(tmp_path):
    def extract(sheet, preview_dir=None): ...

    assert preview_arguments(extract, tmp_path) == {"preview_dir": tmp_path}


def test_the_oldest_supported_engine_is_not_sent_an_argument_it_lacks(tmp_path):
    """0.4.13 has no `preview_dir`; passing it would fail every extraction."""
    def extract(sheet): ...

    assert preview_arguments(extract, tmp_path) == {}
