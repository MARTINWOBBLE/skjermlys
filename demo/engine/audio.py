"""
Audio playback: loads WAV/OGG via pygame.mixer and provides playback time.
Falls back gracefully when no audio file is configured or pygame is missing.
"""

from __future__ import annotations
import time
from pathlib import Path


class AudioPlayer:
    def __init__(self, music_path: str | None):
        self._start_wall: float = 0.0
        self._offset: float     = 0.0
        self._playing: bool     = False
        self._have_audio: bool  = False

        if not music_path:
            return

        path = Path(music_path)
        if not path.exists():
            print(f"[audio] File not found: {music_path}")
            return

        try:
            import pygame.mixer as mx
            mx.init(frequency=44100, size=-16, channels=2, buffer=512)
            mx.music.load(str(path))
            self._have_audio = True
            print(f"[audio] Loaded: {path.name}")
        except Exception as e:
            print(f"[audio] Could not load audio: {e}")

    def play(self, seek: float = 0.0):
        self._offset = seek
        self._start_wall = time.perf_counter() - seek
        self._playing = True
        if self._have_audio:
            try:
                import pygame.mixer as mx
                mx.music.play(start=seek)
            except Exception:
                pass

    def pause(self):
        self._playing = False
        if self._have_audio:
            try:
                import pygame.mixer as mx
                mx.music.pause()
            except Exception:
                pass

    def resume(self):
        self._playing = True
        self._start_wall = time.perf_counter() - self._offset
        if self._have_audio:
            try:
                import pygame.mixer as mx
                mx.music.unpause()
            except Exception:
                pass

    @property
    def time(self) -> float:
        """Current playback position in seconds."""
        if self._playing:
            self._offset = time.perf_counter() - self._start_wall
        return self._offset

    @time.setter
    def time(self, t: float):
        self._offset = t
        self._start_wall = time.perf_counter() - t
        if self._have_audio and self._playing:
            try:
                import pygame.mixer as mx
                mx.music.play(start=t)
            except Exception:
                pass
