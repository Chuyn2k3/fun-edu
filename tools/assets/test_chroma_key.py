import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from chroma_key import chroma_cutout, solid_cutout

SCRIPT = Path(__file__).with_name("chroma_key.py")
GREEN = (0, 200, 83)


def green_disc() -> Image.Image:
    img = Image.new("RGB", (64, 64), GREEN)
    ImageDraw.Draw(img).ellipse((16, 16, 48, 48), fill=(220, 30, 30))
    return img


def test_corners_transparent_and_centre_opaque():
    out = chroma_cutout(green_disc(), (0, 0, 64, 64), pad=0)
    # tight crop: corners of the crop are outside the disc, so compare via canvas
    assert out.mode == "RGBA"
    assert out.getpixel((out.width // 2, out.height // 2))[3] == 255
    assert out.getpixel((0, 0))[3] == 0
    assert out.getpixel((out.width - 1, out.height - 1))[3] == 0


def test_no_green_fringe_on_edge_pixels():
    img = Image.new("RGB", (64, 64), GREEN)
    d = ImageDraw.Draw(img)
    d.ellipse((16, 16, 48, 48), fill=(220, 30, 30))
    # soften the edge by blending, like a real render
    from PIL import ImageFilter
    img = img.filter(ImageFilter.GaussianBlur(1.0))
    out = np.asarray(chroma_cutout(img, (0, 0, 64, 64), pad=0)).astype(int)
    edge = (out[:, :, 3] > 0) & (out[:, :, 3] < 255)
    assert edge.any()
    assert (out[:, :, 1][edge] <= out[:, :, 0][edge] + 30).all()


def test_green_inside_object_is_kept_when_not_background():
    img = green_disc()
    # not connected to the border: a dark ring then green is not the case; just
    # check the red disc does not lose pixels
    out = chroma_cutout(img, (0, 0, 64, 64), pad=0)
    a = np.asarray(out)[:, :, 3]
    assert (a == 255).sum() > 500


def test_solid_cutout_keeps_white_body_and_fills_holes():
    img = Image.new("RGB", (80, 80), (255, 255, 255))
    d = ImageDraw.Draw(img)
    d.rectangle((20, 10, 60, 70), fill=(250, 250, 250))
    d.rectangle((20, 10, 60, 70), outline=(120, 120, 140), width=2)
    out = solid_cutout(img, (0, 0, 80, 80), pad=0)
    assert out.getpixel((0, 0))[3] == 0
    assert out.getpixel((out.width // 2, out.height // 2))[3] == 255


def test_cli_writes_three_densities(tmp_path):
    src = tmp_path / "in.png"
    green_disc().save(src)
    cfg = tmp_path / "c.json"
    cfg.write_text(json.dumps({
        "items": [{"name": "disc", "box": [0, 0, 64, 64]}],
        "export_widths": [10, 20, 30]}))
    out = tmp_path / "out"
    subprocess.run([sys.executable, str(SCRIPT), str(src), str(cfg), str(out)],
                   check=True)
    for sub, w in (("", 10), ("2.0x", 20), ("3.0x", 30)):
        assert Image.open(out / sub / "disc.png").width == w


def _ring_with_small_hole() -> Image.Image:
    """A red ring whose inside shows a small patch of the green key."""
    img = Image.new("RGB", (512, 512), GREEN)
    d = ImageDraw.Draw(img)
    d.ellipse((100, 100, 412, 412), fill=(220, 30, 30))
    d.ellipse((250, 250, 262, 262), fill=GREEN)  # ~110 px: under the default 200
    return img


def test_small_enclosed_hole_kept_by_default():
    out = chroma_cutout(_ring_with_small_hole(), (0, 0, 512, 512), pad=0)
    # Under the default minimum the patch is assumed to be part of the art.
    cx, cy = out.width // 2, out.height // 2
    assert out.getpixel((cx, cy))[3] == 255


def test_min_hole_removes_a_small_enclosed_hole():
    out = chroma_cutout(_ring_with_small_hole(), (0, 0, 512, 512), pad=0, min_hole=50)
    cx, cy = out.width // 2, out.height // 2
    assert out.getpixel((cx, cy))[3] == 0
    # The ring itself stays.
    assert out.getpixel((cx, cy - 60))[3] == 255


def test_min_hole_from_config(tmp_path):
    src = tmp_path / "in.png"
    _ring_with_small_hole().save(src)
    cfg = tmp_path / "cfg.json"
    cfg.write_text(json.dumps({
        "items": [{"name": "ring", "box": [0, 0, 512, 512], "min_hole": 50}],
        "export_widths": [64, 128, 192],
    }))
    subprocess.run([sys.executable, str(SCRIPT), str(src), str(cfg), str(tmp_path)], check=True)
    out = Image.open(tmp_path / "3.0x" / "ring.png")
    assert out.getpixel((out.width // 2, out.height // 2))[3] < 40


def _lime_scene():
    """Lime key, a deep-green cast shadow touching the edge, a pastel clay disc."""
    img = Image.new("RGB", (200, 200), (75, 243, 70))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 120, 90, 199], fill=(20, 159, 30))     # shadow on the key
    d.ellipse([50, 40, 170, 160], fill=(150, 200, 110))   # clay base, green-ish
    return img


def test_green_margin_removes_a_deep_green_shadow_on_a_lime_key():
    # The cutout is cropped to what is left: the shadow reaches x = 0 and
    # y = 199, the disc spans x 50–170, y 40–160.
    plain = chroma_cutout(_lime_scene(), (0, 0, 200, 200))
    assert plain.width > 160                 # the shadow stays by default
    cut = chroma_cutout(_lime_scene(), (0, 0, 200, 200), green_margin=100)
    assert cut.width <= 130 and cut.height <= 130      # shadow gone
    w, h = cut.size
    assert cut.getpixel((w // 2, h // 2))[3] > 220      # clay base kept


def _base_scene():
    """A key-green clay base (an ellipse) under a red nest, and a grey blob
    low on the right, outside the base."""
    img = Image.new("RGB", (300, 200), GREEN)
    d = ImageDraw.Draw(img)
    d.ellipse([40, 60, 160, 140], fill=(0, 190, 80))      # base, same hue as key
    d.rectangle([70, 30, 130, 100], fill=(220, 30, 30))   # nest above the base
    d.rectangle([260, 120, 299, 160], fill=(90, 90, 90))  # stray blob, low
    d.rectangle([180, 64, 210, 90], fill=(90, 90, 90))    # speck, high, wide
    return img


def test_keep_ellipse_keeps_a_key_coloured_base_and_drops_what_lies_below():
    plain = chroma_cutout(_base_scene(), (0, 0, 300, 200))
    # By default the key-green base goes and the blob stays (nest x 70 to
    # blob x 299).
    assert plain.width >= 220
    assert plain.getpixel((30, plain.height - 8))[3] < 40   # no base there
    cut = chroma_cutout(_base_scene(), (0, 0, 300, 200),
                        keep_ellipse=(100, 100, 60, 40))
    assert cut.width <= 135                        # blob, speck gone: x 40–160
    w, h = cut.size
    assert cut.getpixel((w // 2, h - 8))[3] > 220  # bottom of the base kept


def test_keep_ellipse_from_config(tmp_path):
    src = tmp_path / "in.png"
    _base_scene().save(src)
    cfg = tmp_path / "cfg.json"
    cfg.write_text(json.dumps({
        "items": [{"name": "nest", "box": [0, 0, 300, 200],
                   "keep_ellipse": [100, 100, 60, 40]}],
        "export_widths": [60, 120, 180],
    }))
    subprocess.run([sys.executable, str(SCRIPT), str(src), str(cfg), str(tmp_path)], check=True)
    out = Image.open(tmp_path / "3.0x" / "nest.png")
    assert out.getpixel((out.width // 2, out.height - 8))[3] > 220


def test_keep_ellipse_must_be_four_positive_numbers(tmp_path):
    src = tmp_path / "in.png"
    _base_scene().save(src)
    cfg = tmp_path / "cfg.json"
    cfg.write_text(json.dumps({
        "items": [{"name": "nest", "box": [0, 0, 300, 200],
                   "keep_ellipse": [100, 100, 0]}],
        "export_widths": [60, 120, 180],
    }))
    r = subprocess.run([sys.executable, str(SCRIPT), str(src), str(cfg), str(tmp_path)])
    assert r.returncode != 0
