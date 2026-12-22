#!/usr/bin/env bash
# How the photo files in this folder were made. Not run by the tests or by CI: the files are committed.
# Needs ffmpeg, cwebp, img2webp, sips, and exiftool. Run it in this folder.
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
#
# The videos of the photo list are 1.5 seconds of 64 x 48 pixels, and carry no tags:
#   phone.mov        H.264, stored lying down and shown upright as 48 x 64. Says when it was taken twice, in UTC
#                    and with the zone of the place (2026-08-14 23:30:00 +09:00), where, and with which camera.
#   utc.mp4          H.264. Says when it was made only in UTC: 2026-08-14 17:05:00.
#   nodate.mp4       H.264. Says nothing about when it was made.
#   vp9.mp4, hev1.mp4, h264-10bit.mp4   an MP4 that the system opens and cannot decode.
#   clip.mkv, clip.webm                 files that the system cannot open.
# `animated.webp` has two frames of 64 x 48 pixels.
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

video=(-loglevel error -y -f lavfi -i "testsrc2=s=64x48:r=10" -t 1.5)
ffmpeg "${video[@]}" -c:v libx264 -pix_fmt yuv420p "$work/lying.mov"
ffmpeg -loglevel error -y -display_rotation 270 -i "$work/lying.mov" -c copy phone.mov
exiftool -q -overwrite_original -api QuickTimeUTC=1 '-Keys:Make=Apple' '-Keys:Model=iPhone 15 Pro' \
  '-Keys:CreationDate=2026:08:14 23:30:00+09:00' '-Keys:GPSCoordinates=35.6586, 139.7454, 12' \
  '-QuickTime:CreateDate=2026:08:14 14:30:00Z' phone.mov
ffmpeg "${video[@]}" -metadata creation_time=2026-08-14T17:05:00Z -c:v libx264 -pix_fmt yuv420p \
  -movflags +faststart utc.mp4
ffmpeg "${video[@]}" -c:v libx264 -pix_fmt yuv420p -movflags +faststart nodate.mp4
ffmpeg "${video[@]}" -c:v libvpx-vp9 -pix_fmt yuv420p vp9.mp4
ffmpeg "${video[@]}" -c:v libx265 -x265-params log-level=error -pix_fmt yuv420p -tag:v hev1 hev1.mp4
ffmpeg "${video[@]}" -c:v libx264 -pix_fmt yuv420p10le h264-10bit.mp4
ffmpeg "${video[@]}" -c:v libx264 -pix_fmt yuv420p clip.mkv
ffmpeg "${video[@]}" -c:v libvpx-vp9 -pix_fmt yuv420p clip.webm

ffmpeg -loglevel error -y -f lavfi -i color=c=0x993333:s=64x48 -frames:v 1 "$work/one.png"
ffmpeg -loglevel error -y -f lavfi -i color=c=0x333399:s=64x48 -frames:v 1 "$work/two.png"
img2webp -loop 0 -d 100 "$work/one.png" "$work/two.png" -o animated.webp >/dev/null
