# Manual checks: browse

Steps for the requirements of `docs/specs/browse/spec.md` that are marked `(manual)`. An agent can do all of them but those that say so. Keep the recordings and the screenshots outside the repository, and name them in the PR.

## Before

A person gives the agent's terminal these rights once, in System Settings, Privacy & Security: Screen Recording, for `screencapture -v`, and Accessibility, for keys and the pointer on the Mac. A UI test on the Mac also asks for a password once, unless `automationmodetool enable-automationmode-without-authentication` was run.

1. Make the libraries, in a new folder outside every cloud drive. Never use a person's own library.

   ```
   swift Tests/Manual/make-library.swift <folder>/small 2000
   swift Tests/Manual/make-library.swift <folder>/large 30000
   swift Tests/Manual/make-library.swift <folder>/folders 35000 folders
   ```

2. Build the app, for the Mac and for the simulator, in the Release configuration, since a debug build scrolls worse:

   ```
   xcodebuild build -quiet -project App/Photocase.xcodeproj -scheme Photocase -configuration Release -destination 'generic/platform=macOS' -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO
   xcodebuild build -quiet -project App/Photocase.xcodeproj -scheme Photocase -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO
   ```

3. Make an iPhone and an iPad of your own (`xcrun simctl create`), boot them, and install the app (`xcrun simctl install <udid> <app>`).
4. Copy the libraries to On My iPhone. The folder is `File Provider Storage` in the container that this command prints for `group.com.apple.FileProvider.LocalStorage`, once the Files app was opened there:

   ```
   xcrun simctl get_app_container <udid> com.apple.DocumentsApp groups
   ```

5. In the app, choose the folder in the system's picker and agree to make a library.

Fingers are played by a UI test. The repository has none, so make a throwaway project outside it that drives the installed app by its bundle identifier. `XCUIElement.pinch(withScale:velocity:)` cannot rest halfway: BROWSE-14.1 needs finger paths (`XCPointerEventPath`), which are not public API, so they stay in that project. `xcrun simctl io <udid> recordVideo <file>` records the screen of a simulator, and `screencapture -v <file>` that of a Mac. Cut a recording into its frames to measure (`ffmpeg -i <file> -vsync passthrough <folder>/%05d.png`), and count a run only if nine in ten of the frames in which something moves came on time.

## BROWSE-14.1 The grid follows the fingers as one piece

With `small`, on the iPhone and on the iPad, at the third size, with a photo in the middle of the screen under the fingers:

1. Record. Put two fingers down, move them slowly to 1.1 times their distance, and rest for a second. Go on to 1.4, rest for a second, and lift them.
2. Do the same to 0.95 and 0.8.
3. Do it once more to 1.1, and lift the fingers there. (On an iPhone that is 402 points wide the columns change at 1.16 and at 0.89, on an iPad later.)

Look at the frames. While the fingers rest, no two frames differ. The number of columns changes once on the way, within about 0.2 seconds, and never back. The middle of the photo that was under the fingers is within 8 points of its height in every frame. After the fingers are lifted the grid is still after less than 0.6 seconds, no thumbnail is ever larger or smaller than both its size at the lifting and at the end, and in step 3 the columns are those of the beginning.

On the Mac, scroll halfway down, and press ⌘+ twice and ⌘− twice, a second apart. The grid glides to each size, and the middle of the photo that was in the middle of the screen is within 8 points of its height in every frame.

A person does the pinch with the trackpad of a Mac: no script can play that.

## BROWSE-34.2 A large library stays quick

With `large`, on the Mac and on the iPhone, after the first refresh has ended:

1. Record. Scroll from the top for 10 seconds, with one flick after another.
2. Pinch from the smallest size to the largest and back. On the Mac press ⌘+ four times and ⌘− four times.
3. Press ten folders in the sidebar, two seconds apart.
4. Press ⌘R, or pull the grid down, and do 1 and 3 again while the refresh runs.

Look at the frames. While something moves, no frame stays for longer than 0.1 seconds. The first row of each folder is there at most 0.3 seconds after the frame in which its line in the sidebar is marked. A thumbnail may still be missing then, but not its place.

With `folders`, in which `漫畫` holds 1,400 folders, on the Mac and on the iPhone, after the first refresh has ended. Record, and wait two seconds after each press:

1. Open `漫畫` in the sidebar with its arrow, close it, and open it again. Leave it open for all that follows.
2. Scroll the sidebar to its end and back, with one flick after another.
3. Press `漫畫`, `全部照片`, and `漫畫` again.
4. Scroll the cards to the photos below them and back to the top.
5. Press `資料夾` above the photos twice.
6. Choose each order of `排序資料夾`, and each second direction.
7. Do 1 to 6 again while another program writes tags. On a Mac the app sees each of them by itself, and an iPhone does once the grid is pulled down:

   ```
   for n in $(seq 1 59); do printf '{"records": [{"changed": "2026-01-01T00:%02d:00.000Z", "filename": "'"$(ls "<folder>/folders/漫畫/作品 0701" | grep -m 1 jpg)"'", "tags": ["試|%d"]}]}' "$n" "$n" > "<folder>/new.json"; mv "<folder>/new.json" "<folder>/folders/漫畫/作品 0701/_photocase.json"; sleep 3; done
   ```

What each press is for is there at most 0.3 seconds after the frame in which the pointer or the finger goes down, and while something moves, no frame stays for longer than 0.1 seconds.

## BROWSE-72.1 The folders stay open and in their place

With `folders` on the Mac, with `漫畫` open in the sidebar and shown. Scroll the sidebar and the cards to about their middle, rest the pointer on a line, and record.

1. Run the loop of BROWSE-34.2 for half a minute, and touch nothing. No line and no card moves or flashes, and `漫畫` stays open. Press the mouse button: the place that opens is that of the line.
2. Go back to `漫畫`, scroll as before, stop the loop, and copy `作品 0701` to `作品 0000` beside it. The app shows one folder more, and the line under the pointer and the first card that can be seen are at the height at which they were, to the point. Take the copy away, scroll the grid to its very top, and make the copy again: it is still at its very top.
3. Sort the folders by `照片數量`, scroll both to the middle, and copy forty photos into the folder whose line is the first that can be seen. It goes up, the line that was below it is where it was, and `漫畫` and every other folder that was open are still open.
4. On the iPhone, do 2 with the sidebar and with the cards, and pull the grid down for the refresh.
5. On both, scroll the grid until the title `資料夾` is right below the bar, press it twice, and choose `照片數量` and then `名稱` by the button at it. The title does not move, the first folders of the new order are right below it, and `漫畫` is still open in the sidebar.

## What stands above the photos is folded (BROWSE-70.1)

The tests check what is folded, not how it looks. With `folders`, on the Mac, the iPhone, and the iPad, in the light and in the dark appearance, and once with the largest text:

1. Show `漫畫`. The first line above the cards is `資料夾`, the number `1,400 個` beside it as the number of a month stands beside its date, an arrow that points down, and at its other end the button of `排序資料夾`.
2. Press the title, and once more its number and its arrow. Each time the cards go or come, the title stays where it is, and the arrow turns. Folded, `照片（含子資料夾）` and the first photos are right below it.
3. Press a photo that is under the title, scroll until the title is under the bar, and press there. Nothing is folded by that.
4. Fold it, choose a folder without folders in it, and come back. It is folded, and stands at its top.
5. Turn `顯示子資料夾中的照片` off, and show `漫畫`, which has no photo of its own. Below the cards, and folded right below the title, is the text that has `子資料夾`, and the title can still be pressed.
6. With VoiceOver on the Mac, or by the elements of the screen, the title is a heading that can be pressed, and says whether it is folded.

## BROWSE-35.3 What the system gives stays

With `small`. A screenshot of each:

| On | Do | See |
|---|---|---|
| Mac, iPad | press the button for the sidebar, and ⌃⌘S | the sidebar goes and comes back, and the grid takes its place |
| iPhone | open a folder above the photos, and swipe from the left edge | the place before |
| iPhone, iPad | scroll far down, and tap the status bar | the top of the grid |
| Mac | open each menu | the system's own lines are there (Hide, Quit, Close, Minimize, Enter Full Screen, Help), but none for a second window, and the app's have the names and keys of BROWSE-33.3 |
| iPad | hold ⌘ on the keyboard | the same names and keys |
| iPhone, iPad | `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large` | every text of the sidebar, the settings, and the messages grows, and none is cut off without a way to read it |
| Mac | rest the pointer on each button that is only an icon | its text from BROWSE-33.3, or for the one before `排序` that of BROWSE-37.5, and for the one at `資料夾` that of `排序資料夾` |
| all | read the elements of the screen with a UI test (`XCUIApplication.debugDescription`) | each photo has its name, each line of the sidebar its name and number, and each button its text |
| all | put `IMG_00300.gif` on the screen, and record two seconds | it stands still, with its mark `GIF` |
| Mac | scroll halfway down, let another program copy a newer photo into the library, and wait | the photo at the top of the screen stays where it is |
| all | open the settings and close them with the system's gesture or Esc | the library's rules have not changed |

Reading aloud with VoiceOver on a phone is for a person: the simulator has none.

## BROWSE-36.1 Access to a folder outlasts a restart

This is about the system's rights, so build both apps again without `CODE_SIGNING_ALLOWED=NO`, with the signing and the entitlements that the app ships with. `codesign -d --entitlements - <app>` shows them. Say in the PR which they were.

1. On the Mac, choose `small` in the picker. Quit the app, move `small` to another folder on the same volume, and start the app.
2. In the simulator, choose `small` in On My iPhone. Stop the app (`xcrun simctl terminate`), rename the folder in the Files app, and start the app.

Each time the app shows the photos without asking for the folder, with the folder's name of now, and after a rule is changed in the settings, `_photocase/settings.json` at the new place has it, and nothing was made at the old one.

## BROWSE-37.5 Where the commands are

With `small` and one more library. Take a screenshot of each menu of the requirement's table, open, on the Mac, the iPhone, and the iPad, once at All Photos and once in a folder, and compare it with its row. At All Photos `顯示子資料夾中的照片` is grey, and so is `返回` on the Mac, while the iPhone and the iPad do not show it there. The search field is in the toolbar on the Mac and the iPad, and where the system has it on the iPhone, at the bottom with iOS 26.

Press the button before `排序` on the Mac and the iPad: the thumbnails are whole, and its two arrows, which pointed outward, point inward. It looks no more pressed than before, a resting pointer shows `以正方形或完整比例顯示縮圖`, and in the menu `以正方形顯示縮圖` has lost its mark. Press it again, and all is as before. Its name among the elements of the screen is `以完整比例顯示縮圖` while the thumbnails are square, and `以正方形顯示縮圖` while they are whole. Draw the Mac's window so narrow that the system puts the button into its menu `»`: the line there has the same two names, and does what it says. In a window of the iPad as narrow as it can be, and on the iPhone, there is no such button, and the menu has the line.

Open the menu `排序資料夾` at the title `資料夾` above the photos, the one on the section `資料夾` of the sidebar, and `排序` in the menu bar of the Mac, in a library with folders and in one without. All three have the same three lines and two directions with the same marks, in the menu bar under `資料夾` and below the orders of the photos. Choosing one in one place marks it in the others, and changes no mark of the photos. Without folders the one in the menu bar is grey, and the other two are not there. The title `分類與標籤` has no such button.

Start the app on the iPhone: the photos are on the screen, not the sidebar. Hold the app's icon on the iPad: it offers no new window.

## BROWSE-39.1 The photos reach both edges

On an iPhone with a camera in the screen, with `small`. Turn it to each side (`XCUIDevice.shared.orientation`), at All Photos, at the second and the third size, and in a library with a folder in a folder, and take a screenshot of each. In the rows of pixels between two labels, the first and the last pixel at the left and at the right edge belong to a photo. The labels, the title, and the lines above the photos begin and end inside the safe area.

## BROWSE-43.2 Turning an iPhone keeps the place

On an iPhone with `small`, and with a folder in which 40 folders are, named `01` to `40`, each with a photo in it. Read the places of the lines and the photos from the elements of the screen with a UI test, before and after each turn (`XCUIDevice.shared.orientation`).

1. In the folder with the 40, scroll to five places, from near the top to near the end. At each, wait until nothing moves, note the first folder of which at least half is below the row of the filters, turn the phone to its side, and turn it back. At two of them at least, that folder must not be the first of its row on the side, or the check says nothing: a grid that keeps the first of the row would pass.
2. The same at All Photos, at the second and the third size, with the first photo of which at least half is below the row of the filters, and the date under the title.
3. At All Photos once more, at the third size: turn the phone to its side, scroll there by about two screens, note the first photo in the same way, and turn the phone back.

After each turn the folder, or the photo, is in the first row of which at least half is below the row of the filters, unless the grid is at its end there, and so is it once the phone is upright again. The date under the title is the same as before, at the second size a year and at the third a month.

## BROWSE-44.1 Another size of the window keeps the place

On a Mac, and on an iPad whose apps are in windows, with `small`, at All Photos and the third size. Read the places of the photos from the elements of the screen, as for BROWSE-43.2.

1. Scroll down by about four screens, wait until nothing moves, and note the first photo of which at least half is below the bar above the photos.
2. Draw the window by its edge to two thirds of its width, then to its old width, then to two thirds of its height, and wait after each until nothing moves.
3. Scroll on by about six screens, note the first photo again, and do 2 once more. A grid that goes back to where it stood in 1 would pass 1 and 2.

At one of the two places at least, the photo that was noted must not be the first of its row in the narrow window, or the check says nothing: a grid that keeps the first of the row would pass. Where it is, scroll on by one row and begin there.

Each time the photo that was noted last is in the first row of which at least half is below the bar.

## BROWSE-54.1 A place is shown where a person stopped

On a Mac and on an iPhone, with `small`, at the third size. Read the places of the photos from the elements of the screen, as for BROWSE-43.2.

1. Start the app. All Photos is at its top, with the newest photo.
2. Scroll down by about four screens, wait until nothing moves, and note the first photo of which at least half is below the bar.
3. Choose a folder in the sidebar that has more photos than the screen. It is at its top. Scroll it by about a screen, and note its first photo.
4. Choose `全部照片`, then the folder, then `全部照片`. Each time the noted photo of the place is in the first row of which at least half is below the bar.
5. Scroll All Photos to its very top, choose the folder, and choose `全部照片` again. It is at its very top.
6. Scroll All Photos down once more, quit the app, and start it. It is at its top.
7. Sort by the date taken with the oldest first, quit the app, and start it. The newest photo is the last one on the screen, all of it above the lower edge, and any photos without a date are below it. Copy a photo that was taken today into the library: it is the last one then.

## BROWSE-46.2 One frosted band is behind the top

On a Mac this is for a person, with macOS 27, whose toolbar no simulator and no other Mac here shows. A person can look at photos of their own for it. An agent does the same on an iPhone and an iPad with `small`, and takes a screenshot of each step.

Steps 1 to 5 are at All Photos, at the third size, with the row of `篩選` shown:

1. Scroll to the very top. The first label can be read as a whole, right below the band. Under the title is the date of the first photos.
2. Scroll down slowly by one row, and then by some screens. What goes up is seen blurred and toned down through one band, from the upper edge to a straight edge right below the capsules, and is as it is below that. There is no second band and no other line, neither between the title and the capsules nor behind a label.
3. Stop where a new month begins. Its label goes up with its photos and does not stay, and the date under the title is that of the first row of which at least half can be seen.
4. Stop with bright photos under the title and the capsules, and then with dark ones. The title, the date, each button, and each capsule can be read. Click a photo whose upper part is under the band: it is selected, or on an iPhone and an iPad opened, like any other. On the Mac, press ↑ until the grid scrolls: the selected photo is wholly below the band.
5. Hide the row of `篩選` (⌥⌘F), and do 2 and 4 again: the band ends right below the title and the buttons now, and on the Mac it looks as in Apple Photos beside it. With the row it lets as much of the photos through as without it.
6. Open a folder that is inside another one and has folders and photos, and scroll. The folders go under the band in the same way, and as long as one of them is at the top, only the path is under the title, and then the date before it. (A folder at the top of the library has no path: there is nothing under the title at first, and then the date alone.)
7. On the Mac, with the row shown again, and then without it, since the band is another one then: click into the window of another app, and the top of this one is as in 2 and 4. Do it once with the sidebar hidden, and once in full screen. Scroll the sidebar, where it is long enough: the buttons above it can be read. Open a photo and close it: nothing flashes at the top.
8. Show the row, and do 2, 4, and 5 again in the other appearance (System Settings, Appearance).

Where one fails, say which, and in which appearance.

## A first read shows below the list of places (BROWSE-24.2)

The tests check what the app says, not that it is on the screen: on an iPhone the list of places covers the grid. Make a folder that no device has refreshed, with so many files that the app looks for photos for more than two seconds, and a photo in each of thirty folders:

```
mkdir <folder>/many
for n in {1..600}; do mkdir <folder>/many/$n; (cd <folder>/many/$n && touch {1..500}.txt); done
n=0; find <folder>/small -name '*.jpg' | head -30 | while read photo; do n=$((n + 1)); cp "$photo" <folder>/many/$n/; done
```

1. On an iPhone with `small` open, go back to the list of places, choose `加入照片庫…` in the menu of the libraries, choose `many`, and agree to make a library of it. After two seconds `正在找照片` is below the list, with a number of files that grows and `第一次會比較久`, then `正在更新照片清單` in its place, and nothing once the refresh has ended. Where the app goes to the photos by itself, it says this below them; go back to the list at once, and it is there too.
2. Stop the app, start it, go back to the list, and scroll to its end while the app refreshes. It says the same there without `第一次會比較久`, and the last line of the list can be scrolled above it.

## One sign while a library is read (BROWSE-48.1, BROWSE-7.4)

The tests check the lines and the texts, not what is left on the screen of those before. With `many` of the section before, before any device has refreshed it, or with a copy of it without `_photocase`:

1. On a Mac, open `small`, scroll its sidebar up and down, choose `many`, and agree. From the first moment on the sidebar has one header, `many`, with `全部照片`, `未歸檔`, `未標籤`, and `所有標籤` below it and no number, and nothing else: no `資料夾`, no `釘選`, no empty room of another height. The text in the place of the photos has no wheel, and goes once the text at the bottom is there, which has the only one. Press `未標籤` before the photos are there: `全部照片` is still the marked line, now and once they are.
2. While `many` is still read, go to `small` and back three times, once quickly. Each time the sidebar has the lines of the one that is chosen, and no header twice.
3. On an iPhone, do 1 and look at the sidebar: the text is below the lines, without a wheel, and goes once the one at the bottom is there.
4. In the simulator of an iPhone, add a copy of `small` too, open `many`, remove the folder of the copy with `rm -r`, go back to the list of places, and choose the copy in the menu there. In the place of its lines the list says that the app cannot find it, and from there a person comes to `再試一次` and `找出資料夾…`.

## What the system keeps of the screen (BROWSE-40.1)

The tests check when the window is covered. That the system's picture has the cover is to be seen: with a library whose settings restrict a tag, open a photo on the iPhone, press the home button, open the app switcher, and take a screenshot of it. It shows the cover, and so do the pictures in `Library/SplashBoard/Snapshots` of the app's folder (`xcrun simctl get_app_container <udid> <bundle identifier> data`). Do the same from the grid, and with restricted photos hidden.
