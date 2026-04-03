import io
import ctypes
import math
import threading
import tkinter as tk
from ctypes import wintypes
from PIL import Image, ImageDraw
import screen_brightness_control as sbc
import keyboard
import pystray

# ── Innstillinger ──────────────────────────────────────────────────────────────
DIM_SOFT    = 1     # Tilstand 1: kun hardware-dimming
DIM_HARD    = 0     # Tilstand 2: hardware + sort overlay
OVERLAY_ALPHA = 0.97

GWL_EXSTYLE       = -20
WS_EX_LAYERED     = 0x00080000
WS_EX_TRANSPARENT = 0x00000020

# ── Global tilstand ────────────────────────────────────────────────────────────
state               = 0   # 0=normal, 1=soft, 2=hard
original_brightness = None
_lock               = threading.Lock()
root                = None
overlay_windows     = []
tray_icon           = None


# ── Monitor-oppdaging ──────────────────────────────────────────────────────────

def get_monitors():
    monitors = []
    MONITORENUMPROC = ctypes.WINFUNCTYPE(
        ctypes.c_bool,
        ctypes.c_ulong, ctypes.c_ulong,
        ctypes.POINTER(wintypes.RECT), ctypes.c_double,
    )
    def _cb(hMon, hdcMon, lprc, data):
        r = lprc.contents
        monitors.append((r.left, r.top, r.right - r.left, r.bottom - r.top))
        return True
    ctypes.windll.user32.EnumDisplayMonitors(None, None, MONITORENUMPROC(_cb), 0)
    return monitors if monitors else [(0, 0,
        ctypes.windll.user32.GetSystemMetrics(0),
        ctypes.windll.user32.GetSystemMetrics(1))]


# ── Lysstyrke ──────────────────────────────────────────────────────────────────

def get_brightness():
    try:
        b = sbc.get_brightness()
        return b[0] if isinstance(b, list) else b
    except Exception:
        return 100

def set_brightness(value):
    try:
        sbc.set_brightness(max(0, min(100, int(round(value)))))
    except Exception:
        pass


# ── Overlay ────────────────────────────────────────────────────────────────────

def _make_clickthrough(hwnd):
    style = ctypes.windll.user32.GetWindowLongW(hwnd, GWL_EXSTYLE)
    ctypes.windll.user32.SetWindowLongW(
        hwnd, GWL_EXSTYLE, style | WS_EX_LAYERED | WS_EX_TRANSPARENT
    )

def create_overlays():
    global overlay_windows
    for (x, y, w, h) in get_monitors():
        win = tk.Toplevel(root)
        win.overrideredirect(True)
        win.geometry(f"{w}x{h}+{x}+{y}")
        win.configure(bg="black")
        win.attributes("-topmost", True)
        win.attributes("-alpha", OVERLAY_ALPHA)
        win.update()
        _make_clickthrough(win.winfo_id())
        overlay_windows.append(win)

def destroy_overlays():
    global overlay_windows
    for win in overlay_windows:
        try:
            win.destroy()
        except Exception:
            pass
    overlay_windows = []


# ── Tilstandsmaskin ────────────────────────────────────────────────────────────

def _apply_state(next_state):
    global state, original_brightness
    state = next_state
    if next_state == 1:
        set_brightness(DIM_SOFT)
        root.after(0, destroy_overlays)
    elif next_state == 2:
        set_brightness(DIM_HARD)
        root.after(0, create_overlays)
    else:
        target = original_brightness if original_brightness is not None else 100
        set_brightness(target)
        root.after(0, destroy_overlays)

def advance():
    """Sykler: normal → soft → hard → normal"""
    global original_brightness
    with _lock:
        next_state = (state + 1) % 3
        if next_state == 1:
            original_brightness = get_brightness()
    _apply_state(next_state)

def restore_all():
    """Hopper direkte til normal"""
    with _lock:
        if state == 0:
            return
    _apply_state(0)


# ── Ikon-bilder ────────────────────────────────────────────────────────────────

def make_icon_image():
    size = 128
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    cx, cy = size // 2, size // 2
    # Stråler
    for i in range(8):
        angle = math.radians(i * 45)
        x1 = cx + math.cos(angle) * 30
        y1 = cy + math.sin(angle) * 30
        x2 = cx + math.cos(angle) * 48
        y2 = cy + math.sin(angle) * 48
        draw.line([x1, y1, x2, y2], fill=(255, 210, 40, 220), width=5)
    # Sol-sirkel
    r = 26
    draw.ellipse([cx-r, cy-r, cx+r, cy+r], fill=(255, 220, 50, 255))
    draw.ellipse([cx-r+3, cy-r+3, cx+r-3, cy+r-3], fill=(255, 240, 120, 255))
    return img


# ── System tray ────────────────────────────────────────────────────────────────

def build_tray():
    global tray_icon

    img = make_icon_image()

    def on_toggle(icon, item):
        threading.Thread(target=advance, daemon=True).start()

    def on_quit(icon, item):
        restore_all()
        icon.stop()
        root.after(0, root.quit)

    menu = pystray.Menu(
        pystray.MenuItem("Toggle dim", on_toggle, default=True),
        pystray.Menu.SEPARATOR,
        pystray.MenuItem("Avslutt", on_quit),
    )

    tray_icon = pystray.Icon("skjermlys", img, "Skjermlys (Ctrl+Shift+D)", menu)
    tray_icon.run()   # blokkerer — kjøres i egen tråd


# ── Tkinter ghost-vindu (kun for overlay-oppretting) ──────────────────────────

def main():
    global root

    root = tk.Tk()
    root.withdraw()   # fullstendig usynlig, ingen taskbar-knapp

    # Sett opp global snarveier
    keyboard.add_hotkey("ctrl+shift+d",
        lambda: threading.Thread(target=advance, daemon=True).start())
    keyboard.add_hotkey("esc",
        lambda: threading.Thread(target=restore_all, daemon=True).start())

    # Start tray i bakgrunn
    tray_thread = threading.Thread(target=build_tray, daemon=True)
    tray_thread.start()

    root.mainloop()


if __name__ == "__main__":
    main()
