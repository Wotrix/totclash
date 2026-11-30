#!/usr/bin/env python3
"""Generate the TotClash icon set from a single programmatic master."""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SIZE = 1024
BG = (47, 91, 234, 255)
FG = (255, 255, 255, 255)
ACCENT = (124, 155, 255, 255)


def master():
    """The gradient speed-wing mark, padded to a square with no background."""
    source = ROOT / "assets/images/logo_gradient.png"
    with Image.open(source) as opened:
        mark = opened.convert("RGBA")
    side = max(mark.size)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.alpha_composite(
        mark,
        ((side - mark.width) // 2, (side - mark.height) // 2),
    )
    return square.resize((SIZE, SIZE), Image.LANCZOS)


def save_png(image, path, size):
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = image.resize((size, size), Image.LANCZOS) if size != SIZE else image
    resized.save(path, "PNG")
    print("PNG", path.relative_to(ROOT).as_posix(), size)


def save_webp(image, path, size):
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = image.resize((size, size), Image.LANCZOS)
    resized.save(path, "WEBP", quality=92)
    print("WEBP", path.relative_to(ROOT).as_posix(), size)


def main():
    image = master()

    save_png(image, ROOT / "assets/images/icon.png", SIZE)

    ico_sizes = [(16, 16), (32, 32), (48, 48), (64, 64),
                 (128, 128), (256, 256)]
    for target in [ROOT / "assets/images/icon.ico",
                   ROOT / "windows/runner/resources/app_icon.ico"]:
        target.parent.mkdir(parents=True, exist_ok=True)
        image.save(target, "ICO", sizes=ico_sizes)
        print("ICO", target.relative_to(ROOT).as_posix())

    mac_sizes = [16, 32, 64, 128, 256, 512, 1024]
    for size in mac_sizes:
        save_png(
            image,
            ROOT / f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{size}.png",
            size,
        )

    mipmap_sizes = {
        "mdpi": 48,
        "hdpi": 72,
        "xhdpi": 96,
        "xxhdpi": 144,
        "xxxhdpi": 192,
    }
    # Android TV asks for a larger launcher icon at each density.
    tv_mipmap_sizes = {
        "mdpi": 80,
        "hdpi": 120,
        "xhdpi": 160,
        "xxhdpi": 240,
        "xxxhdpi": 320,
    }
    for folder, size in mipmap_sizes.items():
        base = ROOT / f"android/app/src/main/res/mipmap-{folder}"
        save_webp(image, base / "ic_launcher.webp", size)
        save_webp(image, base / "ic_launcher_round.webp", size)
    for folder, size in tv_mipmap_sizes.items():
        tv_base = ROOT / f"android/app/src/main/res/mipmap-television-{folder}"
        save_webp(image, tv_base / "ic_launcher.webp", size)

    banner = Image.new("RGB", (320, 180), BG)
    draw = ImageDraw.Draw(banner)
    draw.rounded_rectangle([24, 56, 296, 68], radius=6, fill=FG)
    draw.rounded_rectangle([146, 56, 174, 132], radius=12, fill=FG)
    draw.ellipse([254, 126, 286, 158], fill=ACCENT)
    banner_path = ROOT / "android/app/src/main/res/mipmap-xhdpi/ic_banner.png"
    banner_path.parent.mkdir(parents=True, exist_ok=True)
    banner.save(banner_path, "PNG")
    print("PNG", banner_path.relative_to(ROOT).as_posix())


if __name__ == "__main__":
    main()
