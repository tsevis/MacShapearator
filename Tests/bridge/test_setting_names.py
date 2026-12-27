"""Both bridges read the settings the app sends the same way."""
from __future__ import annotations

import sys
from pathlib import Path

from test_bridge_contract import BASE_SETTINGS, engine_root

sys.path.insert(0, str(engine_root()))
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Scripts"))

import engine_bridge
import extract_bridge


def test_the_two_bridges_agree_on_every_setting(tmp_path):
    """engine_bridge.py had its own table, without the split and PSD settings,
    so it silently answered for the defaults instead of what the user chose."""
    chosen = dict(BASE_SETTINGS, svgSplit="shape", psdLayers="vector", psdLayout="canvas",
                  lastInputPath=str(tmp_path / "in.svg"), lastOutputDir=str(tmp_path / "out"))

    seen = engine_bridge.load_settings(chosen)

    assert (seen.svg_split, seen.psd_layers, seen.psd_layout) == ("shape", "vector", "canvas")
    assert seen == extract_bridge.build_settings(chosen, tmp_path / "in.svg", tmp_path / "out")
