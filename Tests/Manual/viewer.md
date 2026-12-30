# Manual checks: the viewer

Steps for the requirements of `docs/specs/viewer/spec.md` that are marked `(manual)`. An agent can do all of them but what the last section says. What `Tests/Manual/browse.md` says under "Before" holds here too: the rights, the builds, the simulators, the throwaway project that plays the fingers, how a screen is recorded, and which recordings count. Make the library with

```
bash Tests/Manual/make-viewer-library.sh <folder>/viewer
```

and sort it by filename. Points are those of the screen, not pixels of the recording. To find a photo in a frame, look for its edge against the background, and for the point under the fingers follow a corner of the pattern.

## VIEWER-1.1 A photo opens in every place

On the Mac, double-click a photo, open its details, close them, and go back, in each of these places:

1. `全部照片`.
2. A folder, or a tag, that was opened from its line above the photos of another one.
3. The photos of a tag that were opened from `所有標籤`.
4. `全部照片` again, right after going back from 3.

Each time the last photo of a full row of the grid ends at the right edge of the window, and none is cut off there. The open photo covers the grid, the small pictures are below it once ⌥S was pressed, and the details are beside it. The system does not show what lies over its stack of places while another one than the first is shown.

For VIEWER-31.1, scroll the grid first, so that photos are under the title and the buttons: while the photo is open, the bar above it has the colour of the window, and nothing is seen through it. Then, in the light appearance, go into full screen and out of it with the photo open: it is on black up to the upper edge, with no strip in another colour there, also on a screen with a camera in it.

## VIEWER-18.2 A photo grows out of its place and back into it

On the iPhone and on the iPad, at the third size, three times each:

1. Record. Tap `形狀/a-upright.jpg`, wait a second, press the back button, and wait a second. The same with `b-wide.jpg` and `c-square.jpg`.
2. Open `10.png`, swipe to the next photo until its cell is below the edge of the screen (the row of small pictures is quicker), and press the back button.
3. Turn on Reduce Motion in the simulator (Settings, Accessibility, Motion), and do 1 once more.
4. Open a photo, press its folder in the details, and go back: its cell is in the grid.

Look at the frames from the first one in which the photo differs from its cell. In 1 the edges of the photo move from those of the cell to those of the fitting size in 0.25 to 0.4 seconds, and back in 0.2 to 0.3, in no frame past the end, and in no frame is the screen empty or another photo on it. In 2 the grid has that photo's cell on the screen, and the photo ends in it. In 3 nothing changes its place or its size.

On a Mac, for a person, who can record the window (⇧⌘5): in `全部照片` and in the photos of a tag that were opened from another place, scrolled so that photos are under the bar, do 1 with a double click and Esc, then with Space and Space, then with a double click and another one while the photo still grows. Once, move the window while the photo is open, and once go into full screen and out of it. It is the same as above. The bar above the photo takes the colour of the window while the photo grows, and what is under it comes back while the photo shrinks. Then do 2 with → held down, and 3 with Reduce Motion of the Mac.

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
| Pull down by 100 points, put a second finger down, pinch, and lift the first finger first | the photo is at a size between the fitting one and the largest, with its buttons |
| On the iPhone, drag up by 100 points, and then down | the details are open, with the photo above them, and closed again |
| On the iPhone held sideways, drag up by 100 points, and then down | the details are open beside the photo, and closed again; the photo is still open |
| Drag the row of small pictures slowly by 200 points, and flick it | the large photo is always the one in the middle of the row, without a movement of its own |

The video goes on in every frame of all of these but where it closes.

**The detail of the file.** Open `形狀/f-lines.png` on each device, zoom to the largest size, wait a second, and take a screenshot. A row of pixels in the middle of it alternates between black and white, with each line as wide as the scale says. At the fitting size it is grey.

**A photo of 108 megapixels.** Open `形狀/g-large.jpg` on the iPhone, zoom to the largest size, drag through it for five seconds, go back two photos to the panorama, and to it again, three times, while the screen is recorded and `footprint <pid of the app>` runs once a second. The app is never ended, `footprint` stays below 600 MB (one picture of it is 432), and no two frames of the drag are the same.

## VIEWER-21.2 Every video has the same controls

With `影片/a.mov` and `影片/b.webm`, on each device:

1. Record. Open the video, zoom to twice the fitting size, wait three seconds, press the pause button of its controls, wait, move the position to the middle, and play. On the Mac move the pointer over the video first, and do it in a window and in full screen.
2. Open the details while it plays, and close them.
3. Open it once more from the grid, and leave it alone.
4. Swipe to the next video while it plays, and wait two seconds. Nothing of the first one is heard, and back at it, it begins at its start.
5. On the iPhone and the iPad, turn the sound on, and lock the simulator (Device, Lock) while the video plays, and go to the home screen while it plays: nothing is heard, no small player is there, and the lock screen has neither its name nor its picture. The controls have no button for picture in picture or for AirPlay. A simulator finds no device for AirPlay, so look into the code as well: the player (`allowsExternalPlayback`) and the web view (`allowsAirPlayForMediaPlayback`) are told not to use it.

The counter in the picture goes on in every frame until the pause. The controls are all on the screen and as large as at the fitting size, and those of the two videos, and of an MP4 (`ffmpeg -i a.mov -c copy a.mp4`), look the same: the two rows of the requirement, and none of the system's. On the iPhone and the iPad the sound is off until its button is pressed: read the state of that button in the elements of the screen.

For the hostile name, start `python3 -m http.server 8123 --bind 127.0.0.1`, and check that it writes a line when `http://127.0.0.1:8123/control` is fetched. Open the last two files of `影片` on each device. The first plays, for the second, which is a page of HTML, the app says that it cannot play it, and the server has written nothing but the control. Look into the code as well: no filename is put into a page, the web view runs no script of a page (`allowsContentJavaScript`), keeps nothing (`nonPersistent`), may read the one file and go nowhere else, and gives the file the type of a video whatever is in it.

**From the end to the start.** Move the line to two seconds before the end, let the pointer go away, and record: with `循環播放` on, the counter goes from its last picture to its first, none stands for longer than 0.1 seconds, and the controls do not come. Do it three times with each video. Then turn `循環播放` off: the video stands at its last picture, and a press on `播放` begins at the start.

**The buttons.** On each device:

| Do | See |
|---|---|
| Press `快轉` three times quickly, and `倒轉` twice, while the video plays, and while it is paused | the time goes 15 seconds on at once, and 10 back; the picture follows, and the video plays, or stands, as before; no press closes the photo |
| Right-click `快轉`, or press it long; choose 30 | 5, 10, 15, and 30 with a tick at 5; then both buttons have 30 in their symbol |
| Press `循環播放` | whether it is on can be seen, also in black and white |
| Read the elements of the screen | each button has a name, those for the seconds with their number, and `循環播放` tells whether it is on |

## VIEWER-41.2 When the controls of a video are there

The tests check the times. On the Mac, with `影片/a.mov` and `影片/b.webm`, in a window and in full screen:

1. Open the video and do not touch the pointer: no controls. Move it over the video: they are there. Let it stand still beside them: they are gone after 3 seconds, and with them nothing jumps.
2. Let the pointer stand still on them for ten seconds, and then open the menu of `快轉` and leave it open for ten seconds: they stay each time.
3. With the keyboard navigation of the Mac on (System Settings, Keyboard), move the pointer, press Tab until a button of theirs is marked, and wait ten seconds: they stay, and Space presses the button.
4. Pause with ⌥Space, wait, and move the pointer: they come and go as before.
5. Turn `循環播放` off, press ⌥→ until the end, and wait ten seconds: they are there, with `播放`.
6. Turn VoiceOver on (⌘F5) and open the video: they are there from the beginning, and stay.
7. With the details open and the cursor in the title, press ⌥← and ⌥→: the cursor moves by words, and the video plays on.

On an iPad with a keyboard: ⌥←, ⌥→, and ⌥L do what the list behind ⌘ says.

## VIEWER-45.1 What the pointer brings in full screen

On the Mac, ⌃⌘F with a photo in the middle of others open, and again with `影片/a.mov`. Look at it beside Apple Photos in full screen. A screenshot of each:

| Move the pointer | See |
|---|---|
| in the middle | nothing over the photo; over the video its controls, and 3 seconds later neither these nor the pointer (VIEWER-41.2) |
| to the left edge, and to the right one | one arrow, where the pointer is (VIEWER-44.1), and none at the edge where no photo is left; a press goes on |
| to the upper edge | the menu bar, and under it the bar of the window over the photo, which does not move; `資訊` is grey |
| open `更多` there, and close it | the bar stays while the menu is open |
| back to the middle | only the photo, or the video with its controls |

Then press →, the back button in the bar, and open a photo of the grid: it is alone again, without the bar. Esc closes it, and the grid is there, still in full screen (VIEWER-2.2). ⌃⌘F leaves full screen, and the bar is there as before. Do the same from a window with only the grid: ⌃⌘F, open a photo, Esc.

Then three times ⌃⌘F and Esc with the photo open. The window is as large as at first, and where it was: `defaults read io.github.tomchen86.picnook 'NSWindow Frame main'` has the same first four numbers before and after.

## VIEWER-22.3 An open photo for everybody

A screenshot of each:

| On | Do | See |
|---|---|---|
| all | open a photo, and `更多` | the commands in the places of the requirement's table |
| Mac | open each menu; rest the pointer on each button that is only an icon | the names and keys of VIEWER-16.2; its text with its key |
| iPad | hold ⌘ on the keyboard | the same names and keys |
| iPhone, iPad | open the details, and `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large` | every line can be read to its end, if need be by scrolling |
| all | read the elements of the screen with a UI test | the photo has its title or its filename, and so has each picture of the row; each button has its text |
| Mac | open a photo with a title, and one without | the title, and the filename, above the photo |
| iPhone, iPad | tap the photo, and again | only the photo, on black: neither the day nor the bar below; both are back together |
| iPhone, iPad | with a tag restricted, leave the app from an open photo, from its details, and from the sharing of it, and open the app switcher | each time the picture of the app has no photo and no name (BROWSE-40.1) |
| Mac | ⌃⌘F, →, Esc | only the photo, on black; the next photo; the window as before, with the photo open |

## VIEWER-37.1 Everything around an open photo has its room

On the iPhone upright and sideways, and on the iPad, a screenshot of each, first at the usual size of text and then at `accessibility-extra-extra-extra-large`:

| Do | See |
|---|---|
| Open a photo of this year, one of another year, and one that states no date | the day in the middle above, with the time or `檔案的修改時間` under it, and nothing cut off; back at the left, `更多` at the right |
| Press the day, and press it again | the details are open, and closed; on the iPhone upright the bar is at the bottom of the screen over them, with `資訊` marked, and is gone while a field has the keyboard |
| Press `標籤` | the details with the cursor in the field for a tag, which the keyboard does not cover; on the iPhone upright they are at their full height, and nothing is above the photo |
| Leave the field by scrolling, by drawing the details down until they close, and, from the title, with Return | the details are as high as before, or closed, and the buttons above and the bar are there again |
| Open a photo in a folder whose `_photocase.json` holds `{"records": [` | `標籤` is grey |
| Open `影片/a.mov` | from top to bottom the video's controls, the row of small pictures, and the bar |
| With the video open, copy it while its file is in no place any more (move it away in Terminal, without a refresh) | the message above the controls, and the row and the bar below them |
| Press back, the day, `更多`, and each button of the bar for a second, at the largest size of text | its text, large, in the middle of the screen |

Lay the screenshot of the photo on the iPhone beside `scr-photo.png` of Apple Photos, or one that you take there: the buttons, the day, the row, and the bar are in the same places. An empty place at the right end of the bar is right for as long as nothing stands there.

## VIEWER-25.1 The music of another app

The tests check when the app has the sound of the device. That other music goes on can only be heard on a phone: a simulator has no other app that plays, and it does not stop one for another. See "What a person does". What an agent can check on the iPhone and the iPad, with `影片/a.mov` and `影片/b.webm`: turn the sound on, off, and on again while the video plays, and record. The counter in the picture goes on each time after at most half a second, and the button is as it was pressed.

## VIEWER-27.1 A video that the system stops is shown as paused

A simulator has no headphones and gets no calls. See "What a person does".

## VIEWER-26.1 The window's own buttons cover none of the app's

On the iPad, with windows that can be resized (Settings, Multitasking & Gestures, Windowed Apps). Make the window as narrow as it gets, and then half as wide as the screen, at the left edge of the screen and away from it. In each:

1. Take a screenshot of an open photo of another year, without its details and with them. No part of a button or of the day lies under the window's own buttons (the three dots).
2. Tap the middle of the button above the photo that goes back. The photo closes, and the window does not change.

Before the first window, and again once the window is as large as the screen, take a screenshot of the open photo: the buttons above it are in the same places. In the narrowest window take one each of the grid of a folder, of `所有標籤`, of the settings, and with several photos selected, whose bars are the system's: nothing lies under the three dots there either.

## What a person does

On a Mac with a trackpad: pinch, double tap with two fingers, swipe to the next photo with two fingers, and drag a zoomed photo, with a photo and with a video. No script can play these. On a phone, once: whether the sound is off with the switch at its side on and off.

On a phone, for VIEWER-25.1, with a MOV and with a WebM each, music in another app, and the switch at the side of the phone on, and once off:

1. Open the video. The music plays on.
2. Turn the sound of the video on. The music stops, and the video is heard.
3. Pause the video, and play on. No music is heard in the pause, and the video is heard after it. Swipe to the next video: no music is heard between them, and the second one is heard.
4. Each time with the sound of the video on again: close the photo, swipe to a photo, turn the sound off, and go to the home screen. The music goes on by itself within two seconds.
5. Come back from the home screen, and open and close the Control Center. Each time the music stops again, and the video plays on and is heard.

The web engine has a sound of its own for a WebM, which the app cannot give back while the page is there. Where the music does not go on in step 4 with a WebM, wait ten seconds more, and write down in which of the four cases it does not, and whether it does once the photo is closed.

For VIEWER-27.1, with a MOV and with a WebM: play the video with its sound on in headphones, and take them off, or turn them off. It stands still, its button says `播放`, and one press plays it on, heard from the phone. Then let a timer of the Clock app end while the video plays, and stop it. The video plays on by itself, or its button says `播放`: at no time does it stand still under a button that says `暫停`.
