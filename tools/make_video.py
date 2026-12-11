"""Génère une courte vidéo 16:9 qui présente le langage Go et le projet Hémora.

Sortie : docs/video/hemora-go-presentation.mp4 (1920x1080, 30 i/s, sans son).
Le rendu écrit les images brutes dans ffmpeg par un tube, sans fichier temporaire.
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

W, H, FPS = 1920, 1080, 30
ROOT = Path(__file__).resolve().parent.parent
FOND = Path(r"C:/Users/HP/AppData/Local/Temp/hemora-video/fond.jpg")
SORTIE = ROOT / "docs" / "video" / "hemora-go-presentation.mp4"

FONT_BOLD = r"C:/Windows/Fonts/segoeuib.ttf"
FONT_REG = r"C:/Windows/Fonts/segoeui.ttf"
ROUGE = (196, 30, 58)
BLANC = (255, 255, 255)
ROSE = (240, 226, 228)

# (début, fin) en images ; texte principal ; texte secondaire ; numéro
PLANS = [
    (0, 210, "Go", "Le langage derrière le serveur Hémora", "01"),
    (210, 570, "Qu'est-ce que Go ?", "Un langage créé par Google en 2009. Compilé, typé, simple.", "02"),
    (570, 930, "Un seul fichier à livrer", "Le compilateur produit hemora-server.exe : rien d'autre à installer.", "03"),
    (930, 1290, "La concurrence sans effort", "Une goroutine par téléphone : le serveur sert tout le monde en même temps.", "04"),
    (1290, 1650, "La bibliothèque standard suffit", "TCP, TLS, JSON et journaux sont inclus. Une seule dépendance : le pilote MySQL.", "05"),
    (1650, 2010, "Du code court, facile à relire", "gofmt impose le style, les erreurs sont explicites : la relecture va vite.", "06"),
    (2010, 2370, "À retenir pour la soutenance", "Alertes à 5, 10 et 20 km. Repli SMS. Deux applications, une seule base.", "07"),
    (2370, 2550, "Hémora", "Le sang, plus près de ceux qui en ont besoin.", "08"),
]
TOTAL = PLANS[-1][1]
FONDU = 18


def couvrir(img: Image.Image, w: int, h: int) -> Image.Image:
    """Redimensionne et recadre l'image pour remplir exactement w x h."""
    r = max(w / img.width, h / img.height)
    img = img.resize((round(img.width * r), round(img.height * r)), Image.LANCZOS)
    x = (img.width - w) // 2
    y = (img.height - h) // 2
    return img.crop((x, y, x + w, y + h))


def couper_texte(draw: ImageDraw.ImageDraw, texte: str, font, largeur_max: int) -> list[str]:
    """Découpe un texte en lignes qui tiennent dans largeur_max pixels."""
    mots, lignes, ligne = texte.split(), [], ""
    for mot in mots:
        essai = f"{ligne} {mot}".strip()
        if draw.textlength(essai, font=font) <= largeur_max or not ligne:
            ligne = essai
        else:
            lignes.append(ligne)
            ligne = mot
    if ligne:
        lignes.append(ligne)
    return lignes


def centrer(draw: ImageDraw.ImageDraw, lignes: list[str], font, y: int, fill, interligne: int) -> int:
    for ligne in lignes:
        w = draw.textlength(ligne, font=font)
        draw.text(((W - w) / 2, y), ligne, font=font, fill=fill)
        y += interligne
    return y


def calque_plan(main: str, sous: str, numero: str) -> Image.Image:
    """Dessine une fois le texte d'un plan, sur un calque transparent plein écran."""
    calque = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(calque)
    f_titre = ImageFont.truetype(FONT_BOLD, 104)
    f_sous = ImageFont.truetype(FONT_REG, 52)
    f_num = ImageFont.truetype(FONT_REG, 34)

    lignes = couper_texte(d, main, f_titre, 1560)
    interligne_titre = 128
    hauteur = len(lignes) * interligne_titre
    y = 470 - hauteur // 2
    bas = centrer(d, lignes, f_titre, y, BLANC, interligne_titre)

    # Filet rouge sous le titre.
    d.rounded_rectangle([(W - 130) / 2, bas + 12, (W + 130) / 2, bas + 19], radius=3, fill=ROUGE)

    lignes_sous = couper_texte(d, sous, f_sous, 1460)
    centrer(d, lignes_sous, f_sous, bas + 62, ROSE, 70)

    d.text((W - 190, 96), f"{numero} / 08", font=f_num, fill=(255, 255, 255, 150))
    d.text((150, 96), "HÉMORA  ·  GO", font=f_num, fill=(255, 255, 255, 150))
    return calque


def trouver_ffmpeg() -> str | None:
    """Cherche ffmpeg : variable HEMORA_FFMPEG, module imageio, puis chemins connus."""
    import os
    import shutil

    if os.environ.get("HEMORA_FFMPEG"):
        return os.environ["HEMORA_FFMPEG"]
    if shutil.which("ffmpeg"):
        return shutil.which("ffmpeg")
    try:
        import imageio_ffmpeg

        return imageio_ffmpeg.get_ffmpeg_exe()
    except ImportError:
        pass
    for chemin in (
        r"C:/Program Files/Wondershare/drfone/ffmpeg.exe",
        r"C:/ffmpeg/bin/ffmpeg.exe",
        r"C:/ProgramData/chocolatey/bin/ffmpeg.exe",
    ):
        if Path(chemin).exists():
            return chemin
    return None


def fond_assombri() -> Image.Image:
    """Fond agrandi pour le léger zoom, assombri une fois pour toutes."""
    marge = 1.08
    bw, bh = round(W * marge), round(H * marge)
    base = couvrir(Image.open(FOND).convert("RGB"), bw, bh)
    voile = Image.new("RGB", (bw, bh), (8, 12, 26))
    return Image.blend(base, voile, 0.62)


def apercu(index: int, sortie: Path) -> None:
    """Écrit une image fixe d'un plan, pour contrôler la mise en page."""
    base = fond_assombri()
    img = base.crop((0, 0, W, H)).convert("RGBA")
    _, _, main, sous, num = PLANS[index]
    img.alpha_composite(calque_plan(main, sous, num))
    sortie.parent.mkdir(parents=True, exist_ok=True)
    img.convert("RGB").save(sortie)
    print(f"aperçu écrit : {sortie}")


def main() -> int:
    if len(sys.argv) > 2 and sys.argv[1] == "--apercu":
        apercu(int(sys.argv[2]), Path(sys.argv[3]) if len(sys.argv) > 3 else ROOT / "apercu.png")
        return 0

    ffmpeg = trouver_ffmpeg()
    if not ffmpeg:
        print("ffmpeg introuvable : définir HEMORA_FFMPEG", file=sys.stderr)
        return 1
    if not FOND.exists():
        print(f"fond introuvable : {FOND}", file=sys.stderr)
        return 1

    base = fond_assombri()
    bw, bh = base.size

    calques = [calque_plan(m, s, n) for _, _, m, s, n in PLANS]

    SORTIE.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
        "-i", "-",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "22",
        "-pix_fmt", "yuv420p", "-movflags", "+faststart",
        str(SORTIE),
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    for f in range(TOTAL):
        t = f / (TOTAL - 1)
        z = 1.0 + 0.07 * t
        cw, ch = round(W * z), round(H * z)
        x = (bw - cw) // 2 + round(12 * t)
        y = (bh - ch) // 2 + round(6 * t)
        img = base.crop((x, y, x + cw, y + ch)).resize((W, H), Image.BILINEAR).convert("RGBA")

        for i, (debut, fin, *_rest) in enumerate(PLANS):
            if debut <= f < fin:
                a = min(1.0, (f - debut + 1) / FONDU, (fin - f) / FONDU)
                if a > 0:
                    calque = calques[i]
                    if a < 1.0:
                        calque = calque.copy()
                        calque.putalpha(calque.getchannel("A").point(lambda v, a=a: round(v * a)))
                    img.alpha_composite(calque)
                break

        d = ImageDraw.Draw(img)
        d.rectangle([0, H - 8, round(W * (f + 1) / TOTAL), H], fill=ROUGE + (235,))

        proc.stdin.write(img.convert("RGB").tobytes())
        if f % 300 == 0:
            print(f"image {f}/{TOTAL}", flush=True)

    proc.stdin.close()
    code = proc.wait()
    if code != 0:
        print(f"ffmpeg a échoué (code {code})", file=sys.stderr)
        return code
    print(f"vidéo écrite : {SORTIE} ({SORTIE.stat().st_size / 1048576:.1f} Mo)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
