#!/usr/bin/env python3
"""Build the T068 logo directions: SVG masters -> PNG renders -> in-situ / comparison.

Palette is the Ember theme: background #121212, primary #10B981, card #1B1B1B,
muted #1F1F1F, foreground #ECECEC, mutedForeground #A5A5A0.
Run: python3 design/brand/build.py   (needs rsvg-convert, Pillow)
"""
import math
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parent
BG = "#121212"
EMERALD = "#10B981"
CARD = "#1B1B1B"
MUTED = "#1F1F1F"
FG = "#ECECEC"
MUTED_FG = "#A5A5A0"
FONT = "/System/Library/Fonts/SFNS.ttf"

SIZES = {"1024": 1024, "180": 180, "87": 87}  # 1024 master, 60 pt @3x, 29 pt @3x
CONCEPTS = [
    ("a-echo-arcs", "A · Echo arcs"),
    ("b-mnema-knot", "B · Mnema knot"),
    ("c-waveform-bookmark", "C · Waveform bookmark"),
]


def svg(body, background=True):
    bg = f'<rect width="1024" height="1024" fill="{BG}"/>' if background else ""
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
        f'viewBox="0 0 1024 1024">{bg}{body}</svg>'
    )


def arcs_body():
    """A: page spine + three concentric arcs opening to the right.

    The arcs are centred right of the spine (not on it) so the innermost arc
    clears the bar at 29 pt instead of fusing into a "p". At stroke 84 and
    radius step 150 the bands keep a 66-unit gap (5.6 px at 87 px).
    """
    cx, cy = 302, 512
    out = [
        '<path d="M226 200V824" stroke-width="92"/>',
    ]
    for r in (200, 350, 500):
        a = math.radians(65)
        x, dy = cx + r * math.cos(a), r * math.sin(a)
        out.append(
            f'<path d="M{x:.2f} {cy - dy:.2f}A{r} {r} 0 0 1 {x:.2f} {cy + dy:.2f}" '
            'stroke-width="84"/>'
        )
    return '<g fill="none" stroke="%s" stroke-linecap="round">%s</g>' % (
        EMERALD,
        "".join(out),
    )


def knot_body():
    """B: one continuous line that returns on itself — a 1.6-turn coil.

    A true crossing (lemniscate) was tried and dropped: at 29 pt it reads as
    the numeral eight. The coil keeps the "return" in the turn itself, where it
    survives as two rings plus a curl.
    """
    r0, r1, turns, n, stroke = 430.0, 174.0, 1.6, 1200, 88.0
    th0 = math.radians(-90)
    pts = []
    for i in range(n + 1):
        t = i / n
        th = th0 + turns * 2 * math.pi * t
        r = r0 + (r1 - r0) * t
        pts.append(f"{512 + r * math.cos(th):.2f} {512 + r * math.sin(th):.2f}")
    return (
        f'<path d="M{"L".join(pts)}" fill="none" stroke="{EMERALD}" '
        f'stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round"/>'
    )


def bookmark_body():
    """C: bookmark ribbon whose right edge is a voice waveform."""
    x0, x1 = 348, 676
    top, bottom, apex = 190, 834, 700
    wav0, wav1, amp, periods = 246, 700, 44, 10  # 5 cycles, stopping at the notch line
    pts = [f"M{x0} {top + 56}", f"Q{x0} {top} {x0 + 56} {top}", f"L{x1 - 56} {top}",
           f"Q{x1} {top} {x1} {top + 56}", f"L{x1} {wav0}"]
    for i in range(1, 601):
        y = wav0 + (wav1 - wav0) * i / 600
        x = x1 + amp * math.sin(periods * math.pi * (y - wav0) / (wav1 - wav0))
        pts.append(f"L{x:.2f} {y:.2f}")
    pts += [f"L{x1} {wav1}", f"L{x1} {bottom}", f"L512 {apex}", f"L{x0} {bottom}", "Z"]
    return f'<path d="{"".join(pts)}" fill="{EMERALD}"/>'


BODIES = {"a-echo-arcs": arcs_body, "b-mnema-knot": knot_body, "c-waveform-bookmark": bookmark_body}


def render(svg_path, size, out):
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), str(svg_path),
                    "-o", str(out)], check=True)


def squircle(size):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=round(size * 0.2237), fill=255)
    return mask


def paste_icon(board, icon_path, box, size):
    icon = Image.open(icon_path).convert("RGB").resize((size, size), Image.LANCZOS)
    board.paste(icon, box, squircle(size))


def font(size):
    return ImageFont.truetype(FONT, size)


def text(draw, xy, s, size, fill, anchor="la"):
    draw.text(xy, s, font=font(size), fill=fill, anchor=anchor)


def in_situ(name, icon_180, icon_87, mark_png):
    """Two mockup screens: a home-screen grid (60 pt icon) and the Now Playing sheet."""
    px = 1.5  # board scale: 1 pt = 1.5 px
    panel_w, panel_h = round(390 * px), round(844 * px)
    gap, margin, head, caption_h = 45, 40, 104, 52
    W = margin * 2 + panel_w * 2 + gap
    H = head + panel_h + caption_h + margin
    board = Image.new("RGB", (W, H), CARD)
    d = ImageDraw.Draw(board)
    text(d, (margin, 28), f"EchoMnema — {dict(CONCEPTS)[name]}", 30, FG)
    text(d, (margin, 66), "Home screen at 60 pt · Now Playing sheet cover lockup  (board at 1.5× pt, proportions exact)",
         17, MUTED_FG)

    # --- panel 1: home screen. The wallpaper is a neutral grey (not the app
    # canvas) so the icon's own charcoal field stays visible as a tile.
    x1 = margin
    cx1 = x1 + panel_w // 2
    d.rounded_rectangle((x1, head, x1 + panel_w, head + panel_h), radius=46, fill=MUTED)
    text(d, (x1 + 45, head + 22), "9:41", 20, FG)
    cols, rows, icon, gutter = 4, 6, round(60 * px), round(27 * px)
    grid_w = cols * icon + (cols - 1) * gutter
    gx = x1 + (panel_w - grid_w) // 2
    gy = head + 120
    for r in range(rows):
        for c in range(cols):
            bx, by = gx + c * (icon + gutter), gy + r * (icon + round(30 * px))
            if (r, c) == (0, 1):
                paste_icon(board, icon_180, (bx, by), icon)
            else:
                d.rounded_rectangle((bx, by, bx + icon, by + icon), radius=round(icon * 0.2237), fill="#2A2A2A")
    # dock + page dots
    dock_y = head + panel_h - 190
    d.rounded_rectangle((x1 + 20, dock_y, x1 + panel_w - 20, dock_y + 150), radius=48, fill="#262626")
    dg = panel_w - 40 - 4 * icon - 3 * round(38 * px)
    for i in range(4):
        bx = x1 + 20 + dg // 2 + i * (icon + round(38 * px))
        d.rounded_rectangle((bx, dock_y + 30, bx + icon, dock_y + 30 + icon),
                            radius=round(icon * 0.2237), fill="#333333")
    for i in range(3):
        col = FG if i == 1 else "#3A3A3A"
        dcx = cx1 + (i - 1) * 24
        d.ellipse((dcx - 4, dock_y - 34, dcx + 4, dock_y - 26), fill=col)
    text(d, (cx1, head + panel_h + 16), "Home screen · 60 pt icon", 20, MUTED_FG, anchor="ma")

    # --- panel 2: Now Playing sheet
    x2 = margin + panel_w + gap
    mid = x2 + panel_w / 2
    d.rounded_rectangle((x2, head, x2 + panel_w, head + panel_h), radius=46, fill=BG)
    d.rounded_rectangle((mid - 30, head + 14, mid + 30, head + 22), radius=4, fill=MUTED)
    cover = 400
    cov_x, cov_y = x2 + (panel_w - cover) // 2, head + 86
    d.rounded_rectangle((cov_x, cov_y, cov_x + cover, cov_y + cover), radius=26, fill=CARD)
    mark = Image.open(mark_png).convert("RGBA").resize((240, 240), Image.LANCZOS)
    board.paste(mark, (cov_x + (cover - 240) // 2, cov_y + (cover - 240) // 2), mark)
    text(d, (mid, cov_y + cover + 58), "Chapter One", 26, FG, anchor="ma")
    text(d, (mid, cov_y + cover + 96), "EchoMnema · on-device narration", 16, MUTED_FG, anchor="ma")
    # progress: foreground fill, emerald stays unique to the mark on this panel
    bar_w, bar_y = panel_w - 160, cov_y + cover + 156
    d.rounded_rectangle((x2 + 80, bar_y, x2 + 80 + bar_w, bar_y + 8), radius=4, fill=MUTED)
    d.rounded_rectangle((x2 + 80, bar_y, x2 + 80 + bar_w * 0.38, bar_y + 8), radius=4, fill=FG)
    text(d, (x2 + 80, bar_y + 18), "4:12", 14, MUTED_FG)
    text(d, (x2 + panel_w - 80, bar_y + 18), "−38:07", 14, MUTED_FG, anchor="ra")
    # transport: chevrons + play glyph, foreground only
    ty = head + panel_h - 290
    for dx in (-150, 150):
        d.polygon([(mid + dx + 16, ty - 26), (mid + dx - 14, ty), (mid + dx + 16, ty + 26)], fill=FG)
    d.polygon([(mid - 26, ty - 40), (mid + 34, ty), (mid - 26, ty + 40)], fill=FG)
    # volume: muted track, foreground fill — no second emerald on the panel
    vol_y = head + panel_h - 170
    d.rounded_rectangle((x2 + 80, vol_y, x2 + panel_w - 80, vol_y + 6), radius=3, fill=MUTED)
    d.rounded_rectangle((x2 + 80, vol_y, x2 + 80 + (panel_w - 160) * 0.62, vol_y + 6), radius=3, fill=FG)
    text(d, (mid, head + panel_h + 16), "Now Playing · cover lockup", 20, MUTED_FG, anchor="ma")

    out = ROOT / f"concept-{name}-insitu.png"
    board.save(out)
    return out


def comparison():
    W, H = 1200, 500
    board = Image.new("RGB", (W, H), CARD)
    d = ImageDraw.Draw(board)
    text(d, (70, 40), "EchoMnema — three logo directions at icon size", 30, FG)
    text(d, (70, 84), "29 pt @3x = 87 px  ·  top: emerald on charcoal  ·  bottom: single-tone tint reduction",
         18, MUTED_FG)
    text(d, (70, 130), "colour", 15, MUTED_FG)
    text(d, (70, 268), "tint", 15, MUTED_FG)
    for i, (name, label) in enumerate(CONCEPTS):
        col = 70 + i * 380
        paste_icon(board, ROOT / f"concept-{name}-87.png", (col + 90, 148), 87)
        paste_icon(board, ROOT / f"concept-{name}-tinted-87.png", (col + 90, 286), 87)
        text(d, (col + 90 + 43, 412), label, 22, FG, anchor="ma")
        text(d, (col + 90 + 43, 444), f"{name}.svg", 15, MUTED_FG, anchor="ma")
    out = ROOT / "comparison.png"
    board.save(out)
    return out


def main():
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        for name, _ in CONCEPTS:
            master = ROOT / f"concept-{name}.svg"
            master.write_text(svg(BODIES[name]()))
            for suffix, size in SIZES.items():
                render(master, size, ROOT / f"concept-{name}-{suffix}.png")
            # tint simulation: one tone, luminance of the single emerald fill
            for suffix in ("1024", "87"):
                src = Image.open(ROOT / f"concept-{name}-{suffix}.png").convert("RGB")
                ImageOps.grayscale(src).convert("RGB").save(ROOT / f"concept-{name}-tinted-{suffix}.png")
        # transparent mark for compositing into mockups
        for name, _ in CONCEPTS:
            bare = tmp / f"{name}-mark.svg"
            bare.write_text(svg(BODIES[name](), background=False))
            render(bare, 1024, tmp / f"{name}-mark.png")
        for name, _ in CONCEPTS:
            in_situ(name, ROOT / f"concept-{name}-180.png", ROOT / f"concept-{name}-87.png",
                    tmp / f"{name}-mark.png")
        comparison()


if __name__ == "__main__":
    main()
