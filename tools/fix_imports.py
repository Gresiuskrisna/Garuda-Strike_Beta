#!/usr/bin/env python3
"""Set texture import options (mipmaps + VRAM compression) for all generated textures.
Run after Godot created the .import files:  python3 tools/fix_imports.py"""
import glob, os, re
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
for f in glob.glob(os.path.join(root, "*.png.import")):
    s = open(f).read()
    name = os.path.basename(f)
    s = re.sub(r"compress/mode=\d", "compress/mode=2", s)
    s = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", s)
    if "_normal" in name:
        s = re.sub(r"compress/normal_map=\d", "compress/normal_map=2", s)
    if name.startswith(("leaves", "pine")):
        s = re.sub(r"mipmaps/preserve_alpha_test_coverage=\w+", "mipmaps/preserve_alpha_test_coverage=true", s)
    open(f, "w").write(s)
    print("patched", name)
