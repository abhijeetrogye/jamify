"""One-shot: recolor Jamify monogram/launcher assets to AppColors palette."""

from __future__ import annotations

from pathlib import Path

from PIL import Image

# AppColors neutrals only — no navy/blue on the mark (user: logo must not look blue).
INK = (0x1A, 0x19, 0x17)
PAPER = (0xF7, 0xF6, 0xF2)
INK_SOFT = (0x66, 0x63, 0x5C)
CHALK = (0xED, 0xEB, 0xE5)
CHALK_SOFT = (0xA1, 0x9E, 0x97)

ROOT = Path(__file__).resolve().parents[1]


def luma(r: int, g: int, b: int) -> float:
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def is_grayish(r: int, g: int, b: int) -> bool:
    return abs(r - g) < 28 and abs(g - b) < 28 and abs(r - b) < 36


def classify(r: int, g: int, b: int, a: int) -> str | None:
    if a < 8:
        return None
    L = luma(r, g, b)
    if is_grayish(r, g, b) and 90 <= L <= 210:
        return "dot"
    if is_grayish(r, g, b) and L > 210:
        return "fill"
    if b > r + 20 and b >= g:
        return "fill"
    if L < 90 and b >= r:
        return "fill"
    if a > 40:
        return "fill"
    return None


def recolor(im: Image.Image, fill: tuple[int, int, int], dot: tuple[int, int, int]) -> Image.Image:
    im = im.convert("RGBA")
    out: list[tuple[int, int, int, int]] = []
    for r, g, b, a in im.getdata():
        kind = classify(r, g, b, a)
        if kind is None or a < 8:
            out.append((0, 0, 0, 0))
            continue
        target = fill if kind == "fill" else dot
        aa = 255 if a >= 200 else a
        out.append((target[0], target[1], target[2], aa))
    res = Image.new("RGBA", im.size)
    res.putdata(out)
    return res


def fit_on_canvas(mark: Image.Image, canvas_size: int, scale: float = 0.66) -> Image.Image:
    canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    side = int(canvas_size * scale)
    m = mark.copy()
    bbox = m.getbbox()
    if bbox:
        m = m.crop(bbox)
    m.thumbnail((side, side), Image.Resampling.LANCZOS)
    x = (canvas_size - m.size[0]) // 2
    y = (canvas_size - m.size[1]) // 2
    canvas.paste(m, (x, y), m)
    return canvas


def composite_on(fg: Image.Image, bg_rgb: tuple[int, int, int]) -> Image.Image:
    bg = Image.new("RGBA", fg.size, bg_rgb + (255,))
    return Image.alpha_composite(bg, fg)


def save_png(im: Image.Image, path: Path) -> None:
    """Write via a temp file then replace (avoids Windows Invalid argument on some paths)."""
    tmp = path.with_name(path.stem + ".tmp.png")
    im.save(tmp)
    tmp.replace(path)


def main() -> None:
    src_light = Image.open(ROOT / "assets/brand/monogram_light.png")
    src_dark = Image.open(ROOT / "assets/brand/monogram_dark.png")

    mono_light = recolor(src_light, INK, INK_SOFT)
    mono_dark = recolor(src_dark, CHALK, CHALK_SOFT)
    save_png(mono_light, ROOT / "assets/brand/monogram_light.png")
    save_png(mono_dark, ROOT / "assets/brand/monogram_dark.png")
    print("saved assets/brand monograms", mono_light.size, mono_dark.size)

    launch_src = Image.open(ROOT / "android/app/src/main/res/drawable-nodpi/launch_mark.png")
    launch_light = recolor(launch_src, INK, INK_SOFT)
    save_png(launch_light, ROOT / "android/app/src/main/res/drawable-nodpi/launch_mark.png")

    night_path = ROOT / "android/app/src/main/res/drawable-night-nodpi/launch_mark.png"
    launch_dark = mono_dark.resize(launch_light.size, Image.Resampling.LANCZOS)
    launch_dark = recolor(launch_dark, CHALK, CHALK_SOFT)
    save_png(launch_dark, night_path)
    print("saved launch_mark", launch_light.size)

    densities = {
        "mdpi": (48, 108),
        "hdpi": (72, 162),
        "xhdpi": (96, 216),
        "xxhdpi": (144, 324),
        "xxxhdpi": (192, 432),
    }
    mark = mono_light
    for dens, (full, fg) in densities.items():
        res = ROOT / f"android/app/src/main/res/mipmap-{dens}"
        foreground = recolor(fit_on_canvas(mark, fg, scale=0.62), INK, INK_SOFT)
        save_png(foreground, res / "ic_launcher_foreground.png")
        full_icon = composite_on(
            recolor(fit_on_canvas(mark, full, scale=0.72), INK, INK_SOFT),
            PAPER,
        )
        save_png(full_icon, res / "ic_launcher.png")
        print(dens, "ok", full, fg)

    print("done")


if __name__ == "__main__":
    main()
