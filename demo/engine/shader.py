"""
Shader loader with #include preprocessing and hot-reload.
"""

import os
import re
import time
import moderngl
from pathlib import Path


class ShaderError(Exception):
    pass


def _preprocess(src: str, base_dir: Path, visited: set[str],
                search_dirs: list[Path] | None = None) -> str:
    """Resolve #include "file.glsl" directives recursively.
    Searches base_dir first, then each path in search_dirs."""
    if search_dirs is None:
        search_dirs = []
    lines = src.splitlines()
    out = []
    for line in lines:
        m = re.match(r'\s*#include\s+"([^"]+)"', line)
        if m:
            rel = m.group(1)
            # Search base_dir, then extra dirs
            inc_path = None
            for d in [base_dir] + search_dirs:
                candidate = (d / rel).resolve()
                if candidate.exists():
                    inc_path = candidate
                    break
            if inc_path is None:
                raise ShaderError(f"Include not found: {rel} (searched {base_dir} and {search_dirs})")
            key = str(inc_path)
            if key in visited:
                continue
            visited.add(key)
            inc_src = inc_path.read_text(encoding="utf-8")
            out.append(f"// --- begin include: {rel}")
            out.append(_preprocess(inc_src, inc_path.parent, visited, search_dirs))
            out.append(f"// --- end include: {rel}")
        else:
            out.append(line)
    return "\n".join(out)


def load_shader_source(path: Path, shader_dir: Path) -> str:
    """Load and preprocess a GLSL file.
    shader_dir is added as a fallback include search path."""
    src = path.read_text(encoding="utf-8")
    # Strip the #version line — keep it at the top
    version_line = ""
    lines = src.splitlines()
    body_lines = []
    for line in lines:
        if line.strip().startswith("#version") and not version_line:
            version_line = line
        else:
            body_lines.append(line)
    body = "\n".join(body_lines)
    file_dir = path.parent if path.is_file() else path
    extra_dirs = [shader_dir] if shader_dir != file_dir else []
    processed = _preprocess(body, file_dir, set(), extra_dirs)
    return version_line + "\n" + processed if version_line else processed


class HotShader:
    """
    Compiles a scene fragment shader + fullscreen vertex shader
    into a moderngl Program. Tracks mtime for hot-reload.
    """

    def __init__(self, ctx: moderngl.Context, vert_path: Path, frag_path: Path,
                 shader_dir: Path):
        self.ctx = ctx
        self.vert_path = vert_path
        self.frag_path = frag_path
        self.shader_dir = shader_dir
        self.program: moderngl.Program | None = None
        self._mtimes: dict[str, float] = {}
        self.error: str | None = None
        self.compile()

    def _mtime(self, path: Path) -> float:
        try:
            return os.path.getmtime(path)
        except OSError:
            return 0.0

    def _collect_deps(self, path: Path) -> list[Path]:
        """Collect all files that the shader depends on (includes)."""
        deps = [path]
        try:
            src = path.read_text(encoding="utf-8")
        except OSError:
            return deps
        for m in re.finditer(r'#include\s+"([^"]+)"', src):
            dep = (path.parent / m.group(1)).resolve()
            deps.extend(self._collect_deps(dep))
        return deps

    def compile(self) -> bool:
        try:
            vert_src = self.vert_path.read_text(encoding="utf-8")
            frag_src = load_shader_source(self.frag_path, self.shader_dir)
            prog = self.ctx.program(vertex_shader=vert_src, fragment_shader=frag_src)
            if self.program:
                self.program.release()
            self.program = prog
            self.error = None
            # Update mtime tracking
            deps = self._collect_deps(self.frag_path) + [self.vert_path]
            self._mtimes = {str(d): self._mtime(d) for d in deps}
            print(f"[shader] compiled: {self.frag_path.name}")
            return True
        except Exception as e:
            self.error = str(e)
            print(f"[shader] ERROR in {self.frag_path.name}:\n{e}")
            return False

    def check_reload(self) -> bool:
        """Returns True if shader was recompiled."""
        changed = False
        for p_str, mt in self._mtimes.items():
            try:
                if os.path.getmtime(p_str) != mt:
                    changed = True
                    break
            except OSError:
                pass
        if changed:
            return self.compile()
        return False
