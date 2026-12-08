"""Genere les icones de l'application a partir des logos de docs/logos.

- client  : logo-01-mains-goutte.jpg (pastille sable, marque recadree)
- hopital : logo-03-pouls-goutte.jpg (carre sable, coins blancs retires)

Sorties :
  app/android/app/src/<flavor>/res/mipmap-*/ic_launcher.png
  app/windows/runner/resources/app_icon.ico
  docs/logos/icone-client-1024.png, icone-hopital-1024.png
"""

from pathlib import Path

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[1]
LOGOS = ROOT / "docs" / "logos"

ANDROID_DENSITIES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}


def background_color(img: Image.Image) -> tuple[int, int, int]:
    """Couleur du coin haut-gauche, echantillonnee sur 8x8."""
    patch = img.crop((0, 0, 8, 8)).resize((1, 1), Image.LANCZOS)
    return patch.getpixel((0, 0))[:3]


def content_bbox(img: Image.Image, tolerance: int = 18) -> tuple[int, int, int, int]:
    bg = Image.new("RGB", img.size, background_color(img))
    diff = ImageChops.difference(img, bg).convert("L")
    mask = diff.point(lambda v: 255 if v > tolerance else 0)
    box = mask.getbbox()
    if box is None:
        return (0, 0, img.width, img.height)
    return box


def square_master(img: Image.Image, fill, margin_ratio: float) -> Image.Image:
    """Recadre sur la marque, puis la centre sur un carre de la couleur `fill`."""
    left, top, right, bottom = content_bbox(img)
    mark = img.crop((left, top, right, bottom))

    side = int(max(mark.width, mark.height) * (1 + 2 * margin_ratio))
    canvas = Image.new("RGB", (side, side), fill)
    canvas.paste(mark, ((side - mark.width) // 2, (side - mark.height) // 2))
    return canvas


def build_client() -> Image.Image:
    img = Image.open(LOGOS / "logo-01-mains-goutte.jpg").convert("RGB")
    fill = background_color(img)
    # 16 % de marge : la marque occupe ~68 % de la tuile, comme un lanceur Android.
    return square_master(img, fill, margin_ratio=0.16)


def build_hospital() -> Image.Image:
    img = Image.open(LOGOS / "logo-03-pouls-goutte.jpg").convert("RGB")
    # Le carre sable est dessine avec des coins arrondis sur fond blanc : on
    # recadre de 5 % de chaque cote pour ne garder que du sable.
    inset_x = int(img.width * 0.05)
    inset_y = int(img.height * 0.05)
    cropped = img.crop((inset_x, inset_y, img.width - inset_x, img.height - inset_y))
    side = min(cropped.size)
    left = (cropped.width - side) // 2
    top = (cropped.height - side) // 2
    square = cropped.crop((left, top, left + side, top + side))
    # La goutte est deja bien cadree : 6 % de marge suffisent.
    return square_master(square, background_color(square), margin_ratio=0.06)


def write_android(master: Image.Image, flavor: str) -> None:
    base = ROOT / "app" / "android" / "app" / "src" / flavor / "res"
    for density, size in ANDROID_DENSITIES.items():
        target = base / f"mipmap-{density}"
        target.mkdir(parents=True, exist_ok=True)
        master.resize((size, size), Image.LANCZOS).save(
            target / "ic_launcher.png", "PNG", optimize=True
        )


def main() -> None:
    client = build_client()
    hospital = build_hospital()

    client.resize((1024, 1024), Image.LANCZOS).save(
        LOGOS / "icone-client-1024.png", "PNG", optimize=True
    )
    hospital.resize((1024, 1024), Image.LANCZOS).save(
        LOGOS / "icone-hopital-1024.png", "PNG", optimize=True
    )

    write_android(client, "client")
    write_android(hospital, "hospital")

    # L'executable Windows livre est celui de l'hopital.
    ico = ROOT / "app" / "windows" / "runner" / "resources" / "app_icon.ico"
    hospital.resize((256, 256), Image.LANCZOS).save(
        ico,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )

    for path in [
        LOGOS / "icone-client-1024.png",
        LOGOS / "icone-hopital-1024.png",
        ico,
        ROOT / "app/android/app/src/client/res/mipmap-xxxhdpi/ic_launcher.png",
        ROOT / "app/android/app/src/hospital/res/mipmap-xxxhdpi/ic_launcher.png",
    ]:
        print(f"{path.relative_to(ROOT)}  {path.stat().st_size} o")


if __name__ == "__main__":
    main()
