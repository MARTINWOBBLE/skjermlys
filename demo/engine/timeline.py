"""
Scene timeline: maps demo time → current scene, scene-local time, beat.
"""

from __future__ import annotations
import math
from dataclasses import dataclass
from pathlib import Path


@dataclass
class SceneEntry:
    time: float      # Start time (seconds)
    shader: str      # Path relative to demo root
    label: str = ""  # Display name


class Timeline:
    def __init__(self, cfg: dict, root: Path):
        self.root    = root
        self.bpm     = float(cfg.get("bpm", 120))
        self.end     = float(cfg.get("end", 60))
        self.entries = [
            SceneEntry(
                time   = float(s["time"]),
                shader = s["shader"],
                label  = s.get("label", ""),
            )
            for s in cfg.get("scenes", [])
        ]
        self.entries.sort(key=lambda s: s.time)

    def query(self, demo_time: float) -> tuple[SceneEntry | None, float, float]:
        """
        Returns (scene_entry, scene_local_time, beat_envelope).
        beat_envelope is a [0..1] value that peaks sharply on each beat.
        """
        scene = None
        for entry in reversed(self.entries):
            if demo_time >= entry.time:
                scene = entry
                break

        scene_time = (demo_time - scene.time) if scene else demo_time

        # Beat envelope: sharp attack, exponential decay
        beat_period = 60.0 / self.bpm
        beat_phase  = math.fmod(demo_time, beat_period) / beat_period
        # Sharp decay: e^(-5t)  where t = phase
        beat = math.exp(-5.0 * beat_phase)

        return scene, scene_time, beat

    def shader_path(self, entry: SceneEntry) -> Path:
        return self.root / entry.shader

    def finished(self, demo_time: float) -> bool:
        return demo_time >= self.end
