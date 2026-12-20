#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
GBC TOOLKIT -- tools/font-fetch.py

Утилита для растровых шрифтов: скачать шрифт из интернета, привести его к
формату, который понимает gbc-font.maude (BDF), и сверить результат
преобразования в тайлы Game Boy с тем, что считает Maude.

В самом Maude нет ни сети, ни чтения файлов, поэтому внешняя часть
(загрузка, распаковка, конвертация, эталонный рендер) живёт здесь.

Команды
-------
  list
      Показать реестр известных шрифтов (имя, формат, лицензия, ссылка).

  fetch NAME [-o DIR]
      Скачать шрифт из реестра в DIR (по умолчанию data/fonts).

  convert IN OUT.bdf [--first N] [--last N] [--no-trim]
      Автоопределить формат IN и записать BDF с кодами N..M
      (по умолчанию 32..126, печатный ASCII). Понимает:
        * BDF (текст)            -- как есть, только отбор кодов;
        * PSF1 (.psf)            -- 0x36 0x04;
        * PSF2 (.psf2/psfu)      -- 0x72 0xb5 0x4a 0x86;
        * сырой 1bpp (.F08/.F14/.F16/FON/FNT/raw) -- 256 глифов по
          8 пикселей в строке, высота = размер файла / 256;
        * PNG/другой растр       -- сетка тайлов 8x8 (чёрный = чернила).

  maude IN OUT.maude [--op NAME]
      Записать BDF-текст как строковый литерал Maude: op NAME : -> String .

  tiles IN [--ink N] [--mode N] [--first N] [--last N] [-o OUT.bin]
      Эталонный рендер: адаптация глифов (те же режимы, что glAdapt в
      gbc-font.maude) и упаковка в 2bpp-тайлы Game Boy. Печатает hex.

  art IN CODE
      ASCII-арт глифа кода CODE (после адаптации режимом 1) -- для
      визуальной сверки с glyphArt.

Форматы 2bpp-тайла и режимы адаптации описаны в maude/gbc-font.maude;
этот файл реализует их независимо, чтобы сверять реализацию.
"""

import argparse
import os
import struct
import sys
import urllib.request

# ---------------------------------------------------------------------------
# Реестр шрифтов: имя -> (URL, формат, лицензия, описание)
# ---------------------------------------------------------------------------
REGISTRY = {
    "spleen-8x16": (
        "https://raw.githubusercontent.com/fcambus/spleen/master/spleen-8x16.bdf",
        "bdf", "BSD-2-Clause", "Spleen 8x16 (Frederic Cambus), 1bpp, полный ISO10646"),
    "spleen-5x8": (
        "https://raw.githubusercontent.com/fcambus/spleen/master/spleen-5x8.bdf",
        "bdf", "BSD-2-Clause", "Spleen 5x8, узкий 1bpp"),
    "spleen-12x24": (
        "https://raw.githubusercontent.com/fcambus/spleen/master/spleen-12x24.bdf",
        "bdf", "BSD-2-Clause", "Spleen 12x24"),
    "vga8x16": (
        "https://raw.githubusercontent.com/viler-int10h/vga-text-mode-fonts/master/FONTS/PC-IBM/VGA8.F16",
        "raw", "CC0/PD-подобная", "IBM VGA 8x16 из коллекции vga-text-mode-fonts"),
    "cga8x8": (
        "https://raw.githubusercontent.com/viler-int10h/vga-text-mode-fonts/master/FONTS/PC-IBM/CGA.F08",
        "raw", "CC0/PD-подобная", "IBM CGA 8x8"),
    "bios8x8": (
        "https://raw.githubusercontent.com/viler-int10h/vga-text-mode-fonts/master/FONTS/PC-IBM/BIOS.F08",
        "raw", "CC0/PD-подобная", "IBM PS/2 BIOS 8x8"),
    "toshiba8x16": (
        "https://raw.githubusercontent.com/viler-int10h/vga-text-mode-fonts/master/FONTS/PC-OTHER/TOSH-SAT.F16",
        "raw", "CC0/PD-подобная", "Toshiba Satellite 8x16"),
    "compaq8x16": (
        "https://raw.githubusercontent.com/viler-int10h/vga-text-mode-fonts/master/FONTS/PC-OTHER/COMPAQP3.F16",
        "raw", "CC0/PD-подобная", "Compaq Portable III 8x16"),
    "vdu8x16-psf": (
        "https://raw.githubusercontent.com/vt887/vdu-8x16-psf/master/vdu.8x16.psf",
        "psf1", "свободная", "VDU 8x16, PSF1, с кириллицей"),
    "pokered-font": (
        "https://raw.githubusercontent.com/pret/pokered/master/gfx/font/font.png",
        "png", "PD/свободная (pret)", "Нативный шрифт Pokemon Red/Blue (1bpp 8x8 тайлы)"),
    "gbdk-font": (
        "https://raw.githubusercontent.com/gbdk-2020/gbdk-2020/develop/gbdk-lib/examples/cross-platform/text_basic/res/Font.png",
        "png", "GPL-2.0 (SDCC/GBDK)", "Шрифт из примеров GBDK-2020"),
}


def cmd_list(_args):
    for name, (url, fmt, lic, desc) in sorted(REGISTRY.items()):
        print(f"{name:16s} {fmt:5s} {lic:22s} {desc}")
        print(f"{'':16s} {url}")
    return 0


def cmd_fetch(args):
    url, fmt, lic, desc = REGISTRY[args.name]
    out_dir = args.out or "data/fonts"
    os.makedirs(out_dir, exist_ok=True)
    name = os.path.basename(url)
    path = os.path.join(out_dir, name)
    print(f"скачиваю {desc}\n  {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "gbc-toolkit/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read()
    with open(path, "wb") as f:
        f.write(data)
    print(f"  -> {path} ({len(data)} байт, лицензия: {lic})")
    return 0


# ---------------------------------------------------------------------------
# Чтение входных форматов: список глифов [(код, ширина, высота, строки)]
# ---------------------------------------------------------------------------
class Glyph:
    __slots__ = ("code", "w", "h", "rows")

    def __init__(self, code, w, h, rows):
        self.code, self.w, self.h, self.rows = code, w, h, rows

    def pix(self, x, y):
        if x < 0 or x >= self.w or y < 0 or y >= self.h:
            return 0
        return (self.rows[y] >> (7 - x)) & 1

    def art(self, ink="#", bg="."):
        return "\n".join(
            "".join(ink if self.pix(x, y) else bg for x in range(self.w))
            for y in range(self.h))


def read_bdf(path):
    """Разбор BDF. Возвращает список Glyph (ширина <= 8: берём левый байт)."""
    glyphs = []
    code, w, h = 0, 0, 0
    rows = []
    in_bitmap = False
    with open(path, "r", encoding="latin-1") as f:
        for raw_line in f:
            line = raw_line.rstrip("\r\n")
            if line.startswith("ENCODING"):
                parts = line.split()
                code = int(parts[1])
            elif line.startswith("BBX"):
                parts = line.split()
                w, h = int(parts[1]), int(parts[2])
            elif line.startswith("BITMAP"):
                in_bitmap = True
                rows = []
            elif line.startswith("ENDCHAR"):
                in_bitmap = False
                if 0 <= code <= 255:
                    glyphs.append(Glyph(code, min(w, 8), h, rows[:h]))
            elif in_bitmap:
                s = line.strip()
                if s and all(c in "0123456789abcdefABCDEF" for c in s):
                    rows.append(int(s[:2], 16))
    return glyphs


def read_psf1(data):
    """PSF1: 0x36 0x04 mode charsize, затем глифы (по 8 пикселей в строке)."""
    if data[:2] != b"6\x04":
        raise ValueError("не PSF1")
    mode, charsize = data[2], data[3]
    n = 512 if (mode & 1) else 256
    glyphs = []
    off = 4
    for code in range(n):
        rows = list(data[off:off + charsize])
        off += charsize
        if len(rows) < charsize:
            break
        glyphs.append(Glyph(code, 8, charsize, rows))
    return glyphs


def read_psf2(data):
    """PSF2: заголовок 32 байта, глифы с headersize."""
    magic, version, headersize, flags, length, charsize, height, width = struct.unpack(
        "<8I", data[:32])
    if magic != 0x864AB572:
        raise ValueError("не PSF2")
    bpl = (width + 7) // 8
    glyphs = []
    for i in range(length):
        base = headersize + i * charsize
        rows = []
        for y in range(height):
            row = data[base + y * bpl: base + (y + 1) * bpl]
            if len(row) < bpl:
                row = bytes(row) + b"\0" * (bpl - len(row))
            rows.append(row[0])
        glyphs.append(Glyph(i, min(width, 8), height, rows))
    return glyphs


def read_raw(data):
    """Сырой 1bpp-шрифт: 256 глифов, высота = len/256 (для FON/FNT/Fxx/raw)."""
    if len(data) % 256 != 0 or len(data) == 0:
        raise ValueError("сырой шрифт: размер не кратен 256")
    h = len(data) // 256
    return [Glyph(c, 8, h, list(data[c * h:(c + 1) * h])) for c in range(256)]


def read_png_tiles(path):
    """PNG с сеткой тайлов 8x8: тёмный пиксель = чернила, порядок слева-вправо,
    сверху-вниз, код = номер тайла."""
    from PIL import Image  # необязательная зависимость
    im = Image.open(path).convert("L")
    w, h = im.size
    px = im.load()
    glyphs = []
    code = 0
    for ty in range(h // 8):
        for tx in range(w // 8):
            rows = []
            for y in range(8):
                b = 0
                for x in range(8):
                    if px[tx * 8 + x, ty * 8 + y] < 128:
                        b |= 1 << (7 - x)
                rows.append(b)
            glyphs.append(Glyph(code, 8, 8, rows))
            code += 1
    return glyphs


def load_font(path):
    """Автоопределение формата по содержимому (а не по расширению)."""
    with open(path, "rb") as f:
        data = f.read()
    head = data[:64]
    if head.startswith(b"STARTFONT"):
        return read_bdf(path)
    if data[:2] == b"6\x04":
        return read_psf1(data)
    if data[:4] == b"\x72\xb5\x4a\x86":
        return read_psf2(data)
    if head[:8] == b"\x89PNG\r\n\x1a\n":
        return read_png_tiles(path)
    return read_raw(data)


def write_bdf(glyphs, path, first=32, last=126):
    sel = [g for g in glyphs if first <= g.code <= last]
    wmax = max([g.w for g in sel] or [8])
    hmax = max([g.h for g in sel] or [8])
    with open(path, "w", encoding="ascii") as f:
        f.write("STARTFONT 2.1\n")
        f.write("COMMENT converted by gbc-toolkit tools/font-fetch.py\n")
        f.write("FONT -gbc-toolkit-fixed-medium-r-normal--%d-0-72-72-C-80-ISO10646-1\n" % hmax)
        f.write("SIZE %d 72 72\n" % hmax)
        f.write("FONTBOUNDINGBOX %d %d 0 0\n" % (wmax, hmax))
        f.write("CHARS %d\n" % len(sel))
        for g in sorted(sel, key=lambda x: x.code):
            f.write("STARTCHAR C%03d\n" % g.code)
            f.write("ENCODING %d\n" % g.code)
            f.write("SWIDTH 500 0\n")
            f.write("DWIDTH %d 0\n" % g.w)
            f.write("BBX %d %d 0 0\n" % (g.w, g.h))
            f.write("BITMAP\n")
            for y in range(g.h):
                f.write("%02X\n" % (g.rows[y] & 0xFF))
            f.write("ENDCHAR\n")
        f.write("ENDFONT\n")


# ---------------------------------------------------------------------------
# Сверочный эталон: адаптация глифов и 2bpp-тайлы (как в gbc-font.maude)
# ---------------------------------------------------------------------------
def trim(g):
    """Убрать пустые строки сверху и снизу."""
    rows = [r & 0xFF for r in g.rows[:g.h]]
    while rows and rows[0] == 0:
        rows.pop(0)
    while rows and rows[-1] == 0:
        rows.pop()
    return rows


def fit_top(g):
    """Оставить верхние 8 строк (или меньше)."""
    return [r & 0xFF for r in g.rows[:min(8, g.h)]]


def place(rows, top, w):
    """Вставить строки в поле 8x8 со сдвигом top вниз (лишнее обрезается)."""
    out = [0] * top + [r & 0xFF for r in rows]
    out = out[:8] + [0] * max(0, 8 - len(out))
    return out


def bold(rows):
    """Утолщение на 1 пиксель вправо: row | (row >> 1)."""
    return [(r | (r >> 1)) & 0xFF for r in rows]


def adapt(g, mode):
    """Режимы те же, что glAdapt в gbc-font.maude. Возвращает 8 байт строк."""
    if mode == 0:
        return place(fit_top(g), 0, g.w)
    if mode == 1:
        t = trim(g)
        return place(t, (8 - len(t)) // 2, g.w)
    if mode == 2:
        t = trim(g)
        return bold(place(t, (8 - len(t)) // 2, g.w))
    if mode == 3:
        return bold(place(fit_top(g), 0, g.w))
    if mode == 4:
        return place(trim(g), 0, g.w)
    raise ValueError("неизвестный режим адаптации: %d" % mode)


def tile2(rows, ink):
    """2bpp-тайл GB: 16 байт, на строку lo (бит0 цвета) и hi (бит1 цвета)."""
    out = bytearray()
    for r in rows:
        lo = r if (ink & 1) else 0
        hi = r if (ink & 2) else 0
        out.append(lo & 0xFF)
        out.append(hi & 0xFF)
    return bytes(out)


def cmd_convert(args):
    glyphs = load_font(args.inp)
    write_bdf(glyphs, args.out, args.first, args.last)
    print("формат: %s; глифов всего %d; в BDF записано кодов %d..%d -> %s" % (
        detect(args.inp), len(glyphs), args.first, args.last, args.out))
    return 0


def detect(path):
    with open(path, "rb") as f:
        d = f.read(64)
    if d.startswith(b"STARTFONT"):
        return "BDF"
    if d[:2] == b"6\x04":
        return "PSF1"
    if d[:4] == b"\x72\xb5\x4a\x86":
        return "PSF2"
    if d[:8] == b"\x89PNG\r\n\x1a\n":
        return "PNG-тайлы 8x8"
    return "сырой 1bpp"


def cmd_maude(args):
    with open(args.inp, "r", encoding="latin-1") as f:
        text = f.read()
    esc = text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    with open(args.out, "w", encoding="ascii") as f:
        f.write("*** Сгенерировано tools/font-fetch.py из %s\n" % os.path.basename(args.inp))
        f.write("load ../maude/gbc-font.maude .\n\n")
        f.write("fmod FONT-DATA is\n  protecting GBC-FONT .\n\n")
        f.write("  op %s : -> String .\n" % args.op)
        f.write('  eq %s = "%s" .\n' % (args.op, esc))
        f.write("endfm\n")
    print("записано %s: %d символов BDF -> строковый литерал Maude" % (args.out, len(text)))
    return 0


def cmd_tiles(args):
    glyphs = {g.code: g for g in load_font(args.inp)}
    out = bytearray()
    lines = []
    for code in range(args.first, args.last + 1):
        g = glyphs.get(code)
        if g is None:
            rows = [0] * 8
        else:
            rows = adapt(g, args.mode)
        t = tile2(rows, args.ink)
        out += t
        lines.append(" ".join("%02x" % b for b in t))
    if args.out:
        with open(args.out, "wb") as f:
            f.write(out)
    print(" ".join("%02x" % b for b in out))
    return 0


def cmd_art(args):
    glyphs = {g.code: g for g in load_font(args.inp)}
    g = glyphs[args.code]
    rows = adapt(g, args.mode)
    for y in range(8):
        print("".join("#" if (rows[y] >> (7 - x)) & 1 else "." for x in range(8)))
    return 0


def main(argv=None):
    p = argparse.ArgumentParser(description="GBC toolkit: растровые шрифты (загрузка, конвертация, сверка)")
    sub = p.add_subparsers(dest="cmd", required=True)

    sub.add_parser("list", help="реестр шрифтов").set_defaults(fn=cmd_list)

    pf = sub.add_parser("fetch", help="скачать шрифт из реестра")
    pf.add_argument("name")
    pf.add_argument("-o", "--out")
    pf.set_defaults(fn=cmd_fetch)

    pc = sub.add_parser("convert", help="конвертировать шрифт в BDF")
    pc.add_argument("inp")
    pc.add_argument("out")
    pc.add_argument("--first", type=int, default=32)
    pc.add_argument("--last", type=int, default=126)
    pc.set_defaults(fn=cmd_convert)

    pm = sub.add_parser("maude", help="BDF -> строковый литерал Maude")
    pm.add_argument("inp")
    pm.add_argument("out")
    pm.add_argument("--op", default="BDF")
    pm.set_defaults(fn=cmd_maude)

    pt = sub.add_parser("tiles", help="эталонные 2bpp-тайлы в hex")
    pt.add_argument("inp")
    pt.add_argument("--ink", type=int, default=1)
    pt.add_argument("--mode", type=int, default=1)
    pt.add_argument("--first", type=int, default=32)
    pt.add_argument("--last", type=int, default=126)
    pt.add_argument("-o", "--out")
    pt.set_defaults(fn=cmd_tiles)

    pa = sub.add_parser("art", help="ASCII-арт глифа (после адаптации)")
    pa.add_argument("inp")
    pa.add_argument("code", type=int)
    pa.add_argument("--mode", type=int, default=1)
    pa.set_defaults(fn=cmd_art)

    args = p.parse_args(argv)
    return args.fn(args)


if __name__ == "__main__":
    sys.exit(main())
