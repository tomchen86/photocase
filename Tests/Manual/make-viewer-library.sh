#!/usr/bin/env bash
# Makes a folder of photos and videos for the manual checks of the viewer and of editing:
#   bash Tests/Manual/make-viewer-library.sh <folder that does not exist>
# Needs ffmpeg with libvpx. The videos have a counter in them, so that a frame of a recording tells where they are.
set -euo pipefail
[ $# -eq 1 ] && [ ! -e "$1" ] || { echo "usage: make-viewer-library.sh <folder that does not exist>" >&2; exit 2; }
mkdir -p "$1/形狀" "$1/影片"
cd "$1"
picture() { ffmpeg -loglevel error -nostdin -f lavfi -i "$1" -frames:v 1 "$2"; }

# Three shapes, a small one, and forty in a row to go through.
picture "testsrc2=s=3000x4000" 形狀/a-upright.jpg
picture "testsrc2=s=4000x3000" 形狀/b-wide.jpg
picture "testsrc2=s=3000x3000" 形狀/c-square.jpg
picture "testsrc2=s=240x160" 形狀/d-small.png
picture "testsrc2=s=20000x2000" 形狀/e-panorama.jpg
for number in $(seq 10 49); do
  picture "color=c=0x$(printf '%02x' $((number * 5)))60$(printf '%02x' $((250 - number * 5))):s=1200x900" "$number.png"
done
# 108 megapixels, as the camera of a phone gives them.
picture "testsrc2=s=12000x9000" 形狀/g-large.jpg
# Lines of one pixel.
picture "nullsrc=s=6000x4000,format=gray,geq=lum='255*mod(X,2)'" 形狀/f-lines.png

video=(-loglevel error -nostdin -f lavfi -i "testsrc2=s=1280x720:r=30" -f lavfi -i "sine=frequency=440" -t 20)
ffmpeg "${video[@]}" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac 影片/a.mov
ffmpeg "${video[@]}" -c:v libvpx -deadline realtime -cpu-used 8 -threads 8 -b:v 1M -c:a libopus 影片/b.webm
ffmpeg "${video[@]}" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac 影片/c.mkv
ffmpeg -loglevel error -nostdin -f lavfi -i "testsrc2=s=320x240:r=10" -t 2 影片/d.gif
# A name that asks for an address on this machine where a page takes it for HTML. A name cannot have a slash.
cp 影片/b.webm '影片/e"><img src="http:&#47;&#47;127.0.0.1:8123&#47;asked">.webm'
# The name of a WebM on a page of HTML that asks for the same address.
echo '<!doctype html><img src="http://127.0.0.1:8123/asked"><script src="http://127.0.0.1:8123/run"></script>' > 影片/f.webm
echo "$(find . -type f | wc -l | tr -d ' ') files: $PWD"
