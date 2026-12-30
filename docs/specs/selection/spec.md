# Selection

## Purpose

How a person selects photos in the grid, one or thousands, and takes them along: copies them, shares them, opens them in another app, or drags them out. The grid, the places, and the menu on a photo are in `docs/specs/browse/spec.md`, and an open photo is in `docs/specs/viewer/spec.md`. Their words hold here too, and texts on the screen stand in code marks.

There is one selection, of none, one, or several photos of the grid on the screen, on a Mac and in the selecting that `選取` begins on an iPhone and an iPad. The order of the photos is the one that the grid has at that moment, across its sections.

The starting photo is the one that a person pressed, or reached with an arrow key, last without ⇧, or with it while none was selected, and after a frame or `全選` the first one that is selected. Where it is not selected any more, the next one after it that is selected takes its place, or the last one before it where there is none after.

## Requirements

### Requirement: SELECTION-1.1 ⌘ and ⇧ select several

WHEN a person presses a photo with ⌘, the app SHALL select it beside the others, or take it out where it was selected; WHEN they press one with ⇧, SHALL select all from the starting photo to that one, or only that one where none is selected, beside what was selected when the starting photo became that, and in the place of what ⇧ added since; WHEN they press an arrow key with ⇧, SHALL do the same with the photo beside the one that they pressed or reached last (BROWSE-19.1); and WHEN they press a photo or an arrow key with neither, SHALL select one photo alone, as BROWSE-19.1 says, the arrow key from the photo that was pressed or reached last, or from the starting photo where that one is not selected any more.

#### Scenario: one press after another

- **WHEN** the grid has the photos `a` to `j`, and a person does on a Mac what the rows say, one after another
- **THEN** the photos of the row are selected

| Press | Selected |
|---|---|
| ⇧ and `c` | `c` |
| ⌘ and `e`, ⌘ and `g` | `c`, `e`, `g` |
| ⇧ and `i` | `c`, `e`, `g`, `h`, `i` |
| ⇧ and `e` | `c`, `e`, `f`, `g` |
| ⌘ and `f` | `c`, `e`, `g` |
| ⇧ and `j` | `c`, `e`, `g`, `h`, `i`, `j` |
| `e` | `e` |
| → | `f` |
| ⇧ and →, twice | `f`, `g`, `h` |
| ⇧ and ← | `f`, `g` |
| → | `h` |

#### Scenario: the order of the grid

- **WHEN** the grid has the sections 2026 with `d` and `b`, and 2025 with `c` and `a`, and `b` and then, with ⇧, `a` is pressed
- **THEN** `b`, `c`, and `a` are selected
- **AND** where the photos are then sorted by filename, and `d` is pressed with ⇧, `b`, `c`, and `d` are

### Requirement: SELECTION-2.1 A frame selects what it touches

WHEN a person draws a frame from an empty spot of the grid on a Mac, the app SHALL at every moment have selected the photos that the frame touches then, beside those that were selected before where ⌘ or ⇧ is held, and else no others, so that a click on an empty spot without these keys selects none.

#### Scenario: a frame that grows and shrinks

- **WHEN** `a` is selected, and a frame touches `c`, then `c`, `d`, `f`, and `g`, then `c` and `d`, and the button is let go
- **THEN** each time these are selected and no others, and with ⌘ or ⇧ also `a`
- **AND** without `a`, `f` pressed with ⇧ then selects `c` to `f`, a click on an empty spot with ⌘ or ⇧ leaves them, and one without selects none

### Requirement: SELECTION-3.1 On an iPhone and an iPad a tap selects after `選取`

WHEN a person chooses `選取` on an iPhone or an iPad, or there does with a keyboard what selects several, which is `全選`, or a press with ⌘ or ⇧, the app SHALL begin the selecting, with the photo that an arrow key had selected, and WHILE it goes on, SHALL select a photo that is tapped, or take it out, as a press with ⌘ does, at every size, in the place of BROWSE-15.1 and VIEWER-1.1, and SHALL let the person change the size, the order, and what the grid shows as at any time; and WHEN the person chooses `完成`, or another place or library is shown, SHALL end it, with none selected.

#### Scenario: taps

- **WHEN** `選取` is chosen on an iPhone at the first size, and `a`, `c`, and then `a` again are tapped, and the grid is pinched to the third size, and `d` is tapped
- **THEN** `c` and `d` are selected, no photo is open, and the grid has the third size
- **AND** after `完成` none is, and a tap on `d` opens it
- **AND** none is either, and the selecting is over, once another library is open, also where that has a photo `c`

#### Scenario: a keyboard

- **WHEN** nobody has chosen `選取` on an iPad, and one of the rows happens
- **THEN** the selecting goes on, with the photos of the row

| What happens | Selected |
|---|---|
| ⌘A | all |
| `b` is pressed with ⌘ | `b` |
| → is pressed twice, and then with ⇧ | `b`, `c` |
| → is pressed twice, and then `d` with ⇧ | `b`, `c`, `d` |
| → is pressed twice, and then `選取` is chosen | `b` |

- **AND** → alone selects one without beginning it, and on a Mac nothing begins it

### Requirement: SELECTION-4.1 A finger that moves to the side selects a run of photos

WHILE the selecting goes on, WHEN a finger comes down on a photo and moves to the side first (SELECTION-11.1), the app SHALL at every moment until it is lifted have selected all from that photo to the one under the finger, beside what was selected before, or have taken all of these out where that photo was selected before, SHALL leave every other photo as it was before the finger came, and SHALL count from the next photo after the first one that the grid has, or the last one before it, where the first one is gone meanwhile.

#### Scenario: there and back

- **WHEN** `b` and `h` are selected of `a` to `j`, and a finger goes from one photo to others
- **THEN** the photos of the row are selected

| The finger goes | Selected |
|---|---|
| from `d` to `f` | `b`, `d`, `e`, `f`, `h` |
| from `d` to `i`, and back to `e` | `b`, `d`, `e`, `h` |
| from `d` to `a` | `a`, `b`, `c`, `d`, `h` |
| from `h` to `a`, and back to `g` | `b` |

#### Scenario: a refresh in the middle

- **WHEN** a finger has gone from `b` to `d`, a refresh ends that found `c2` after `c` and `b` no more, and the finger goes on to `e`
- **THEN** `c`, `c2`, `d`, and `e` are selected

### Requirement: SELECTION-5.1 What stays selected

The app SHALL have selected only photos that the grid has, SHALL let a photo go out of the selection at the moment at which it goes out of the grid, and not select it again when it comes back, SHALL keep the others selected while the order, the size, the list of photos, or what the grid shows of its place changes, SHALL have none selected once another place or library is shown, and WHEN a photo that was opened is closed while the selecting goes on or several are selected, SHALL leave the selection as it is, in the place of VIEWER-2.2.

#### Scenario: what happens to the grid

- **WHEN** `旅行` is shown on a Mac with `a`, `b`, `c`, and `d`, where only `a` and `b` have the title `海邊`, the first three are selected, and something of the table happens
- **THEN** the photos of the row are selected

| What happens | Selected |
|---|---|
| the order and the size change, and the library is refreshed after `e` was added | `a`, `b`, `c` |
| `海邊` is entered in the search field, and taken away again | `a`, `b` |
| another program deletes `b`, and the library is refreshed | `a`, `c` |
| All Photos is shown, and then `旅行` again | none |
| `打開` is chosen in the menu on `d`, and that photo is closed | `a`, `b`, `c` |

- **AND** where the photos of a tag are shown on a Mac and selected, they stay so when the tag is renamed (TAGMANAGER-6.1), and none is when it is deleted

### Requirement: SELECTION-6.1 The app says how many are selected

WHILE the selecting goes on, or several photos are selected, the app SHALL say how many are, such as `已選取 3 張`.

#### Scenario: the number

- **WHEN** `選取` is chosen on an iPad, and three photos are tapped
- **THEN** the app says `已選取 0 張`, and then `已選取 3 張`, and nothing of it after `完成`
- **AND** on a Mac it says so of two photos, and nothing of one

### Requirement: SELECTION-7.1 The commands for a selection

The app SHALL have, beside those of BROWSE-33.3 and with the same texts for the pointer and for assistive technology, the commands below, which SHALL be of use only where their row says, and SHALL let Space and `打開照片` (VIEWER-16.2) open nothing WHILE several photos are selected.

| Command | Key | What it does | Of use while |
|---|---|---|---|
| `選取`, and `完成` in its place while the selecting goes on | | begins and ends the selecting | on an iPhone or an iPad no photo is open, and the grid has one or the selecting goes on |
| `全選` | ⌘A | selects every photo of the grid | no photo is open, and the grid has one |
| `取消全選` | ⇧⌘A | selects none, and lets the selecting go on | no photo is open, and at least one is selected |
| `拷貝` | ⌘C | copies the open photo, or those that are selected | a photo is open, or at least one is selected |
| `分享…` | | shares them | the same |

#### Scenario: what each says

- **WHEN** no library is open, a library is open, two photos are selected in it, `選取` is chosen, a photo is open, and All Tags is shown
- **THEN** each command has its name, its key, and a text that is more than its name and has the key, and can be used only where its row says

#### Scenario: all, and none

- **WHEN** `旅行` with the folder `京都` in it is shown with the search text `海邊`, and ⌘A and then ⇧⌘A is pressed
- **THEN** every photo of the result is selected and no other, and then none

### Requirement: SELECTION-8.1 The files are handed over together

WHEN a person copies or shares the selected photos or the open one, or chooses that or `用其他 App 打開` in a menu (BROWSE-20.7), the app SHALL hand the system the files of the photos that these were then, together and in the order of the grid, as soon as each of them is on the device, SHALL download those that are not, and until it hands them over say `正在下載` and how many of how many are there, with a button that stops it, SHALL leave out those that it cannot give, and say for each reason how many, before every other message, until the person selects something else, goes to another place, or hands over something else, or one of these photos is hidden, SHALL hand over nothing where it can give none, and SHALL give up what is under way when the person stops it, copies or shares anew, goes to another place or library, or goes on from or closes the open photo that it is for.

| Why a photo is left out | The text has |
|---|---|
| the drive cannot fetch it | `連上網路` |
| there is no file in its place any more | `找不到` |
| the app has no right to read it, or may not give it (SELECTION-10.1) | `現在讀不到` |

#### Scenario: each way

- **WHEN** `c`, `a`, and `b` are selected one after another in a grid by filename, and ⌘C is pressed, `分享…` is chosen, or one of the two in the menu on `b`, on a Mac, an iPhone, and an iPad
- **THEN** the files of `a`, `b`, and `c` are handed over in this order
- **AND** in the menu on `d`, which is not selected, only that of `d`, and while `d` is open, ⌘C hands over that of `d`

#### Scenario: photos in the cloud

- **WHEN** `b` and `c` of the selected `a`, `b`, and `c` are not downloaded, and ⌘C is pressed
- **THEN** the app says `正在下載` with 0 and 2, and hands over nothing until both are there, and then all three, also where `c` was taken out of the selection meanwhile, or `完成` was chosen
- **AND** where the drive cannot fetch them, it hands over `a`, and says 2 and `連上網路`, until something else is selected, and where another program has deleted `a` too, it hands over nothing, and says also 1 and `找不到`
- **AND** where the person stops it, or shows another place, before they arrive, their downloads end, and nothing is handed over

#### Scenario: a photo that is gone

- **WHEN** another program has deleted `b` since the last refresh, `a` and `b` are selected, and they are shared
- **THEN** the app hands over `a`, and says 1 and `找不到`, and where only `b` is selected, it hands over nothing
- **AND** it says so also while a tag file cannot be read, which it tells of otherwise, and still after a refresh has taken `b` out of the grid

### Requirement: SELECTION-9.2 Photos are dragged out as copies

WHEN a person drags a photo out of the grid, the app SHALL drag all that are selected where that photo is one of them, in the order of the grid, and else that photo alone, with the selection as it was, SHALL give the app on which they are dropped a copy of the file of each, and never the library's own file or its address, looked for and downloaded only from the drop on, whatever the person does in the app meanwhile, but none any more once another library is opened, SHALL, on a Mac, give an app that takes only the address of a file those of copies that are made as the drag begins, of all photos of the drag, or of none where there are more than 100, or where one of them is not on the device, is on another disk than the app, or may not be given then (SELECTION-10.1), SHALL delete these copies where the photos are not dropped, and else when the app is started again, but for those of SELECTION-14.1, SHALL say of those of one drop that it cannot give, together, what SELECTION-8.1 says, and SHALL allow the other app nothing but to copy, whatever it asks for.

#### Scenario: one, and several

- **WHEN** `a` and `c` are selected, `c` is dragged and dropped, and then `b`
- **THEN** the files of `a` and `c` are given, and then that of `b`, with `a` and `c` still selected and all three in the library

#### Scenario: a photo in the cloud

- **WHEN** `a`, which is not downloaded, is dragged, and then dropped
- **THEN** nothing is downloaded before the drop, and the file is given once it is there
- **AND** where the drive cannot fetch it, no file is given, and the app says 1 and `連上網路`, or 2 where it cannot fetch two of those that were dropped
- **AND** where a library that has another `a` is opened before the file is there, or before the drop, no file is given

#### Scenario: an app that takes only addresses

- **WHEN** a photo is dragged on a Mac to the address bar of a browser, or to an app in the Dock
- **THEN** that app gets the address of a copy, which is not in the library, and which is gone once the drag ends without a drop, and after a drop once the app is started again, where nobody has changed it
- **AND** of 100 selected photos it gets 100 addresses, and none of 101, or where one of the photos is not downloaded, and nothing is downloaded for it

### Requirement: SELECTION-14.1 A copy that was changed in another app is kept

WHEN the app is started and finds that a file was changed whose address another app got (SELECTION-9.2), or that another one was saved beside it, the app SHALL leave these files as they are, then and at each later start. It SHALL say that they are still there (`改過的檔案還留著`) and are not in the library (`沒有存進照片庫`), with their names, six at most and then how many more there are, after a save that failed and before a refresh that failed (BROWSE-26.2), until the person goes to another place, and SHALL offer to show them in the Finder (`在 Finder 中顯示`). It SHALL say so again at each start until the person has taken that offer. WHILE restricted photos are hidden, it SHALL say in each case the same, without a name, a number, or that offer, and that they can be seen once `隱藏私密照片` is off.

A file is changed where its size, or the time at which its content was last modified, is not what it was when the other app got it, and not where that app only opened it, or the Finder gave it a tag.

#### Scenario: a photo that a person draws on in Preview

- **WHEN** `a.png` and `b.png` are dropped on Preview in the Dock, a line is drawn on `a.png` there and saved, and the app is started again
- **THEN** the copy of `a.png` is there with the line, that of `b.png` is gone, `a.png` in the library is as it was, and the app says `改過的檔案還留著` with `a.png` and without `b.png`
- **AND** the same where opening `b.png` gave it an extended attribute, where the changed file is as long as before, where Preview saves `a 2.png` beside an unchanged `a.png`, and where `a.png` is not in the library any more

#### Scenario: until the person has looked

- **WHEN** the person goes to another place, and the app is started twice more
- **THEN** the text is gone at that other place, and there again after each start
- **AND** once the person has chosen `在 Finder 中顯示`, the text is gone at once, and after the next start too, where the file is still there

#### Scenario: another text at the same time

- **WHEN** a tag file cannot be read either, and the person gives a photo a rating, which cannot be saved
- **THEN** the app says after the start that the changed file is still there, then `還沒有存好`, and once the rating is saved, the first again
- **AND** once the person has chosen `在 Finder 中顯示`, it names the tag file

#### Scenario: a copy that the person takes away

- **WHEN** the person moves the changed file out of its folder, in which the Finder leaves a `.DS_Store`, and the app is started
- **THEN** the app says nothing

#### Scenario: many of them

- **WHEN** eight copies were changed
- **THEN** the text names six of them, and has `還有 2 個`

#### Scenario: a private photo

- **WHEN** a copy of `b.png`, which has a restricted tag, was changed, restricted photos are hidden, and the app is started
- **THEN** the app says `改過的檔案還留著` with `隱藏私密照片`, offers nothing, and has neither `b.png` nor a number, which is the same where the changed copy is that of a photo that is not restricted
- **AND** once the switch is off, the text has `b.png` and the offer, and once it is on again, neither

### Requirement: SELECTION-10.1 No restricted photo is selected or taken along

WHILE restricted photos are hidden, the app SHALL at no moment have a photo that is hidden, or that could be restricted (BROWSE-29.2), in the selection, in a number or a text that this spec names, or among the files that it hands over or gives, whatever was pressed, touched, or begun before, SHALL, where the library restricts a tag, give a file only where VIEWER-5.1 would let it draw that file at the moment at which it gives it, after one refresh of the library where it would not at first, SHALL say nothing of one that it leaves out since it is hidden, and SHALL, as soon as one of the photos in it is hidden, close the system's sharing, and begin a copy that the system is still taking (SELECTION-13.1) anew without that photo.

#### Scenario: the switch is turned on

- **WHEN** `b` of `a`, `b`, and `c` has a restricted tag, restricted photos are shown, something of the table happens, and the switch is turned on
- **THEN** at no moment after that is `b` in the selection, in a number, or in what is handed over or given

| What happens |
|---|
| all three are selected, and then the switch is turned on, and off again |
| a frame, or a finger, has touched all three, or the others while `b` was selected before, and touches them still |
| ⌘C is pressed, and `c` is being downloaded, or `b` is |
| the three are shared, and the system's sharing is open; then it is closed |
| the three are copied, and the system is still taking them; then only `a` and `c` are handed to it again |
| the three are being dragged, and are dropped after it |
| `b` was copied, alone or with the others, and the app says that it does not find its file |

#### Scenario: another device restricts a tag

- **WHEN** restricted photos are hidden, `a` and `b` are selected, another device restricts the tag of `b`, and the library is refreshed
- **THEN** only `a` is selected, and with the selecting the app says `已選取 1 張`
- **AND** where the person opens `b` and gives it that tag instead (EDITING-7.3), while the system still takes the two that were copied, that is so at once, and only `a` is handed to it again

#### Scenario: nobody knows what is restricted

- **WHEN** `a` and `c` are selected and being shared, `_photocase` is moved away, the library is refreshed, and the switch is turned on
- **THEN** no photo is selected any more, also once the switch is off again, and the system's sharing is closed

#### Scenario: another photo in the place of a selected one

- **WHEN** restricted photos are hidden, `a` and `c` are selected and `b` has a restricted tag, another program deletes `a` and renames `b` to `a`, and before a refresh they are copied, or dragged and dropped
- **THEN** the app refreshes the library, and gives only the file of `c`, and none where `a` alone was copied, from its menu or while it is open
- **AND** it is the same where that happens only while `c` is being downloaded

#### Scenario: a photo that nobody has read

- **WHEN** restricted photos are hidden, `b`, which is not downloaded and has no record, carries the restricted tag in its file, and `a` and `b` are copied
- **THEN** `b` is downloaded, the library is refreshed, and only the file of `a` is handed over, without a text about `b`
- **AND** where `b` carries no tag, both are

### Requirement: SELECTION-13.1 Many photos at once on an iPhone and an iPad

WHERE the app runs on an iPhone or an iPad, whose system takes the files of a copy one after another and only while the app is awake, the app SHALL say `正在拷貝` once that has gone on for more than half a second, until the system has them all, SHALL stay awake for it, and for the download before it, while the person is in another app, for as long as the system lets it, SHALL say how many were not taken (`沒能拷貝`) where some were not, and SHALL, where more than 1000 photos are copied or shared at once, hand over and download none, and say `一次最多 1000 張`, both for as long as it would say why a photo is left out (SELECTION-8.1).

#### Scenario: a long copy

- **WHEN** `a`, `b`, and `c` are copied on an iPad, and the system takes them for longer than half a second
- **THEN** the app says `正在拷貝` until then, and nothing after it where all were taken, and `沒能拷貝` with 2 where two were not

#### Scenario: too many

- **WHEN** 1,001 photos are selected, one of them is not downloaded, and they are copied or shared
- **THEN** on an iPhone and an iPad the app says `一次最多 1000 張`, downloads and hands over nothing, and keeps them selected
- **AND** once one is taken out, it says that no more, and hands over the 1,000
- **AND** on a Mac it hands over all 1,001

### Requirement: SELECTION-11.1 (manual) What the pointer and the fingers do

The app SHALL follow the pointer and the fingers in the grid as the table says, also with 30,000 photos in it, and SHALL show what is selected, also by `全選`, at most 0.1 seconds later.

| Movement | What happens |
|---|---|
| a drag from an empty spot on a Mac | draws a frame; one from a photo drags the photo |
| a click without a key on one of several selected photos | that one alone is selected, but only once the button is let go, so that a drag takes all |
| while the selecting goes on, a finger that moves to the side first | selects (SELECTION-4.1), and the grid does not scroll until it is lifted; one that moves up or down first scrolls, and selects nothing |
| the finger that selects, or the frame, is held at the upper or the lower edge of the grid | the grid scrolls by itself, the faster the nearer the edge, until its end, and what passes is selected |
| two fingers while the selecting goes on | change the size as BROWSE-13.2 says, and select nothing |
| a finger from the left edge of the screen | goes back to the place before, as at any time |
| a long press on a photo | opens the menu, and drags the photos when the finger moves on |

#### Scenario: each movement

- **WHEN** the steps of `Tests/Manual/selection.md` are done in the simulators with the library of 30,000 photos, and the screen is recorded
- **THEN** each row holds in the frames, and so do those of a Mac on its own screen

### Requirement: SELECTION-12.3 (manual) Selecting for everybody

The app SHALL mark each selected photo with a frame in the system's accent colour, and on an iPhone and an iPad with a tick on it too, as Apple Photos does, and tell assistive technology that it is selected, SHALL let a person select and take out a photo with VoiceOver on every device, SHALL let the number and the texts grow with the size that the person has set, SHALL leave ⌘A, ⇧⌘A, and ⌘C to a text field WHILE the cursor is in it, and SHALL have the commands and the number in these places.

| Place | What is there |
|---|---|
| above the grid on an iPhone and an iPad | `選取`, or in its place a cross, which is `完成`, and beside it `更多` (SELECTION-17.1) |
| below the grid there while the selecting goes on | `分享…` at the left, and the number in the middle |
| under the name of the place on a Mac | the number |
| the menu bar of a Mac, and the list of an iPad while ⌘ is held | every command of SELECTION-7.1, but `選取` not on a Mac |

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/selection.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each is as the requirement says, and photos that are dropped into the Finder, Files, and Mail arrive as their files

### Requirement: SELECTION-17.1 `更多` has what else can be done with the selected photos

WHILE the selecting goes on, the app SHALL have in `更多` what the menu on one of several selected photos has (BROWSE-20.7), about all that are selected, also where that is only one, but not `分享…`, which has a button of its own (SELECTION-12.3), and nothing WHILE none is selected.

#### Scenario: none, one, and several

- **WHEN** `選取` is chosen on an iPhone, and on an iPad, and `c` and then `a` are tapped
- **THEN** `更多` has nothing at first, then `拷貝` and `設為私密` with the file of `c`, and then the same lines with those of `a` and `c`
- **AND** once `設為私密` is chosen there while restricted photos are shown, it has `取消私密` in that place at once, also where that cannot be saved
- **AND** at no time does it have `打開`, `在資料夾中顯示`, or `分享…`, and it has nothing any more after `完成`

### Requirement: SELECTION-20.1 A stack is selected as a whole

WHEN a person presses, reaches, or touches a stack (BROWSE-67.1) in a way that selects a photo or takes it out, or drags one that is not selected (SELECTION-9.2), the app SHALL do so with all pages that it stands for, and with no other page of the set, by filename at its place in the order of the grid, which every number and every command for the selected photos is about, but SHALL take one that is selected alone for one photo where SELECTION-5.1 and SELECTION-7.1 speak of several, so that it can be opened (BROWSE-69.1), and is no longer selected once another photo is closed (VIEWER-2.2); and WHERE only some of the pages that a stack stands for are selected, since others have come to it or the pages have only just become a stack, SHALL take these out of the selection, and out of what ⇧, a frame, or a finger adds to.

#### Scenario: one thing after another

- **WHEN** a grid by filename has the stack of `1`, `2`, and `3`, and then `a`, `b`, and `c`, and a person does on a Mac what the rows say, one after another
- **THEN** the photos of the row are selected, and the app says how many where there are several

| What happens | Selected | It says |
|---|---|---|
| the stack is pressed | `1`, `2`, `3` | `已選取 3 張` |
| ⌘ and `b` | `1`, `2`, `3`, `b` | `已選取 4 張` |
| ⌘ and the stack | `b` | |
| ⇧ and the stack | `1`, `2`, `3`, `a`, `b` | `已選取 5 張` |
| `a`, and then ← | `1`, `2`, `3` | `已選取 3 張` |
| ⇧ and → | `1`, `2`, `3`, `a` | `已選取 4 張` |
| a frame touches the stack and `c` | `1`, `2`, `3`, `c` | `已選取 4 張` |
| ⌘A | all | `已選取 6 張` |

- **AND** `打開照片` is of use after those rows alone that have the stack, `a`, or `b` selected and nothing else
- **AND** on an iPad the stack is selected by a tap after `選取`, and taken out by another one, and by a finger that goes from it to `a`

#### Scenario: taken along

- **WHEN** `c` and the stack are selected, and ⌘C is pressed, or `c` is dragged, and then, with `c` selected alone, the stack is dragged
- **THEN** the files of `1`, `2`, `3`, and `c` are given, in this order, each time, and then those of `1`, `2`, and `3`

#### Scenario: only what is found

- **WHEN** only `2` and `3` have the title `海邊`, `海邊` is entered in the search field, and the stack is dragged, pressed, and copied, and `設為私密` is chosen in the menu on it
- **THEN** each of these is about `2` and `3`, with `已選取 2 張`, and `1` is not private

#### Scenario: pages that come and go

- **WHEN** something of the table happens
- **THEN** the photos of the row are selected

| Before | What happens | Selected |
|---|---|---|
| the stack and `a` | another program deletes `1`, its cover, and the library is refreshed | `2`, `3`, `a` |
| the stack and `a` | another program adds the page `0`, and the library is refreshed | `a` |
| the same | and then ⇧ and `b` are pressed, or the frame that touched `a` with ⌘ goes on to `b` | `a`, `b` |
| the stack and `a`, of which `2`, `3`, and `a` have the title `海邊` | `海邊` is entered in the search field | `2`, `3`, `a` |
| the same | and then it is taken away again | `a` |
| the stack without `2`, which is private and hidden, and `a` | `隱藏私密照片` is turned off | `a` |
| `1`, `2`, and `a`, while `疊起套圖` is off | it is turned on | `a` |
| `1`, `2`, `3`, and `a`, while it is off | it is turned on, and off again | the same four |
