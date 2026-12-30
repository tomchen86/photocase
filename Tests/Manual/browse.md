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

Fingers are played by a UI test. The repository has none, so make a throwaway project outside it that drives the installed app by its bundle identifier. `XCUIElement.pinch(withScale:velocity:)` cannot rest halfway: BROWSE-14.2 needs finger paths (`XCPointerEventPath`), which are not public API, so they stay in that project. `xcrun simctl io <udid> recordVideo <file>` records the screen of a simulator, and `screencapture -v <file>` that of a Mac. Cut a recording into its frames to measure (`ffmpeg -i <file> -vsync passthrough <folder>/%05d.png`), and count a run only if nine in ten of the frames in which something moves came on time.

## BROWSE-14.2 The zoom of the grid looks like that of Apple Photos

A person does 1 to 6, with `small` in photocase and any library in Photos, the two windows side by side on the Mac, two iPhones or one after the other on an iPhone and an iPad. Scroll both to the middle first.

1. Pinch in slowly from the third size, rest halfway, go on to the smallest, turn round, go to the largest, and lift the fingers halfway between two sizes. Do it over a photo in the middle and over one at the left edge.
2. Do the same at the very top of the grid, and with a quick pinch, lifted while the fingers still move: both apps go on in that direction, mostly to the same size. Pinch quickly and rest a moment before lifting: both go to the nearest size.
3. On the Mac press ⌘+ and ⌘− slowly, and then four times as fast as you can.
4. Turn on Reduce Motion in the system's settings, and do 1 and 3 once more: nothing grows or shrinks, one size fades into the next.
5. In photocase alone, by date at the third size, pinch over a month until its first row begins with empty places. Put two fingers on a photo of the month beside it and rest: nothing moves (BROWSE-55.1). Then scroll down slowly until nothing of the first month is seen, and with a quick flick once more, and back up: its first row begins at the left edge, and nothing on the screen jumped while it was put straight.
6. In photocase alone, in a folder with so few folders in it that photos are on the screen too, at the very top, pinch with the fingers over the folders: the folders fade out and come back, and the photo nearest to the fingers keeps its column (BROWSE-56.1). Do the same in a folder whose folders fill the screen, also with ⌘+ and ⌘−, and once more with Reduce Motion: they stay as they are, neither fading nor moving, and further down the photos have the new size.

In 1 to 3 both look the same: no side is ever empty, no photo jumps, the photo under the fingers stays under them until the grid is still, and it is never larger than before the lifting and after it. Only photocase has labels: they are gone while the size changes, and come back once the grid is still.

An agent does 7 and 8.

7. Record 1 and 2 in the simulators with finger paths, and look at the frames: in each the columns reach both edges, and the middle of the held photo is within 2 points of the straight line from its first place to its last, which is level wherever the grid can be scrolled far enough.
8. In time, with a Release build, `small`, square thumbnails, and on the Mac a window that fills the screen: record 10 seconds of pinching from the smallest size to the largest and back on an iPhone, and of ⌘− and ⌘+ on the Mac, with the template Animation Hitches of Instruments (`xcrun xctrace record --template 'Animation Hitches' --attach Photocase --time-limit 10s`). The sum of the hitches is under 50 milliseconds, the 5 in a second that Apple calls good. A simulator does not count: it draws late by itself.

## BROWSE-34.3 A large library stays quick

With `large`, on the Mac and on the iPhone, after the first refresh has ended:

1. Record. Scroll from the top for 10 seconds, with one flick after another.
2. Pinch from the smallest size to the largest and back. On the Mac press ⌘+ four times and ⌘− four times.
3. Press ten folders in the sidebar, two seconds apart.
4. Press ⌘R, or pull the grid down, and do 1 and 3 again while the refresh runs.

Look at the frames. While something moves, no frame stays for longer than 0.1 seconds. The first row of each folder is there at most 0.3 seconds after the frame in which its line in the sidebar is marked. A thumbnail may still be missing then, but not its place.

With `folders`, in which `漫畫` holds 1,400 folders, on the Mac, on an iPad, and, but for the sidebar, on the iPhone, after the first refresh has ended. Record, and wait two seconds after each press:

1. Open `漫畫` in the sidebar with its arrow, close it, and open it again. Leave it open for all that follows.
2. Scroll the sidebar to its end and back, with one flick after another.
3. Press `漫畫`, `全部照片`, and `漫畫` again.
4. Scroll the cards to the photos below them and back to the top.
5. Press `資料夾` above the photos twice.
6. Choose each order of `排序資料夾`, and each second direction.
7. Do 1 to 6 again while another program writes tags. On a Mac the app sees each of them by itself, and an iPad and an iPhone do once the grid is pulled down:

   ```
   for n in $(seq 1 59); do printf '{"records": [{"changed": "2026-01-01T00:%02d:00.000Z", "filename": "'"$(ls "<folder>/folders/漫畫/作品 0701" | grep -m 1 jpg)"'", "tags": ["試|%d"]}]}' "$n" "$n" > "<folder>/new.json"; mv "<folder>/new.json" "<folder>/folders/漫畫/作品 0701/_photocase.json"; sleep 3; done
   ```

What each press is for is there at most 0.3 seconds after the frame in which the pointer or the finger goes down, and while something moves, no frame stays for longer than 0.1 seconds.

## BROWSE-72.2 The folders stay open and in their place

With `folders` on the Mac, with `漫畫` open in the sidebar and shown. Scroll the sidebar and the cards to about their middle, rest the pointer on a line, and record.

1. Run the loop of BROWSE-34.3 for half a minute, and touch nothing. No line and no card moves or flashes, and `漫畫` stays open. Press the mouse button: the place that opens is that of the line.
2. Go back to `漫畫`, scroll as before, stop the loop, and copy `作品 0701` to `作品 0000` beside it. The app shows one folder more, and the line under the pointer and the first card that can be seen are at the height at which they were, to the point. Take the copy away, scroll both to their very top, take every photo out that is in no folder, make the copy again, and put a photo beside `漫畫`: both are still at their very top, and `未歸檔` is a line more.
3. Sort the folders by `照片數量`, scroll both to the middle, and copy forty photos into the folder whose line is the first that can be seen. It goes up, the line that was below it is where it was, and `漫畫` and every other folder that was open are still open.
4. On an iPad, do 2 with the sidebar and with the cards, and on the iPhone with the cards, and pull the grid down for the refresh.
5. On both, scroll the grid until the title `資料夾` is right below the bar, press it twice, and choose `照片數量` and then `名稱` by the button at it. The title does not move, the first folders of the new order are right below it, and `漫畫` is still open in the sidebar.
6. On the Mac, scroll until the last cards and the first photos are on the screen, and let a script (`osascript` with System Events) press ⌘+ and, 0.1 seconds later, choose `照片數量` in `排序` of the menu bar. The cards change their order at once, none flashes up while the texts are faded out, and the photo in the middle goes on as if nothing had been chosen. Then press ⌘− and at once where the title `資料夾` was: nothing is folded.

## What stands above the photos is folded (BROWSE-70.1)

The tests check what is folded, not how it looks. With `folders`, on the Mac, the iPhone, and the iPad, in the light and in the dark appearance, and once with the largest text:

1. Show `漫畫`. The first line above the cards is `資料夾`, the number `1,400 個` beside it as the number of a month stands beside its date, an arrow that points down, and at its other end the button of `排序資料夾`.
2. Press the title, and once more its number and its arrow. Each time the cards go or come, the title stays where it is, and the arrow turns. Folded, `照片（含子資料夾）` and the first photos are right below it.
3. Press a photo that is under the title, scroll until the title is under the bar, and press there. Nothing is folded by that.
4. Fold it, choose a folder without folders in it, and come back. It is folded, and stands at its top.
5. Turn `顯示子資料夾中的照片` off, and show `漫畫`, which has no photo of its own. Below the cards, and folded right below the title, is the text that has `子資料夾`, and the title can still be pressed.
6. With VoiceOver on the Mac, or by the elements of the screen, the title is a heading that can be pressed, and says whether it is folded.

## The folders in the sidebar of a Mac

The app has the lines of the folders from its own list and not from the system's outline (BROWSE-34.3). With `folders`, on the Mac:

1. The symbol of a folder stands right under that of `全部照片`, and that of each level 12 points further in. A folder with folders in it has an arrow left of its symbol, small and grey like the one that the system draws for an album folder in Photos, in the light and in the dark appearance, and also seen where the line is marked. One without has none. Press an arrow, once in its middle and once at its left edge: it turns each time, and the folder is not chosen by that. Press the name: the folder is shown, and does not open in the sidebar.
2. Press `漫畫`, and then → and ←. It opens and closes. Press → and ↓ until `作品 0100` is marked, which has a folder in it, then →, ↓, ←, and ←: it opens, `特典` is marked, then `作品 0100`, and then that is closed. Another ← marks `漫畫`. It is still open: scroll down to `作品 0700`, press that, and then ←: `漫畫` is marked, and is on the screen.
3. Open three folders, choose another library, and come back: the three are still open. Fold the section `資料夾` and unfold it, press ⌘R, and press ⌃⌘S twice: the same. Start the app again: none is open.
4. With VoiceOver, each folder is read out with its name and its number, an open one also with `已展開`, a closed one with `已收合`, and one without folders with neither, and the actions on it open and close it.

## BROWSE-35.4 What the system gives stays

With `small`. A screenshot of each:

| On | Do | See |
|---|---|---|
| Mac, iPad | press the button for the sidebar, and ⌃⌘S | the sidebar goes and comes back, and the grid takes its place |
| iPhone | open a folder above the photos, and swipe to the right, once from the left edge and once from the middle of the grid | the place before |
| iPhone, iPad | scroll far down, and tap the status bar | the top of the grid |
| Mac | open each menu | the system's own lines are there (Hide, Quit, Close, Minimize, Enter Full Screen, Help), but none for a second window, and the app's have the names and keys of BROWSE-33.3 |
| iPad | hold ⌘ on the keyboard | the same names and keys |
| iPhone, iPad | `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large` | every text of the sidebar, of `選集`, the settings, and the messages grows, and none is cut off without a way to read it |
| Mac | rest the pointer on each button that is only an icon | its text from BROWSE-33.3, or for the one before `排序` that of BROWSE-37.5, and for the one at `資料夾` that of `排序資料夾` |
| all | read the elements of the screen with a UI test (`XCUIApplication.debugDescription`) | each photo has its name, each line of the sidebar its name and number, and each button its text |
| all | put `IMG_00300.gif` on the screen, and record two seconds, first as the app is, and then with `播放動圖` on, in the menu right after `以正方形顯示縮圖` (BROWSE-84.1) | it stands still at first, and then plays, both times with its mark `GIF`; it stands still again while two fingers change the size |
| Mac | scroll halfway down, let another program copy a newer photo into the library, and wait | the photo at the top of the screen stays where it is |
| all | open the settings and close them with the system's gesture or Esc | the library's rules have not changed |

Reading aloud with VoiceOver on a phone is for a person: the simulator has none.

## BROWSE-36.1 Access to a folder outlasts a restart

This is about the system's rights, so build both apps again without `CODE_SIGNING_ALLOWED=NO`, with the signing and the entitlements that the app ships with. `codesign -d --entitlements - <app>` shows them. Say in the PR which they were.

1. On the Mac, choose `small` in the picker. Quit the app, move `small` to another folder on the same volume, and start the app.
2. In the simulator, choose `small` in On My iPhone. Stop the app (`xcrun simctl terminate`), rename the folder in the Files app, and start the app.

Each time the app shows the photos without asking for the folder, with the folder's name of now, and after a rule is changed in the settings, `_photocase/settings.json` at the new place has it, and nothing was made at the old one.

## BROWSE-37.5 Where the commands are

With `small` and one more library. Take a screenshot of each menu of the requirement's table, open, on the Mac, the iPhone, and the iPad, once at All Photos and once in a folder, and compare it with its row. At All Photos `顯示子資料夾中的照片` is grey, and so is `返回` on the Mac, while the iPhone and the iPad do not show it there. The search field is in the toolbar on the Mac and the iPad. Do it on the iPad once more in a window as narrow as an iPhone: everything is where the iPhone has it.

Press the button before `排序` on the Mac and the iPad: the thumbnails are whole, and its two arrows, which pointed outward, point inward. It looks no more pressed than before, a resting pointer shows `以正方形或完整比例顯示縮圖`, and in the menu `以正方形顯示縮圖` has lost its mark. Press it again, and all is as before. Its name among the elements of the screen is `以完整比例顯示縮圖` while the thumbnails are square, and `以正方形顯示縮圖` while they are whole. Draw the Mac's window so narrow that the system puts the button into its menu `»`: the line there has the same two names, and does what it says. In a window of the iPad as narrow as it can be, and on the iPhone, there is no such button, and the menu has the line.

Open the menu `排序資料夾` at the title `資料夾` above the photos, the one on the section `資料夾` of the sidebar, and `排序` in the menu bar of the Mac, in a library with folders and in one without. All three have the same three lines and two directions with the same marks, in the menu bar under `資料夾` and below the orders of the photos. Choosing one in one place marks it in the others, and changes no mark of the photos. Without folders the one in the menu bar is grey, and the other two are not there. The title `分類與標籤` has no such button.

On the iPhone, open the menu above the page of `選集`: `收合全部` leaves only the names of the sections, and `顯示全部` brings the cards back. Choose `重新排列釘選…`, drag the last pin to the first place, and close the list: the cards stand in the new order, and so do the lines of the sidebar on another device. Press a card long: it has the menu of the line in the sidebar. With VoiceOver's actions, or a UI test, a pin can be moved without dragging.

Hold the app's icon on the iPad: it offers no new window.

## BROWSE-39.1 The photos reach both edges

On an iPhone with a camera in the screen, with `small`. Turn it to each side (`XCUIDevice.shared.orientation`), at All Photos, at the second and the third size, and in a library with a folder in a folder, and take a screenshot of each. In the rows of pixels of the photos, the first and the last pixel at the left and at the right edge belong to a photo. The labels, the title, and the lines above the photos begin and end inside the safe area.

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

## BROWSE-54.2 A place is shown where a person stopped

On a Mac and on an iPhone, with `small`, at the third size. Read the places of the photos from the elements of the screen, as for BROWSE-43.2.

1. Start the app. All Photos is at its top, with the newest photo.
2. Scroll down by about four screens, wait until nothing moves, and note the first photo of which at least half is below the bar.
3. Choose a folder that has more photos than the screen, on the Mac in the sidebar, and on the iPhone on its card in `選集`. It is at its top. Scroll it by about a screen, and note its first photo.
4. Choose `全部照片`, on the iPhone `圖庫`, then the folder, on the iPhone from the page of `選集` once more, then `全部照片`. Each time the noted photo of the place is in the first row of which at least half is below the bar.
5. Scroll All Photos to its very top, choose the folder, and choose `全部照片` again. It is at its very top.
6. Scroll All Photos down once more, quit the app, and start it. It is at its top.
   On the iPhone, scroll `圖庫` once more before that, press `搜尋`, enter a text that most photos have, and go back to `圖庫`: the result begins at its top, and `圖庫` is where it was.
7. Sort by the date taken with the oldest first, quit the app, and start it. The newest photo is the last one on the screen, all of it above the lower edge, and any photos without a date are below it. Copy a photo that was taken today into the library: it is the last one then.

## BROWSE-46.3 One frosted band is behind the top

On a Mac this is for a person, with macOS 27, whose toolbar no simulator and no other Mac here shows. A person can look at photos of their own for it. An agent does the same on an iPad in a wide window with `small`, and takes a screenshot of each step.

Steps 1 to 5 are at All Photos, at the third size, with the row of `篩選` shown:

1. Scroll to the very top. The first label can be read as a whole, right below the band. Under the title is the date of the first photos.
2. Scroll down slowly by one row, and then by some screens. What goes up is seen blurred and toned down through one band, from the upper edge to a straight edge right below the capsules, and is as it is below that. There is no second band and no other line, neither between the title and the capsules nor behind a label.
3. Stop where a new month begins. Its label goes up with its photos and does not stay, and the date under the title is that of the first row of which at least half can be seen.
4. Stop with bright photos under the title and the capsules, and then with dark ones. The title, the date, each button, and each capsule can be read. Click a photo whose upper part is under the band: it is selected, or on an iPad opened, like any other. On the Mac, press ↑ until the grid scrolls: the selected photo is wholly below the band.
5. Hide the row of `篩選` (⌥⌘F), and do 2 and 4 again: the band ends right below the title and the buttons now, and on the Mac it looks as in Apple Photos beside it. With the row it lets as much of the photos through as without it.
6. Open a folder that is inside another one and has folders and photos, and scroll. The folders go under the band in the same way, and as long as one of them is at the top, only the path is under the title, and then the date before it. (A folder at the top of the library has no path: there is nothing under the title at first, and then the date alone.)
7. On the Mac, with the row shown again, and then without it, since the band is another one then: click into the window of another app, and the top of this one is as in 2 and 4. Do it once with the sidebar hidden, and once in full screen. Scroll the sidebar, where it is long enough: the buttons above it can be read. Open a photo and close it: nothing flashes at the top.
8. Show the row, and do 2, 4, and 5 again in the other appearance (System Settings, Appearance).

Where one fails, say which, and in which appearance.

## BROWSE-63.3 The tabs, the cards, and the top look as in Apple Photos

On an iPhone, and on an iPad in a window as narrow as an iPhone, with `small`, in which two categories and a tag are pinned. Look at each step in the light and in the dark appearance, and take a screenshot. Never open Apple Photos on a device with somebody's own photos: the simulator has some of its own.

1. In `圖庫`, before anything is scrolled: three columns without a line between two months, `圖庫` large at the upper left, the number of photos below it, the button for `排序與篩選` and `選取` at the right, and at the bottom the system's tabs with `搜尋` apart from the other two. The photos reach the upper edge of the screen. In a library with four photos the first row is below the title, which is black then, or white in the dark appearance.
2. Scroll by some screens, and stop with bright photos under the title and then with dark ones. The date is in the place of the number, the title, the date, and the time of the system can be read, the photos get darker or lighter there without an edge, and the tabs are smaller. Scroll up a little: the tabs are as before.
3. Choose `選取`: there are no tabs, and what SELECTION-12.2 says is there. End it: the tabs come back, and the grid has not moved. Open a photo and close it: the same.
4. Go to `選集`. Each section has its name, a sign that folds it, and one row of cards, which scrolls sideways. The third card is cut off by the edge, so that a person sees that there are more. The names and the numbers can be read over a bright and over a dark picture. A category has its symbol at the upper right, and so have `未歸檔` and `沒有標籤`; a folder and a tag have none.
5. Look at the card of a tag that no photo has, and at one whose newest photo has no thumbnail yet (remove the folder `_photocase/cache/thumbnails` of the library while the app is closed): grey, with the symbol of the place in the middle, and the name can be read. The second gets its picture without a jump.
6. Press a card. The place slides in with its name large, and goes back with the button and with a swipe to the right that begins in the middle of a photo. `選集` is where it was, also as far as its rows were scrolled.
7. Press `搜尋`: the cursor is in the field, with the keyboard. Enter `海邊`, and press the cross beside the field: the tab of before is there again, and the field is empty the next time.
8. Scroll `圖庫` by some screens, go to `選集`, open a folder, go to `圖庫`, and back: both are as they were left. Press `圖庫` twice: the newest photos are at the top.
9. Turn the iPhone to its side in `圖庫`, in `選集`, and in `搜尋`: nothing is cut off, and the tabs are there.
10. On the iPad, open a folder and a photo in it, and draw the window narrow and wide again: the photo stays open, and once it is closed, the folder is there, in the narrow window with its page below it. Scroll on by some screens, and draw the window wide: the grid does not go back to the photo that was open. In a window as narrow as it can be, choose `選取`: the cross that ends it is there.
11. Set the largest text (`xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`): the names on the cards, the titles, and the sections can be read. Read the elements of the screen: each card is one element, with its name and its number, and each section a heading that says whether it is folded.

## A first read shows in `選集` too (BROWSE-24.3)

The tests check what the app says, not that it is on the screen: on an iPhone the page of `選集` is there without the grid. Make a folder that no device has refreshed, with so many files that the app looks for photos for more than two seconds, and a photo in each of thirty folders:

```
mkdir <folder>/many
for n in {1..600}; do mkdir <folder>/many/$n; (cd <folder>/many/$n && touch {1..500}.txt); done
n=0; find <folder>/small -name '*.jpg' | head -30 | while read photo; do n=$((n + 1)); cp "$photo" <folder>/many/$n/; done
```

1. On an iPhone with `small` open, go to `選集`, choose `加入照片庫…` in the menu of the libraries, choose `many`, and agree to make a library of it. The app is in `圖庫`; go to `選集` again at once. After two seconds `正在找照片` is above the tabs, with a number of files that grows and `第一次會比較久`, then `正在更新照片清單` in its place, and nothing once the refresh has ended. It says the same in `圖庫` and in `搜尋`, and covers no tab.
2. Stop the app, start it, go to `選集`, and scroll to its end while the app refreshes. It says the same there without `第一次會比較久`, and the last cards can be scrolled above it.

## One sign while a library is read (BROWSE-48.2, BROWSE-7.4)

The tests check the lines and the texts, not what is left on the screen of those before. With `many` of the section before, before any device has refreshed it, or with a copy of it without `_photocase`:

1. On a Mac, open `small`, scroll its sidebar up and down, choose `many`, and agree. From the first moment on the sidebar has one header, `many`, with `全部照片`, `未歸檔`, `未標籤`, and `所有標籤` below it and no number, and nothing else: no `資料夾`, no `釘選`, no empty room of another height. The text in the place of the photos has no wheel, and goes once the text at the bottom is there, which has the only one. Press `未標籤` before the photos are there: `全部照片` is still the marked line, now and once they are.
2. While `many` is still read, go to `small` and back three times, once quickly. Each time the sidebar has the lines of the one that is chosen, and no header twice.
3. On an iPhone, do 1 and press `選集` at once: it has no card, and the text is in the middle, without a wheel, and goes once the one at the bottom is there.
4. In the simulator of an iPhone, add a copy of `small` too, open `many`, remove the folder of the copy with `rm -r`, go to `選集`, and choose the copy in the menu there. In `圖庫` and in `選集` the app says that it cannot find it, both with `再試一次` and `找出資料夾…`, and the menu of the libraries can still be opened.

## Photos that come while a library is read (BROWSE-51.2)

With a copy of `large` that has no `_photocase/cache`, in the Release configuration, on a Mac and on the simulator of an iPhone. Time the first refresh first, from the choice of the folder until the text at the bottom is gone, with the tag `私人` restricted in `_photocase/settings.json`: then nothing comes before the end. Take that tag out and delete the cache again, for each run anew.

1. Choose the folder, touch nothing, and record until the refresh has ended. The first photos are there at most a second after the text at the bottom says `正在更新照片清單`, and not only once the number in it has grown past 100. New photos come at most every two seconds, the grid stays at the very top, and its first row is always the newest of what is there. The whole takes at most a tenth longer than the time before.
2. Do it again, and scroll down by about ten screens while photos come. Leave the grid alone for ten seconds, and look at the photo in the first row: it stays at its height, to the point, while the numbers of the dates above it grow.
3. Scroll with one flick after another for ten seconds, and pinch twice, while photos come. No photo comes while the grid moves, no glide stops before its time, and no frame stays for longer than 0.1 seconds.
4. Press ten folders in the sidebar, two seconds apart. Each has its first row, or says `還在讀取`, at most 0.3 seconds after the press.
5. Quit the app half way, and start it again. The photos come once more from the newest on, faster than the first time.

## What the system keeps of the screen (BROWSE-40.1)

The tests check when the window is covered. That the system's picture has the cover is to be seen: with a library whose settings restrict a tag, open a photo on the iPhone, press the home button, open the app switcher, and take a screenshot of it. It shows the cover, and so do the pictures in `Library/SplashBoard/Snapshots` of the app's folder (`xcrun simctl get_app_container <udid> <bundle identifier> data`). Do the same from the grid, and with restricted photos hidden.

## BROWSE-68.1 A stack looks like a few playing cards

Make a folder with 18 portrait pages, one with 2 landscape photos, and one whose first file by name is a video, each beside 20 other photos of about the same dates, and make the three folders sets in their menus.

1. On a Mac and on an iPhone, take a screenshot of the stacks at each of the five sizes, with square and with whole thumbnails, on a light and on a dark screen, and of the second size and the third one once more with a stack selected.
2. Measure in the screenshots of the third and the fifth size, in widths of the cell: the cover is 0.56 wide and 0.75 high and turned 3° to the left, and the corners of the two behind are where the table has them, within one pixel. The set of two pages has one card behind the cover. The video has neither its mark nor another shape.
3. The number of pages is at the lower right at the three larger sizes, has room there also as `10／18 頁` (search for ten of the pages), can be read on white and on black photos, and is not there at the two smaller ones. The tick and the colour of a selected stack are those of a photo beside it, and the number can still be read. A stack that gets a heart in its menu has it at the lower left of the cover at every size, and it can be seen on a light and on a dark screen, also beside the number and the tick.
4. Pinch from the third to the fourth size and back, slowly. The cards grow with the photos around them, and nothing jumps when the fingers are lifted.
5. Open the photo before a stack, go on to the cover, and close it: it fades out over the grid, and the stack is there as before, whole.
6. Let VoiceOver read a stack: `套圖`, its name, and the number of pages, and that it is selected where it is.
7. Open the menu `排序`, on a Mac also in the menu bar: `疊起套圖` stands after the orders, with a mark while it is on, and is grey in a library without a set. In an open folder with photos `設為套圖` or `取消套圖` stands right after it, in both menus, and changes to the other one once it is chosen (BROWSE-83.1). Turn `疊起套圖` off and on in the middle of a scrolled grid: what was at the top stays there, or the stack that it is in. Scroll All Photos down by some screens, open a stack, and go back: the stack is where it was.
8. Make all folders of `large` (BROWSE-34.3) sets with `photocase mark-sets`, and record on a Mac and on an iPhone: press All Photos, scroll for 10 seconds, pinch, and turn `疊起套圖` off and on. The grid comes, moves, and changes as quickly as BROWSE-34.3 says.
