#!/bin/sh
# Contact sheet: tools/sheet.sh out.png a.png b.png ...
out=$1; shift
magick montage "$@" -geometry 960x540+4+4 -tile 2x "$out"
