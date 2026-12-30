# Viewer

## Purpose

What a person sees and does when one photo is open: opening it from the grid and going back, going on to the next one, zooming, playing, and reading what is known of it. The grid and the places are in `docs/specs/browse/spec.md`, whose words hold here too: a photo is an item of the photo list, so a video is one, the shown photos are those that are not hidden, and texts on the screen stand in code marks.

The photos that a person can go to are, while a photo is open, those that the grid had when it was opened, so only the result where a search text or a condition is set (FILTERBAR-1.2), in their order then, without those that are gone or hidden since. When the photo is closed, too, the place has only the photos of its grid. A photo is restricted, or could be, as BROWSE-28.2 and BROWSE-29.2 say.

The scale of a photo is how many points wide one pixel of it is on the screen. It is zoomed while its scale is above the one that fits (VIEWER-6.1).

## Requirements

### Requirement: VIEWER-1.1 A photo is opened from the grid

WHEN a person double-clicks a photo on a Mac, presses Space or ⌘↓ while a photo is selected on a Mac or an iPad, taps a photo on an iPad, or on an iPhone at a size at which BROWSE-15.1 does not zoom in, or chooses `打開` in its menu (BROWSE-20.7), the app SHALL show that photo alone, at the scale that fits, with its buttons, but in full screen on a Mac without them (VIEWER-7.3), and without its details.

#### Scenario: each way

- **WHEN** `b.png` is opened in one of these ways
- **THEN** it is open, and its details are not

| Device | Way |
|---|---|
| Mac | a double click |
| Mac, iPad | selected by an arrow key, and then Space, or ⌘↓ |
| iPad | a tap |
| iPhone | a tap at the third size, but not at the first |
| all | `打開` in the menu |

- **AND** a click on a Mac opens nothing, and neither does Space while no photo is selected

### Requirement: VIEWER-2.2 Back to the grid

WHEN a person presses the back button, or on a Mac or an iPad ⌘[, ⌘↑, Space, or Esc, or on a Mac double-clicks the photo, the app SHALL close it and show the place where it was opened, with the photo that was open last on the screen, or, where the place does not have it any more, the nearest one after it that it has, or before it where there is none after, and selected on a Mac, and on an iPad where a photo was selected before; except that Esc SHALL only leave full screen WHERE the photo was open before that began; and WHILE a photo is open, SHALL have it on the screen of the grid behind it, so that a drag down shows it there (VIEWER-19.1).

#### Scenario: after going on

- **WHEN** `a.png`, `b.png`, and `c.png` are in `旅行`, `a.png` is opened there, the person goes on to `b.png`, and closes it in each of the ways
- **THEN** the app shows `旅行` with `b.png` on the screen, on a Mac selected, and on an iPhone not
- **AND** ⌘[ once more goes back to the place before `旅行`

#### Scenario: a photo that is no longer found

- **WHEN** `a.png`, `b.png`, and `c.png` have the title `海邊`, `海邊` is entered in the search field, `b.png` is opened, another device takes its title away, and the library is refreshed
- **THEN** `b.png` is still open, and once it is closed, the grid has `a.png` and `c.png`, with `c.png` on the screen

#### Scenario: Esc in full screen

- **WHEN** a photo is open, full screen begins, and Esc is pressed twice
- **THEN** the first leaves full screen, with the photo open, and the second closes it

#### Scenario: Esc for a photo that was opened in full screen

- **WHEN** full screen begins with the grid, `a.png` is opened, the person goes on to `b.png`, and Esc is pressed
- **THEN** the grid is there with `b.png` on the screen, still in full screen
- **AND** where the person opens a photo in full screen, leaves that and goes back into it with the photo open, Esc leaves full screen, with the photo open

### Requirement: VIEWER-3.1 The previous and the next photo

WHEN a person presses ← or →, or swipes, while a photo is open, the app SHALL show the one before or after it among those that they can go to, at the scale that fits, once for each time, also where the last one was not drawn yet, and at an end SHALL stay; and WHEN a refresh ends meanwhile, SHALL leave the order, the scale, and whether a video plays as they are, and put no new photo into the order.

#### Scenario: from end to end

- **WHEN** `旅行/a.png`, `旅行/b.png`, `旅行/c.png`, and `z.png` are sorted by filename, `旅行/b.png` is opened in `旅行`, and → is pressed three times at once, and then ← five times
- **THEN** `旅行/c.png` is open, and then `旅行/a.png`, and at no moment `z.png`

#### Scenario: in a result

- **WHEN** `a.png`, `海邊1.png`, `山.png`, and `海邊2.png` are sorted by filename, `海邊` is entered in the search field, `海邊1.png` is opened, and → is pressed twice, and then ← twice
- **THEN** `海邊2.png` is open, and then `海邊1.png`

#### Scenario: a photo that arrives

- **WHEN** `a.png` and `c.png` are sorted by filename, `a.png` is open, `b.png` is added, the library is refreshed, and → is pressed
- **THEN** `c.png` is open
- **AND** once the photo is closed, the grid has all three

### Requirement: VIEWER-4.1 A photo that goes while it is open

WHEN the open photo is not among the shown ones any more, the app SHALL show at once the next one that a person can go to, or the one before where there is none, or the grid where there is neither, and SHALL say, until the person opens or goes on to a photo, closes it, goes to another place, or turns the switch off, and before anything that BROWSE-26.2 tells, `「隱藏私密照片」是打開的，所以不再顯示剛才那張照片。` where it is hidden, and else that the photo `已經不在原來的地方` and may have been moved, renamed, or deleted; and WHILE no photo of the library may be shown (BROWSE-29.2), the app SHALL have none open.

#### Scenario: gone, and hidden

- **WHEN** `a.png`, `b.png`, and `c.png` are sorted by filename, `b.png` is open, something of the table happens, and the library is refreshed
- **THEN** `c.png` is open, with the text of the row

| What happens | The text has |
|---|---|
| another program deletes `b.png` | `已經不在原來的地方` |
| another program renames it to `d.png` | `已經不在原來的地方` |
| restricted photos are hidden, and another device gives it a restricted tag | `隱藏私密照片`, and not `b.png` |

- **AND** where it was `c.png` that went, `b.png` is open, and where it was the only photo that may be shown, the grid is there with the text

#### Scenario: the switch

- **WHEN** `b.png`, which has a restricted tag, is open while restricted photos are shown, and the switch is turned on
- **THEN** `c.png` is open at once, with that text, and the text is gone after →, and also once the switch is turned off again

#### Scenario: a library that goes away

- **WHEN** a photo is open, `_photocase` is moved away, and the library is refreshed
- **THEN** the photo is still open where restricted photos are not hidden, and is closed where they are

### Requirement: VIEWER-5.1 A restricted photo is at no moment on the screen

WHILE restricted photos are hidden, the app SHALL have nothing of a photo that is hidden, or that could be restricted, in the open photo, those beside it, the row of small pictures, the details, or a number, also while a person goes on quickly, and where the library restricts a tag, SHALL draw the file of an open photo, or of one beside it, only where it is still the file that the last list tells of, and never that of a pending photo without a record (PHOTOLIST-22.1), which could carry such a tag. Where the open one's is there and may not be drawn, the app SHALL say `正在讀取` and refresh the library, once each time that the photo is opened or gone to, and where it may not be drawn after that either, SHALL say that it cannot be read now (`現在讀不到`), and offer to refresh again.

#### Scenario: going on quickly

- **WHEN** of 20 photos every third one has a restricted tag, restricted photos are hidden, the first one that is shown is opened, → is pressed 30 times at once, and the switch was turned on before, or is turned on in the middle of it
- **THEN** at no moment from then on has the open photo, the one before or after it, or the row a restricted one

#### Scenario: a photo that carries a restricted tag

- **WHEN** restricted photos are hidden, `b.jpg` carries the restricted tag, is not downloaded, and has no record, so that the grid shows a symbol for it, and it is opened
- **THEN** the app says that it is being downloaded, and then `正在讀取` until the refresh after that has ended, and at no moment shows the photo itself
- **AND** then the next one is open, with the text of VIEWER-4.1
- **AND** where another program downloaded it after the last refresh, it is not shown beside `a.png` either, and when it is gone to, the app says `正在讀取`, and then the next one is open, without being asked
- **AND** where it was opened before the switch was turned on, and was drawn already while that refresh runs, the app draws it no longer from the moment on in which the switch is turned on

#### Scenario: another photo in the place of an open one

- **WHEN** restricted photos are hidden, `a.png` is shown and `b.png` is not, another program deletes `a.png` and renames `b.png` to `a.png`, and `a.png` is opened before a refresh
- **THEN** at no moment does the app draw that file, and it says `正在讀取` until the refresh that it begins has ended
- **AND** where `c.png` is opened instead, the app does not draw that file beside it either
- **AND** it is the same where `a.png` was drawn before, the person went on, `b.png` took its place only then, and they go back to it

#### Scenario: a photo that cannot be read

- **WHEN** restricted photos are hidden, `b.png` has no record, and the app has no right to read it, and it is opened
- **THEN** the app never draws it, refreshes the library once, and says `現在讀不到`

### Requirement: VIEWER-6.1 How large a photo can be

The app SHALL show a photo, and a video, at first at the scale at which all of it fits into the window, but at most at 1, SHALL let no way of zooming end below that scale or above 2, and SHALL zoom as the table says.

| Way | Scale |
|---|---|
| a double tap on an iPhone or an iPad on a photo that is not zoomed | the one at which it fills the window, at least twice the one that fits, and at most 2 |
| a double tap on a zoomed one | the one that fits |
| Z on a photo that is not zoomed | 100%: one pixel of the photo on one of the screen, where that is larger |
| Z on a zoomed one | the one that fits |
| ⌘+, ⌘− | half as large again, and back |

#### Scenario: on an iPhone

- **WHEN** a photo is shown in a window of 402 x 874 points, and is tapped twice
- **THEN** its scales are

| Photo in pixels | Fits at | After the double tap |
|---|---|---|
| 3000 x 4000 | 0.134 | 2 times as large |
| 3000 x 3000 | 0.134 | 2.17 times |
| 4000 x 3000 | 0.1005 | 2.90 times |
| 1000 x 5000 | 0.1748 | 2.30 times |
| 240 x 160 | 1 | 2 times |

- **AND** after another double tap each has the first one again

#### Scenario: on a Mac

- **WHEN** a photo of 4000 x 3000 pixels is shown in a window of 1000 x 750 points on a screen with two pixels for each point
- **THEN** it has the scale 0.25, after Z 0.5, and after Z again 0.25
- **AND** after ⌘+ it has 0.375, after ⌘− 0.25, after ⌘− once more still 0.25, and after ⌘+ ten times 2

#### Scenario: another photo, and another window

- **WHEN** a photo is zoomed, and the person goes on to the next one, or back
- **THEN** each has the scale that fits it
- **AND** where the window gets another size, a photo that was not zoomed fits the new one, and a zoomed one keeps its scale, or gets the one that fits where that is larger

### Requirement: VIEWER-7.3 Only the photo

WHEN a person taps the open photo on an iPhone or an iPad, the app SHALL hide its buttons and the row of small pictures, and show them again with the next tap, and WHILE the window is in full screen on a Mac, also where it was before the photo was opened, SHALL show only the photo, and over it nothing but what the pointer brings (VIEWER-44.1, VIEWER-45.1), the controls of a video (VIEWER-41.2), and what the app says of a file that it cannot show or that comes (VIEWER-12.1, VIEWER-13.2), in both cases on black; a tap SHALL change neither the scale nor whether a video plays, and SHALL never hide the buttons of a zoomed photo.

#### Scenario: taps

- **WHEN** a photo is tapped, then zoomed, and tapped twice, a second apart
- **THEN** its buttons are hidden, are there after the first of the two taps, and stay after the second, and the photo stays zoomed
- **AND** they are there again when a photo is opened the next time

#### Scenario: full screen

- **WHEN** a photo is open on a Mac, the window goes into full screen, and → is pressed
- **THEN** the next photo is there without buttons, row, or details
- **AND** `資訊` and `顯示縮圖列` cannot be used there
- **AND** out of full screen, the buttons are there, and the details where they were open before
- **AND** a photo that is opened in a window that is in full screen already is alone too
- **AND** where the pointer moves in the middle of it, only the controls of a video come

### Requirement: VIEWER-8.1 What the details say

WHILE the details are open, the app SHALL list what is known of the open photo under these names and in this order, SHALL leave out a line of the second kind of which nothing is known, and SHALL say, in the place of the title, the description, the rating, the tags, and the source, that they cannot be read now (`現在讀不到`) where the photo's record is not known (PHOTOLIST-37.3).

| Line | What it says | Without it |
|---|---|---|
| `標題`, `描述` | the text | `沒有標題`, `沒有描述` |
| `日期` | the day and the time taken, and `檔案的修改時間` where they are only that | left out |
| `星等` | the number of stars | `沒有評分` |
| `標籤` | the tags, each by its name with the category it is in | `還沒有標籤` |
| `來源` | the text, or the host of a web address | `沒有來源` |
| `資料夾` | its path, or `照片庫` | |
| `檔名` | the filename | |
| `大小`, `尺寸`, `長度`, `相機` | the size as the Finder writes it; the width and the height in pixels; how long a video is; the camera | left out |

#### Scenario: a photo with everything, and one with nothing

- **WHEN** `旅行/a.png`, of 80 x 60 pixels and 2,000,000 bytes, was taken on 2026-08-14 at 23:30 and has the title `清水寺`, the description `雨後`, the rating 4, the tags `地點|京都` and `海邊`, and the source `https://example.com/works/1`, and `b.png`, a photo of 80 x 60 pixels that states no date, has no record
- **THEN** the details are

| Line | `旅行/a.png` | `b.png` |
|---|---|---|
| `標題` | `清水寺` | `沒有標題` |
| `描述` | `雨後` | `沒有描述` |
| `日期` | with `2026年8月14日` and the time | with `檔案的修改時間` |
| `星等` | `4` | `沒有評分` |
| `標籤` | `京都` in `地點`, `海邊` | `還沒有標籤` |
| `來源` | `example.com` | `沒有來源` |
| `資料夾` | `旅行` | `照片庫` |
| `檔名` | `a.png` | `b.png` |
| `大小` | `2 MB` | its size |
| `尺寸` | `80 × 60` | `80 × 60` |

- **AND** a video has the line `長度`, such as `0:01`, and a photo that is not downloaded and that no device has read has none of `日期`, `尺寸`, `長度`, and `相機`

#### Scenario: a record that is not known

- **WHEN** restricted photos are not hidden, `旅行/_photocase.json` cannot be read, and `旅行/a.png` is open with its details
- **THEN** its five lines of the record have `現在讀不到`, and the others are as before

### Requirement: VIEWER-9.1 The details stay, and lead on

WHEN a person presses ⓘ or ⌘I, the app SHALL open or close the details, which SHALL stay open from photo to photo until the photo is closed, and SHALL have each change that a refresh brings; WHEN they press a tag or the folder there, SHALL close the photo and show that place, from which they can go back; and WHERE the source is a web address of `http` or `https`, SHALL offer to open it (`打開來源網址`), and no other source.

#### Scenario: from photo to photo

- **WHEN** the details of `a.png` are open, and → is pressed
- **THEN** they are open, and say what is known of `b.png`
- **AND** once another device's record gives `b.png` the rating 5, and the library is refreshed, they say `5`

#### Scenario: a tag and a folder

- **WHEN** `旅行/a.png` with the tag `地點|京都` is opened in All Photos, and the tag, or the folder, is pressed in its details
- **THEN** the app shows `地點|京都`, or `旅行`, without an open photo, and goes back to All Photos when the person asks for it

#### Scenario: sources

- **WHEN** the source is one of these
- **THEN** the app offers to open it, or not

| Source | Offered |
|---|---|
| `https://example.com/a?b=c` | yes |
| `HTTP://example.com` | yes |
| `example.com/a` | no |
| `file:///etc/hosts` | no |
| `javascript:alert(1)` | no |
| `向阿姨借的相簿` | no |

### Requirement: VIEWER-10.1 How each file is shown

The app SHALL show the file of an open photo as its row says, with its thumbnail until it is drawn, and again where a refresh finds that the file has changed.

| File | How |
|---|---|
| a photo, a raw | the picture of the original file |
| an animated image | plays, without controls |
| a video that the system plays | played by the system's player |
| a WebM | played by the system's web engine |

#### Scenario: each kind

- **WHEN** `a.png`, the animated `b.gif`, `c.webp`, and `d.png`, `e.mov`, and `f.webm` are opened one after another
- **THEN** the first is shown as a picture, the next three are played, `e.mov` has the system's player, and `f.webm` the web engine, each with its own file

#### Scenario: a file that is replaced

- **WHEN** `a.png` is open, another program writes another picture into it, and the library is refreshed
- **THEN** the app draws the file again, and `a.png` stays open

### Requirement: VIEWER-11.1 Videos play when they are opened

WHEN a video is opened, or gone to, the app SHALL play it from the start, on an iPhone and an iPad without sound until the person turns it on, which holds until the photo is closed, SHALL stop the one that was open before, and WHEN they press ⌥Space, SHALL pause it or play on.

#### Scenario: sound

- **WHEN** `a.mov` is opened, → is pressed after the sound was turned on, so that `b.mov` is open, and the photo is closed and `a.mov` opened again
- **THEN** on an iPhone and an iPad the first plays without sound, `b.mov` with it, and the last without it, and on a Mac all three with it

#### Scenario: pausing

- **WHEN** ⌥Space is pressed twice while `a.mov` plays, and once while `c.png` is open
- **THEN** the video pauses and plays on, and nothing happens to the photo

### Requirement: VIEWER-12.1 A file that cannot be shown says why

IF the system cannot show an open photo or play an open video, or fails at it, or its file is not where the photo list says, THEN the app SHALL say why in the words of the table, with the thumbnail behind it where there is one, and SHALL offer what the table says.

| Why | The text has | Offered |
|---|---|---|
| the system does not know the format | `不支援`, and the format, such as `MKV` | another app |
| it does not know the way in which the video is encoded | `不支援`, and its name: `VP9`, `VP8`, `AV1`, or `HEVC`, and otherwise the four characters that the file has | another app |
| the file is damaged | `檔案壞了` | another app |
| the player or the web engine fails | `播不了` | another app |
| the file is not there | `找不到這個檔案`, and its path in the library | to refresh the library |

#### Scenario: each reason

- **WHEN** `clip.mkv`, `vp9.mp4`, `hev1.mp4`, a JPEG and an MP4 whose bytes are neither, and a WebM at which the web engine fails are opened
- **THEN** the texts are those of the first row with `MKV`, the second with `VP9` and with `HEVC`, the third twice, and the fourth, and each is offered to another app

#### Scenario: deleted since the last refresh

- **WHEN** another program deletes `旅行/b.png`, and it is opened on an iPad
- **THEN** the app says `找不到這個檔案` and `旅行/b.png`
- **AND** once the library is refreshed, the next photo is open (VIEWER-4.1)

### Requirement: VIEWER-13.2 A photo that is not downloaded is fetched

WHEN the open photo is in a cloud drive and not downloaded, the app SHALL download it, unless its format is one that the app cannot show (VIEWER-12.1), and no other photo, SHALL show meanwhile that it does (`正在下載`), with the file's size, SHALL then show it, SHALL give the download up when the person goes on or closes the photo, unless a change of the photo waits for it (EDITING-10.1), and IF the drive cannot fetch it, THEN SHALL say so, with `連上網路`, and offer to try again; and WHEN the open photo is there and still pending (PHOTOLIST-24.1), SHALL refresh the library, once each time that it is opened or gone to.

#### Scenario: a video in the cloud

- **WHEN** `b.mov` is not downloaded and that no device has read, is opened, and arrives
- **THEN** the app says `正在下載` until then, and then plays it, and its details have `長度`
- **AND** where another program downloaded it after the last refresh, its details have `長度` too, without being asked
- **AND** a WebM that is not downloaded is downloaded and played, and an MKV is not downloaded, and the app says `不支援`

#### Scenario: going on

- **WHEN** `a.png`, `b.png`, `c.png`, and `d.png` are not downloaded, `a.png` is opened, and → is pressed twice before anything arrives
- **THEN** `c.png` is being downloaded and nothing else is, and `d.png` was never asked for

#### Scenario: no network

- **WHEN** the drive cannot fetch `a.png`
- **THEN** the app says so with `連上網路`, and shows the photo once the network is back and the person tries again

### Requirement: VIEWER-15.1 The row of small pictures

WHILE a photo is open, the app SHALL have below it a row with the thumbnails of the photos that a person can go to, in their order, with the open one marked, and SHALL show at once the one that they press; on a Mac ⌥S SHALL show and hide the row, which is hidden at first.

#### Scenario: a jump

- **WHEN** 30 photos are sorted by filename, the first one is open, and the 20th is pressed in the row
- **THEN** the 20th is open, at the scale that fits, and → goes to the 21st

#### Scenario: on a Mac

- **WHEN** a photo is opened on a Mac, ⌥S is pressed, the photo is closed, and another one is opened
- **THEN** the row is hidden at first, and is there after ⌥S and also for the second photo

### Requirement: VIEWER-16.2 The commands of an open photo

The app SHALL have, beside those of BROWSE-33.3 and with the same texts for the pointer and for assistive technology, the commands below, which SHALL be of use only where their row says, and SHALL offer for the open photo what the menu on it in the grid has (BROWSE-20.7), without `打開`, and always with `在資料夾中顯示`.

| Command | Key | Of use while |
|---|---|---|
| `打開照片` | ⌘↓ | no photo is open, and one is selected |
| `上一張`, `下一張` | ←, → | a photo is open that has one before, or after, it |
| `資訊` | ⌘I | a photo is open, and not in full screen |
| `放大照片`, `縮小照片`, in the place of `放大縮圖` and `縮小縮圖` | ⌘+, ⌘− | a photo is open whose scale can grow, or shrink |
| `符合視窗／原始大小` | Z | a photo is open and drawn |
| `播放／暫停` | ⌥Space | a video is open that can be played |
| `倒轉 5 秒`, `快轉 5 秒`, with the number that the person has chosen (VIEWER-42.1) | ⌥←, ⌥→ | a video is open that can be played |
| `循環播放`, a switch (VIEWER-43.1) | ⌥L | a video is open that can be played |
| `顯示縮圖列` | ⌥S | a photo is open on a Mac, and not in full screen |

#### Scenario: what each says

- **WHEN** no library is open, a library is open, and a video in it is open between two photos
- **THEN** each command has its name, its key, and a text that is more than its name and has the key, and can be used only where its row says

#### Scenario: the menu

- **WHEN** `旅行/a.png` is open in `旅行` on a Mac, and `在資料夾中顯示` is chosen
- **THEN** the menu had `拷貝`, `分享…`, `加入喜好項目`, `用其他 App 打開`, `在 Finder 中顯示`, `在資料夾中顯示`, and `設為私密`, each with the file, and the photo is closed and selected in `旅行`

### Requirement: VIEWER-18.2 (manual) A photo grows out of its place and back into it

WHEN a photo is opened from the grid, or closed, the app SHALL let it grow out of its thumbnail, or shrink into that of the photo that was open last, with no other photo, no empty screen, and no jump in between, WHILE the grid fades out behind it, or in again, together with what covers it behind the title and the buttons on a Mac (VIEWER-31.1), and SHALL do neither, and only fade, WHILE the system asks for less motion, and where the grid has no thumbnail of it on the screen.

#### Scenario: opening and closing

- **WHEN** photos of three shapes are opened and closed by the back button in the simulator of an iPhone and an iPad, and the screen is recorded (`Tests/Manual/viewer.md`)
- **THEN** each is in its place after 0.25 to 0.4 seconds, and back in its cell after 0.2 to 0.3, and never goes past the end
- **AND** a photo that was gone to since, and whose cell was not on the screen, shrinks into its own cell

#### Scenario: on a Mac

- **WHEN** a person does the same on a Mac, opening with a double click and with Space, and closing with a double click, Esc, and the back button
- **THEN** it is the same, and a second double click or key that comes on the way there or back is not lost

### Requirement: VIEWER-19.1 (manual) What the fingers do

WHILE a photo or a video is open, the app SHALL follow the fingers as the table says, on an iPhone, on an iPad, and, for the rows that name it, on the trackpad of a Mac.

| Movement | What happens |
|---|---|
| two fingers move apart, or a double tap; also on a Mac by pinching | the photo grows in proportion around the point under them, which stays under them |
| let go below the scale that fits, or above 2 | it glides back to that scale |
| rest on a zoomed photo | it has the detail of its file, a second later at the latest, also a photo of 100 megapixels, for which nothing stops |
| a drag on a zoomed photo; also on a Mac | it moves with the finger, never closes, never opens the details, and never goes on to another photo |
| a new drag that begins while a zoomed photo rests at its left or right edge | goes on to the photo there |
| a swipe to the side on one that is not zoomed; also with two fingers on a Mac | the photo follows the finger, with a gap to the next one; it goes on past half the width or with a flick, and else glides back; a second flick before it rests counts too; from the left edge of the screen it is the previous photo, not the way back |
| a drag down on one that is not zoomed | the photo follows the finger from 10 points on and shrinks a little, with the grid behind it; let go, it goes back into its cell; pushed up again by 6 points or more before that, it stays open |
| a drag up on an iPhone, and down again | opens the details, and closes them |
| a drag to the side on the row of small pictures | the photo in the middle of the row is the open one, at once |

#### Scenario: each movement

- **WHEN** the steps of `Tests/Manual/viewer.md` are done in the simulators, with a photo and with a video, and the screen is recorded
- **THEN** each row holds in the frames, and the point under the fingers is never more than 8 points away from them while a photo is zoomed
- **AND** a photo of 6000 x 4000 pixels with black and white lines, each one pixel wide, has the single lines in a screenshot at the largest scale

### Requirement: VIEWER-21.2 (manual) Every video has the same controls

WHILE a video is open, the app SHALL give it the controls of the table, which are the app's own and the same for every video, on every device, and in and out of full screen, SHALL have them low over the video, all of them on the screen, at the same size, and of use also while it is zoomed, SHALL let a video that begins again at its end (VIEWER-43.1) do so without a stop that a person sees, SHALL play on while it is zoomed, moved, or the details open, SHALL let the page in which a WebM plays load and run nothing but that file, and SHALL let nothing of a video be seen or heard once its photo is not open any more, or outside the app: no picture in picture, no AirPlay, and no name or picture on the lock screen.

| Row | From left to right |
|---|---|
| the upper one | the loudspeaker (`打開聲音` or `關掉聲音`) at the left; in the middle `倒轉`, `播放` or `暫停`, and `快轉`, the first and the last with the number of seconds in their symbol; at the right `循環播放`, which shows whether it is on |
| the lower one | the time, the line (`位置`), and the time that is left |

#### Scenario: a MOV, an MP4, and a WebM

- **WHEN** each is opened on a Mac, in a window and in full screen, and on an iPhone and an iPad
- **THEN** each has the same controls, and none has a control of the system's

#### Scenario: from the end to the start

- **WHEN** a video with a counter in its picture plays past its end with `循環播放` on, and the screen is recorded
- **THEN** no picture stands for longer than 0.1 seconds there, and the controls do not come by themselves

#### Scenario: zoomed

- **WHEN** a MOV and a WebM are opened on a Mac, an iPhone, and an iPad, zoomed, and paused and moved on by their controls
- **THEN** the pictures go on in every frame until the pause, and the controls are as large as before and all of them on the screen

#### Scenario: a WebM with a hostile name

- **WHEN** a WebM is opened whose filename has a tag of HTML with an address on this machine in it (`Tests/Manual/viewer.md`)
- **THEN** it plays, and nobody asks for that address
- **AND** nobody does either where a file with the name of a WebM is a page of HTML that shows a picture from that address, which the app says it cannot play

### Requirement: VIEWER-41.2 When the controls of a video are there

WHILE a video that can be played is open on a Mac, in and out of full screen, the app SHALL show its controls once the pointer moves over the photo, in full screen only away from both side edges (VIEWER-44.1), or a person uses `播放／暫停`, `倒轉`, `快轉`, or `循環播放`, and SHALL hide them, in full screen together with the pointer until that moves again, 3 seconds after the last of these, also where the video is paused, but not WHILE the pointer is on them, a menu of theirs is open, a button of theirs has the keys, or VoiceOver is on; WHEN the video comes to its end and does not begin again, or the system stops it, SHALL show them without being asked, until it plays on or another photo is open; and on an iPhone and an iPad SHALL show and hide them with the other buttons (VIEWER-7.3).

#### Scenario: the pointer

- **WHEN** a MOV, and then a WebM, is opened on a Mac, once in a window and once in full screen, the pointer moves over it, moves again 2 seconds later, and then stands still
- **THEN** the controls are not there at first, are there from the first movement on, and are gone 3 seconds after the second one
- **AND** it is the same where the video is paused
- **AND** where the pointer stands still on the controls, or a menu of theirs is open, they stay, and are gone 3 seconds after it has left them, or the menu is closed

#### Scenario: a video that has ended

- **WHEN** `循環播放` is off, a video plays to its end in full screen, and nobody moves the pointer
- **THEN** the controls come, with `播放`, and are still there a minute later
- **AND** they are gone 3 seconds after ⌥Space, which plays the video from the start

#### Scenario: with a key

- **WHEN** ⌥→ or ⌥L is pressed while the pointer stands still
- **THEN** the controls are there for 3 seconds

### Requirement: VIEWER-42.1 Some seconds back and on

WHEN a person uses `倒轉` or `快轉`, the app SHALL go back or on in the video by the seconds that they have chosen, for each press from where the one before it leads, but not past the start or the end, and SHALL leave it paused or playing, but where one that plays comes to its end by this, SHALL do what VIEWER-43.1 says; SHALL go on without an end where the length is not known, and do nothing where the video cannot be played yet; and SHALL let them choose 5, 10, 15, or 30 seconds, 5 at first, in the menu that a right click or a long press on either button opens, for both buttons and every video, and show the number in both.

#### Scenario: from several places

- **WHEN** a video of 60 seconds is where the row says, and a button for 5 seconds is pressed
- **THEN** it is then as the row says

| Where | `循環播放` | Pressed | Then |
|---|---|---|---|
| at 20, plays | on | `快轉` | at 25, plays |
| at 20, paused | on | `倒轉` | at 15, paused |
| at 20, plays | on | `快轉`, four times at once | at 40, plays |
| at 3, plays | on | `倒轉` | at 0, plays |
| at 57, plays | on | `快轉` | at 0, plays |
| at 57, plays | off | `快轉` | at its end, and stops there, with its controls (VIEWER-41.2) |
| at 57, paused | on | `快轉` | at its end, paused |
| at its end, stopped | off | `倒轉` | at 55, paused |

#### Scenario: other seconds

- **WHEN** 15 is chosen in the menu of `快轉`, and → is pressed, so that another video is open
- **THEN** both buttons and both commands say 15, and go 15 seconds, also in that video, and after the app was started again

### Requirement: VIEWER-43.1 A video begins again at its end

WHILE `循環播放` is on, as it is at first, the app SHALL play each video on from its start when it comes to its end, and WHILE it is off, SHALL stop it there, with its last picture, and play it from the start when a person plays it on; and WHEN they turn it on or off, SHALL change nothing else in the video, and keep this for every video (BROWSE-3.10).

#### Scenario: on, and off

- **WHEN** `a.mov` plays, ⌥L is pressed, and → is pressed, so that `b.webm` is open
- **THEN** `a.mov` plays on, and `b.webm` stops at its end, and so does each video after the app was started again, until `循環播放` is turned on

### Requirement: VIEWER-44.1 An arrow at the edge of a full screen

WHILE a photo is open in full screen on a Mac, the app SHALL show at the left edge the button `上一張`, or at the right edge the button `下一張`, for as long as the pointer is within 100 points of that edge, but not where no photo is there to go to, and never both; and SHALL not show the controls of a video for a pointer that moves there.

#### Scenario: from edge to edge

- **WHEN** `a.png`, `b.png`, and `c.png` are sorted by filename, `a.png` is open in full screen, and the pointer goes to the left edge, to the right one, and rests there while `下一張` is pressed twice
- **THEN** nothing is at the left edge, `下一張` is at the right one, also over `b.png`, and is gone over `c.png`
- **AND** over `b.png` only `上一張` is there while the pointer is at the left edge, and neither once it has left it

#### Scenario: over a video

- **WHEN** a video is open in full screen, and the pointer moves at the left edge, and then in the middle
- **THEN** its controls come only then

### Requirement: VIEWER-45.1 (manual) The bar above a full screen

WHILE a photo is open in full screen on a Mac, the app SHALL show the bar of the window (VIEWER-22.3) over the photo, which stays where it is, together with the menu bar of the system once the pointer is at the upper edge, and SHALL hide it with that once the pointer has left them, or a menu of theirs is closed; and SHALL have `資訊` in it, but grey, since the details are not there in full screen (VIEWER-7.3). WHEN the window leaves full screen, it SHALL have the size and the place that it had before, each time.

#### Scenario: up, and down again

- **WHEN** a photo, and then a video, is open in full screen on a Mac, and the pointer goes to the upper edge, presses the heart, and goes back to the middle
- **THEN** the bar comes with the menu bar, with the name, back, `分享…`, the heart, `資訊`, and `更多`, the photo has a heart and has not moved, and then both bars are gone

#### Scenario: there and back

- **WHEN** a photo is open in a window on a Mac, and the window goes into full screen and out of it three times
- **THEN** it is as large as at first, and where it was

### Requirement: VIEWER-22.3 (manual) An open photo for everybody

The app SHALL let the text of the details and of the messages of an open photo grow with the size that the person has set, SHALL name each button, the photo, and each picture of the row for assistive technology, SHALL show for each button that is only an icon its text under the resting pointer, and SHALL have the commands of an open photo in these places.

| Place | Commands |
|---|---|
| above the photo on a Mac | its name (BROWSE-18.4), back, `分享…`, `加入喜好項目` (EDITING-20.1), `資訊`, and `更多`, a menu with the rest of what VIEWER-16.2 offers |
| beside it on a Mac | `上一張`, `下一張` |
| below it on a Mac | the row of small pictures |
| above the photo on an iPhone and an iPad | back at the left, the day and the time in the middle (VIEWER-35.1), and at the right `更多` |
| below it there | the row of small pictures, and under it a bar with `分享…` at the left, and `加入喜好項目`, `資訊`, and `標籤` (VIEWER-36.1) together in the middle |
| the menu bar of a Mac, and the list of an iPad while ⌘ is held | every command of VIEWER-16.2 |

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/viewer.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each is as the requirement says, and at the largest size of text no line of the details is cut off

### Requirement: VIEWER-23.1 Why a photo counts as restricted that only looks like one

WHILE restricted photos are not hidden, and the details are open of a photo that would be hidden only because it looks like a photo with a restricted tag (SEARCH-16.2), also where it could be that photo itself (RECORDS-25.4), the app SHALL say so in the details, with the path and the restricted tag that come first there (PHOTOLIST-39.2), as in `這張照片的大小和時間跟「旅行/a.png」一樣，那張有私密標籤「分級 › 限制級」，所以這張也當成私密照片。`, SHALL offer `這張不是私密照片` there, and SHALL do neither in another place, nor anywhere WHILE restricted photos are hidden.

#### Scenario: copies of a restricted photo and of another one

- **WHEN** a library restricts `分級|限制級`, `旅行/a.png` has this tag, `b.png` is a copy of it, `龍/e.png` one that has the tag itself, `旅行/c.png` has the tag `地點|京都`, `d.png` is a copy of that one, restricted photos are not hidden, and each of the five is opened
- **THEN** only the details of `b.png` have such a text, with `旅行/a.png` and `分級 › 限制級`, and `這張不是私密照片`, and only while they are open
- **AND** once restricted photos are hidden, the grid has only `旅行/c.png` and `d.png`, and nothing on the screen has the name of `b.png` or says that there is such a photo

### Requirement: VIEWER-24.1 A person says that a photo is not restricted

WHEN a person presses `這張不是私密照片`, the app SHALL save as a change of this photo alone, which EDITING-10.1 lets wait as any other, that a person has said that it is not restricted (RECORDS-49.1), SHALL hide the photo, for as long as this is said of it, neither for what it looks like nor for what it could be (RECORDS-25.4), and where it cannot save this, SHALL keep it, SHALL say that it is not saved yet (`還沒有存好`), but not WHILE restricted photos are hidden, and SHALL save it after the next refresh that succeeds.

#### Scenario: a copy that is to show

- **WHEN** the person presses it in the details of `b.png`, as in VIEWER-23.1
- **THEN** the photo is still open, its details have neither the text nor the button any more, and its record says it, and that of `旅行/a.png` does not
- **AND** once restricted photos are hidden, the grid has every photo but `旅行/a.png` and `龍/e.png`, also after the app was started again

#### Scenario: a photo that could be the restricted one

- **WHEN** `旅行/a.png`, which has the tag `分級|限制級`, is moved to `龍/b.png` in Finder, a copy of it is at `秘密/d.png`, the library is refreshed, the person presses it in the details of `秘密/d.png`, which name `旅行/a.png`, and hides restricted photos
- **THEN** `秘密/d.png` is shown, and `龍/b.png` is not

#### Scenario: a photo that nobody has read

- **WHEN** `b.jpg`, a copy of `a.jpg`, carries the restricted tag `海邊` as that one does, has no record, and is not downloaded, the person presses it, and the photo arrives
- **THEN** nothing was written before it arrived, and then its record has the tag and says that the photo is not restricted
- **AND** once restricted photos are hidden, neither of the two is shown

#### Scenario: a folder in which nothing can be written

- **WHEN** the copy is `旅行/b.png`, nothing can be written in `旅行` and in `_photocase`, and the person presses it
- **THEN** a text has `還沒有存好`, and none has it once restricted photos are hidden
- **AND** once the folder can be written again, and the library is refreshed, no text has it any more, and the record of `旅行/b.png` says that the photo is not restricted

### Requirement: VIEWER-25.1 The music of another app goes on after a video with sound

WHILE the open video plays with its sound on, on an iPhone or an iPad, the app SHALL have the sound of the device, for which the system stops the music of another app, SHALL then keep it or give it back as the table says, so that this music goes on by itself once it is given back, and SHALL take it at no other time, nor ever on a Mac, where the system plays both.

| What happens then | The sound of the device |
|---|---|
| the video is paused, or comes to its end | the app keeps it |
| another video takes its place, since the person goes on, or since the open one is hidden or gone | the app keeps it until it has looked at the file of that video, and while that one plays; where it is not there yet, or cannot be played, the app gives it back |
| anything else takes its place | the app gives it back |
| the person turns the sound off | the app gives it back |
| the photo is closed, also by a tag or a folder that is pressed in its details, or by another library | the app gives it back |
| the app is not in front any more, also where only the Control Center or an alert of the system is over it | the app gives it back, and has it again once it is in front and the video plays on |

#### Scenario: from one video to the next

- **WHEN** `a.mov`, `b.mov`, `c.png`, and `d.mov` are in the library, `a.mov` is opened on an iPhone or an iPad, its sound is turned on, it is paused and played on, and → is pressed three times
- **THEN** the app has the sound of the device from the moment at which the sound was turned on, also during the pause, and without a gap until `c.png` is open, which gives it back, and has it again once `d.mov` plays
- **AND** it has it no more once the sound is turned off or the photo is closed, and not where `a.mov` is opened again, which plays without sound

#### Scenario: another app is in front

- **WHEN** a MOV or a WebM plays with its sound on, the person goes to another app, or opens only the Control Center, and comes back
- **THEN** the app does not have the sound of the device while it is away, and has it again once it is back
- **AND** where the video was paused before, it has it only once the video plays on

#### Scenario: nothing to hear

- **WHEN** the sound is on, and the open video cannot be played, the next one is still in the cloud, or the only one gets hidden
- **THEN** the app does not have the sound of the device, and in the second case has it once the video has arrived and plays

#### Scenario: a video that goes, and a photo that is closed

- **WHEN** `a.mov` plays with its sound on, and is hidden or deleted, so that `b.webm` or `b.png` is open, or a tag or the folder in its details is pressed, or another library is opened
- **THEN** the app has the sound of the device with `b.webm`, and with nothing else

### Requirement: VIEWER-26.1 (manual) The window's own buttons cover none of the app's

WHILE the app is in a window of an iPad that does not fill the screen, however narrow, the app SHALL keep what stands above an open photo clear of the window's own buttons, as the bars of the system do.

#### Scenario: a window as narrow as an iPhone

- **WHEN** a photo is opened in a window of an iPad that is as narrow as an iPhone, and in one that is half as wide as the screen (`Tests/Manual/viewer.md`)
- **THEN** no part of a button or of the day lies under the window's own buttons, and a finger on the middle of the button that goes back closes the photo

### Requirement: VIEWER-27.1 (manual) A video that the system stops is shown as paused

WHEN the system stops the open video while the app is in front on an iPhone or an iPad, as for headphones that are taken off, an alarm, or an app beside it that takes the sound, the app SHALL show it as paused, so that one press on the button plays it on, with its sound where that is on.

#### Scenario: headphones

- **WHEN** a video plays with its sound on in headphones, and they are taken off (`Tests/Manual/viewer.md`)
- **THEN** the button says `播放`, and one press plays the video on, heard from the phone

### Requirement: VIEWER-28.1 A file beside a photo that hides it

WHILE restricted photos are not hidden, and the details are open of a photo whose record is known and has no restricted tag, but where another file of its item has one (PHOTOLIST-34.1), as the raw or the video beside it can, the app SHALL say so in the details, with the name of the first such file, in the order of the code points of the names, and the first restricted tag of its record, as in `旁邊的「a.CR2」有私密標籤「分級 › 限制級」，所以這張也當成私密照片。`, SHALL offer `拿掉「a.CR2」的這個標籤` there, and SHALL do neither in another place, nor anywhere WHILE restricted photos are hidden, nor for a tag that the person has taken off the photo, until this is saved and the other file has kept the tag.

#### Scenario: a raw with a tag that its photo does not have

- **WHEN** a library restricts `分級|限制級`, `旅行/a.CR2` beside `旅行/a.jpg` has the tags `地點|京都` and `分級|限制級`, `b.CR2` beside `b.jpg` has the tag `地點|京都`, `c.jpg` and `c.CR2` beside it both have `分級|限制級`, restricted photos are not hidden, and each of the three photos is opened
- **THEN** only the details of `旅行/a.jpg` have such a text, with `a.CR2` and `分級 › 限制級`, and `拿掉「a.CR2」的這個標籤`, and only while they are open
- **AND** once restricted photos are hidden, the grid has only `b.jpg`, and nothing on the screen has the name of `a.CR2` or says that there is such a file

#### Scenario: a tag of its own that stays

- **WHEN** another program gave `a.CR2` the tag `分級|限制級`, `a.jpg` beside it gets the tag, too, and a person takes it off `a.jpg` in its details
- **THEN** the raw keeps the tag (RECORDS-57.1), and the details, which said nothing of it before, name `a.CR2` once the change is saved

#### Scenario: a tag that the raw has only from the photo

- **WHEN** `b.jpg` got the tag `分級|限制級` in the app, `b.CR2` beside it has it from there (RECORDS-56.1), and a person takes it off `b.jpg` in its details while nothing can be written in their folder and in `_photocase`
- **THEN** at no moment do the details say anything of `b.CR2`, neither then nor once the folder can be written again and the library is refreshed, which takes the tag off both records

### Requirement: VIEWER-29.1 A person takes the restricted tag off the file beside a photo

WHEN a person presses the button of VIEWER-28.1, the app SHALL take that tag off the record of that file, and change nothing else, as a change of this file that is logged and can be undone as any other (RECORDS-15.3, RECORDS-20.2), SHALL show the photo while restricted ones are hidden where nothing else hides it, and else say in the details what does: the next such tag or file (VIEWER-28.1), or then a photo that it looks like (VIEWER-23.1), and where it cannot save this, SHALL keep it, SHALL say that it is not saved yet (`還沒有存好`), but not WHILE restricted photos are hidden, and SHALL save it after the next refresh that succeeds.

#### Scenario: a raw that was private for no reason

- **WHEN** the person presses it in the details of `旅行/a.jpg`, as in VIEWER-28.1
- **THEN** the photo is still open, its details have neither the text nor the button any more, the record of `旅行/a.CR2` has the tag `地點|京都` alone, `旅行/a.jpg` has no record, and the log has one more change, with one entry, that of `旅行/a.CR2`
- **AND** once restricted photos are hidden, the grid has `旅行/a.jpg`, also after two more refreshes and after the app was started again
- **AND** once this change is undone, `旅行/a.CR2` has both tags, and `旅行/a.jpg` is hidden

#### Scenario: several files, and a photo that it looks like

- **WHEN** a library also restricts `私人`, `a.CR2` beside `a.jpg` has the tags `分級|限制級` and `私人`, `a.mov` has the tag `私人`, `秘密/x.CR2` is a copy of `a.CR2` with the tag `分級|限制級`, and the person presses the button in the details of `a.jpg` three times, and then `這張不是私密照片`
- **THEN** the details name `a.CR2` with `分級 › 限制級`, `a.CR2` with `私人`, `a.mov` with `私人`, and `秘密/x.CR2` (VIEWER-23.1), one after another, and then nothing
- **AND** once restricted photos are hidden, the grid has `a.jpg`

#### Scenario: a folder in which nothing can be written

- **WHEN** nothing can be written in `旅行` and in `_photocase`, and the person presses it
- **THEN** a text has `還沒有存好`, and none has it once restricted photos are hidden, while `旅行/a.jpg` stays hidden
- **AND** once the folder can be written again, and the library is refreshed, no text has it any more, and the record of `旅行/a.CR2` has the tag `地點|京都` alone

### Requirement: VIEWER-30.1 A person says that a photo is the one that is missing

WHERE the open photo looks like another one only because it could be that photo after another program changed it (PHOTOLIST-41.1), the app SHALL say this in the text of VIEWER-23.1 instead of the size and the time, as in `這張照片可能是「旅行/a.jpg」改過的樣子，那張有私密標籤「分級 › 限制級」，所以這張也當成私密照片。`. WHERE the photo that this text names is missing, the app SHALL offer `這就是那張照片` beside the other button, and WHEN a person presses it, SHALL save as a change of the open photo that it has, besides its own tags, those of the record that waits, and of the title, the description, the rating, and the source each the one of the two that was changed later (RECORDS-61.1), and SHALL keep this and say so as VIEWER-24.1 does where it cannot save it.

#### Scenario: a restricted photo that is cropped and gets another name

- **WHEN** a library restricts `分級|限制級`, `旅行/a.jpg` has this tag, the tag `地點|京都`, a title, and the rating 4, another program crops it, it is moved to `龍/b.jpg` in Finder, the library is refreshed, and the details of `龍/b.jpg` are opened
- **THEN** they have such a text, with `旅行/a.jpg` and `分級 › 限制級`, and both buttons
- **AND** once restricted photos are hidden, nothing on the screen has the name of the photo or either button

#### Scenario: a person says that it is that photo

- **WHEN** the person gives `龍/b.jpg` the tag `海邊` and the title `音羽山`, the library is refreshed, which leaves the text and the buttons there, and the person presses `這就是那張照片`
- **THEN** both are gone, and the record of `龍/b.jpg` has the three tags, the title `音羽山`, and the rating 4
- **AND** where nothing can be written in `龍` and in `_photocase` then, a text has `還沒有存好`, and it is the same once they can be written again and the library is refreshed
- **AND** once restricted photos are hidden, the photo is not shown, also after the app was started again

#### Scenario: a copy of a restricted photo

- **WHEN** the details of `b.png` are opened, as in VIEWER-23.1
- **THEN** they do not have `這就是那張照片`
- **AND** once `旅行/a.png` is deleted, `龍/f.png` is another copy of it, and the library is refreshed, they have it, beside the text of VIEWER-23.1

### Requirement: VIEWER-31.1 (manual) Nothing of the grid is behind the bar of an open photo

WHILE a photo is open on a Mac, and not in full screen, the app SHALL have the colour of the window behind the title and the buttons above the photo, in place of the band of BROWSE-46.3, as Apple Photos does, and SHALL let nothing of the grid be seen there, however far that is scrolled.

#### Scenario: over a scrolled grid

- **WHEN** a photo is opened on a Mac while other photos are under the bar of the window, in a place from the sidebar and in one that was opened from it (`Tests/Manual/viewer.md`)
- **THEN** nothing of them is seen through the bar until the photo is closed, and then they are there as before

### Requirement: VIEWER-35.1 The day above an open photo

WHILE a photo is open on an iPhone or an iPad, the app SHALL show above it the day on which it was taken, without the year where that is the present one, and under it the time, in the place of its name, SHALL say `檔案的修改時間` in the place of the time where the day is only that (VIEWER-8.1), and `沒有拍攝時間` alone where neither is known, SHALL bring each up to date with a refresh, and SHALL do what `資訊` does when a person presses it (VIEWER-9.1).

#### Scenario: each kind of photo

- **WHEN** it is 2026-12-29, and photos are opened that were taken when the rows say
- **THEN** above each stand the two lines of its row

| Photo | The day | Under it |
|---|---|---|
| taken on 2026-08-14 at 23:30 | `8月14日` | the time, as in the details |
| taken on 2025-08-14 at 23:30 | `2025年8月14日` | the time |
| states no date, and its file was changed on 2026-08-02 | `8月2日` | `檔案的修改時間` |
| is not downloaded, and no device has read it | `沒有拍攝時間` | |

- **AND** once the last one has arrived and is read, its day and its time stand there
- **AND** where one is made private while restricted photos are hidden, its day is at no moment after that on the screen

#### Scenario: a new year

- **WHEN** it is half past midnight on 2027-01-01 where the device is, and the photo of 2026-08-14 is opened
- **THEN** the day is `2026年8月14日`

### Requirement: VIEWER-36.1 `標籤` leads to the tags of an open photo

WHEN a person chooses `標籤` while a photo is open on an iPhone or an iPad, the app SHALL open the details where they are closed, and put the cursor into the field for a tag there (EDITING-4.1), after it has saved a text that was being typed; and SHALL have this command, which has no key, with the same texts for the pointer and for assistive technology as those of BROWSE-33.3, and of use only there, and while the photo's record can be changed.

#### Scenario: from the photo to a new tag

- **WHEN** `a.png` is open on an iPhone, and on an iPad, without its details, `標籤` is chosen, `海邊` is typed, and Return is pressed
- **THEN** the details are open, and the photo has the tag `海邊`
- **AND** where a title was being typed when `標籤` was chosen, the photo has that title, and the person is in the field for a tag

#### Scenario: where it is of no use

- **WHEN** no photo is open, one is open on a Mac, or one is open in a folder whose tag file cannot be read (EDITING-9.1)
- **THEN** `標籤` cannot be chosen, and nothing happens

### Requirement: VIEWER-37.1 (manual) Everything around an open photo has its room

WHILE a photo is open on an iPhone or an iPad, the app SHALL have the controls of a video, and over them its messages, above the row of small pictures, as in Apple Photos, SHALL, on an iPhone held upright, keep the bar with `分享…` at the bottom of the screen over the open details, with `資訊` marked, but not while a person types there, SHALL have the details there at their full height for as long as they type, so that the keyboard covers neither the field nor the tags that are offered, and then as high as before, SHALL show nothing above the photo while they are at their full height, SHALL let no two of these overlap, nor cut one off, also at the largest size of text and on an iPhone held sideways, SHALL let the buttons and the day grow only as far as the bars of the system do, and show each large while it is pressed long, and SHALL let all of them go and come together (VIEWER-7.3).

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/viewer.md` are done on an iPhone, upright and sideways, and on an iPad, with a photo, with a video, and with a message on the screen
- **THEN** each is as the requirement says, and beside a picture of Apple Photos the back button, the day, `更多`, the row, and the bar are in the same places

### Requirement: VIEWER-40.1 An open photo goes past a stack

The app SHALL have among the photos that a person can go to from one that was opened beside a stack (BROWSE-67.1) only its cover, in the place of the stack, as a photo like any other, and WHEN the photo that is open last is a page of a stack once it is closed, SHALL have that stack on the screen, and selected where VIEWER-2.2 has the photo selected.

#### Scenario: from one end to the other

- **WHEN** All Photos has by filename `0.png`, the stack of `漫畫` with `1.png`, `2.png`, and `3.png`, and `a.png`, `0.png` is opened on a Mac, and → is pressed twice
- **THEN** `漫畫/1.png` is open, and then `a.png`, and the row of small pictures has these three photos
- **AND** where `a.png` is closed, it alone is selected
- **AND** where `漫畫/1.png` is closed, the stack is on the screen and selected, with `已選取 3 張`
- **AND** in `漫畫` → goes from `1.png` to `2.png`, and to `3.png`

#### Scenario: a set that becomes one meanwhile

- **WHEN** `漫畫/2.png` is opened in All Photos, where `漫畫` is no set, another device makes it one, the library is refreshed, and → is pressed, and the photo is closed
- **THEN** `漫畫/2.png` is still open after the refresh, then `漫畫/3.png`, and then the stack is on the screen and selected
