#!/usr/bin/env bash
# How the photo files in this folder were made. Not run by the tests or by CI: the files are committed.
# Needs ffmpeg, cwebp, sips, and exiftool. Run it in this folder.
#
# Every `tagged.*` file carries the same XMP, written by exiftool the way other tools write it:
#   lr:hierarchicalSubject  角色|原神|雷電將軍
#   dc:subject              原神, 雷電將軍, 海邊
#   dc:title                稻妻的雷
#   dc:description          官方插畫
#   xmp:Rating              4
#   dc:source               https://example.com/art/1
# `iptc-keywords.jpg` carries the XMP title 稻妻的雷 and the XMP subject 海邊, and the IPTC keyword 沙灘, which the
# XMP does not have, without an IPTC title.
# `plain.jpg` carries no tags, title, description, rating, or source.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ffmpeg -loglevel error -y -f lavfi -i color=c=0x336699:s=16x16 -frames:v 1 "$work/base.png"
ffmpeg -loglevel error -y -i "$work/base.png" -q:v 5 plain.jpg
exiftool -q -overwrite_original -all= plain.jpg

cp plain.jpg tagged.jpg
cp "$work/base.png" tagged.png
exiftool -q -overwrite_original -all= tagged.png
sips -s format heic "$work/base.png" --out tagged.heic >/dev/null
cwebp -quiet -lossless "$work/base.png" -o tagged.webp
ffmpeg -loglevel error -y -i "$work/base.png" tagged.gif
ffmpeg -loglevel error -y -f lavfi -i color=c=0x336699:s=16x16:r=5 -t 0.4 -c:v libx264 -pix_fmt yuv420p -movflags +faststart tagged.mp4
ffmpeg -loglevel error -y -f lavfi -i color=c=0x336699:s=16x16:r=5 -t 0.4 -c:v libx264 -pix_fmt yuv420p tagged.mov

for file in tagged.jpg tagged.png tagged.heic tagged.webp tagged.gif tagged.mp4 tagged.mov; do
  exiftool -q -overwrite_original -charset utf8 -sep ', ' \
    '-XMP-lr:HierarchicalSubject=角色|原神|雷電將軍' \
    '-XMP-dc:Subject=原神, 雷電將軍, 海邊' \
    '-XMP-dc:Title=稻妻的雷' \
    '-XMP-dc:Description=官方插畫' \
    '-XMP-xmp:Rating=4' \
    '-XMP-dc:Source=https://example.com/art/1' \
    "$file"
done

cp plain.jpg iptc-keywords.jpg
exiftool -q -overwrite_original -charset utf8 -charset iptc=utf8 \
  '-XMP-dc:Title=稻妻的雷' '-XMP-dc:Subject=海邊' '-IPTC:Keywords=沙灘' iptc-keywords.jpg
