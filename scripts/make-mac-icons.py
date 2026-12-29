#!/usr/bin/env python3
"""Writes native/icons_mac.h: the Material Icons the app uses, moved to the Segoe MDL2 code points
in src/icons.blood, so both systems draw the same text.

    pip install fonttools
    scripts/make-mac-icons.py MaterialIcons-Regular.ttf MaterialIcons-Regular.codepoints

Both inputs are in the `font` folder of github.com/google/material-design-icons (Apache 2.0).
"""
import io, pathlib, re, sys

from fontTools import subset
from fontTools.ttLib import TTFont

MATERIAL = {
    "PHOTOS": "photo_library", "STAR": "star_border", "STAR_FILL": "star", "FOLDER": "folder",
    "LOCK": "lock", "UNLOCK": "lock_open", "HIDE": "visibility_off", "SHOW": "visibility",
    "TRASH": "delete", "ADD": "add", "RENAME": "drive_file_rename_outline", "MOVE": "drive_file_move",
    "EXPORT": "ios_share", "SETTINGS": "settings", "CHECK": "check", "CLOSE": "close",
    "LEFT": "chevron_left", "RIGHT": "chevron_right", "PLAY": "play_arrow", "PAUSE": "pause",
    "RESTORE": "restore", "IMPORT": "file_download", "INBOX": "inbox", "KEY": "vpn_key",
    "ROTATE": "rotate_right", "ZOOM_IN": "zoom_in", "ZOOM_OUT": "zoom_out", "COVER": "image",
    "ADD_FOLDER": "create_new_folder",
}
FAMILY = "Photo Vault Icons"

root = pathlib.Path(__file__).resolve().parent.parent
source, names = sys.argv[1], sys.argv[2]
used = dict((name, int(code, 16)) for code, name in re.findall(
    r'/// U\+([0-9A-F]{4})\npub const ICON_(\w+)', (root / "src/icons.blood").read_text()))
if used.keys() != MATERIAL.keys():
    sys.exit(f"src/icons.blood and this script differ: {sorted(used.keys() ^ MATERIAL.keys())}")
codes = dict(line.split() for line in pathlib.Path(names).read_text().splitlines())
wanted = {name: int(codes[MATERIAL[name]], 16) for name in used}

font = TTFont(source)
options = subset.Options()
options.layout_features = []
options.drop_tables += ["GSUB", "GPOS"]
keep = subset.Subsetter(options)
keep.populate(unicodes=wanted.values())
keep.subset(font)

glyphs = font.getBestCmap()
moved = {used[name]: glyphs[wanted[name]] for name in used}
for table in font["cmap"].tables:
    table.cmap = dict(moved)
for record in font["name"].names:
    if record.nameID in (1, 4, 16):
        record.string = FAMILY
    elif record.nameID == 6:
        record.string = FAMILY.replace(" ", "")

out = io.BytesIO()
font.recalcTimestamp = False
font.save(out)
data = out.getvalue()
lines = [", ".join(f"0x{b:02x}" for b in data[i:i + 16]) + "," for i in range(0, len(data), 16)]
(root / "native/icons_mac.h").write_text(
    "// Made by scripts/make-mac-icons.py from Material Icons by Google, Apache 2.0\n"
    "// (native/licenses/MaterialIcons-LICENSE.txt). Cut down, renamed and moved to other code points.\n"
    "static const unsigned char icon_font[] = {\n" + "\n".join(lines) + "\n};\n")
print(f"{len(used)} icons, {len(data)} bytes")
