#!/usr/bin/env python3
"""Build the boot splash: the title logo (assets/ui/logo.png, from tools/process_art.py) centred on a 640x360
canvas in the splash background colour. Godot scales it to the window (stretch mode Keep, no filtering).

Usage: tools/.venv/bin/python tools/make_splash.py
"""
import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
BG = (0x1B, 0x1F, 0x3A, 255)   # application/boot_splash/bg_color in project.godot

logo = Image.open(ROOT / "assets/ui/logo.png").convert("RGBA")
out = Image.new("RGBA", (640, 360), BG)
out.alpha_composite(logo, ((640 - logo.width) // 2, (360 - logo.height) // 2))
out.save(ROOT / "assets/ui/splash.png")
print("assets/ui/splash.png", out.size)
