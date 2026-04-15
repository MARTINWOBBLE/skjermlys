"""
GPU renderer: manages fullscreen quad, FBOs, post-processing pass.
"""

from __future__ import annotations
import numpy as np
import moderngl
from pathlib import Path
from .shader import HotShader


# Fullscreen triangle (more efficient than quad)
_FULLSCREEN_VERTS = np.array([
    -1.0, -1.0,
     3.0, -1.0,
    -1.0,  3.0,
], dtype="f4")


class Renderer:
    def __init__(self, ctx: moderngl.Context, width: int, height: int,
                 shader_dir: Path):
        self.ctx        = ctx
        self.width      = width
        self.height     = height
        self.shader_dir = shader_dir

        self.vert_path  = shader_dir / "fullscreen.vert"
        self.post_path  = shader_dir / "post.glsl"

        # Fullscreen VBO
        self.vbo = ctx.buffer(_FULLSCREEN_VERTS.tobytes())

        # Scene FBO (HDR)
        self._build_fbo(width, height)

        # Post-processing shader (compiled once, not hot-reloaded)
        self.post_prog = self._compile_post()

        # Scene shader (hot-reloaded)
        self.scene_shader: HotShader | None = None
        self.scene_vao: moderngl.VertexArray | None = None
        self.post_vao:   moderngl.VertexArray | None = None

    def _build_fbo(self, w: int, h: int):
        """Create HDR floating-point framebuffer."""
        self.fbo_tex = self.ctx.texture((w, h), 4, dtype="f2")  # RGBA16F
        self.fbo_tex.filter = (moderngl.LINEAR, moderngl.LINEAR)
        self.fbo     = self.ctx.framebuffer(color_attachments=[self.fbo_tex])

    def _compile_post(self) -> moderngl.Program:
        vert = self.vert_path.read_text(encoding="utf-8")
        frag = self.post_path.read_text(encoding="utf-8")
        prog = self.ctx.program(vertex_shader=vert, fragment_shader=frag)
        return prog

    def load_scene(self, frag_path: Path):
        """Load/reload scene shader. Called by main loop on scene change."""
        self.scene_shader = HotShader(
            self.ctx, self.vert_path, frag_path, self.shader_dir
        )
        self._rebuild_vaos()

    def _rebuild_vaos(self):
        if self.scene_vao:
            self.scene_vao.release()
        if self.post_vao:
            self.post_vao.release()

        if self.scene_shader and self.scene_shader.program:
            prog = self.scene_shader.program
            if "in_vert" in prog:
                self.scene_vao = self.ctx.vertex_array(
                    prog, [(self.vbo, "2f", "in_vert")]
                )
            else:
                self.scene_vao = None

        post = self.post_prog
        if "in_vert" in post:
            self.post_vao = self.ctx.vertex_array(
                post, [(self.vbo, "2f", "in_vert")]
            )
        else:
            self.post_vao = None

    def check_reload(self):
        if self.scene_shader and self.scene_shader.check_reload():
            self._rebuild_vaos()

    def render(self, uniforms: dict):
        if not self.scene_shader or not self.scene_shader.program:
            return

        prog = self.scene_shader.program

        # ── Scene pass → FBO ──────────────────────────────────
        self.fbo.use()
        self.ctx.clear(0.0, 0.0, 0.0, 1.0)

        self._set_uniforms(prog, uniforms)

        if self.scene_vao:
            self.scene_vao.render(moderngl.TRIANGLES)

        # ── Post pass → screen ────────────────────────────────
        self.ctx.screen.use()
        self.ctx.clear(0.0, 0.0, 0.0, 1.0)

        post = self.post_prog
        # Bind scene texture
        self.fbo_tex.use(location=0)
        if "iChannel0" in post:
            post["iChannel0"].value = 0
        self._set_uniforms(post, uniforms)

        if self.post_vao:
            self.post_vao.render(moderngl.TRIANGLES)

    def _set_uniforms(self, prog: moderngl.Program, uniforms: dict):
        for name, value in uniforms.items():
            if name in prog:
                prog[name].value = value

    def resize(self, width: int, height: int):
        self.width, self.height = width, height
        self.fbo.release()
        self.fbo_tex.release()
        self._build_fbo(width, height)
        self._rebuild_vaos()

    def release(self):
        self.fbo.release()
        self.fbo_tex.release()
        self.vbo.release()
        if self.scene_vao:
            self.scene_vao.release()
        if self.post_vao:
            self.post_vao.release()
