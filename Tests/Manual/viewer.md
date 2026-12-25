# Manual checks: the viewer

Steps for the requirements of `docs/specs/viewer/spec.md` that are marked `(manual)`. An agent can do all of them but what the last section says. What `Tests/Manual/browse.md` says under "Before" holds here too: the rights, the builds, the simulators, the throwaway project that plays the fingers, how a screen is recorded, and which recordings count. Make the library with

```
bash Tests/Manual/make-viewer-library.sh <folder>/viewer
```

and sort it by filename. Points are those of the screen, not pixels of the recording. To find a photo in a frame, look for its edge against the background, and for the point under the fingers follow a corner of the pattern.

## VIEWER-18.1 A photo grows out of its place and back into it

On the iPhone and on the iPad, at the third size, three times each:

1. Record. Tap `形狀/a-upright.jpg`, wait a second, press the back button, and wait a second. The same with `b-wide.jpg` and `c-square.jpg`.
2. Open `10.png`, swipe to the next photo until its cell is below the edge of the screen (the row of small pictures is quicker), and press the back button.
3. Turn on Reduce Motion in the simulator (Settings, Accessibility, Motion), and do 1 once more.

Look at the frames from the first one in which the photo differs from its cell. In 1 the edges of the photo move from those of the cell to those of the fitting size in 0.25 to 0.4 seconds, and back in 0.2 to 0.3, in no frame past the end, and in no frame is the screen empty or another photo on it. In 2 the grid has that photo's cell on the screen, and the photo ends in it. In 3 nothing changes its place or its size.

## VIEWER-19.1 What the fingers do

On the iPhone, and all but the row for the details on the iPad, with `形狀/b-wide.jpg` and with `影片/a.mov`:

| Do | See |
|---|---|
| Put two fingers on a corner of the pattern, move them slowly to 3 times their distance, rest, and lift them | from about 7 points on the size is in proportion to the distance, within 3 %; the corner stays within 8 points of the middle between the fingers; nothing moves after the lifting |
| Pinch to half the fitting size, and to more than the largest, and lift | back at the fitting size, or at the largest, after at most 0.3 seconds |
| Tap twice on a corner of the pattern, and again | the corner stays within 8 points of the finger; each takes 0.2 to 0.35 seconds; the second is at the fitting size |
| Zoom, and drag slowly by 100 points in each direction | the photo moves by as much, and only by a part of it past its edge |
| Zoom, and flick down, and up | the photo is still open, and so are the details still closed |
| Zoom, drag past the right edge without lifting for 300 points, and lift; then drag again | the first drag stays on the photo; the second goes on to the next one |
| Swipe slowly by 100 points and lift; by 250; flick by 100 in 0.2 seconds | the photo follows the finger; it glides back; it goes on; it goes on |
| Flick twice within 0.2 seconds | two photos on |
| Swipe from the left edge of the screen | the photo before, not the grid |
| Drag down by 20 points, and lift; by 200, and lift | it goes back into its cell; while the finger moves, the photo follows it and is smaller, 80 to 90 % at 200 points, with the grid behind it |
| Drag down by 200 points, up by 20, and lift | the photo is still open |
| On the iPhone, drag up by 100 points, and then down | the details are open, with the photo above them, and closed again |

The video goes on in every frame of all of these but where it closes.

## VIEWER-20.1 A zoomed photo has the detail of its file

Open `形狀/f-lines.png` on each device, zoom to the largest size, wait a second, and take a screenshot. A row of pixels in the middle of it alternates between black and white, with each line as wide as the scale says. At the fitting size it is grey.

## VIEWER-21.1 Videos play as the system plays them

With `影片/a.mov` and `影片/b.webm`, on each device:

1. Record. Open the video, zoom to twice the fitting size, wait three seconds, press the pause button of its controls, wait, move the position to the middle, and play. On the Mac move the pointer over the video first.
2. Open the details while it plays, and close them.
3. Open it once more from the grid, and leave it alone.
4. Swipe to the next video while it plays, and wait two seconds. Nothing of the first one is heard, and back at it, it begins at its start.

The counter in the picture goes on in every frame until the pause. The controls are all on the screen and as large as at the fitting size. On the iPhone and the iPad the sound is off until its button is pressed: read the state of that button in the elements of the screen.

For the hostile name, start `python3 -m http.server 8123 --bind 127.0.0.1`, and check that it writes a line when `http://127.0.0.1:8123/control` is fetched. Open the last file of `影片` on each device. The video plays, and the server has written nothing but the control. Look into the code as well: the web view has no scripts of the page, no storage that outlasts it, and may read the one file.

## VIEWER-22.1 An open photo for everybody

A screenshot of each:

| On | Do | See |
|---|---|---|
| all | open a photo, and the menu above it | the commands in the places of the requirement's table |
| Mac | open each menu; rest the pointer on each button that is only an icon | the names and keys of VIEWER-16.1; its text with its key |
| iPad | hold ⌘ on the keyboard | the same names and keys |
| iPhone, iPad | open the details, and `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large` | every line can be read to its end, if need be by scrolling |
| all | read the elements of the screen with a UI test | the photo has its title or its filename, and so has each picture of the row; each button has its text |
| Mac | ⌃⌘F, →, Esc | only the photo, on black; the next photo; the window as before, with the photo open |

## What a person does

On a Mac with a trackpad: pinch, double tap with two fingers, swipe to the next photo with two fingers, and drag a zoomed photo, with a photo and with a video. No script can play these. On a phone, once: whether the sound is off with the switch at its side on and off.
