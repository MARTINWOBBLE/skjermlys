#!/usr/bin/env python3
"""
demoscene intro framework
Inspired by Logicoma / Ferris & Wobble
─────────────────────────────────────────
Controls:
  SPACE       Pause / resume
  LEFT/RIGHT  Seek ±5 seconds
  UP/DOWN     Previous / next scene
  F5          Force shader reload
  F11 / F     Toggle fullscreen
  ESC         Quit
  1-9         Jump to scene N
  R           Restart from beginning
"""

import sys
import json
import time
import argparse
from pathlib import Path

import pygame
import moderngl

from engine.renderer import Renderer
from engine.timeline  import Timeline
from engine.audio     import AudioPlayer


ROOT       = Path(__file__).parent
SHADER_DIR = ROOT / "shaders"
CONFIG     = ROOT / "demo.json"


def main():
    parser = argparse.ArgumentParser(description="Demoscene intro player")
    parser.add_argument("--config",      default=str(CONFIG), help="demo.json path")
    parser.add_argument("--width",       type=int, default=None)
    parser.add_argument("--height",      type=int, default=None)
    parser.add_argument("--fullscreen",  action="store_true")
    parser.add_argument("--no-post",     action="store_true", help="Disable post-processing")
    args = parser.parse_args()

    cfg_path = Path(args.config)
    with open(cfg_path, "r", encoding="utf-8") as f:
        cfg = json.load(f)

    width      = args.width  or cfg.get("resolution", [1280, 720])[0]
    height     = args.height or cfg.get("resolution", [1280, 720])[1]
    fullscreen = args.fullscreen or cfg.get("fullscreen", False)
    title      = cfg.get("title", "DEMO")

    # ── Pygame / OpenGL window ────────────────────────────────
    pygame.init()
    pygame.display.set_caption(title)

    flags = pygame.OPENGL | pygame.DOUBLEBUF | pygame.RESIZABLE
    if fullscreen:
        flags |= pygame.FULLSCREEN
        info   = pygame.display.Info()
        width, height = info.current_w, info.current_h

    pygame.display.set_mode((width, height), flags, vsync=1)
    pygame.display.gl_set_attribute(pygame.GL_CONTEXT_MAJOR_VERSION, 4)
    pygame.display.gl_set_attribute(pygame.GL_CONTEXT_MINOR_VERSION, 3)
    pygame.display.gl_set_attribute(pygame.GL_CONTEXT_PROFILE_MASK,
                                    pygame.GL_CONTEXT_PROFILE_CORE)

    ctx = moderngl.create_context()
    print(f"[gl] {ctx.info['GL_RENDERER']}  GL {ctx.version_code // 100}.{ctx.version_code % 100}")

    renderer = Renderer(ctx, width, height, SHADER_DIR)
    timeline = Timeline(cfg, ROOT)
    audio    = AudioPlayer(cfg.get("music"))

    # ── State ─────────────────────────────────────────────────
    paused        = False
    demo_time     = 0.0
    wall_start    = time.perf_counter()
    current_scene_path: str | None = None
    frame         = 0
    show_hud      = True
    clock         = pygame.time.Clock()

    audio.play(0.0)

    def load_scene_if_needed(scene_entry):
        nonlocal current_scene_path
        if scene_entry is None:
            return
        shader_path = str(timeline.shader_path(scene_entry))
        if shader_path != current_scene_path:
            renderer.load_scene(timeline.shader_path(scene_entry))
            current_scene_path = shader_path

    def seek_to(t: float):
        nonlocal demo_time, wall_start
        demo_time  = max(0.0, min(t, timeline.end))
        wall_start = time.perf_counter() - demo_time
        audio.time = demo_time

    # ── Main loop ─────────────────────────────────────────────
    running = True
    while running:
        for event in pygame.event.get():
            if event.type == pygame.QUIT:
                running = False

            elif event.type == pygame.KEYDOWN:
                k = event.key

                if k == pygame.K_ESCAPE:
                    running = False

                elif k == pygame.K_SPACE:
                    paused = not paused
                    if paused:
                        audio.pause()
                    else:
                        audio.resume()
                        wall_start = time.perf_counter() - demo_time

                elif k == pygame.K_LEFT:
                    seek_to(demo_time - 5.0)

                elif k == pygame.K_RIGHT:
                    seek_to(demo_time + 5.0)

                elif k == pygame.K_UP:
                    # Previous scene
                    for i, entry in enumerate(reversed(timeline.entries)):
                        if entry.time < demo_time - 0.5:
                            seek_to(entry.time)
                            break

                elif k == pygame.K_DOWN:
                    # Next scene
                    for entry in timeline.entries:
                        if entry.time > demo_time + 0.1:
                            seek_to(entry.time)
                            break

                elif k == pygame.K_r:
                    seek_to(0.0)

                elif k == pygame.K_F5:
                    if renderer.scene_shader:
                        renderer.scene_shader.compile()
                        renderer._rebuild_vaos()

                elif k in (pygame.K_F11, pygame.K_f):
                    fullscreen = not fullscreen
                    flags = pygame.OPENGL | pygame.DOUBLEBUF | pygame.RESIZABLE
                    if fullscreen:
                        flags |= pygame.FULLSCREEN
                    pygame.display.set_mode((width, height), flags, vsync=1)

                elif k == pygame.K_h:
                    show_hud = not show_hud

                elif pygame.K_1 <= k <= pygame.K_9:
                    idx = k - pygame.K_1
                    if idx < len(timeline.entries):
                        seek_to(timeline.entries[idx].time)

            elif event.type == pygame.VIDEORESIZE:
                width, height = event.w, event.h
                renderer.resize(width, height)

        # ── Time ──────────────────────────────────────────────
        if not paused:
            demo_time = time.perf_counter() - wall_start

        if timeline.finished(demo_time):
            seek_to(0.0)

        # ── Scene dispatch ────────────────────────────────────
        scene_entry, scene_time, beat = timeline.query(demo_time)
        load_scene_if_needed(scene_entry)

        # Hot-reload every 60 frames
        if frame % 60 == 0:
            renderer.check_reload()

        # ── Uniforms ──────────────────────────────────────────
        w, h = pygame.display.get_surface().get_size()
        uniforms = {
            "iResolution": (float(w), float(h)),
            "iTime":       float(demo_time),
            "iSceneTime":  float(scene_time),
            "iBeat":       float(beat),
            "iFrame":      frame,
        }

        # ── Render ────────────────────────────────────────────
        renderer.render(uniforms)

        # ── HUD (pygame surface overlay) ──────────────────────
        if show_hud:
            _draw_hud(pygame, demo_time, scene_entry, beat, paused, renderer)

        pygame.display.flip()
        clock.tick(0)  # Uncapped; vsync limits rate
        frame += 1

    renderer.release()
    pygame.quit()


def _draw_hud(pygame, demo_time: float, scene_entry, beat: float, paused: bool, renderer):
    """Render a minimal HUD using pygame font blitting into the GL window."""
    try:
        if not hasattr(_draw_hud, "_font"):
            pygame.font.init()
            _draw_hud._font = pygame.font.SysFont("consolas", 14)
        font = _draw_hud._font

        lines = [
            f"TIME  {demo_time:7.2f}s  {'[PAUSED]' if paused else ''}",
            f"SCENE {scene_entry.label if scene_entry else '---'}",
            f"BEAT  {'|' * int(beat * 12):<12}",
        ]
        if renderer.scene_shader and renderer.scene_shader.error:
            lines.append("SHADER ERROR — see console")

        surf = pygame.display.get_surface()
        y = 8
        for line in lines:
            text = font.render(line, True, (200, 220, 200))
            surf.blit(text, (8, y))
            y += 18
    except Exception:
        pass


if __name__ == "__main__":
    main()
