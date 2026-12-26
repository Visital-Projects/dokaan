"""
Generates Dokaan premium Android launcher icon assets.
Run from the project root:  python gen_launcher_assets.py

Pure-Pillow implementation — no numpy dependency.
"""

import sys
import subprocess
import os

# ---------- dependency check ----------
try:
    from PIL import Image, ImageDraw, ImageFilter
except ImportError:
    print("Installing Pillow …")
    subprocess.check_call([sys.executable, "-m", "pip", "install", "Pillow"])
    from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
os.makedirs("assets/launcher", exist_ok=True)
os.makedirs("assets/images/textures", exist_ok=True)

# ----- brand colours -----
VIOLET = (124, 58, 237)    # #7C3AED
PINK   = (236, 72, 153)    # #EC4899
MID    = tuple((a + b) // 2 for a, b in zip(VIOLET, PINK))   # midpoint for gradient
BLOB1  = (167, 139, 250)   # #A78BFA
BLOB2  = (196, 181, 253)   # #C4B5FD
BLOB3  = (245, 208, 254)   # #F5D0FE

# ----- launcher background colours (white / soft lavender) -----
BG_WHITE   = (255, 255, 255)   # pure white
BG_LAVENDER= (245, 243, 255)   # #F5F3FF soft lavender


# ─────────────────────────────────────────────────
# Helper: remove white matte with smooth edges
# Uses getdata()/putdata() — no numpy needed.
# ─────────────────────────────────────────────────
def remove_white_bg(img: Image.Image) -> Image.Image:
    if img.mode != "RGBA":
        img = img.convert("RGBA")
    pixels = list(img.getdata())
    out = []
    for r, g, b, a in pixels:
        # Whiteness = minimum channel;  alpha = 255 - whiteness
        whiteness = min(r, g, b)
        new_alpha = min(a, 255 - whiteness)
        out.append((r, g, b, new_alpha))
    result = img.copy()
    result.putdata(out)
    return result


# ─────────────────────────────────────────────────
# 1. BACKGROUND  1024×1024  RGB
#    White / soft-lavender — premium, readable on all adaptive masks
# ─────────────────────────────────────────────────
def make_background() -> Image.Image:
    # Diagonal gradient: top-left=pure white → bottom-right=soft lavender #F5F3FF
    seed = Image.new("RGB", (2, 2))
    seed.putpixel((0, 0), BG_WHITE)
    seed.putpixel((1, 0), (250, 248, 255))  # near-white lilac
    seed.putpixel((0, 1), (250, 248, 255))
    seed.putpixel((1, 1), BG_LAVENDER)
    img = seed.resize((SIZE, SIZE), Image.BILINEAR).convert("RGBA")

    # ── Soft central white glow (depth) ──
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd   = ImageDraw.Draw(glow)
    cx = cy = SIZE // 2
    for radius, alpha in [(420, 30), (300, 22), (180, 16)]:
        gd.ellipse(
            [cx - radius, cy - radius, cx + radius, cy + radius],
            fill=(255, 255, 255, alpha),
        )
    glow = glow.filter(ImageFilter.GaussianBlur(90))
    img  = Image.alpha_composite(img, glow)

    # ── Subtle violet accent blob — top-right corner (#A78BFA @ 12%) ──
    blobs = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    bd    = ImageDraw.Draw(blobs)
    blob_specs = [
        # x1,   y1,   x2,   y2,  colour,  opacity %
        ( 680,  -80, 1120,  420, BLOB1,   12),   # top-right violet
        ( -80,  600,  380, 1120, BLOB2,   10),   # bottom-left lavender
        ( 800,  700, 1200, 1100, (236, 72, 153),  8),  # bottom-right pink
        ( -60,  -60,  320,  350, BLOB3,    8),   # top-left pale
    ]
    for x1, y1, x2, y2, col, pct in blob_specs:
        bd.ellipse([x1, y1, x2, y2], fill=(*col, int(255 * pct / 100)))
    blobs = blobs.filter(ImageFilter.GaussianBlur(110))
    img   = Image.alpha_composite(img, blobs)

    return img.convert("RGB")


print("Creating background …")
bg = make_background()
bg.save("assets/launcher/dokaan_launcher_background.png", optimize=True)
print("  OK  dokaan_launcher_background.png")


# ─────────────────────────────────────────────────
# 2. FOREGROUND  1024×1024  RGBA  (transparent)
# ─────────────────────────────────────────────────
LOGO_SRC = "assets/images/app_launcher_logo/launcher_icon.png"
print(f"\nLoading source logo from  {LOGO_SRC} …")
logo_orig = Image.open(LOGO_SRC)
print(f"  mode={logo_orig.mode}  size={logo_orig.size}")

SCALE   = 0.75                    # 75 % of 1024 = 768 px
logo_px = int(SIZE * SCALE)       # 768
offset  = (SIZE - logo_px) // 2  # 128

logo_resized = logo_orig.resize((logo_px, logo_px), Image.LANCZOS)
# Source PNG already has background removed — use as-is to preserve all logo details
logo_clean = logo_resized if logo_resized.mode == "RGBA" else logo_resized.convert("RGBA")
print("  Using source PNG as-is (background already transparent)")

fg = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
fg.paste(logo_clean, (offset, offset), logo_clean)
fg.save("assets/launcher/dokaan_launcher_foreground.png")
print("  OK  dokaan_launcher_foreground.png")


# ─────────────────────────────────────────────────
# 3. COMPOSITE ICON  1024×1024  RGB
# ─────────────────────────────────────────────────
print("\nCreating composite icon …")
icon = Image.alpha_composite(bg.convert("RGBA"), fg)
icon.convert("RGB").save("assets/launcher/dokaan_launcher_icon.png", optimize=True)
print("  OK  dokaan_launcher_icon.png")


# ─────────────────────────────────────────────────
# 4. MONOCHROME  1024×1024  RGBA  (white silhouette)
# ─────────────────────────────────────────────────
print("\nCreating monochrome icon …")
fg_pixels = list(logo_clean.getdata())
# Replace every pixel's RGB with white; keep the alpha as the shape mask
mono_pixels = [(255, 255, 255, a) for (r, g, b, a) in fg_pixels]
mono_logo = logo_clean.copy()
mono_logo.putdata(mono_pixels)

mono = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
mono.paste(mono_logo, (offset, offset), mono_logo)
mono.save("assets/launcher/dokaan_launcher_monochrome.png")
print("  OK  dokaan_launcher_monochrome.png")

print("\nAll 4 launcher assets created in  assets/launcher/")


# ─────────────────────────────────────────────────
# 5. GRAIN NOISE TEXTURE  512×512  RGBA
#    Very subtle tileable white/grey noise for UI overlays.
#    Use at 4–8 % opacity in Flutter via Image.asset.
# ─────────────────────────────────────────────────
import random
print("\nCreating grain noise texture …")
GRAIN_SIZE = 512
grain = Image.new("RGBA", (GRAIN_SIZE, GRAIN_SIZE), (0, 0, 0, 0))
grain_pixels = []
rng = random.Random(42)  # deterministic seed
for _ in range(GRAIN_SIZE * GRAIN_SIZE):
    v = rng.randint(180, 255)   # white-ish noise
    a = rng.randint(0, 38)      # very low alpha (0–15 %)
    grain_pixels.append((v, v, v, a))
grain.putdata(grain_pixels)
grain.save("assets/images/textures/grain_noise.png", optimize=True)
print("  OK  assets/images/textures/grain_noise.png")
print("\nDone.")
