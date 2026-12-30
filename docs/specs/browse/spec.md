# Browse

## Purpose

What a person sees and does when they look through their libraries with the app: the list of libraries, the sidebar, the grid of photos, hiding restricted photos, and the settings of a library. What the core knows of a library is in the other specs; this one says what the app makes of it.

A place is what the main part of the window shows the photos of: All Photos, Unfiled, Untagged, a category or a tag, or a folder; All Tags is one too, and shows a list. Unfiled and Untagged are those of PHOTOLIST-27.1. The photos of a category are those that have a tag inside it at any depth.

A window is narrow on an iPhone, however it is held, and on an iPad while the system gives it the layout of an iPhone. A narrow window has tabs (BROWSE-60.1) and no sidebar, and every other one is wide and has the sidebar.

A photo here is an item of the photo list, so a video is one too. The shown photos are all photos, or, while restricted photos are hidden, those that are not hidden (BROWSE-28.2, BROWSE-29.2). Every number, section, cover, and place in the app is that of the shown photos, except in the settings of a library, which name every tag and count all photos.

A set is a folder that a person made one (BROWSE-66.1), and its pages are the shown photos directly in it. Several of them can stand in the grid as one stack (BROWSE-67.1). Where a spec speaks of a photo of the grid that is pressed, reached, held, or brought on the screen, it means a stack too, which is there as its cover.

The app refreshes a library as the core does (`docs/specs/photo-list/spec.md`), and saves its settings through the core (`docs/specs/library/spec.md`). The network shares are the folders that the system says are on another computer.

Texts on the screen are in Traditional Chinese, as they stand here in code marks. There the restricted photos are the 私密 ones.

## Requirements

### Requirement: BROWSE-1.4 A chosen folder becomes a library once the person agrees

WHEN a person chooses a folder, the app SHALL add it to its list of libraries, once, SHALL open it, and SHALL show its photos without any other tool having run, except that BROWSE-4.2 holds where the folder has only settings or only a tag list, and that where it has neither, it SHALL first ask, with the name of the folder, that a folder `_photocase` is made in it, that tags are written in files `_photocase.json` beside the photos, and that the photos stay as they are, and, where it holds a folder `_photocase` or, at any depth but in no package (RECORDS-44.1), a tag file, that it `可能是還沒同步完的照片庫`, SHALL write nothing and list nothing before the person agrees, and SHALL then create the library with no category, no tag, and the default of each organizing rule (LIBRARY-6.1, LIBRARY-7.1), or, where it cannot, say so and list nothing. It SHALL name no template in that question, and take none there.

#### Scenario: the first library

- **WHEN** the app is started for the first time, and the folder `旅遊` with `a.png`, `京都/b.png`, and `筆記.txt` is chosen
- **THEN** the app shows that it has no library, and asks with a text that names `旅遊`, `_photocase`, and `_photocase.json`, while the folder holds what it held
- **AND** the text does not have `範本`
- **AND** once the person agrees, the app shows `a.png` and `京都/b.png` and asks nothing more, the library has no category and no tag, its folder rule is `{yyyy}/{yyyy}-{mm} {event}`, renaming is off, no tag is restricted, and the three files are as they were
- **AND** a category `地點` that is then added is among the pins (TAGS-15.1)

#### Scenario: a library that has not arrived yet

- **WHEN** a folder is chosen that holds `a.png` and an empty folder `_photocase`, or `旅行/a.png` and `旅行/_photocase.json`, and neither settings nor a tag list
- **THEN** the text of the question has `可能是還沒同步完的照片庫`, which it does not have for the folder of the first scenario, nor where the only tag file is in `相片圖庫.photoslibrary` or in `目錄 Previews.LRDATA`

#### Scenario: the person does not agree

- **WHEN** the same folder is chosen, and the person does not agree
- **THEN** the folder holds what it held, and the app has no library

#### Scenario: a folder in which nothing can be written

- **WHEN** nothing can be written in the same folder, it is chosen, and the person agrees
- **THEN** the app says with the name `旅遊` that it could not make the library, and has no library

#### Scenario: a folder that is a library

- **WHEN** a folder with `_photocase/settings.json`, `_photocase/tag-list.json`, and a photo is chosen
- **THEN** the app shows the photo without asking, and neither file has changed
- **AND** where the folder has only one of the two files, the app names the other one, and shows the photo once the person opens the library without it

#### Scenario: a folder that is in the list

- **WHEN** the libraries `甲` and `乙` are in the list, `乙` is open, and the folder of `甲` is chosen
- **THEN** `甲` is open, and the list has each of the two once

### Requirement: BROWSE-2.1 Libraries are listed, switched, and removed from the list

The app SHALL list its libraries at the top of the sidebar by the names of their folders, the one that was opened last first, each with the name of the folder above it where two have the same name, and the open one marked, SHALL open the one that a person presses, SHALL ask before it removes one from the list, and SHALL then change no file of that library, and open the next one of the list where the removed one was open.

#### Scenario: switching

- **WHEN** `甲` with `a.png` and `乙` with `b.png` were added in this order, and `甲` is pressed
- **THEN** the list was `乙`, `甲` with `乙` marked, and is `甲`, `乙` with `甲` marked, and the app shows All Photos with `a.png`

#### Scenario: two folders of one name

- **WHEN** the libraries are `家裡/照片` and `備份/照片`
- **THEN** both are listed as `照片`, one with `家裡` and the other with `備份` beside it

#### Scenario: a library is removed

- **WHEN** `甲` and `乙` are in the list, `乙` is open and is to be removed, and the person agrees
- **THEN** the list is `甲`, which is open, and every file of `乙` is as it was
- **AND** nothing is removed where the person does not agree, and once `甲` is removed too, the app shows that it has no library

### Requirement: BROWSE-3.10 What the app keeps on the device

The app SHALL keep outside the libraries, in its own folder on the device, only its list of libraries with the system's saved access to each and where its folder was last, the identifier of the device (RECORDS-17.1), the preferences below, how many photos have a change that is not saved (EDITING-12.1), the copies that another app got (SELECTION-9.2), with what tells whether one was changed and whether the person has looked at it (SELECTION-14.1), what the core keeps there of the libraries in the list (LIBRARY-36.1), and, where its own file cannot be read, a copy of that file, SHALL have them again after a restart, also those that an earlier version of the app kept, with each preference that it did not have yet as at first, and SHALL then open the library that was open last.

| Preference | Kept for | At first |
|---|---|---|
| the size of the thumbnails | the device | the middle one of the five, and on an iPhone the fourth, which has three columns while it is held upright |
| square or uncropped thumbnails | the device | square |
| whether a folder shows the photos of its subfolders | the device | yes |
| whether restricted photos are hidden | the device | no |
| whether the row of capsules is hidden in a wide window (FILTERBAR-3.2) | the device | no |
| how many seconds `倒轉` and `快轉` go in a video (VIEWER-42.1) | the device | 5 |
| whether a video begins again at its end (VIEWER-43.1) | the device | yes |
| which sections of the sidebar and of `選集` are folded | the device | none |
| whether the folders above the photos are folded, and whether the categories and tags there are (BROWSE-70.1) | the device | neither |
| the order of the photos | each library | by date taken, the newest first |
| the order of the folders (BROWSE-71.1) | each library | by name, `A 到 Z` |
| whether animated images play in the grid (BROWSE-84.1) | the device | no |
| whether sets are stacked (BROWSE-81.1) | each library | yes |

#### Scenario: after a restart

- **WHEN** the app was started for the first time
- **THEN** each preference is as the table says
- **AND** once each of them is changed and the app is started again, each is as it was left, and the library that was open is open

#### Scenario: an update of the app

- **WHEN** a library is in the list, preferences are changed, the app's own file says nothing of whether the row of capsules is hidden, how the folders are sorted, how videos play, and whether animated images play in the grid, as one of an earlier version does not, and the app is started
- **THEN** the library is open, each preference is as it was left, the row is there, the folders are sorted by name, videos begin again at their end and go 5 seconds back and on, and no animated image plays in the grid

#### Scenario: an order for each library

- **WHEN** `甲` is sorted by filename and `乙` by rating, the folders of `甲` by `照片數量`, `疊起套圖` is turned off in `甲`, and off and on again in `乙`, and the person switches between them
- **THEN** each has its own two orders, and only `甲` has no stacks, also after a restart, and the size of the thumbnails is the same in both

#### Scenario: what is kept of a library

- **WHEN** a library holds `旅行/IMG_4711.png` with the title `清水寺` and the tag `地點|京都`, the folder `旅行`, the tag, and the photo are pressed, and the settings are saved
- **THEN** of the files in the app's own folder only those in `library-files` (LIBRARY-36.1) hold `IMG_4711`, `清水寺`, `京都`, or `旅行`, and the file `device-id` there has the name of the folder that the library has for the device's log
- **AND** once the library is removed from the list, no file there holds any of these names

### Requirement: BROWSE-42.1 What is kept of a library goes with it

WHEN a person removes a library from the list, also one that could not be opened or whose folder is gone, and WHEN the app finds the folder of a library at another place, the app SHALL have the core forget (LIBRARY-37.1) what it keeps of the library at the place where its folder was last, without waiting for a drive, unless another library in the list is there.

#### Scenario: a library that is removed

- **WHEN** something of the table is so, and a library whose tag list has `私人|日記` is removed from the list
- **THEN** no file in the app's own folder holds `日記`, also before the drive answers

| What is so |
|---|
| the library is open |
| its folder is gone, and the app was started again since |
| its folder was moved to a place that the system can tell, and another library is open since before that |
| the app could never open it, since it lacks `_photocase/settings.json`, and another library is open |
| the app opens it for the first time, and the cloud drive does not answer |

#### Scenario: a library that is moved

- **WHEN** only `京都/_photocase.json` of a library has the title `清水寺`, the library's folder is moved, the folder `京都` is deleted there, and the app comes to the front, is started, or is shown the new place by the person (BROWSE-4.2)
- **THEN** no file in the app's own folder holds `清水寺`
- **AND** where a new library was made at the old place and added to the list, and then the moved one is opened or removed from the list, the app still shows the new one without a network (BROWSE-41.2)
- **AND** where the folder `Trip` of a library is renamed to `TRIP` instead, and the app comes to the front, the app shows it without a network

### Requirement: BROWSE-45.1 A device that cannot keep the switch is told of

IF a person turns `隱藏私密照片` on and the app cannot keep that on the device (BROWSE-3.10), as where this has no room left, THEN the app SHALL hide restricted photos all the same, SHALL say at once, before every other text about a problem or a photo that went (VIEWER-4.1), that the device could not save it and that restricted photos show again the next time (`下次打開時，私密照片會顯示出來`), SHALL offer to try again, and SHALL take the text away once the app has kept it, also with another change of what it keeps, or once the switch is off.

#### Scenario: a device without room

- **WHEN** nothing can be written in the app's own folder, `b.png`, which has a restricted tag, is open, and `隱藏私密照片` is turned on
- **THEN** `b.png` is not shown, and the app says `隱藏私密照片` and `下次打開時，私密照片會顯示出來`, and not that a photo is not shown any more, and still so after the person has gone to another place
- **AND** it says so too where the person tries again and nothing can be written yet
- **AND** once it can be, and the person tries again, or chooses another size of the thumbnails, the text is gone, and after a restart restricted photos are hidden

#### Scenario: the switch is turned off

- **WHEN** nothing can be written there, and the switch is turned on and off again, or was on when the app was started and is turned off
- **THEN** the app says nothing of it

### Requirement: BROWSE-4.2 A library that cannot be opened stays in the list

IF the app cannot find or open the folder of a library, does not find both settings and a tag list in it, or cannot read one of the library's own files that it needs, THEN the app SHALL say so with the name of the library and what is wrong, SHALL write nothing there, SHALL try again by itself WHEN the app comes to the front, SHALL offer to try again, to locate the folder, to remove the library from the list, and, where only one of the two files is missing from a library that is not open, to open it without that file (BROWSE-38.2), saying that restricted photos can then show, SHALL keep the library in the list, marked, with its preferences, until a person removes it, and SHALL take the folder that a person locates in the place of the one that is gone, where that folder has settings or a tag list, and otherwise say that it is no library.

#### Scenario: what is wrong

- **WHEN** the library `旅遊` is in the list, something of the first column is so, and the app is started
- **THEN** the app shows a text with the words of the second column, the library is marked in the list, and it shows its photos once that is over and the person tries again

| What is so | The text has |
|---|---|
| the folder is gone | `旅遊`, `找不到` |
| the folder is there without `_photocase`, as when its drive has not listed everything yet | `旅遊`, `_photocase` |
| only `_photocase/settings.json`, or only `_photocase/tag-list.json`, is not there | `旅遊`, the name of that file, `私密照片可能會出現` |
| `_photocase/settings.json` is `{"folderRule": ` | `旅遊`, `settings.json` |
| `_photocase/tag-list.json` holds what the app has not read yet, is not downloaded, and cannot be fetched | `旅遊`, `tag-list.json`, `還沒下載` |

#### Scenario: a library is opened without one of the two files

- **WHEN** only `_photocase/settings.json`, or only `_photocase/tag-list.json`, of the library `旅遊` is not there, the app is started, and the person opens the library without that file
- **THEN** the app shows its photos, also while restricted photos are hidden, the library is not marked, and the file has not been made
- **AND** the app names the file again when it is started once more
- **AND** where neither file is there, the app does not offer this

#### Scenario: one of the two files goes while the settings are open

- **WHEN** the settings of a library that restricts `分級|限制級` are open, `_photocase/settings.json`, or `_photocase/tag-list.json`, is moved away, and another folder rule is saved
- **THEN** the app says that this was not finished, and names the file, and the folder holds what it held
- **AND** once the settings are closed, they do not open again, and the app names the file
- **AND** where the file is back instead, and the person tries again, the settings hold the new folder rule and the restricted tag
- **AND** it is the same where `_photocase/settings.json` is moved away only once the save has begun and waits for this file

#### Scenario: a drive that is plugged in again

- **WHEN** the app says that it cannot find `旅遊`, the folder is there again, and the app comes to the front
- **THEN** the app shows its photos

#### Scenario: the folder is located

- **WHEN** the library `旅遊`, sorted by filename, was moved to another place that the system cannot tell, and the person locates it there
- **THEN** the app shows its photos by filename, and the list has it once, not marked
- **AND** where the person locates the folder `照片` instead, which has a photo and no `_photocase`, the app says with its name that it is no library, writes nothing there, and `旅遊` is still marked
- **AND** where the folder that the person locates has only one of the two files, the app names the other one, and offers to open the library without it

#### Scenario: the other libraries

- **WHEN** the libraries are `甲`, which is gone and was open last, and `乙`, and the app is started
- **THEN** the app says that it cannot find `甲`, lists both, and no place of `甲`, and opens `乙` when it is pressed, with `甲` still in the list and marked

### Requirement: BROWSE-38.2 A library that a person opened without one of its two files

WHERE a person opens a library without its settings or without its tag list (BROWSE-4.2), the app SHALL go on without that file until it is there again or the library is opened the next time, SHALL hide what the logs restrict, and SHALL, in the place of LIBRARY-23.3 and LIBRARY-26.2, make no settings from the logs, but only where the person saves the settings, also as they are, and then with the restricted tags that these showed, and those that the app knows by then.

#### Scenario: a library is opened without its settings, and a log restricts a tag

- **WHEN** the settings of a library restrict `分級|限制級` and `私人`, of which the log knows only `私人`, `b.png` has the first tag and `c.png` the second, `a.png` has neither, restricted photos are hidden, only `_photocase/settings.json` is not there, and the person opens the library without it
- **THEN** the app shows `a.png` and `b.png`, there is no new `_photocase/settings.json`, also after a refresh, and the app names the file again when it is started once more
- **AND** where the person saves another folder rule instead, in settings that show `私人` as the one restricted tag, `_photocase/settings.json` holds this rule and this tag, and the app does not name the file when it is started once more
- **AND** where the person saves these settings as they are, `_photocase/settings.json` holds this tag, and the app does not name the file either
- **AND** where the log of another device that restricts `分級|限制級` arrives while these settings are open, and the library is refreshed before they are saved, `_photocase/settings.json` holds both tags
- **AND** where nobody saves them, and the log of another device arrives that gave `a.png` the tag `私人`, a refresh writes this tag into the tag file, and the app shows only `b.png`, and makes no `_photocase/settings.json`

#### Scenario: the file was there again

- **WHEN** the person opened that library without `_photocase/settings.json`, the file is there again, the library is refreshed, the settings are opened, the file is moved away once more, and another folder rule is saved
- **THEN** the app shows only `a.png` after the refresh, and no photo after the save, says that this was not finished, and names the file, and the folder holds what it held
- **AND** where the folder is renamed after that refresh instead, and the file is moved away there, the app shows no photo once it comes to the front, and names the file

### Requirement: BROWSE-41.2 A library is shown without a network

WHILE the settings, the tag list, the photo list, a tag file, or a log of a library is not downloaded, and the cloud drive cannot fetch it, the app SHALL open and refresh the library, and hide its restricted photos, as if the file were downloaded, where it is as the app last read or wrote it at the same place (LIBRARY-36.1), or where it is the photo list and an earlier refresh of the app gave one, by which the app then goes (PHOTOLIST-32.3), and otherwise SHALL say that it is not downloaded (BROWSE-4.2, BROWSE-26.2), and, while restricted photos are hidden, show no photo (BROWSE-29.2).

#### Scenario: a phone without a network

- **WHEN** the app on an iPhone has shown a library with `a.png` and with `秘密/b.png`, which has the restricted tag `分級|限制級`, restricted photos are hidden, no file of the library is downloaded any more, the drive can fetch none, and the app is started, or comes to the front
- **THEN** the app shows `a.png`, says nothing, and shows at no moment `秘密/b.png`, its number, or its folder, and no file of the library has changed
- **AND** once the switch is turned off, it shows both photos

#### Scenario: another device has made a photo private since

- **WHEN** that library also has `c.png` with the tag `地點|京都`, which the app has shown, another device changes one file of the library as in the table, no file of the library is downloaded any more, the drive can fetch none, and the app is started
- **THEN** the app shows no photo at any moment, and says with the name of that file that it is not downloaded
- **AND** once the drive can fetch the files, and the person tries again, the app shows only `a.png`

| The file | What it says now |
|---|---|
| `_photocase/settings.json` | `地點|京都` is restricted too |
| `_photocase.json` | `c.png` has the tag `分級|限制級` |
| the log that the app has read | `地點|京都` was restricted |

#### Scenario: another device has listed a new photo since

- **WHEN** that library also has `c.png` with the tag `地點|京都`, which the app has shown, another device adds `d.png` and refreshes the library, so that the photo list in the cache is another one, no file of the library is downloaded any more, the drive can fetch none, and the app is started
- **THEN** the app shows `c.png` alone, shows no other photo at any moment, nor the number or the folder of one, and says that some photos do not show since their tags cannot be read yet (BROWSE-29.2)
- **AND** once the switch is turned off, it shows the photos that it finds, also `a.png` and `秘密/b.png`, and says nothing
- **AND** once the switch is on again, it shows `c.png` alone and says so again, and once the drive can fetch the files, and the app refreshes the library, it shows `a.png`, `c.png`, and `d.png`, and says nothing

### Requirement: BROWSE-5.1 The app follows a library that is moved

WHEN the app comes to the front, before it saves, and WHEN a refresh or a save has ended, the app SHALL look where the folder of the open library is, SHALL go on with it at its new place where the system can tell it, and otherwise SHALL say that it cannot find the library (BROWSE-4.2), and SHALL NOT show the old place as a library without photos.

#### Scenario: moved while the app is behind another one

- **WHEN** the folder `旅行` of a library is shown, the library's folder is moved to another place that the system can tell, and the app comes to the front
- **THEN** the app shows the same photos of `旅行`, and the library in the list has the name of its folder now
- **AND** settings that are then saved are in the new place, and there is nothing at the old one

#### Scenario: another library is at the old place

- **WHEN** the settings of a library are open, its folder is moved to another place that the system can tell, another library is put at the old place, and the settings are saved
- **THEN** they are saved at the new place, and no file at the old one has changed

#### Scenario: moved during a refresh

- **WHEN** a library's folder is moved while a refresh of it runs, once to a place that the system can tell, and once to one that it cannot
- **THEN** the app shows the photos the first time, and that it cannot find the library the second time, and at no moment a library without photos

### Requirement: BROWSE-6.2 An empty listing from a network share is not an empty library

IF a folder on a network share, a library's or one that a person chose, lists nothing, or a library there lacks its settings, its tag list, or every photo that it had, THEN the app SHALL say that it is still reading the folder or cannot read it, or what is missing (BROWSE-4.2, BROWSE-26.2), SHALL keep the photos that it shows, as far as BROWSE-29.2 lets it, SHALL neither write in a folder that lists nothing nor ask to make a library there, and SHALL look again every 5 seconds until that is over, and then go on, but no longer at a library once another one is opened, or a person opens it without the file that it lacks, nor at a chosen folder once a library is opened or another folder is chosen.

#### Scenario: a library

- **WHEN** a library on a network share lists nothing when the app is started, and lists its files 5 seconds later
- **THEN** the app first says that it is still reading, and not that there are no photos, writes nothing, and then shows the photos

#### Scenario: a library that is open

- **WHEN** restricted photos are not hidden, and a library on a network share that shows `a.png` lists nothing when it is refreshed
- **THEN** the app still shows `a.png`, and says that it cannot read the folder

#### Scenario: a library of which only a part is listed

- **WHEN** restricted photos are not hidden, a library on a network share shows `a.png`, `_photocase`, only one of the two files of BROWSE-4.2, or every photo is not listed any more, the library is refreshed, or the app is started, and all is listed again later
- **THEN** the app says what is missing, and 5 seconds after all is listed again, it shows `a.png` and says nothing any more, without being asked

#### Scenario: a chosen folder

- **WHEN** a folder on a network share that lists nothing is chosen, and lists `a.png` 5 seconds later
- **THEN** the app asks whether to make a library there only once the folder lists the photo
- **AND** where another library was opened before that, it does not ask

#### Scenario: an empty folder on the device

- **WHEN** an empty folder that is on no network share is chosen, and the person agrees
- **THEN** the app says that there are no photos yet

### Requirement: BROWSE-7.4 What the sidebar lists

The app SHALL list in the sidebar the sections and lines below, in this order, each line but All Tags with its number of photos, which for a folder counts those of the folders inside it, SHALL leave out a section without lines, and Unfiled and Untagged while they have no photos, and SHALL let a person fold each section. WHILE nothing of the open library can be shown yet (BROWSE-48.2), it SHALL list there the four lines of the first section alone, without numbers, which lead nowhere until then, and nothing of the library that was open before, and WHILE it says why it can show none (BROWSE-4.2, BROWSE-29.2), no line at all.

| Section | Lines |
|---|---|
| the name of the library | `全部照片`; `未歸檔`, which is Unfiled; `未標籤`, which is Untagged; `所有標籤` |
| `釘選` | the pinned categories and tags in their order (TAGS-14.1, TAGS-15.1), with the path of the category it is in beside a pin whose name another pin has too |
| `資料夾` | the folders as a tree (PHOTOLIST-28.1), those in each folder in the order that the person chose (BROWSE-71.1) |

#### Scenario: a library

- **WHEN** the library `旅遊` holds `a.png` without a tag, `2025/b.png` with `地點|京都`, `2026/c.png` with `地點|京都` and `地點|東京`, `2026/夏/d.png` without a tag, and `旅行/e.png` with `作品|原神`, and the pins are `地點`, `作品|原神`, and `角色|原神`
- **THEN** the sidebar is

| Section | Lines |
|---|---|
| `旅遊` | `全部照片` 5, `未歸檔` 1, `未標籤` 2, `所有標籤` |
| `釘選` | `地點` 2, `原神` beside `作品` 1, `原神` beside `角色` 0 |
| `資料夾` | `2026` 2 with `夏` 1 in it, `2025` 1, `旅行` 1 |

#### Scenario: a library that is being read

- **WHEN** a library with a pin and a folder is open, `旅遊` with only `旅行/e.png`, which has a tag, is added, restricts another tag, so that no photo comes before the end (PHOTOLIST-42.1), and the drive holds its first refresh
- **THEN** from the first moment on the sidebar has the one section `旅遊` with `全部照片`, `未歸檔`, `未標籤`, and `所有標籤`, none with a number, and the app still shows All Photos where `未標籤` is pressed
- **AND** once the photos are there, the lines are `全部照片` 1 and `所有標籤`, and below them is the section `資料夾`

#### Scenario: nothing to organize

- **WHEN** the library's only photo is `旅行/e.png`, which has a tag, no pin is set, and the tag list has no category
- **THEN** the sidebar has neither `未歸檔`, `未標籤`, nor the section `釘選`

#### Scenario: colours and icons

- **WHEN** the category `地點` with the colour `red` and the icon `mappin.and.ellipse`, and the tag `地點|京都` in it, are pinned
- **THEN** the line of the category has that icon and that colour, and the line of the tag has that colour

### Requirement: BROWSE-8.2 All Tags lists every category and tag

The app SHALL list in All Tags, level by level (TAGMANAGER-1.1), the categories and tags of the tag list in the tag list's order, in each category its categories before its tags, and after them the tags that shown photos have and the tag list lacks, by name in the order that the Finder has, each at its path, with the number of photos that have it or a tag inside it, SHALL show the photos of a tag that a person presses, and, where they ask for them, those of a category, and SHALL change nothing by that.

#### Scenario: a tree with numbers

- **WHEN** the tag list has the category `地點` with the tag `大阪` and the category `關西` with the tag `京都`, and the tag `待整理`, one photo has `地點|關西|京都`, `地點|奈良`, and `10 月`, and another only `9 月` and `海邊`
- **THEN** the list is `地點` 1, in it `關西` 1 with `京都` 1, `大阪` 0, and `奈良` 1, then `待整理` 0, `9 月` 1, `10 月` 1, and `海邊` 1
- **AND** asking for the photos of `關西` shows the first photo, and the person can go back to the list
- **AND** the tag list has not changed

### Requirement: BROWSE-9.1 A folder is shown with or without the photos of its subfolders

WHILE a folder is shown, the app SHALL offer the switch `顯示子資料夾中的照片`, and SHALL show the photos of the folder and of every folder inside it while the switch is on, and only those of the folder itself while it is off.

#### Scenario: the switch

- **WHEN** `旅行` with `旅行/a.png`, `旅行/京都/b.png`, and `旅行/京都/夜/c.png` is shown, beside the folder `旅行記` with `d.png`
- **THEN** it shows `a.png`, `b.png`, and `c.png`, and only `a.png` once the switch is off
- **AND** the switch cannot be used while All Photos is shown

### Requirement: BROWSE-10.2 What is inside a folder or a category stands above its photos

The app SHALL show the name of the place as the title of the grid, with the path of the folder or the category that it is in under it, and WHILE a folder or a category is shown, SHALL list above its photos, under `資料夾` or `分類與標籤`, the folders, or the categories and tags, that are directly inside it and have photos, each with its number and its newest photo, in the order of the sidebar or of All Tags, unless they are folded (BROWSE-70.1), and then the photos under `照片`, or under `照片（含子資料夾）` where those of the folders inside are among them, SHALL open the one that a person presses, and SHALL go back to where they came from when they ask for it, except that choosing a place in the sidebar leaves nothing to go back to.

#### Scenario: folders, and back

- **WHEN** `旅行` holds `c.png`, `京都` with a photo of 2025 and one of 2026, and `大阪` with none, `旅行` is chosen in the sidebar, and `京都` is pressed above the photos
- **THEN** the title was `旅行`, and above the photos stood `資料夾` with only `京都`, with 2 and the photo of 2026, and then `照片（含子資料夾）`, or `照片` once the photos of subfolders are not shown
- **AND** the app shows `京都` with `旅行` under the title and no heading, and `旅行` again when the person goes back, after which there is nothing to go back to

#### Scenario: a category

- **WHEN** the category `地點` holds the tags `京都`, which a photo has, and `大阪` and `關西 › 神戶`, which none has, and is shown
- **THEN** above its photo stands `分類與標籤` with only `京都`, with 1, and then `照片`
- **AND** `神戶` has `地點 › 關西` under its title

### Requirement: BROWSE-70.1 What stands above the photos can be folded

WHILE folders, or categories and tags, stand above the photos of a place (BROWSE-10.2), the app SHALL say beside `資料夾` or `分類與標籤` how many of them stand there, such as `1,400 個`, also WHILE they are folded, SHALL fold them WHEN a person presses that title, so that nothing of them is left but the title, with the photos, or the text of BROWSE-21.1, right below it, SHALL show them again WHEN the title is pressed once more, with the arrow that a section of the sidebar has, which tells which of the two it is, SHALL keep `資料夾` as the person left it for every folder, and `分類與標籤` for every category, each apart from the other and from the section `資料夾` of the sidebar, and SHALL change no photo and no number by it.

#### Scenario: the folders are folded

- **WHEN** `旅行` holds `c.png` and the folders `京都`, with `a.png` and the folder `夜`, and `大阪`, `作品` holds only the folder `原神`, `地點` holds two tags that photos have, `旅行` is shown, and `資料夾` is pressed above the photos
- **THEN** `資料夾` with `2 個` is still there, and right below it `照片（含子資料夾）` with the photos that were there before
- **AND** `資料夾` with `1 個` is folded in `作品` too, and in every other library, also after a restart, while `分類與標籤` in `地點` and the section `資料夾` of the sidebar are not
- **AND** all is as before once the title is pressed again

#### Scenario: a folder without photos of its own

- **WHEN** the photos of subfolders are not shown, and `資料夾` is folded in `作品`
- **THEN** below the title is the text that has `子資料夾`

#### Scenario: photos that are hidden

- **WHEN** `旅行` holds the folders `甲`, `乙`, and `秘密`, all photos of `秘密` are restricted, and restricted photos are hidden
- **THEN** the title said `3 個`, and from then on it says `2 個`, folded or not

### Requirement: BROWSE-71.1 The folders are sorted as chosen

The app SHALL sort the folders at each level of the sidebar, those above the photos, and the cards of `選集` (BROWSE-61.2) in one of the orders below, the same everywhere in a library, SHALL offer these under their names in the menu `排序資料夾`, which can be used where the sidebar lists a folder, SHALL begin with the first direction of a row WHEN a person chooses what to sort by, SHALL put folders with the same number or the same date in the first order of `名稱` in both directions, and those in which no photo has a date after all others, and WHEN the numbers or the dates change, as by a refresh or by hiding restricted photos, SHALL sort them by the new ones. The order of the photos, the pins, and that of the categories and tags SHALL stay as they are.

| Sort by | Directions | What counts |
|---|---|---|
| `名稱` | `A 到 Z`, `Z 到 A` | the folders whose names begin with a digit first, from the last to the first, and then the others, both by the order that the Finder has in the person's language; and the reverse of all that |
| `照片數量` | `多的在前`, `少的在前` | the number of the line, which counts the photos of the folders inside it too |
| `最新的照片` | `新的在前`, `舊的在前` | when the newest photo in the folder or in one inside it was taken, which is the photo on the card |

#### Scenario: each order

- **WHEN** the library has at the top, and once more in `漫畫`, the folders `2025` with a photo of March 2026, `2026` with one of January 2026 and in its folder `夏` one of May 2026 and one of 2024, `A` with one of April 2026 and one of 2020, and `旅行` with one of February 2026, in Traditional Chinese as in Taiwan, and each row is chosen in turn, and then its second direction
- **THEN** at the top, beside `漫畫` itself, and in `漫畫`, in the sidebar and above the photos, they are

| Sort by | The first direction | The second |
|---|---|---|
| `名稱` | `2026`, `2025`, `旅行`, `A` | `A`, `旅行`, `2025`, `2026` |
| `照片數量` | `2026`, `A`, `2025`, `旅行` | `2025`, `旅行`, `A`, `2026` |
| `最新的照片` | `2026`, `A`, `2025`, `旅行` | `旅行`, `2025`, `A`, `2026` |

#### Scenario: names

- **WHEN** the library has the folders `10 月`, `9 月`, `b`, `A`, and `旅行`, each with a photo, in Traditional Chinese as in Taiwan, and no order was chosen
- **THEN** they are listed as `10 月`, `9 月`, `旅行`, `A`, `b`

#### Scenario: photos that are not downloaded

- **WHEN** `乙` has a photo of 2025, `丙` one of 2026, and `2024`, `2023`, and `甲` only photos that are not downloaded, of which nobody knows when they were taken
- **THEN** by `最新的照片` the last three come after `乙` and `丙` in both directions, as `2024`, `2023`, `甲`

#### Scenario: photos that come

- **WHEN** the folders are sorted by `照片數量`, `漫畫` is shown, in which `甲` has two photos and `丙` one, and the library is refreshed after three photos came into `丙`
- **THEN** `丙` stands before `甲`, in the sidebar and above the photos

#### Scenario: photos that are hidden

- **WHEN** `甲` has a photo of 2020 and two restricted ones of 2026, `乙` two of 2024, `丙` one of 2022, and `秘密` only a restricted one, and restricted photos are hidden
- **THEN** at once the folders are `乙`, `丙`, `甲` by `最新的照片`, `乙` is the first by `照片數量`, and `秘密` is nowhere
- **AND** where every folder has only restricted photos, the menu `排序資料夾` cannot be used any more

#### Scenario: suggestions while photos are hidden

- **WHEN** the folders are sorted by `最新的照片`, `京 1` has a photo of 2024 and a restricted one of January 2026, `京 2` one of 2025, and `京 3` only a restricted one of February 2026, `京` is in the search field, and restricted photos are hidden
- **THEN** the suggestions (FILTERBAR-10.4) were `京 1`, `京 3`, `京 2`, and from then on they are `京 2`, `京 1`

### Requirement: BROWSE-11.1 A place that is gone

IF the folder that is shown has no photos any more, or the category or the tag that is shown is not in All Tags any more (BROWSE-8.2), THEN the app SHALL show the next one above it that is there, or else All Photos, and SHALL NOT go back to a place that is gone.

#### Scenario: a folder that is renamed, and one that is emptied

- **WHEN** `旅行/京都` is shown, and another program renames it to `旅行/京阪`, or moves its photos to `旅行`, and the library is refreshed
- **THEN** the app shows `旅行`

#### Scenario: a folder at the top

- **WHEN** `旅行` is shown, another program renames it to `遊記`, and the library is refreshed
- **THEN** the app shows All Photos

#### Scenario: the last photo that was unfiled

- **WHEN** Unfiled is shown, its only photo is moved to a folder, and the library is refreshed
- **THEN** the app still shows Unfiled, and says that there is no unfiled photo

### Requirement: BROWSE-12.1 The thumbnails have five sizes

The app SHALL show the thumbnails in one of five sizes, in as many columns as fit where a thumbnail is at least as wide as the table says, but at least one, each as wide as fills the row, and SHALL change to the next larger or smaller size, where there is one, by a menu, by ⌘+ and ⌘−, and by pinching (BROWSE-13.2).

| Layout | Smallest widths of the five sizes, in points | Between thumbnails | At the edges |
|---|---|---|---|
| the system's narrow one, as on an iPhone | 56, 76, 96, 128, 190 | 2 | 0 |
| any other | 80, 110, 150, 220, 320 | 2 at the two smallest sizes, otherwise 8 | 12 |

#### Scenario: columns

- **WHEN** the grid has the width of the first column
- **THEN** the five sizes have the columns of its row

| Width | Columns |
|---|---|
| 402, narrow | 6, 5, 4, 3, 2 |
| 1000 | 11, 8, 6, 4, 3 |
| 300 | 3, 2, 1, 1, 1 |

#### Scenario: a size at a time

- **WHEN** the app is started for the first time, and the next larger size is asked for three times, and then the next smaller one five times
- **THEN** the sizes are the fourth, the fifth, and the fifth, and then the fourth, the third, the second, the first, and the first
- **AND** a larger one cannot be asked for at the fifth, nor a smaller one at the first

### Requirement: BROWSE-13.2 What a pinch shows

WHILE two fingers are on the grid, the app SHALL draw the columns, each a thumbnail with the space beside it, as much wider or narrower than they were as the fingers are farther apart or closer than when they came down, but past the smallest and past the largest size only by 0.15 times as much as the fingers ask, to no less than 0.95 times the one and no more than 1.25 times the other, SHALL draw the two sizes between whose widths that is over each other, both with columns of that width and the one with more columns beneath, and past the smallest size, beneath it, one with two more columns, at which the grid never stays, so that no side of the grid is empty, and WHEN the fingers are lifted, SHALL glide to the one of the five sizes, however many away, whose columns are nearest by ratio to the width that they would have 0.1 seconds later at the speed that the fingers had in the last 0.05 seconds, and of equally near ones to the one nearest to the size it had, slower and slower and never past it, with 1/e of the way left after 0.15 seconds and nothing after 0.9 seconds. Fingers that rested, a tap, a menu, and a key have no speed, and with less motion (BROWSE-56.1) the grid goes to the same size.

#### Scenario: fingers that move

- **WHEN** the grid is 1000 points wide and has the third size, whose columns are 164 wide, beside 122.25 and 246, and the fingers are as far apart as the first column says, one after another without being lifted
- **THEN** the grid is drawn as its row says, and would go to the size of its row if they rested and were lifted

| Fingers | Columns that are drawn, those beneath first | Width of a column | Size to go to |
|---|---|---|---|
| 1.2 | 6, 4 | 196.8 | third |
| 1.24 | 6, 4 | 203.36 | fourth |
| 1.4 | 6, 4 | 229.6 | fourth |
| 1.5 | 4 | 246 | fourth |
| 1.8 | 4, 3 | 295.2 | fifth |
| 10 | 3 | 410 | fifth |
| 0.9 | 8, 6 | 147.6 | third |
| 0.8 | 8, 6 | 131.2 | second |
| 0.5 | 13, 11 | 87.87 | first |
| 0.1 | 13, 11 | 84.46 | first |

#### Scenario: the sides

- **WHEN** the grid is 300, 1000, or 1733 points wide, or 402 on an iPhone, and is pinched from each size, around a photo in each column, to a fifth and to four times
- **THEN** at each moment the columns that are drawn reach from the left edge to the right one

#### Scenario: the fingers are lifted

- **WHEN** the grid that is 1000 points wide is pinched from the third size to 1.4, or to 1.2, and the fingers rest and are lifted
- **THEN** it has the fourth size with 4 columns, or the third with 6, and has it again after a restart
- **AND** lifted at 1.375, where the four columns are drawn at 0.917 of their size, they are at 0.969 after 0.15 seconds, and at 1 after 0.9, and larger in each picture than in the one before

#### Scenario: a quick pinch

- **WHEN** the grid is 1200 points wide, where the five sizes have 14, 10, 7, 5, and 3 columns, is pinched from the size of the first column, and the fingers are lifted at the second while they move as much in a second as the third says, with and without less motion
- **THEN** it goes to the size of its row

| From | Fingers | In a second | Goes to |
|---|---|---|---|
| 3 columns | 0.565 | −2 | 7 columns |
| 3 columns | 0.565 | 0 | 5 columns |
| 3 columns | 0.626 | 1.7 | 3 columns |
| 3 columns | 0.626 | 0 | 5 columns |
| 3 columns | 0.7 | −4 | 10 columns |
| 3 columns | 0.5 | −9 | 14 columns |
| 14 columns | 1.5 | 40 | 3 columns |

#### Scenario: fingers that come down while the grid glides

- **WHEN** two fingers come down 0.1 seconds after ⌘+ and rest
- **THEN** the grid stands still where it is drawn then

#### Scenario: a window with one column for three sizes

- **WHEN** the grid is 300 points wide, has the fifth size, and two fingers come down and are lifted without moving
- **THEN** it still has the fifth size

### Requirement: BROWSE-55.1 The photo that is held keeps its place

WHEN the size of the thumbnails changes, the app SHALL hold one photo until the size is reached, the one nearest to the fingers, or the one that was tapped (BROWSE-15.1), or, by a menu or a key, the one nearest to the middle of the screen, SHALL put it, at each size, into the column in which its middle was when the change began, with as many empty places before the first photo of its section as that takes, SHALL lead its middle in a straight line, by the width of the columns, from its place at one size to its place at the next, SHALL draw the size at which the change began with every section as it was before, SHALL leave the photos in these columns, by which the arrow keys go too (BROWSE-19.1), from above or below an empty place to the first photo, until the size changes again, the grid gets another place, order, or width, or no photo of that section is on the screen any more, and SHALL then move none that is, and WHERE the held photo leaves the grid, SHALL hold in its place the next one of its section, or, where it was the last, the one before it.

#### Scenario: the column at each size

- **WHEN** the grid is 1000 points wide, has one section and the third size, and is pinched around the 15th photo, which is in the third of six columns
- **THEN** the photo is, at each size, in the column of its row, and as many places are empty before the first photo as its row says

| Size | Columns | Column of the photo | Empty places |
|---|---|---|---|
| first | 11 | fifth | 1 |
| second | 8 | fourth | 5 |
| third | 6 | third | 0 |
| fourth | 4 | second | 3 |
| fifth | 3 | second | 2 |

- **AND** its middle is 418 points from the left edge at the third size, 377 at the fourth, and 397.5 halfway between them
- **AND** the numbers are the same after the pinch has gone to another size first

#### Scenario: afterwards

- **WHEN** the fingers are lifted at the fourth size, and then a photo that comes first in the order arrives with a refresh
- **THEN** the photo is still in the second column, with two empty places before the first one
- **AND** in another place, sorted the other way round, or in a wider window, every section begins in the first column again

#### Scenario: out of sight

- **WHEN** a section with `a1` to `a8` stands above one with `b10` to `b19`, in four columns with two empty places before `b10`, and the grid is scrolled until only `b19` is seen of the second, and then until only photos of the first are
- **THEN** the two places are still empty at first, and then `b10` is in the first column, and no photo that is on the screen has moved

#### Scenario: another section after that

- **WHEN** in the same grid, with the two empty places, two fingers come down on `a2`, move to 0.9, and back to 1, and are lifted
- **THEN** the two places before `b10` are empty in the four columns all the time, and still are afterwards, and none is in the six columns beneath
- **AND** lifted at 0.66 instead, at the third size, one place is empty before `a1` and none before `b10`

#### Scenario: the held photo leaves

- **WHEN** 40 photos `10` to `49` have three empty places before the first in four columns, for `24` in the second column, and `24` is deleted, and then all after it
- **THEN** `25` is in the second column with three empty places, and then `23` in the first with three
- **AND** where `24` is hidden while two fingers hold it, `25` is held in its place at once

#### Scenario: sections of another length

- **WHEN** three photos were taken in February and five in January of 2026, newest first, and the grid is pinched from the third size to the second around the third photo of January
- **THEN** it goes from the third of six columns to the fourth of eight, with six empty places before the first photo of 2026, also while both sizes are drawn

#### Scenario: the arrow keys

- **WHEN** a section with `a1` to `a8` stands above one with `b10` to `b19`, in four columns with two empty places before `b10`
- **THEN** the key down goes from `a5` to `b10` and from `b11` to `b15`, and the key up from `b12`, below an empty place, to `b10`, and from `b10` to `a7`

#### Scenario: a key pressed twice

- **WHEN** ⌘+ is pressed, and again 0.1 seconds later
- **THEN** the photo that was nearest to the middle of the screen before the first press is held until the grid is still

### Requirement: BROWSE-56.1 One size fades into the next

WHILE the size of the thumbnails changes, by fingers, a tap, a menu, or a key, the app SHALL, on a Mac, draw the two sizes (BROWSE-13.2) as strong as the first table says for the width of the columns, whether or not it changes just then, SHALL, on an iPhone and an iPad, draw the one with more columns whole from the first moment and let those with fewer come in over it or go, evenly in 0.7 seconds, also while the fingers rest, once the fingers have gone a tenth of the way to the next size, and the other way round once they have gone a tenth of the way back, SHALL let everything in the grid that is no photo, the labels and also the folders, the categories, and the tags above the photos, fade out in 0.15 seconds, and in again in 0.2 seconds once the size is reached, but WHERE no photo is on the screen, as where folders fill it, SHALL leave all that is there as it is and give the photos each size at once, and WHILE the system asks for less motion, SHALL instead draw each size only as it is at rest, and fade in 0.25 seconds from one to the next as soon as that is the nearest, or the one to go to.

On a Mac, of a way of 1 from the size with fewer columns to the one with more:

| Way | The one with more columns, beneath | The one with fewer, over it |
|---|---|---|
| 0 | 0 | 1 |
| 0.1 | 0.037 | 0.99 |
| 0.25 | 0.200 | 0.938 |
| 0.5 | 0.611 | 0.75 |
| 0.75 | 0.948 | 0.438 |
| 0.9 | 1 | 0.19 |
| 1 | 1 | 0 |

At a way w between these, the one beneath has 3p² − 2p³, where p is w / 0.87 and at most 1, and the one over it 1 − w².

#### Scenario: on a Mac

- **WHEN** the grid is 1000 points wide, and is pinched from the third size to 1.25, or from the fourth to 0.8333, halfway between the two
- **THEN** the third size is drawn with 0.611 and the fourth over it with 0.75, at once and also after two seconds in which the fingers rest

#### Scenario: on an iPhone and an iPad, apart

- **WHEN** the same grid is pinched from the third size to 1.2, and the fingers rest
- **THEN** the third size stays whole, and the fourth is drawn over it with 0.5 after 0.35 seconds and with 1 after 0.7
- **AND** pinched only to 1.04, less than a tenth of the way, the fourth does not come

#### Scenario: on an iPhone and an iPad, together

- **WHEN** it is pinched to 0.99 and rests, and then to 0.9 and rests
- **THEN** at 0.99 the second size is at once whole beneath the third, so that the sides are filled, and the third is still whole after a second, and at 0.9 the third has 0.5 after 0.35 seconds and is gone after 0.7

#### Scenario: a key

- **WHEN** ⌘+ is pressed at the third size
- **THEN** the grid is drawn in that moment as before, and is at the fourth size after a second, and after 0.15 seconds the third has 0.385 and the fourth 0.865 on a Mac, and the third 1 and the fourth 0.214 on an iPad

#### Scenario: less motion

- **WHEN** the system asks for less motion, and the grid is pinched from the third size to 1.2, and then to 1.3
- **THEN** at 1.2 nothing changes, and at 1.3 the fourth size is drawn over the third with 0.4 after 0.1 seconds and alone after 0.25, both as at rest

### Requirement: BROWSE-14.2 (manual) The zoom of the grid looks like that of Apple Photos

WHEN the size of the thumbnails changes, the app SHALL look as Apple Photos does beside it on the same kind of device, with the held photo at its height at every moment, or, where the end of the grid does not let it stay there, on a straight line to where it will be, and SHALL draw each picture in time, also with 2,000 photos and at the smallest size of a window that fills the screen.

#### Scenario: beside Apple Photos

- **WHEN** a person pinches the grid of both apps slowly, rests halfway, goes on, turns round, and lifts the fingers, on a Mac, an iPhone, and an iPad (`Tests/Manual/browse.md`)
- **THEN** in both no side is ever empty, no photo jumps, and the photo under the fingers stays under them until the grid is still
- **AND** ⌘+ and ⌘− look on the Mac like a pinch that somebody else does

#### Scenario: in time

- **WHEN** the library of 2,000 photos is pinched from the smallest size to the largest and back, on a Mac and on an iPhone, each for 10 seconds
- **THEN** Instruments counts less than 5 milliseconds of hitches in each second

### Requirement: BROWSE-15.1 At the two smallest sizes a tap on an iPhone zooms in

WHEN a person taps a photo on an iPhone while the thumbnails have one of the two smallest sizes, the app SHALL show the next larger size with that photo on the screen.

#### Scenario: a tap

- **WHEN** the thumbnails have the first size on an iPhone, and `旅行/b.png` is tapped three times
- **THEN** they have the second size, and then the third, each time with `旅行/b.png` on the screen, and still the third after the last tap
- **AND** on an iPad and on a Mac the first size stays

### Requirement: BROWSE-16.1 The photos are sorted as chosen

The app SHALL sort the photos of every place in one of the orders below (SEARCH-18.2), offered in a menu under these names, and SHALL begin with the first direction of a row when a person chooses what to sort by.

| Sort by | Directions |
|---|---|
| `拍攝日期` | `新的在前`, `舊的在前` |
| `檔名` | `A 到 Z`, `Z 到 A` |
| `標題` | `A 到 Z`, `Z 到 A` |
| `星等` | `高的在前`, `低的在前` |

#### Scenario: each order

- **WHEN** `b.png` was taken in 2024 and has the title `甲` and the rating 5, `a.png` in 2026 with the title `丙` and the rating 1, and `c.png` in 2025 with the title `乙` and the rating 3, in Traditional Chinese as in Taiwan, and each row is chosen in turn, and then its second direction
- **THEN** by date they are `a`, `c`, `b`, by filename `a`, `b`, `c`, by title `c`, `a`, `b`, and by rating `b`, `c`, `a`, and each time the other way round in the second direction

### Requirement: BROWSE-17.3 By date taken the grid is divided into sections

WHILE the photos are sorted by date taken, and the window is wide (BROWSE-62.1), the app SHALL divide them into sections (SEARCH-19.1), by year at the two smallest sizes, by month at the two in the middle, and by day at the largest, each with a label above its photos, which is scrolled with them, with its date and its number of photos, and those without a date under `沒有拍攝時間` at the end, SHALL show under the title of the grid the date of the section whose photos are at the top, also while nothing is scrolled, before the path of the place where it has one (BROWSE-10.2), and only that path WHILE a folder, a category, or a tag is at the top, and WHILE they are sorted another way, SHALL do neither. At the top is the first row of which at least half can be seen (BROWSE-43.2). On a Mac the number of selected photos stands in the place of the date and the path while the app says it (SELECTION-6.1).

#### Scenario: labels

- **WHEN** two photos were taken on 2026-08-14, one on 2026-08-02, one on 2025-08-14, and one is not downloaded, so that its date is not known
- **THEN** the labels are, at each size

| Size | Labels |
|---|---|
| first, second | `2026年` `3 張`, `2025年` `1 張`, `沒有拍攝時間` `1 張` |
| third, fourth | `2026年8月` `3 張`, `2025年8月` `1 張`, `沒有拍攝時間` `1 張` |
| fifth | `2026年8月14日` `2 張`, `2026年8月2日` `1 張`, `2025年8月14日` `1 張`, `沒有拍攝時間` `1 張` |

- **AND** sorted by filename, the grid is one section without a label

#### Scenario: the date under the title

- **WHEN** `旅行/京都` has a photo of 2026-08-14 and one of 2025-08-02, and the folder `夜` with one of 2025-08-01, it is shown at the third size, and what the table says is at the top
- **THEN** under its title stands what the row says

| At the top | Under the title |
|---|---|
| the folder `夜` | `旅行` |
| the first photo | `2026年8月 · 旅行` |
| the second photo | `2025年8月 · 旅行` |
| the second photo, at the first size | `2025年 · 旅行` |
| the second photo, sorted by filename | `旅行` |

- **AND** in All Photos, with the first photo at the top, it is `2026年8月`
- **AND** where the first photo has a restricted tag, and restricted photos are then hidden, its date is gone from the first moment on

### Requirement: BROWSE-18.4 What a thumbnail shows

The app SHALL show each photo as its thumbnail, cut to a square or whole, as chosen, SHALL mark a video, and an animated image with `GIF` or, of another format, `動圖`, SHALL let none of them move in the grid but as BROWSE-84.1 says, SHALL show a symbol where there is no thumbnail, and SHALL call the photo by its title, or by its filename where it has none.

#### Scenario: photos of each kind

- **WHEN** a library holds `a.png` with the title `清水寺`, the animated `b.gif` and `c.png`, the video `d.mov`, and `e.gif` and `f.mov`, which are not downloaded
- **THEN** each is shown as its row says, and stands still

| Photo | Thumbnail | Mark | Name |
|---|---|---|---|
| `a.png` | yes | | `清水寺` |
| `b.gif` | yes | `GIF` | `b.gif` |
| `c.png` | yes | `動圖` | `c.png` |
| `d.mov` | yes | video | `d.mov` |
| `e.gif` | a symbol | `GIF` | `e.gif` |
| `f.mov` | a symbol | video | `f.mov` |

- **AND** all are square at first, and whole once `以正方形顯示縮圖` is switched off

### Requirement: BROWSE-19.1 A photo is selected by a click and by the arrow keys

WHEN a person clicks a photo on a Mac, the app SHALL select it and no other, and WHEN they press an arrow key on a Mac or an iPad, SHALL select the first photo where none is selected, and otherwise the one beside it in the order of the grid for the left and the right, and for up and down the one in the same column of the row above or below, the last one of a row that is shorter, also across the sections, SHALL keep the selection where there is none, and SHALL bring the selected photo on the screen.

#### Scenario: rows of three in three sections

- **WHEN** the grid has three columns, and sections with the photos `a1` to `a5`, `b1` and `b2`, and `c1` to `c4`, and a key is pressed while the first photo is selected
- **THEN** the second is selected

| Selected | Key | Then |
|---|---|---|
| none | any of the four | `a1` |
| `a1` | left, up | `a1` |
| `a5` | right | `b1` |
| `b1` | left | `a5` |
| `c4` | right, down | `c4` |
| `a2` | down | `a5` |
| `a3` | down | `a5` |
| `a5` | down | `b2` |
| `b2` | down | `c2` |
| `c3` | up | `b2` |
| `b1` | up | `a4` |

- **AND** where `c4` is selected and was scrolled away, the right key brings it on the screen again

#### Scenario: a tap

- **WHEN** a photo is tapped on an iPad
- **THEN** none is selected

### Requirement: BROWSE-20.7 The menu on a photo and on a folder

WHEN a person clicks a photo with the right button or presses it long, the app SHALL offer to open it (VIEWER-1.1), to copy and to share its file, to give it a heart, or take that away (EDITING-19.1), to open the file in another app, on a Mac to show it in the Finder, and to show it in its folder, which shows that folder, or Unfiled for a photo in none, with the photo on the screen and, on a Mac, selected, and leaves out this one where that folder itself is shown, and, at the end, to make it private, or no longer so (EDITING-15.1, EDITING-18.1), SHALL offer the same for all selected photos together where the photo is one of several that are selected and none is open (SELECTION-8.1), but not to open them here or to show them in their folder, to open them in another app only on a Mac, and to show them in the Finder only where they are in one folder, SHALL leave the selection as it is, and on a folder it SHALL offer on a Mac to show it in the Finder, and then what BROWSE-66.1 and BROWSE-65.1 say.

#### Scenario: the menus

- **WHEN** the menu is opened on `旅行/a.png` in All Photos, and in `旅行`
- **THEN** it has `打開`, `拷貝`, `分享…`, `加入喜好項目`, `用其他 App 打開`, `在 Finder 中顯示`, `在資料夾中顯示`, and `設為私密`, each with the file `旅行/a.png`, and in `旅行` not `在資料夾中顯示`
- **AND** an iPhone and an iPad do not have `在 Finder 中顯示`
- **AND** the menu on the folder `旅行` has `在 Finder 中顯示` and `設為套圖` on a Mac, and only the second on an iPhone

#### Scenario: several photos

- **WHEN** `旅行/a.png` and `旅行/b.png` are selected, and the menu is opened on `旅行/a.png`, and on `z.png`
- **THEN** the first has `拷貝`, `分享…`, `加入喜好項目`, `用其他 App 打開`, `在 Finder 中顯示`, and `設為私密`, each with both files, and on an iPhone and an iPad only the first three and the last
- **AND** once `z.png` is selected too, it has not `在 Finder 中顯示`
- **AND** the menu on `z.png`, while it is not selected, is about this photo alone, and so is the menu of an open photo, also of a selected one

#### Scenario: a photo in its folder

- **WHEN** `旅行/a.png`, and then `z.png`, which is in no folder, is shown in its folder from All Photos on a Mac
- **THEN** the app shows `旅行`, and then Unfiled, with that photo selected and on the screen, and goes back to All Photos when the person asks for it

### Requirement: BROWSE-21.1 An empty grid says why

WHILE the place that is shown has no photos, the app SHALL say why, and what a person can do.

#### Scenario: each place

- **WHEN** a place has no photo
- **THEN** the text has the words of its row

| Place | The text has |
|---|---|
| All Photos of a library without photos | `沒有照片` |
| Unfiled | `沒有未歸檔的照片` |
| Untagged | `每一張都有標籤了` |
| a folder whose photos are all in folders inside it, while these are not included | `子資料夾` |
| a tag that no photo has | `沒有照片` |

### Requirement: BROWSE-22.1 When the app refreshes a library

The app SHALL refresh the open library, one refresh at a time, when an event of the table happens on that kind of device, and WHEN one happens during a refresh, SHALL refresh once more after it, however many there were.

| Event | Mac | iPhone and iPad |
|---|---|---|
| the library is opened, at the start or by switching | yes | yes |
| another program or a cloud drive changes a file (PHOTOLIST-30.3) | yes | |
| the app comes to the front | for a library on a network share | yes |
| `重新整理`, or ⌘R | yes | yes |
| the grid is pulled down | | yes |
| `隱藏私密照片` is turned on | for a library on a network share | yes |

#### Scenario: a photo that another program adds

- **WHEN** a library is open on a Mac, and another program adds `new.png`
- **THEN** the app shows it without being asked, and on an iPhone once the app comes to the front

#### Scenario: a share

- **WHEN** a library on a network share is open on a Mac, and a photo is added whose arrival the system does not tell
- **THEN** the app shows it once it comes to the front

#### Scenario: asked during a refresh

- **WHEN** a refresh runs, a photo is added that it does not find any more, and a refresh is asked for three times
- **THEN** the app refreshes the library once more after it, not three times, and shows the photo

### Requirement: BROWSE-23.1 A new list takes the place of the old one

WHEN a library is opened, the app SHALL show the list of its last refresh until the new one is there, and WHEN a refresh ends, SHALL show its list with the place and the selected photo that the person has, and each thumbnail that was made in the place of its symbol, except that a photo that is gone is no longer selected, and that WHILE a person pinches, the photos SHALL stay as they are until the fingers are lifted, but for one that is to be hidden (BROWSE-28.2), which goes at once.

#### Scenario: the list of the last refresh

- **WHEN** the app is started with a library whose list has `a.png`, `b.png` was added since, and the refresh takes long
- **THEN** the app shows `a.png` while the refresh runs, and both afterwards

#### Scenario: where the person is

- **WHEN** `旅行` is shown by filename with `旅行/b.png` selected, `旅行/a.png` is added, and the library is refreshed
- **THEN** the app shows `旅行/a.png` and `旅行/b.png` in `旅行`, with `旅行/b.png` selected
- **AND** once `旅行/b.png` is removed and the library is refreshed, nothing is selected

#### Scenario: a thumbnail that is made

- **WHEN** the thumbnail of `a.png` is not in the library any more, the app is started, and the refresh makes it again
- **THEN** the app shows a symbol, and then the thumbnail, though the list says the same of the photo

#### Scenario: during a pinch

- **WHEN** a person pinches, a photo is added, and the refresh ends
- **THEN** the grid shows the photo only once the fingers are lifted
- **AND** while restricted photos are hidden, a photo that got a restricted tag meanwhile is gone as soon as the refresh has ended

### Requirement: BROWSE-24.3 What takes long shows that it runs

WHILE a refresh has run for more than 2 seconds, the app SHALL show `正在找照片`, with the number of files that were found so far, and once it knows how many photos there are, `正在更新照片清單` in its place, with the numbers of photos that are done and that there are (PHOTOLIST-29.2), but before the first and after the last is done, while it reads the tag files, that it reads the tags (`先讀標籤`), or checks them once more (`再核對標籤`), with the number of photos that there are. It SHALL show both without a number, and without these words, WHILE `隱藏私密照片` is on. In a library that has no photo list yet, from no device (ADR-0010), it SHALL add to both that the first time takes longer (`第一次會比較久`), until a refresh has succeeded. WHILE a save has run for more than half a second, the app SHALL show `正在儲存`.

#### Scenario: a refresh

- **WHEN** a refresh of a library with 3 photos runs for 2 seconds, and goes on
- **THEN** the app shows nothing of it before the 2 seconds are over, then its text with the number 3, and no 0, and nothing again once it has ended
- **AND** where it goes on only after two photos are done, the text has the numbers 2 and 3
- **AND** in a library with 201 photos, the app says that it checks the tags once more, with the number 201, once the last one is done
- **AND** while restricted photos are hidden, the text has no number

#### Scenario: a large library that is added

- **WHEN** a person adds a folder that is a library and that no device has refreshed, with `a.png`, `b.png`, `筆記.txt`, and the folder `旅行`, and the refresh stands still for more than 2 seconds once it has come to `旅行`
- **THEN** the app shows `正在找照片` with the number 3, and that the first time takes longer, and once it knows how many photos there are, `正在更新照片清單` with that number, and still that the first time takes longer
- **AND** where restricted photos are hidden, it shows the same without a number, also from the moment on in which the person turns that on
- **AND** at the next refresh, and where another device has refreshed the library before, it says nothing of a first time

#### Scenario: a save

- **WHEN** the settings are saved while another program holds their file for longer than half a second
- **THEN** the app shows `正在儲存`, and nothing again once the save has ended

### Requirement: BROWSE-48.2 One sign that a library is being read

WHILE nothing of the open library can be shown yet, and nothing is wrong that the app could tell (BROWSE-4.2, BROWSE-6.2, BROWSE-29.2), as at the beginning of the first refresh, the app SHALL say in the place of the photos that the library is being read (`正在讀取`), with its name, whenever the text of BROWSE-24.3 is not there, and only then. In a narrow window it SHALL say in `選集`, in the place of the cards, what it says in the place of the photos that are not there, also of a share that lists nothing (BROWSE-6.2), and why it can show none (BROWSE-4.2, BROWSE-29.2). Of all these, only the text of BROWSE-24.3 SHALL have the system's sign that something runs.

#### Scenario: a library that is added

- **WHEN** `旅遊` is added on a Mac, and the drive holds its first refresh for more than 2 seconds
- **THEN** the app says `正在讀取` with `旅遊` in the place of the photos and nowhere else, and once `正在更新照片清單` is there, only this
- **AND** neither is there once the refresh has ended

#### Scenario: on an iPhone

- **WHEN** the same is done on an iPhone, and `選集` is pressed
- **THEN** it has no card and says `正在讀取` with `旅遊`, until `正在更新照片清單` is there

#### Scenario: a share that lists nothing yet

- **WHEN** a library on a network share is open on an iPhone, lists nothing when the app is started, and is not being refreshed at the moment, and `選集` is pressed
- **THEN** it has no card, and says the same as the app says in the place of the photos

#### Scenario: a library that cannot be opened

- **WHEN** the folder of the library `旅遊` is gone, the app is started on an iPhone, and `選集` is pressed
- **THEN** it has no card, and says the same as the app says in the place of the photos, with `旅遊` and `找不到`
- **AND** on a Mac the sidebar has no line, and says nothing of it

### Requirement: BROWSE-49.1 The photos of a new library come while it is read

WHILE the first refresh of a library has run for more than 2 seconds and gives photos before its end (PHOTOLIST-42.1), the app SHALL have all lines of BROWSE-7.4 in the sidebar, with the numbers of all photos of the library, for Untagged and the tags by the records that the tag files have until the library is up to date, and SHALL show in each place those of its photos that are read, each where the chosen order has it (BROWSE-16.1), with new ones at most every 2 seconds. It SHALL take none of them out of All Photos again before a refresh has succeeded, also where the first refresh starts over or is tried again, but one that is to be hidden. WHILE restricted photos are hidden, it SHALL show nothing of this before the library is up to date (BROWSE-29.2). WHILE a place, or what a person looks for in it, has no photo to show, and not all photos of the place are read, it SHALL say so (`還在讀取`) in the place of the texts of BROWSE-21.1 and FILTERBAR-13.1.

#### Scenario: photos that come

- **WHEN** `旅遊` holds `2026/a.png`, `2026/b.png` with the pinned category `地點` in `地點|京都`, `旅行/c.png`, and `d.png`, no device has refreshed it, it is opened, and the drive holds `2026/b.png` for more than 2 seconds
- **THEN** the app shows the other three, with their thumbnails, and the sidebar has `全部照片` 4, `未歸檔` 1, `未標籤` 3, `地點` 1, `2026` 2, and `旅行` 1
- **AND** `2026` shows `2026/a.png`, which can be opened, and `地點|京都` shows no photo and says `還在讀取`, and so does `2026` where a person searches for `b.png`
- **AND** once the drive lets go, `2026/b.png` is there too, and the person is still where they went

#### Scenario: a library in which many files carry tags

- **WHEN** a library without records holds 100 photos in `旅行` and the older `old.png`, is opened for the first time, and it takes minutes to find out what `old.png` carries
- **THEN** the app shows the 100 photos meanwhile, and the sidebar has `全部照片` 101 and `旅行` 100
- **AND** where restricted photos are hidden, or once the person hides them, it shows no photo and no number until that is known

#### Scenario: no more often than every two seconds

- **WHEN** the app shows `a.png` while the first refresh goes on, and `b.png` is read just after that
- **THEN** the app shows `b.png` about 2 seconds after `a.png`, and not before

#### Scenario: a library that restricts a tag

- **WHEN** a library that no device has refreshed restricts the tag `私人`, which one of its photos has, is opened, whether restricted photos are hidden or not, and its first refresh takes long
- **THEN** the app shows no photo and no number of the library before that refresh has ended (BROWSE-48.2)

#### Scenario: another library

- **WHEN** the app shows photos of `旅遊` while its first refresh goes on, and `乙` is opened
- **THEN** no photo, no number, and no folder of `旅遊` is shown from then on

### Requirement: BROWSE-50.3 Nothing is changed before the first refresh has ended

WHILE the app shows photos of a library whose first refresh has not succeeded yet (BROWSE-49.1), it SHALL let nobody change a photo, a folder, a category or a tag, a template, or the settings of the library, SHALL have none of `加入喜好項目`, `從喜好項目中移除`, `設為私密`, and `取消私密` in the menu on a photo, and the commands for them off, and nothing about sets in the menu on a folder, in the place of what BROWSE-20.7, BROWSE-65.1, BROWSE-66.1, EDITING-15.1, and EDITING-19.1 say, and SHALL add to the text of BROWSE-24.3, while that is there, that this works once all is read (`讀完以後才能更改`).

#### Scenario: while photos come

- **WHEN** a photo is open that was read, while the first refresh of the library goes on
- **THEN** neither its stars, its tags, nor its title can be changed, the commands for a new tag, a new category, a template, the settings, `加入喜好項目`, and `設為私密` are off, the menu on the photo has neither of the last two, that on its folder does not have `設為套圖`, and the text at the bottom has `讀完以後才能更改`, also while restricted photos are hidden
- **AND** all of it works once the refresh has ended, and that text is gone

#### Scenario: a first refresh that fails

- **WHEN** the app shows photos while the first refresh goes on, and the refresh fails, since the photo list cannot be written
- **THEN** the app goes on to show them and says what is wrong (BROWSE-26.2), and nothing can be changed until the person tries again and the refresh succeeds
- **AND** the photos stay while it is tried again

### Requirement: BROWSE-51.2 (manual) The photos come soon, and move nothing that a person looks at

The app SHALL show the first photos of BROWSE-49.1 at most a second after the 2 seconds are over and the files are found, however many there are and whatever they carry. WHILE photos come, it SHALL keep the photo at the top of the grid where it is, however many come in above it, SHALL stay at the very top where the person is there, so that the first photo of the order is always on the screen, and SHALL let no photo and no folder come in while a finger or a glide moves the grid. The first refresh SHALL take at most a tenth longer than one that gives no photo before its end, and BROWSE-34.3 SHALL hold meanwhile.

#### Scenario: 30,000 photos that are read for the first time

- **WHEN** a library of 30,000 photos is opened for the first time, and is scrolled, pinched, and left alone at the top and in the middle while its photos come (`Tests/Manual/browse.md`)
- **THEN** the first photos are there at most a second after `正在更新照片清單`, no photo on the screen moves but by the finger, and at the top new ones come in without the grid scrolling away

### Requirement: BROWSE-25.2 A result that is out of date is not shown

WHEN a refresh ends, the app SHALL take over its photos and its rules only where the library was neither left nor its settings or its tag list saved since the refresh began, and SHALL refresh the library once more where one of them was; a save that failed counts too, since it can have changed files; and where only records of photos were changed meanwhile (EDITING-1.1), SHALL take over the photos, with those records as the tag files have them by then and the changes that are not saved yet, SHALL hide what the refresh or such a record restricts, and SHALL refresh once more only where a change failed.

#### Scenario: the library is switched during a refresh

- **WHEN** a refresh of `甲` with `a.png` runs, `乙` with `b.png` is opened, and the refresh of `甲` ends
- **THEN** the app shows `b.png`, and at no moment after the switch `a.png`, a number or a folder of `甲`, or how far its refresh is

#### Scenario: the library is opened again during a refresh

- **WHEN** a refresh of `甲` runs, `乙` is opened, `new.png` is added to `甲`, `甲` is opened again and shows it, and then the first refresh ends, which did not find it
- **THEN** the app goes on to show `new.png`

#### Scenario: a tag is restricted during a refresh

- **WHEN** restricted photos are hidden, a refresh runs that has read the rules already, the tag `地點|京都` of `a.png` is restricted in the settings and saved, and the refresh ends
- **THEN** the app does not show `a.png` at any moment after the save, and shows a photo that was added since that refresh began
- **AND** it does not show `a.png` either where that save fails once the device's log has the tag

#### Scenario: photos are rated during a refresh

- **WHEN** a refresh runs that has read the records already, `c.png` was added before it, `a.png` is rated while it runs, and it ends
- **THEN** the app shows `c.png`, and the new rating of `a.png`, and no other refresh begins
- **AND** where restricted photos are hidden, and `b.png` got a restricted tag instead, `b.png` is at no moment shown again
- **AND** nor is it where the app rated it, and another device gave it the tag after that and before the refresh read its record

### Requirement: BROWSE-26.2 A problem leaves the photos and is told in words

IF a refresh fails, THEN the app SHALL keep the photos and the rules that it has, SHALL, while restricted photos are hidden, hide until a refresh succeeds also what the library's files restrict by then, by their restricted tags and by the records of the photos, or all of them where BROWSE-29.2 says so, SHALL say what is wrong in words that name the file, or that it cannot find the library's photos where there is none any more (PHOTOLIST-36.1), not in those of a program, until a refresh ends without it, except that where another program held a file (`CocoaError.fileLocking`), it SHALL start the refresh again by itself after a second, twice at most, and say so only where the third one fails so too; and IF a refresh reports files that it cannot read (RECORDS-5.1), THEN the app SHALL name them, as far as BROWSE-28.2 lets it. Of several problems it SHALL tell first a library that could not be made or located (BROWSE-1.4, BROWSE-4.2), until a refresh ends, then a save that failed (BROWSE-32.1), then a refresh that failed, then files that cannot be read, and then photos whose records are not known (BROWSE-28.2).

#### Scenario: settings that cannot be read

- **WHEN** a library shows `a.png`, restricted photos are not hidden, another program writes `{"folderRule": ` to `_photocase/settings.json`, and the library is refreshed
- **THEN** the app still shows `a.png`, and a text that names `settings.json`
- **AND** the text is gone after the file is whole again and the library is refreshed

#### Scenario: a tag file that cannot be read

- **WHEN** `旅行/_photocase.json` holds `{"records": [`, and the library is refreshed
- **THEN** the app shows the photos of `旅行`, and a text that names `旅行/_photocase.json`
- **AND** where restricted photos are hidden, and `_photocase.json` cannot be read, the app names this file also where `旅行/c.png` is left out since its record is not known

#### Scenario: another device restricts a tag, and the refresh fails

- **WHEN** restricted photos are hidden, `a.png` has no tag and `b.png` has `地點|京都`, the log of another device arrives, which restricts `地點|京都`, another program gives `c.png` a restricted tag, and a refresh brings the library up to date and then fails, since the photo list cannot be written
- **THEN** the app shows only `a.png`, and says what is wrong
- **AND** so it does where restricted photos were shown until then, and the switch is turned on after the refresh failed

#### Scenario: a library whose own files go away

- **WHEN** restricted photos are not hidden, a library shows `a.png`, another program moves `_photocase`, or only `_photocase/settings.json`, or only `_photocase/tag-list.json`, away, and the library is refreshed
- **THEN** the app still shows `a.png`, says what is gone by its name, and makes nothing in its place
- **AND** once that is back, a refresh takes the text away, which on a Mac comes without being asked for

#### Scenario: a library whose photos go away

- **WHEN** restricted photos are not hidden, a library shows `a.png` and `旅行/b.png`, neither is there any more, and the library is refreshed, or the app is started
- **THEN** the app still shows both, says that it cannot find the photos of `旅遊`, with `找不到` and `照片`, and at no moment that there are none
- **AND** once `a.png` is back, a refresh shows only this one, and the text is gone

#### Scenario: a file that another program holds

- **WHEN** a refresh ends once with `CocoaError.fileLocking`, and a photo was added before it
- **THEN** the app shows the photo a second later without being asked again, and no text, and those it had all the time, also while restricted photos are hidden
- **AND** where it ends so three times in a row, the app says that another program holds a file, and starts no fourth one by itself

#### Scenario: a library that cannot be made

- **WHEN** the app names a tag file that cannot be read, and the person agrees to make a library in the folder `唯讀`, in which nothing can be written
- **THEN** the app says that it could not make the library `唯讀`, and names the tag file again once a refresh has ended

### Requirement: BROWSE-27.1 The app never waits for a library

WHILE the app opens, refreshes, updates, or saves a library, it SHALL go on to do what a person asks of it, and SHALL save, one save after another, without waiting for a refresh to end.

#### Scenario: a drive that does not answer

- **WHEN** the cloud drive does not answer while a library with `a.png` and `旅行/b.png` is being opened, and while it is being refreshed
- **THEN** the size of the thumbnails changes when it is asked for, and during the refresh the folder `旅行` is shown when it is pressed, before the drive answers

#### Scenario: a save during a refresh

- **WHEN** the settings are changed and saved during a refresh that the cloud drive holds after it brought the library up to date
- **THEN** `_photocase/settings.json` has the change before the refresh ends

### Requirement: BROWSE-28.2 Restricted photos are hidden by a switch

WHILE `隱藏私密照片` is on, the app SHALL leave out of every place, number, section, and cover the photos that SEARCH-16.2 hides, with the restricted tags of the open library, SHALL, where it leaves one out since its record is not known (PHOTOLIST-6.4), say that there are photos that it does not show for now, and that they show once the switch is off, and SHALL list nowhere but in the settings, and name in no text about a problem, a restricted category or tag, what is inside one, a folder that has no shown photo, or a tag that the tag list lacks and no shown photo has. Where the app explains the switch (BROWSE-33.3), it SHALL say that a photo that has just arrived `可能會短暫出現`.

#### Scenario: a library with restricted photos

- **WHEN** the restricted tag is `分級|限制級`, the tag list has the tags `分級|限制級`, `分級|全年齡`, and `地點|京都`, `分級` and `分級|限制級` are pinned, `a.png` of 2026 has `地點|京都`, `旅行/b.png` of 2025 has `分級|限制級` and `海邊`, `秘密/c.png` of 2024 has `分級|限制級`, and `旅行/d.png` of 2023 has no tag, all is shown at first, and the switch is turned on
- **THEN** All Photos had 4 photos and has `a.png` and `旅行/d.png`, with the sections of 2026 and 2023
- **AND** the sidebar has `全部照片` 2, `未歸檔` 1, `未標籤` 1, the pin `分級` 0, and the folder `旅行` 1
- **AND** All Tags has `分級` 0 with only `全年齡` 0, and `地點` 1 with `京都` 1
- **AND** all is as before once the switch is turned off

#### Scenario: a place that is hidden

- **WHEN** the folder `秘密`, or the tag `分級|限制級`, is shown, and the switch is turned on
- **THEN** the app shows All Photos, or `分級`
- **AND** where the person came by such a place to another one, going back leaves it out, and the places on the way back have no hidden photo either

#### Scenario: a photo whose tags are not known

- **WHEN** the switch is on, the restricted tag is `分級|限制級`, and `旅行/_photocase.json` cannot be read, or holds what the app has not read yet, is not downloaded, and cannot be fetched
- **THEN** no photo of `旅行` is shown, and the app says that a file with tags cannot be read, or that it is not downloaded, without the name `旅行`

#### Scenario: a photo whose record is not known

- **WHEN** the switch is on, the restricted tag is `分級|限制級`, `a.png` and `旅行/b.png` are shown, and then `旅行/b.xmp`, which is not downloaded and which the drive cannot fetch, comes beside `旅行/b.png`, a photo without a record, or `旅行/_photocase.json`, which alone has the record of `旅行/b.png`, is removed
- **THEN** once the library is refreshed, only `a.png` is shown, and a text has `先不顯示` and `隱藏私密照片`, and neither `旅行` nor `b.png`
- **AND** both photos are shown without that text once the switch is off, and also while it is on where the library restricts nothing

### Requirement: BROWSE-29.2 A photo that could be restricted is not shown at any moment

WHILE restricted photos are hidden, the app SHALL show a photo only once it is sure that the photo is not restricted: not before the library was brought up to date since it was opened, not where the last list, or the library's files as they are by then, say that it is (SEARCH-16.2), not where its record is not known by then (PHOTOLIST-6.4, PHOTOLIST-37.3), not where the file that the last list tells of is no longer there, and not where the photo could be the one of a record that waits for its file and has a restricted tag (RECORDS-25.4); and IF the library cannot be brought up to date, when it is opened or by a later refresh, or has lost one of its own files or every photo (LIBRARY-35.1, PHOTOLIST-36.1), THEN the app SHALL show none of its photos, and say what is wrong and what helps: to connect to the network (`連上網路`) where a file is not downloaded, or to turn `隱藏私密照片` off, except that BROWSE-26.2 holds alone where another program holds a file, before the third time, and BROWSE-38.2 where a person opened the library without the file that it lacks.

#### Scenario: moments

- **WHEN** restricted photos are hidden, the restricted tag is `分級|限制級`, a library was refreshed with `a.png` without a tag and `b.png`, then something of the table happens, and the app is started
- **THEN** it shows `a.png` in the end, and at no moment `b.png`, its number, its thumbnail, or its folder

| What happens before the start |
|---|
| `b.png` had the tag `分級|限制級` at the last refresh already |
| the log of another device arrives, which restricts `地點|京都`, the tag of `b.png` |
| another program gives `b.png` the tag `分級|限制級` in the tag file |
| the same, and `c.png`, which was there at the last refresh too, is a copy of `b.png`; then neither of the two is shown |
| the tag of `b.png` is renamed from `分級|限制級` to `分級|R18`, and the old name is taken off the restricted tags |
| another program gave `b.png` the tag in the tag file, and then renamed it to `c.png`, which takes the record with it |
| `b.png`, which had the tag, was renamed by another program to `c.png` beside a new `d.png` of the same size and modification time, so that neither is known to be the one; then neither `c.png` nor `d.png` is shown |
| `b.xmp`, which is not downloaded and which the drive cannot fetch, comes beside `b.png`, which has no record |
| the tag file is removed that alone has the record of `b.png`, with the tag `地點|京都` |

#### Scenario: a restricted tag that the person takes off one of two copies

- **WHEN** `a.png` and its copy `b.png` have the tag `分級|限制級`, the person takes it off `b.png` in the details, and hides restricted photos before the library is refreshed again
- **THEN** the details of `b.png` say at once that it looks like `a.png` (VIEWER-23.1), and neither of the two is shown once they are hidden

#### Scenario: a photo that the person makes private before they hide such photos

- **WHEN** `b.png` is a copy of `a.png`, restricted photos are not hidden, the person gives `a.png` the tag `分級|限制級`, and hides them before the library is refreshed again
- **THEN** the details of `b.png` say at once that it looks like `a.png` (VIEWER-23.1), and neither of the two is shown once they are hidden

#### Scenario: while the library is being brought up to date

- **WHEN** restricted photos are hidden, or the switch is turned on just then, and bringing the library up to date after it was opened takes long
- **THEN** the app shows no photo and no number of the library until that is done, and then `a.png` while the refresh goes on

#### Scenario: a library that cannot be brought up to date

- **WHEN** restricted photos are hidden, a log that the app has not read is not downloaded and cannot be fetched, and the app is started
- **THEN** the app shows no photo, and says that the log is not downloaded, with `連上網路` and `隱藏私密照片`
- **AND** once the switch is turned off, it shows the photos of the last list, and once it is on again, the log can be fetched, and the person tries again, those that are not restricted

#### Scenario: a library that has lost its own files, or its photos

- **WHEN** restricted photos are hidden, a library shows `a.png` and not `b.png`, `_photocase`, only one of the two files of BROWSE-4.2, both photos, or, on a network share, all of it is moved away, and the library is refreshed
- **THEN** the app shows no photo, says what is wrong, with `隱藏私密照片`, and shows at no moment `b.png` or a library without photos
- **AND** once that is back, a refresh shows `a.png`
- **AND** it shows no photo either where the switch is turned on only after the refresh

#### Scenario: settings that go while the library is opened

- **WHEN** restricted photos are hidden, only `_photocase/settings.json` says that the tag of `b.png` is restricted, the app is started, and that file is moved away while the app waits for it
- **THEN** the app shows no photo at any moment, and makes no new `_photocase/settings.json`

#### Scenario: an `.xmp` file that carries nothing

- **WHEN** restricted photos are hidden, `b.xmp` beside `b.png`, a photo without a record, carried nothing at the last refresh, and the app is started
- **THEN** the app shows `b.png` once the library was brought up to date, before the refresh has ended

#### Scenario: a log that arrives later

- **WHEN** a library shows `a.png` and `b.png`, the log of another device arrives, which restricts the tag of `b.png`, is not downloaded, and cannot be fetched, and the library is refreshed while restricted photos are hidden, or before the switch is turned on
- **THEN** from then on the app shows no photo, and says that the log is not downloaded, as when it is started
- **AND** once the log can be fetched and the person tries again, it shows `a.png`

#### Scenario: another library

- **WHEN** restricted photos are hidden, `甲` restricts nothing, `乙` restricts the tag of its only photo, and `乙` is opened
- **THEN** the photo is not shown at any moment

### Requirement: BROWSE-30.1 The settings of a library

The app SHALL offer a screen for the organizing rules of the open library (LIBRARY-5.1), with the folder rules below to choose from or one that is typed, and beside three of the fields what can be entered there, SHALL offer to save while no save runs, and WHEN a person saves it, SHALL change in the library only what the person changed, and close the screen, and WHEN they close it otherwise, SHALL change nothing.

| Folder rule | Its name |
|---|---|
| `{yyyy}/{yyyy}-{mm} {event}` | `年／年-月 事件（預設）` |
| `{yyyy}/{yyyy}-{mm}/{event}` | `年／年-月／事件（三層）` |
| `{yyyy}/{yyyy}-{mm}-{dd} {event}` | `年／年-月-日 事件` |
| `{place}/{yyyy}-{mm} {event}` | `地點／年-月 事件` |
| `{yyyy}/{event}` | `年／事件` |
| `收藏/{類型}/{作者}` | `收藏／類型／作者（插畫收藏）` |

| Field | What stands beside it |
|---|---|
| the folder rule | `{yyyy} 年、{mm} 月、{dd} 日、{event} 事件、{place} 地點。也可以用分類的名稱，例如 {類型}、{作者}、{作品}，會換成照片在那個分類裡的標籤。` |
| the folder rule for screenshots and documents | `留空就不分開` |
| the filename rule | `{date} 拍攝日期、{keywords} 關鍵字、{original} 原檔名` |

#### Scenario: rules are changed

- **WHEN** the screen is opened, each of the rules but the restricted tags is changed, and it is saved
- **THEN** the three fields had their texts beside them, the screen is closed, and `_photocase/settings.json` holds the new rules
- **AND** nothing has changed where the screen is closed without saving, and it then opens with the library's rules

#### Scenario: another device changes a rule meanwhile

- **WHEN** the screen is open, another program restricts `人物|家人` and changes the filename rule to `{original}`, the library is refreshed, and the person changes the folder rule to `{yyyy}` and saves
- **THEN** the settings hold the folder rule `{yyyy}`, the filename rule `{original}`, and the restricted tag `人物|家人`

#### Scenario: no library is open

- **WHEN** the app has no library
- **THEN** the screen cannot be opened

### Requirement: BROWSE-31.1 Restricted tags are picked from a menu

WHILE the settings are open, the app SHALL offer the categories and tags of All Tags in a menu, SHALL restrict the one that is picked, SHALL show the restricted tags as LIBRARY-34.1 gives them, each tag in one line with its old names, and with `已不在標籤清單裡` where the tag list lacks it, SHALL take a tag off together with its old names, and SHALL say, before it is saved, how many photos that are restricted now will not be, whether or not they are hidden; and IF the core cannot give the restricted tags, as where a log is not downloaded, THEN the settings SHALL stay closed, and the app SHALL say what is wrong as in BROWSE-26.2.

#### Scenario: a tag is picked

- **WHEN** the tag `分級|限制級` of `b.png` is picked twice from the menu, restricted photos are hidden, and the settings are saved
- **THEN** the settings showed one line, `分級 › 限制級`, `b.png` was shown until they were saved, and it is not shown afterwards

#### Scenario: a tag with an old name is taken off

- **WHEN** the restricted tag `分級|限制級`, which two photos have, was renamed to `R18`, and `分級 › R18` is taken off
- **THEN** its line had the old name `分級 › 限制級`, no line is left, the app says that `2 張` will be shown, and after saving neither name is restricted
- **AND** where both were hidden, they are shown once the settings are saved, and not before

#### Scenario: a name that the tag list lacks

- **WHEN** the restricted tag `分級|限制級` was deleted from the tag list, and no photo has it
- **THEN** its line has `已不在標籤清單裡`, it can be taken off, and the app says nothing about photos

#### Scenario: a log that is not downloaded

- **WHEN** a library is open, a log arrives that is not downloaded and cannot be fetched, and the settings are asked for
- **THEN** they do not open, and the app says that this log is not downloaded
- **AND** where the folder of the library is gone after that, and the library is refreshed, the app says only this

#### Scenario: a photo that stays restricted

- **WHEN** `b.png` has the tags `分級|限制級` and `人物|家人`, both are restricted, and one is taken off
- **THEN** the app says nothing about photos

### Requirement: BROWSE-32.1 A save that fails is not lost

IF a save fails, THEN the app SHALL say that it was not finished and why, until a save succeeds or the settings are closed, SHALL keep what the person entered, SHALL, while restricted photos are hidden, hide what the save restricts until a refresh that began after it succeeds, SHALL refresh the library, SHALL offer to try again, and to save, only once that refresh has ended, and, where that refresh failed too, SHALL refresh the library again before it saves once more what was entered when the person asked for it.

#### Scenario: a file that cannot be written

- **WHEN** nothing can be written in `_photocase`, the folder rule is changed to `{yyyy}`, and the settings are saved
- **THEN** the screen is still open with `{yyyy}`, and the app says that this was not finished, offers to try again only once the refresh has ended, and shows the photos all the time
- **AND** once the folder can be written again and the person tries again, the settings hold `{yyyy}`, and the screen and the text are gone
- **AND** where that refresh failed too, the library is refreshed before the settings are saved, whether the person tries again or presses the button that saves
- **AND** where the tag `地點|京都` of `a.png` was restricted in that save, and restricted photos are hidden, `a.png` is hidden though the save failed, and shown again after the refresh only where no file of the library restricts the tag

#### Scenario: a save without every log

- **WHEN** restricted photos are hidden, a log arrives that is not downloaded and cannot be fetched, and settings with one more restricted tag are saved
- **THEN** the app shows no photo, and keeps what the person entered, also when it comes to the front
- **AND** once the log can be fetched and the person tries again, the settings are saved and closed, and the photos are shown that are not restricted

#### Scenario: more than one problem

- **WHEN** a save fails, `旅行/_photocase.json` cannot be read, and the refresh after the save succeeds
- **THEN** the app still says that the save was not finished, and once the settings are closed, names `旅行/_photocase.json`

### Requirement: BROWSE-33.3 Every command says what it does

The app SHALL have the commands below with these names and keys on every device with a keyboard, also while a photo is open, but for `放大縮圖` and `縮小縮圖`, in whose place VIEWER-16.2 then has others, and SHALL tell for each of them, for the pointer that rests on its button and for assistive technology, what it does and its key.

| Command | Key |
|---|---|
| `加入照片庫…` | ⌘O |
| `照片庫`, which is the menu of the libraries | |
| `設定…` | ⌘, |
| `返回` | ⌘[ |
| `全部照片`, `未歸檔`, `所有標籤`, `未標籤` | ⌘1, ⌘2, ⌘3, ⌘4 |
| `重新整理` | ⌘R |
| `放大縮圖`, `縮小縮圖` | ⌘+, ⌘− |
| `以正方形顯示縮圖` | |
| `顯示子資料夾中的照片` | ⌥⌘S |
| `隱藏私密照片` | ⇧⌘H |
| `排序`, which is the menu for sorting | |
| `篩選` | ⌥⌘F |
| `搜尋` | ⌘F |

#### Scenario: what each says

- **WHEN** a library is open
- **THEN** each command has its name and its key, and a text that is more than its name and has the key
- **AND** so has the button that takes a tag off the restricted ones, with the name of the tag

#### Scenario: what cannot be done

- **WHEN** the app has no library
- **THEN** only `加入照片庫…`, `照片庫`, and those for how thumbnails look, `放大縮圖`, `縮小縮圖`, `以正方形顯示縮圖`, and `隱藏私密照片`, can be used

### Requirement: BROWSE-34.3 (manual) A large library stays quick

WHILE a library of 30,000 photos is shown, also one in which a folder that is open in the sidebar holds 1,400 folders, the app SHALL scroll the grid and the sidebar and pinch without visible stutter, SHALL show the first row of a place at most 0.3 seconds after it is pressed, and SHALL as quickly open and close a folder in the sidebar, fold what stands above the photos (BROWSE-70.1), and sort the folders another way (BROWSE-71.1), also while a refresh runs, and while one after another gives a new list, as where another program writes tags beside the app.

#### Scenario: 30,000 photos

- **WHEN** a library of 30,000 photos in 100 folders is made by the script in `Tests/Manual`, is scrolled from the top for 10 seconds, pinched from the smallest to the largest size and back, and ten folders are pressed one after another, on a Mac and in the simulator of an iPhone, and the screen is recorded (`Tests/Manual/browse.md`)
- **THEN** no picture of the recording stands still for longer than 0.1 seconds while a finger moves, and each folder has its first row at most 0.3 seconds after the press

#### Scenario: 1,400 folders in one

- **WHEN** a library of 35,000 photos, whose folder `漫畫` holds 1,400 folders, is made by the same script, `漫畫` is opened and closed in the sidebar, pressed, scrolled, folded, and sorted, and then `全部照片` and `漫畫` are pressed in turn while it is open in the sidebar, once while nothing else goes on, and once while a program writes a tag file every three seconds
- **THEN** each of these shows at most 0.3 seconds after the press, and no picture of the recording stands still for longer than 0.1 seconds while a finger moves

### Requirement: BROWSE-72.2 (manual) The folders stay open and in their place

WHEN a refresh gives a new list, or the folders are sorted another way, the app SHALL leave open in the sidebar those that a person opened; WHEN a refresh gives a new list, SHALL leave at its height on the screen the first line of the sidebar that can be seen and has the same number and newest photo as before, and in the same way the first card that can be seen, but WHERE the sidebar or the grid is at its very top, SHALL leave that there; and WHEN a person folds the folders above the photos, shows them again, or sorts them by the menu at their title, SHALL leave that title at its height, but WHILE the size of the thumbnails changes, the held photo (BROWSE-55.1); each as far as can be scrolled.

#### Scenario: tags that another program writes

- **WHEN** `漫畫` with its 1,400 folders is open in the sidebar and shown, both are scrolled to the middle, the pointer rests on a line, and a program writes a tag file every three seconds for half a minute (`Tests/Manual/browse.md`)
- **THEN** `漫畫` stays open, no line and no card moves or flashes, and the line that is pressed then is the one that was under the pointer

#### Scenario: a folder that comes

- **WHEN** the same is so, the folders are sorted by name, and a folder with a photo comes that stands above all that can be seen
- **THEN** the line under the pointer and the first card that can be seen are still at their height, and `漫畫` has one more
- **AND** where the sidebar or the grid was at its very top, it still is, also where `未歸檔` comes in above

#### Scenario: a folder that goes up

- **WHEN** the same is so, the folders are sorted by `照片數量`, and forty photos come into the folder whose line is the first that can be seen
- **THEN** that line goes up, the one that was below it is still at its height, and `漫畫` is still open

#### Scenario: at the title above the photos

- **WHEN** the grid is scrolled until the title `資料夾` of `漫畫` is right below the bar, the title is pressed twice, and `照片數量` is chosen there
- **THEN** the title stays where it is each time, with the photos, the cards, and then the folders with the most photos right below it, and `漫畫` is still open in the sidebar

#### Scenario: in the glide of a zoom

- **WHEN** photos of `漫畫` are on the screen, ⌘+ is pressed on a Mac, and `照片數量` is chosen in the menu bar before the grid rests
- **THEN** the cards are in the new order at once, and the photo nearest to the middle is still where the zoom leads it

### Requirement: BROWSE-35.4 (manual) What the system gives stays

The app SHALL leave in place what the system gives such an app: the button and ⌃⌘S that hide the sidebar, the swipe that goes back, the tap on the status bar that scrolls to the top, the size of the text that the person has set, and the reading aloud of what is on the screen.

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/browse.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each of these works as it does in Apple Photos, every button that is only an icon shows its text under the resting pointer, and no animated image moves in the grid while `播放動圖` is off (BROWSE-84.1)

### Requirement: BROWSE-36.1 (manual) Access to a folder outlasts a restart

WHEN the app is started again, it SHALL open a library that was chosen in the system's folder picker without asking for the folder again, also after the folder was moved on the same volume.

#### Scenario: chosen in the picker

- **WHEN** a library is chosen in the picker on a Mac, and one in On My iPhone in the simulator, the app is quit, the folder is moved, and the app is started
- **THEN** the app shows the photos of the library at its new place, and saves its settings there

### Requirement: BROWSE-37.5 (manual) Where the commands are

The app SHALL have one window, and SHALL have the commands of BROWSE-33.3 in the places below.

| Place | Commands |
|---|---|
| above the sidebar, the menu `照片庫` | the libraries of the list, `加入照片庫…`, removing the open one from the list, and on an iPhone and an iPad `設定…` |
| above the grid of a wide window | `返回`, which on an iPad is the system's own button and is there only where there is a place to go back to, and the menu `排序` with what to sort by, the directions, `顯示子資料夾中的照片`, `以正方形顯示縮圖`, `隱藏私密照片`, `放大縮圖`, and `縮小縮圖`; a button for `以正方形顯示縮圖` before that menu, as the prototype has it: named by what a press does, `以完整比例顯示縮圖` with the symbol `rectangle.arrowtriangle.2.outward` while the thumbnails are square, and `以正方形顯示縮圖` with `rectangle.arrowtriangle.2.inward` while they are whole, also for assistive technology and where the system puts it into a menu, with the help `以正方形或完整比例顯示縮圖`, and never drawn as pressed; `篩選`, and the search field |
| above the grid of a narrow window | the system's button that goes back, where there is a place to go back to, and one menu, `排序與篩選`, with what to sort by, the directions, `篩選`, `顯示子資料夾中的照片`, `以正方形顯示縮圖`, `隱藏私密照片`, `放大縮圖`, and `縮小縮圖` |
| above the page of `選集` | a menu with `顯示全部` and `收合全部`, which unfold and fold all of its sections, and `重新排列釘選…`, a list in which a person drags the pins into another order (TAGMANAGER-15.1), and beside it the menu `照片庫` |
| at the title `資料夾` above the photos, also while it is folded | the menu `排序資料夾`, a button that is only the icon of `排序`, with what to sort the folders by and the directions (BROWSE-71.1) |
| the menu on the section `資料夾` of the sidebar, by a right click, or by a long press on an iPad, and on that of `選集`, by a long press | the same |
| the menu on a card, by a long press | that of its line in the sidebar |
| the menu bar of a Mac | every command of BROWSE-33.3, the libraries of the list, and removing the open one from the list; in its menu `排序` what to sort the folders by and the directions stand under `資料夾`, below those of the photos |

#### Scenario: on each kind of device

- **WHEN** each of these menus is opened on a Mac, an iPhone, and an iPad (`Tests/Manual/browse.md`)
- **THEN** it has the commands of its row, and one that cannot be used now is grey

### Requirement: BROWSE-39.1 (manual) The photos reach both edges

WHILE an iPhone is held sideways, the app SHALL let the photos of the grid reach the left and the right edge of the screen, and SHALL keep titles, labels, and the lines above the photos clear of the camera and the corners.

#### Scenario: held sideways

- **WHEN** All Photos and a folder with folders in it are shown in the simulator of an iPhone with a camera in the screen, turned to each side (`Tests/Manual/browse.md`)
- **THEN** no strip without photos is beside the grid at either edge, and no text is cut off

### Requirement: BROWSE-40.1 The app switcher shows no photo of a library that restricts some

WHILE the app is not in front on an iPhone or an iPad, and the open library restricts a tag, the app SHALL cover all of its window, and what lies over it, such as the details or the sharing of a photo, whether or not restricted photos are hidden, so that the picture that the system keeps of it has no photo.

#### Scenario: leaving the app

- **WHEN** a library is open that restricts `分級|限制級`, the person goes to another app, and comes back
- **THEN** the window is covered while the app is away, also where a photo is open, and not after that
- **AND** it is never covered where the library restricts nothing, nor on a Mac

### Requirement: BROWSE-43.2 (manual) Turning an iPhone keeps the place in the grid

WHEN an iPhone is turned, the app SHALL still show at the top of the grid, as far as the grid can be scrolled, what stood there before, the photo with the date of its section under the title (BROWSE-17.3), or the line of a folder, a category, or a tag above the photos, and SHALL show it there also after the iPhone is turned back, unless the person has scrolled meanwhile.

#### Scenario: turned and turned back

- **WHEN** a folder with 40 folders in it and All Photos are scrolled down, and the iPhone is turned to its side and back (`Tests/Manual/browse.md`)
- **THEN** each time the folder that was the first at the top is in the first row of which at least half can be seen, and so is the photo, with the date of its section under the title

### Requirement: BROWSE-44.1 (manual) Another size of the window keeps the place in the grid

WHEN the window of a Mac or an iPad gets another size, the app SHALL still show at the top of the grid, as far as the grid can be scrolled, what stood there before, as BROWSE-43.2 says of an iPhone that is turned.

#### Scenario: narrower and wider

- **WHEN** All Photos is scrolled down by some screens, twice, to two places, and at each the window is drawn narrower, wider, and lower (`Tests/Manual/browse.md`)
- **THEN** each time the photo that was the first at the top is in the first row of which at least half can be seen, and never one from a place at which the grid stood before

### Requirement: BROWSE-54.2 (manual) A place is shown where a person stopped

WHEN a person goes to a place by the sidebar, or in a narrow window by a card or `圖庫` (BROWSE-60.1), in which they were since the app was started, the app SHALL show at the top of the grid, as far as the grid can be scrolled, what stood there when they left, as BROWSE-43.2 says of an iPhone that is turned, and where they were at the very top, the very top; and WHEN they go to a place for the first time, did not leave its beginning the last time, or none of what they saw there is in it any more, SHALL show its beginning: the top of the grid, but in All Photos, WHILE the photos are sorted by the date taken with the oldest first, the newest photo as the last one on the screen, where it SHALL stay WHEN newer ones come.

#### Scenario: away and back

- **WHEN** All Photos is scrolled down by some screens, a folder is chosen and scrolled, and All Photos and the folder are chosen once more, on a Mac in the sidebar and on an iPhone in the tabs and on the card of the folder (`Tests/Manual/browse.md`)
- **THEN** each time the photo that was the first at the top when the place was left is in the first row of which at least half can be seen

#### Scenario: the app is started

- **WHEN** the app is quit with All Photos scrolled down, and started again, once with the newest photos first and once with the oldest first
- **THEN** the newest photo is on the screen both times

### Requirement: BROWSE-46.3 (manual) One frosted band is behind the top

WHILE the grid of a wide window is scrolled, the app SHALL show what goes under the title and the buttons above it, a photo as well as a folder, a category, a tag, or a label, blurred and toned down through one band, which ends in a straight edge right below them, as in Apple Photos on a Mac with macOS 27, or WHILE the row of `篩選` is there (FILTERBAR-3.2), right below that row, SHALL show everything below that edge as it is, SHALL have no second band and no other line there, neither between the buttons and the row nor behind a label between the photos, and SHALL keep the title, the date under it (BROWSE-17.3), the buttons, and the capsules legible over bright and over dark photos, in the light and in the dark appearance.

#### Scenario: on a Mac

- **WHEN** the steps of `Tests/Manual/browse.md` are done by a person on a Mac with macOS 27
- **THEN** each holds

#### Scenario: on an iPad

- **WHEN** the same steps are done in the simulator
- **THEN** each holds

### Requirement: BROWSE-47.1 The switch says how a photo becomes private

WHEN a person turns `隱藏私密照片` on while the open library restricts nothing, the app SHALL say that this library has no private photo yet (`還沒有私密照片`), and how one becomes private: `設為私密` in the menu on a photo, with a right click on a Mac (`按右鍵`), and with a long press on an iPhone and an iPad (`長按`); after every text about a problem, and until the library restricts something, the switch is off, or the person goes to another place or library.

#### Scenario: a library without a private photo

- **WHEN** a library restricts nothing, and the switch is turned on, on a Mac and on an iPhone
- **THEN** every photo is still shown, and a text has `還沒有私密照片`, `設為私密`, and `按右鍵`, or `長按`
- **AND** it is gone once another place is shown, the switch is turned off, or a photo is made private, and after a start with the switch on there is none

#### Scenario: a library that restricts a tag

- **WHEN** a library restricts `分級|限制級`, which no photo has, and the switch is turned on
- **THEN** the app says nothing of it

### Requirement: BROWSE-57.1 The photos with a heart are a place

WHILE a shown photo has a heart, the app SHALL have in the sidebar, right after `全部照片` (BROWSE-7.4), the line `喜好項目`, with the number of those photos, SHALL show them there in the grid, in the order that is set, as Unfiled does with its own, SHALL bring the line, its number, and that grid up to date at once when a person gives a photo a heart or takes one away, and WHERE the last one goes while the place is shown, SHALL still show it (BROWSE-11.1), without the line, and say `還沒有喜好項目`, and how a photo gets there. WHILE restricted photos are hidden, it SHALL count and show none of them, and say the same where one of them has a heart as where none does.

#### Scenario: from the first heart to the last

- **WHEN** a library holds `a.png`, `旅行/b.png`, and `c.png`, no photo has a heart, `a.png` and `旅行/b.png` get one, `喜好項目` is chosen, and both are taken away there, one after the other
- **THEN** the sidebar has no line `喜好項目` at first, then `喜好項目` 2 between `全部照片` and `未歸檔`, and the grid of this place has these two photos
- **AND** then the line has 1 and the grid `旅行/b.png` alone, and then the line is gone, the place is still shown, and its text has `還沒有喜好項目`

#### Scenario: a photo that is opened there

- **WHEN** `a.png` and `旅行/b.png` have a heart, `a.png` is opened in `喜好項目`, `.` is pressed, and then →
- **THEN** `a.png` is still open, and then `旅行/b.png`, and once that is closed, the grid has it alone

#### Scenario: another device

- **WHEN** the `iPhone` gives `c.png` a heart, and the library is refreshed on the Mac while `喜好項目` is shown there
- **THEN** the grid and the number have it too

#### Scenario: a private photo with a heart

- **WHEN** `a.png` has a heart, `b.png` one and the restricted tag `分級|限制級`, `喜好項目` is shown, and `隱藏私密照片` is turned on, and then `a.png` loses its heart
- **THEN** from the first moment on the line has 1 and the grid `a.png` alone, and then there is no such line, and the text is that of a library in which no photo has a heart
- **AND** nothing on the screen says that there is another

#### Scenario: a photo that is just made private

- **WHEN** neither change is saved yet, and `a.png` gets a heart and is made private while restricted photos are hidden, or is made private, gets a heart, and `隱藏私密照片` is turned on
- **THEN** the sidebar has no line `喜好項目` and the grid no `a.png` from that moment on, also once both are saved and after a refresh, and once the switch is off, the line has 1

### Requirement: BROWSE-58.1 A thumbnail says that its photo has a heart

The app SHALL say of each photo in the grid whether it has a heart, in every place and at every size, beside what BROWSE-18.4 has, from the moment on at which a person gives it one or takes it away, also before that is saved.

#### Scenario: given, and taken away

- **WHEN** `a.png` and the video `b.mov` get a heart while the save is held, and that of `b.mov` is taken away once it is saved
- **THEN** both thumbnails have one at once, `b.mov` beside its mark, and then `a.png` alone, also after a refresh and after the app was started again

### Requirement: BROWSE-66.1 A folder is made a set in its menu, and says that it is one

The app SHALL offer in the menu on a folder, in the sidebar, above the photos (BROWSE-10.2), and on a card (BROWSE-61.2), on every device, `設為套圖`, or `取消套圖` where it is a set (RECORDS-68.1), WHERE the folder has a shown photo of its own, SHALL have for a set in each of these places another symbol than for other folders, and the word `套圖` in its text for the pointer and for assistive technology, from the moment on at which a person chooses one of the two, also before that is saved, and once a refresh has found it, and SHALL do and say of a folder without a shown photo of its own what it would where nobody had called it a set.

#### Scenario: a set, and none again

- **WHEN** `漫畫/第一話` and `漫畫/第二話` hold a photo each, `漫畫` holds none of its own, `漫畫` is shown, a refresh is held, and `設為套圖` is chosen in the menu on `漫畫/第一話`, on a Mac, an iPad, and an iPhone
- **THEN** its line in the sidebar and the one above the photos have another symbol than those of `漫畫/第二話`, and a text with `套圖` and `第一話`, before that refresh ends, also after it, and after the app was started again, and the menu on it has `取消套圖`
- **AND** once that is chosen, both lines are as they were at first
- **AND** neither the menu on `漫畫` nor that on All Photos, a category, or a tag has one of the two

#### Scenario: a card

- **WHEN** `旅行` holds a photo and is in no other folder, and `設為套圖` is chosen in the menu on its card in `選集` on an iPhone, and then `取消套圖`
- **THEN** the card has at once the symbol of a set and a text with `套圖`, and then neither

#### Scenario: another device

- **WHEN** another device makes `漫畫/第一話` a set, and the library is refreshed
- **THEN** its lines say so, and the menu on it has `取消套圖`

#### Scenario: private photos

- **WHEN** `私人` is a set, both its photos have the restricted tag `分級|限制級`, `私人/公開` holds another photo, and `隱藏私密照片` is turned on
- **THEN** from the first moment on the lines and the menu of `私人` are those of a folder that nobody has called a set, and nothing else on the screen says that it is one
- **AND** once the switch is off again, it is a set as before

### Requirement: BROWSE-65.1 The folders in a folder are made sets together

WHERE at least one of the folders directly inside a folder has a shown photo of its own, the app SHALL offer in the menu on the outer one (BROWSE-66.1), after what that has for this folder itself, `將裡面的資料夾設為套圖`, or, where each of those is a set already, `取消裡面的套圖`, SHALL make all of them sets by the first, and end that for all of them by the second, as one change (EDITING-25.1), without a question, and at once on the screen, as BROWSE-66.1 has it for one, and SHALL neither change nor tell of any other folder: not the outer one itself, not one further inside, and not one directly inside that has no shown photo of its own.

#### Scenario: all of them, and none again

- **WHEN** `漫畫` holds a photo, and the folders `第一話`, which is a set, and `第二話` with a photo each, and `特典`, which holds only the folder `海報` with a photo, `漫畫` is shown, a refresh is held, and `將裡面的資料夾設為套圖` is chosen in the menu on `漫畫`, on a Mac, an iPad, and an iPhone
- **THEN** before that refresh ends, `漫畫/第一話` and `漫畫/第二話` are sets on the screen, and `漫畫`, `漫畫/特典`, and `漫畫/特典/海報` are none, and the menu on `漫畫` has `設為套圖` and `取消裡面的套圖`, and once all is saved, the tag files of these two alone say that they are sets, and one more change is in the log, which names `漫畫/第二話` alone
- **AND** once `取消裡面的套圖` is chosen, neither is a set, by one change that names both, and the menu has `設為套圖` and `將裡面的資料夾設為套圖`

#### Scenario: where it is offered

- **WHEN** no folder of that library is a set
- **THEN** the menu on `漫畫` has `設為套圖` and `將裡面的資料夾設為套圖`, that on `漫畫/特典` only the second, and that on `漫畫/第一話` only the first
- **AND** the menu on All Photos, a category, or a tag has neither

#### Scenario: private photos

- **WHEN** both photos of `漫畫/私人` have the restricted tag `分級|限制級`, `隱藏私密照片` is on, `漫畫/私人` is a set or is none, and the folders in `漫畫` are made sets, and then none again
- **THEN** the menu on `漫畫` has `取消裡面的套圖` after the first, `漫畫/私人` is what it was, and nothing on the screen names it at any moment

### Requirement: BROWSE-60.1 A narrow window has tabs

WHILE the window is narrow, the app SHALL have in the place of the sidebar the tabs `圖庫`, which is All Photos, `選集` (BROWSE-61.2), and `搜尋` (FILTERBAR-26.1), SHALL begin in `圖庫` with each library, SHALL show every other place that a person chooses on a card or by a command in `選集`, with its page to go back to, SHALL keep the places that were opened in a tab while a person is in another one, and WHEN they press the tab that they are in, SHALL go back to where it begins, or, where they are there already, scroll to its top, or in `搜尋` put the cursor into the field. WHEN the window gets narrow or wide, the app SHALL still show the same place, with those to go back to, and the same open photo, but `搜尋` where a text is entered (FILTERBAR-26.1), and All Photos where the page of `選集` was shown.

#### Scenario: from tab to tab

- **WHEN** a library with `a.png` and `旅行/京都/b.png` is open on an iPhone, the card `旅行` is pressed, `京都` is opened from there, and then `圖庫` is pressed, and `選集`
- **THEN** the app shows `京都`, then All Photos with nothing to go back to, and then `京都` again, from where the person goes back to `旅行`, and to the page of `選集`
- **AND** where `選集` is pressed once more in `京都`, the app shows its page, and where `圖庫` is pressed once more at All Photos, the top of the grid
- **AND** `未歸檔` chosen with ⌘2 is shown in `選集`, and `全部照片` chosen with ⌘1 is `圖庫`
- **AND** once another library is opened, the app is at once in `圖庫`, and `選集` at its page, with no card of the library before

#### Scenario: a window that gets narrow, and wide again

- **WHEN** on an iPad `旅行` is chosen in the sidebar, `京都` is opened from it, and in that `b.png`, and the window gets narrow, and wide again
- **THEN** `b.png` stays open, and behind it is `京都`, narrow in `選集`, from where the person can go back to `旅行` and to the page, and wide with `旅行` to go back to
- **AND** All Photos is `圖庫` in the narrow window, and where the page of `選集` is shown when the window gets wide, the app shows All Photos

### Requirement: BROWSE-61.2 What `選集` has

WHILE the window is narrow, the app SHALL have on the page of `選集` the sections below, in this order, each with a card for each place, SHALL say on a card the name of the place, the path that BROWSE-7.4 has beside a pin, and the number of photos there, or for a category the number of tags in it at any depth, such as `12 個標籤`, SHALL give it the newest photo of the place as its picture, or none where the place has no photo that is read (BROWSE-49.1), SHALL leave out a section without cards, but not `所有標籤`, SHALL let a person fold each section, one that the sidebar has too in both, and WHEN they press a card, SHALL show its place, and WHEN they press the name `所有標籤`, All Tags.

| Section | Cards |
|---|---|
| `已釘選` | `喜好項目` WHILE the sidebar has its line (BROWSE-57.1), and the pins of the sidebar, in their order |
| `資料夾` | the folders that are in no other one, in the order of the sidebar |
| `所有標籤` | the categories and tags that are in no category, in the order of All Tags |
| `整理` | `未歸檔`, which is Unfiled, and `沒有標籤`, which is Untagged, each while it has photos |

#### Scenario: a library

- **WHEN** a library is open on an iPhone with `a.png` of 2026 without a tag, `旅行/b.png` of 2025 with `地點|京都`, and `旅行/夜/c.png` of 2024 with `地點|關西|大阪`, its tag list has the tag `待整理` too, and the pins are `地點` and `地點|京都`
- **THEN** the page has

| Section | Cards |
|---|---|
| `已釘選` | `地點` `2 個標籤` with the picture of `b.png`, `京都` 1 with `b.png` |
| `資料夾` | `旅行` 2 with `b.png` |
| `所有標籤` | `地點` `2 個標籤` with `b.png`, `待整理` 0 without a picture |
| `整理` | `未歸檔` 1 with `a.png`, `沒有標籤` 1 with `a.png` |

- **AND** a library with only `a.png` has the sections `所有標籤`, without a card, and `整理`

#### Scenario: a photo with a heart

- **WHEN** a library is open on an iPhone with `a.png` of 2026 and `b.png` of 2025, no pin, and no heart, `b.png` gets one, then `a.png`, then `b.png` is made a private photo while these are hidden, and then `a.png` loses its heart
- **THEN** there is no section `已釘選` at first, then it has the card `喜好項目` 1 with the picture of `b.png`, then 2 with `a.png`, then 1 with `a.png`, each time at once, and then the section is gone
- **AND** the card is before those of the pins, and the list in which the pins are put in order does not have it

#### Scenario: a section that is folded

- **WHEN** `資料夾` and `整理` are folded on an iPad whose window is narrow, and the window gets wide
- **THEN** `資料夾` is folded in the sidebar, and both are folded in `選集` after a restart

#### Scenario: photos that are hidden

- **WHEN** restricted photos are hidden, the restricted tag is `分級|限制級`, the tag list has `分級|限制級` and `分級|全年齡`, `旅行/b.png` of 2026 and `秘密/c.png` have `分級|限制級`, and `旅行/d.png` of 2025 has no tag
- **THEN** at once, also while the library is refreshed, the card `旅行` has 1 and the picture of `d.png`, `分級` has `1 個標籤` and no picture, and there is no card `秘密`
- **AND** where `旅行/e.png` of 2027 was shown, another program gives it `分級|限制級`, and the app is started, no card has its picture, or counts it, at any moment

### Requirement: BROWSE-62.1 The grid of a narrow window is one run

WHILE the window is narrow, the app SHALL show the photos of a place one after another without sections and labels, SHALL call All Photos `圖庫` above them, and Untagged `沒有標籤`, SHALL say under the title how many photos there are, such as `12 張`, and WHILE the grid is scrolled, they are sorted by date taken, and a photo is at the top, SHALL say in the place of that number the date of the section that this photo has in a wide window (BROWSE-17.3), either before the path of the place where it has one (BROWSE-10.2).

#### Scenario: under the title

- **WHEN** `旅行/京都` has `a.png` of 2026-08-14, `b.png` of 2025-08-02, and the folder `夜` with `c.png` of 2025-08-01, and is shown on an iPhone at the size of its row
- **THEN** the grid has the three photos without a label, and under its title stands what the row says

| Size | At the top | Under the title |
|---|---|---|
| fourth | nothing is scrolled | `3 張 · 旅行` |
| fourth | scrolled, the folder `夜` | `3 張 · 旅行` |
| fourth | scrolled, `b.png` | `2025年8月 · 旅行` |
| first | scrolled, `b.png` | `2025年 · 旅行` |
| fifth | scrolled, `b.png` | `2025年8月2日 · 旅行` |
| fourth | scrolled, `b.png`, sorted by filename | `3 張 · 旅行` |

- **AND** All Photos has the title `圖庫`, and `3 張` under it, and Untagged the title `沒有標籤`

### Requirement: BROWSE-63.3 (manual) The tabs, the cards, and the top look as in Apple Photos

WHILE the window is narrow, the app SHALL have the system's own bar of tabs, which gets small while a person scrolls down, with `搜尋` apart from the others, SHALL put the cursor into the field there WHEN they press it, and WHEN they end the search with the cross beside the field, have no text any more and go back to the tab of before, SHALL have no tabs WHILE they select (SELECTION-12.2) or a photo is open, SHALL have each tab as it was left, also as far as it was scrolled, SHALL go back WHEN a person swipes to the right anywhere in a place, SHALL have the title large at the upper left, the line of BROWSE-62.1 under it, and the buttons at the right, SHALL keep the title of `圖庫` and `搜尋` there, however far they are scrolled, over the photos, which reach the upper edge of the screen, but begin below the title WHILE they do not fill the screen, SHALL have the name of an opened place and its line above its photos, and both small in the bar once they are scrolled away, SHALL tone the photos down behind the title, the bar, and the buttons without an edge, so that each text can be read over bright and over dark photos, SHALL have the cards of a section in a row that scrolls sideways, each a square with round corners that its picture fills, with the name and the number at the lower left, and at the upper right the symbol of a category, of `喜好項目`, of a set (BROWSE-66.1), of `未歸檔`, and of `沒有標籤`, SHALL draw a card grey, with the symbol of its place large in the middle, where it has no picture or the picture is not there yet, SHALL let every text grow with the size that the person has set, and SHALL name each card for assistive technology with its name and its number.

#### Scenario: beside Apple Photos

- **WHEN** the steps of `Tests/Manual/browse.md` are done in the simulators of an iPhone and of an iPad with a narrow window
- **THEN** each picture is as its step says

### Requirement: BROWSE-67.1 The pages of a set stand in the grid as one stack

WHILE `疊起套圖` is on (BROWSE-81.1), the app SHALL have in the grid of every place but the set itself, WHERE two or more pages of a set are among the photos of that place, one stack for them, SHALL take the first of them by filename as its cover and have the stack where that photo would stand, in every order and in the section of that photo, SHALL say on it how many pages it stands for, such as `18 頁`, or WHERE more pages of the set may be shown (BROWSE-28.2) than it stands for, also of how many, such as `2／18 頁`, SHALL call it for assistive technology with the name of the folder and that number, such as `套圖 第一話，18 頁`, SHALL say of it that it has a heart, as of a photo (BROWSE-58.1), WHILE each page that it stands for has one, and SHALL count photos and not stacks in every number, so that the number of a section has all pages of a stack that stands in it.

#### Scenario: each order

- **WHEN** the set `漫畫` holds `10.png`, `2.png`, and `1.png`, beside it are `a.png` and `z.png`, all are as the first table says, and All Photos is shown at the third size

| Photo | Date | Title | Rating |
|---|---|---|---|
| `漫畫/1.png` | 2025-05-01 | `乙` | 3 |
| `漫畫/2.png` | 2027-01-01 | | 5 |
| `漫畫/10.png` | 2023-01-01 | | |
| `a.png` | 2026-01-01 | `丙` | 1 |
| `z.png` | 2024-01-01 | `甲` | 5 |

- **THEN** the grid has the two photos and one stack, `漫畫`, of `1.png`, `2.png`, and `10.png` in this order, with `3 頁` and the name `套圖 漫畫，3 頁`, in the order of the second table, and the other way round in the second direction, with the same cover

| Sorted by | The grid |
|---|---|
| `拍攝日期`, `新的在前` | `a.png`, `漫畫`, `z.png` |
| `檔名`, `A 到 Z` | `漫畫`, `a.png`, `z.png` |
| `標題`, `A 到 Z` | `漫畫`, `a.png`, `z.png` |
| `星等`, `高的在前` | `z.png`, `漫畫`, `a.png` |

- **AND** by date the labels are `2026年1月` `1 張`, `2025年5月` `3 張`, and `2024年1月` `1 張`, and All Photos has 5 in the sidebar

#### Scenario: each place

- **WHEN** the sets `書/第一話` with three pages and `書/第二話` with two, `書/c.png`, and the folder `旅行` with `a.png` and `b.png` are in the library, and only `書/第一話/1.png`, `書/第一話/3.png`, and `旅行/a.png` have the tag `原神`
- **THEN** by filename each place has what its row says

| Place | The grid |
|---|---|
| All Photos | `第一話` `3 頁`, `第二話` `2 頁`, `a.png`, `b.png`, `c.png` |
| `書` | `第一話` `3 頁`, `第二話` `2 頁`, `c.png` |
| `書`, without the photos of subfolders | `c.png` |
| `原神` | `第一話` `2／3 頁`, `a.png` |
| Untagged | `第二話` `2 頁`, `2.png` of `第一話`, `b.png`, `c.png` |
| `旅行` | `a.png`, `b.png` |

#### Scenario: what is found

- **WHEN** `第一話` holds `1.png`, `2.png`, and `3.png`, of which the last two have the title `海邊`, `第二話` holds two pages, one of them with that title, and `海邊` is entered in the search field
- **THEN** All Photos has a stack with `2／3 頁`, whose cover is `2.png`, and the page of `第二話` as a photo like any other, and where `只看沒有標籤的` is chosen too, `3 張` stands beside the capsules

#### Scenario: pages that go

- **WHEN** `第一話` holds `1.png`, `2.png`, and `3.png`, `b.png` is beside it, and another program deletes the pages one after another, the first one first
- **THEN** after each refresh the grid has the stack with `2 頁` and the cover `2.png`, then `3.png` as a photo like any other, and then `b.png` alone

#### Scenario: private pages

- **WHEN** the first page of three has the restricted tag, then the first two, and then all three, All Photos is shown each time, also while a person pinches, and `隱藏私密照片` is turned on
- **THEN** from the first moment on there is a stack with `2 頁` and the cover `2.png`, then `3.png` as a photo like any other, and then nothing of the set, and nothing on the screen has the name of a hidden page, or counts it
- **AND** once the switch is off, the stack is as it was

#### Scenario: a heart

- **WHEN** the set `漫畫` holds `1.png` and `2.png`, `a.png` is beside it, and in All Photos `加入喜好項目` is chosen in the menu on the stack, and then `2.png` loses its heart in the set
- **THEN** the stack has a heart at once, and `喜好項目` has the stack with `2 頁`, and then the stack has none, and `喜好項目` has `1.png` as a photo like any other

### Requirement: BROWSE-68.1 (manual) A stack looks like a few playing cards

The app SHALL draw a stack in its cell, at every size, as the cards of its first three pages by filename, or of both where it has two, the cover in front, each 0.56 times as wide and 0.75 times as high as the cell is wide, in the middle of the cell and 0.14 times that width below its upper edge, turned around the middle of its lower edge and moved as the table says, filled by the thumbnail of the page or with its symbol (BROWSE-18.4), with round corners, a white edge, and a shadow, also where thumbnails are whole, SHALL have the number of pages white on a dark ground at the lower right of the cell, but not at the two smallest sizes, where it would cover the cards, SHALL have on it no mark of a page, but its heart (BROWSE-67.1) as a photo has it, at the lower left of the cover, SHALL mark a selected one as it marks a photo, and WHEN an open photo is closed that is in a stack by then, SHALL only fade (VIEWER-18.2). It SHALL have `疊起套圖` after the orders, in the menu `排序` and in the menu bar of a Mac, and right after it the lines of BROWSE-83.1.

| Card | Turned | To the right, in widths of the cell | Up |
|---|---|---|---|
| the cover | 3° to the left | 0 | 0 |
| the second | 3° to the right | 0.02 | 0.01 |
| the third | 8° to the right | 0.03 | 0.02 |

#### Scenario: at each size

- **WHEN** a set of 18 pages, one of two, and one that begins with a video are shown beside photos at each of the five sizes, square and whole, on a bright and on a dark ground, selected and not, on a Mac and on an iPhone (`Tests/Manual/browse.md`)
- **THEN** each picture is as its step says

### Requirement: BROWSE-69.1 A stack leads into its set

WHEN a person opens a stack in one of the ways in which VIEWER-1.1 opens a photo, the app SHALL show the folder of the set, from where they can go back (BROWSE-10.2), and open no photo.

#### Scenario: each way

- **WHEN** All Photos has a stack of `漫畫`, and it is opened in one of these ways

| Device | Way |
|---|---|
| Mac | a double click |
| Mac, iPad | selected by an arrow key, and then Space, or ⌘↓ |
| iPad | a tap |
| iPhone | a tap at the third size, but not at the first |
| all | `打開` in the menu |

- **THEN** the app shows `漫畫` with its pages, no photo is open, and the person goes back to All Photos
- **AND** where `海邊` is entered on a Mac, which finds two of its three pages, `漫畫` has these two

### Requirement: BROWSE-80.1 A set shows its pages by filename

WHILE a set is shown (BROWSE-66.1), the app SHALL show its pages, each as a photo of its own, by filename from `A 到 Z`, and no photo of a folder inside it, in the place of BROWSE-9.1 and BROWSE-16.1, SHALL count only these in the panel of a capsule (FILTERBAR-4.1), SHALL offer in the menu `排序` only that order, and `顯示子資料夾中的照片` as of no use, also WHILE `疊起套圖` is off, and SHALL leave the order of every other place as it is.

#### Scenario: a set in a library by date

- **WHEN** the library is sorted by date, the newest first, the set `漫畫` holds `10.png`, `2.png`, and `1.png`, of which `10.png` is the newest and `1.png` the oldest, and the folder `附錄` with `0.png`, and `漫畫` is chosen in the sidebar
- **THEN** the grid has `1.png`, `2.png`, and `10.png`, without a label, below the folder `附錄` and `照片`, the menu has only `檔名` and `A 到 Z`, the panel of `種類` has `照片` 3, and `顯示子資料夾中的照片` cannot be used
- **AND** All Photos is by date afterwards, also where `檔名` and `A 到 Z` were pressed in that menu, and has all four orders in its own
- **AND** where `漫畫` is no set any more, it has `0.png` too, and is by date

### Requirement: BROWSE-81.1 A person turns the stacks off and on

The app SHALL have, beside the commands of BROWSE-33.3 and with the same texts for the pointer and for assistive technology, the switch `疊起套圖`, on at first, of use WHILE the library shows a set (BROWSE-66.1), SHALL have in the grid each page as a photo of its own as soon as it is off, and the stacks again as soon as it is on, and SHALL keep it as BROWSE-3.10 says.

#### Scenario: off and on

- **WHEN** a library with the set `漫畫` of two pages and `a.png` is open, by filename, and the switch is turned off, and on
- **THEN** it has its name and a text that says more, and All Photos has the stack, then the two pages and `a.png`, and then the stack
- **AND** it cannot be used in a library without a set, while no library is open, nor where every page of the only set is hidden

### Requirement: BROWSE-82.1 The menu on a stack

WHEN a person opens the menu on a stack, the app SHALL offer to open it (BROWSE-69.1), what BROWSE-20.7 offers for several photos, for all of its pages together, and `取消套圖`, which does what it does in the menu on the folder (BROWSE-66.1), and WHERE the stack is one of several selected things, only the second of these, for all selected photos.

#### Scenario: the menus

- **WHEN** the menu is opened on the stack of `漫畫` with two pages in All Photos, beside `a.png`, on a Mac, and on an iPhone
- **THEN** it has the lines of its row, each but the first and the last with both files, and `取消套圖` leaves two pages in the grid

| Device | Lines |
|---|---|
| Mac | `打開`, `拷貝`, `分享…`, `加入喜好項目`, `用其他 App 打開`, `在 Finder 中顯示`, `設為私密`, `取消套圖` |
| iPhone | `打開`, `拷貝`, `分享…`, `加入喜好項目`, `設為私密`, `取消套圖` |

- **AND** where the stack and `a.png` are selected on a Mac, the menu on either has `拷貝`, `分享…`, `加入喜好項目`, `用其他 App 打開`, and `設為私密`, with three files

### Requirement: BROWSE-83.1 The open folder can be made a set

WHILE a folder is shown, the app SHALL offer in the menu `排序`, on every device, the lines for sets that the menu on this folder has, `設為套圖` or `取消套圖` (BROWSE-66.1), which do the same there, and SHALL offer none in any other place.

#### Scenario: a folder that is open

- **WHEN** `漫畫` holds two photos and is no set, it is shown, and `設為套圖` is chosen in the menu `排序`, on a Mac and on an iPhone
- **THEN** the menu has `取消套圖` in its place, and All Photos has the stack of `漫畫` with `2 頁`
- **AND** once `取消套圖` is chosen in `漫畫`, the menu has `設為套圖` again, and All Photos has the two photos
- **AND** the menu has neither in All Photos, in a folder without a photo of its own, nor in a set whose own photos are all private and hidden

### Requirement: BROWSE-84.1 A person lets animated images play in the grid

The app SHALL have, beside the commands of BROWSE-33.3 and with the same texts for the pointer and for assistive technology, the switch `播放動圖`, off at first, right after `以正方形顯示縮圖` in every menu that has that one, and SHALL keep it as BROWSE-3.10 says. WHILE it is on, the app SHALL play in the grid, of the animated images on the screen that are downloaded, and whose file VIEWER-5.1 lets it draw, the six nearest its middle, and SHALL let every other one stand still, and all of them at the two smallest sizes, while the size of the thumbnails changes (BROWSE-13.2), while a photo is open, while nothing of the window can be seen, as behind others, in the Dock, or with the app hidden, in Low Power Mode, and while the system asks for less motion. A stack (BROWSE-67.1) stands still.

#### Scenario: off and on

- **WHEN** a library with `a.png`, the animated `b.gif` and `c.png`, the video `d.mov`, and `e.gif`, which is not downloaded, is open, all five are on the screen, and the switch is turned on, and off
- **THEN** it has its name and a text that says more, nothing plays at first, then `b.gif` and `c.png`, and then nothing, and each keeps its thumbnail, its mark, and its name (BROWSE-18.4)

#### Scenario: when they stand still

- **WHEN** the switch is on and `b.gif` is on the screen
- **THEN** it does not play at the first and the second size, from the moment on in which two fingers begin to change the size until the grid is still, while a photo is open, while nothing of the window can be seen, in Low Power Mode, and while the system asks for less motion, and plays again after each of these
- **AND** it does not play once it is not downloaded any more

#### Scenario: many animated images

- **WHEN** the switch is on, ten animated images are on the screen, of which the third from the middle is not downloaded, and then others are scrolled there
- **THEN** the six nearest the middle that are downloaded play, and after that six of the others, and no more of the first ones

#### Scenario: another animated image in the place of one

- **WHEN** the switch is on, restricted photos are hidden, `a.gif` plays and `b.gif` has a restricted tag, `a.gif` is scrolled away, another program deletes it and renames `b.gif` to `a.gif`, and it is scrolled back before a refresh
- **THEN** at no moment does it play there, and its thumbnail is the one of before
