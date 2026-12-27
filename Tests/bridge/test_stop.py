"""The Stop button: SIGTERM, in the middle of a run."""
from __future__ import annotations

import os
import signal
import subprocess
import sys

from test_bridge_contract import SCRIPTS, engine_root, settings_file


def test_stopping_a_run_leaves_nothing_in_the_output_folder(tmp_path):
    """It left a hidden folder of half an export, and its scratch files."""
    scratch = tmp_path / "scratch"
    scratch.mkdir()
    out = tmp_path / "out"
    process = subprocess.Popen(
        [sys.executable, str(SCRIPTS / "extract_bridge.py"),
         "--settings", str(settings_file(tmp_path)),
         "--input", str(engine_root() / "docs" / "base.png"),
         "--output", str(out), "--preview-dir", str(tmp_path / "previews"), "--formats", "png"],
        cwd=engine_root(), stdout=subprocess.PIPE, text=True,
        env={**os.environ, "TMPDIR": str(scratch)},
    )
    for line in process.stdout:
        if '"export"' in line:
            process.send_signal(signal.SIGTERM)
            break
    process.stdout.read()

    # The app tells a stopped run from a failed one by the signal.
    assert process.wait(timeout=30) == -signal.SIGTERM
    assert list(out.iterdir()) == []
    assert list(scratch.iterdir()) == []
