# Editing

## Purpose

What a person changes of an open photo, in its details (VIEWER-8.1): its tags, title, description, rating, and source; and how they make photos private or give them a heart, in the grid too. How a record is written, brought up to date, and merged is the core's (`docs/specs/records/spec.md`), and what a photo's details and the shown photos are, and which of them could be restricted, is in `docs/specs/viewer/spec.md` and `docs/specs/browse/spec.md`.

A change is what a person did to one of these five: gave a rating, added or took off a tag, or left other words in a text than were there. It is saved once the photo's record has it. Texts on the screen are in Traditional Chinese, as they stand here in code marks.

`設為私密` and `取消私密` are changes too, of the tags of each photo that they are about: that on which the menu is, or all selected ones where it is one of several (BROWSE-20.7), and for a command the open photo, or those that are selected. A photo is private by its tags where its record, or that of a file beside it (PHOTOLIST-34.1), has a restricted tag. `加入喜好項目` is a change too, of whether each of the same photos has a heart (RECORDS-65.1).

## Requirements

### Requirement: EDITING-1.1 A change is saved at once

WHILE the details are open, the app SHALL let a person change the tags, the title, the description, the rating, and the source there, SHALL have in the field of a text all of it, also of a source of which VIEWER-8.1 shows the host, SHALL show each change at once, and SHALL save it, without being asked, at the moment of the table.

| Change | Saved when |
|---|---|
| a rating, a tag that is added or taken off | it is made |
| a text | the person leaves its field, also by closing the details or going into full screen, presses Return in the title or the source, goes on to another photo, closes the photo, goes to another place or library, or to another app, or has typed nothing for two seconds, and also where the photo is not shown any more (VIEWER-4.1) |

#### Scenario: each kind

- **WHEN** the details of `旅行/a.png`, which has the tag `海邊`, are open, and the person gives it 4 stars, adds `地點|京都`, takes `海邊` off, and types the title `清水寺`, the description `雨後`, and the source `https://example.com/1`, and leaves each field
- **THEN** the details say each of these at once
- **AND** the record in `旅行/_photocase.json` has all of them, and the change is in the device's log

#### Scenario: a text that is still being typed

- **WHEN** a title is typed, and the person then does one thing of the second row, or nothing for two seconds
- **THEN** the record has the title, also where the library was left for another one, and less than two seconds after the last key it has not

#### Scenario: a photo that goes while a text is typed

- **WHEN** a title is typed for `a.png`, and restricted photos are hidden while it has a restricted tag, or another device gives it one while they are hidden, or another program deletes it, and the library is refreshed
- **THEN** `b.png` is open, with nobody in a field, and the record of `a.png` has the title, or, where the photo is gone, a text has it (EDITING-11.1)
- **AND** where the library's folder is moved away, or `_photocase` while restricted photos are hidden, so that no photo is open (VIEWER-4.1), the record has the title once the library is back, or the person shows where it is now (BROWSE-4.2)

#### Scenario: a source

- **WHEN** the source is `https://example.com/works/1`, and the person goes into its field
- **THEN** the field has all of it, and once they leave it, the details say `example.com`

### Requirement: EDITING-2.1 Only what the person touched is written, and what they type stays

WHEN a change is saved, the app SHALL give the record only what the person changed, on top of what the record holds at that moment (RECORDS-7.2), whatever the app showed; and WHILE a person types a text, SHALL leave that text as it is, whatever a refresh or a save brings, and show the rest of the details as the record has it.

#### Scenario: two devices

- **WHEN** `a.png` is shown with the tag `海邊` and the title `甲`, another device gives it the tag `夜景`, takes `海邊` off, and gives it the title `乙`, no refresh has run since, and the person adds `地點|京都`
- **THEN** the record has the tags `夜景` and `地點|京都` and the title `乙`, and so have the details once it is saved

#### Scenario: a text that was only looked at

- **WHEN** a person goes into the field of the title and leaves it without a change, or writes the same text again
- **THEN** neither the tag file nor the log changes

#### Scenario: a refresh in the middle of a description

- **WHEN** the description `雨` is typed, another device gives the photo 5 stars and the description `晴`, the library is refreshed, and the person goes on to `雨後` and leaves the field
- **THEN** the field had `雨` after the refresh, and the rating was 5
- **AND** the record has the description `雨後` and the rating 5

### Requirement: EDITING-4.1 Tags are offered while a name is typed

WHEN a person types in the field for a tag, the app SHALL offer at most eight tags of the tag list and of the shown photos that the photo does not have: first those whose name begins with the text (SEARCH-5.1), then those whose name has it, then those that have it in the name of a category they are in, each group in the order of All Tags (BROWSE-8.2), each with the category it is in; WHEN they press Return, SHALL add the tag that has exactly this name (TAGS-5.1), the first of them where there are several, and otherwise a tag of this name in no category; SHALL offer `新增「…」` with the name only where neither the photo nor a tag that it could offer has it; and SHALL empty the field, and add nothing of it to another photo, once the photo is not open any more.

#### Scenario: suggestions

- **WHEN** the tag list has the tags `作品|新東京`, `東京名勝|塔`, `地點|京都`, and `地點|東京`, the photo has `地點|京都`, and each text is typed
- **THEN** these are offered, in this order

| Text | Tags | `新增「…」` |
|---|---|---|
| `東` | `地點|東京`, `作品|新東京`, `東京名勝|塔` | yes |
| `东京` | `地點|東京`, `作品|新東京`, `東京名勝|塔` | no |
| `新` | `作品|新東京` | yes |
| `京都` | none | no |
| `海邊` | none | yes |
| nothing, or only spaces | none | no |

#### Scenario: Return

- **WHEN** Return is pressed after `东京`, and after `海邊`
- **THEN** the photo has `地點|東京`, and the tag `海邊`, which the tag list does not get

#### Scenario: a name that cannot be one

- **WHEN** `a|b` is typed, and Return is pressed
- **THEN** nothing is added, the text stays, and the app says that a name has no `|`

### Requirement: EDITING-5.1 Tags are picked by category, and made in one

WHEN a person asks for the tag list in the details (`從標籤清單選擇`), the app SHALL show the categories and tags of All Tags as a tree, with those marked that the photo has, SHALL add, or take off, the tag that they press, and only tags, and SHALL close the tree, and change no other photo by it, once the photo is not open any more; and WHEN they choose a category for a name that was typed (`新增到某個分類…`), SHALL put the new tag into the tag list there and give it to the photo, SHALL offer for it every category but one in which a category has that name (TAGS-6.1), and SHALL treat a tag list that cannot be saved as a change that cannot be (EDITING-11.1).

#### Scenario: picking

- **WHEN** the tag list has `地點|京都` and `地點|大阪`, the photo has `地點|京都`, and `地點`, `地點|大阪`, and `地點|京都` are pressed
- **THEN** nothing happens at the first, and then the photo has both, and then only `地點|大阪`
- **AND** where the photo went while its tree was open (VIEWER-4.1), and a tag is pressed there, the photo that is open then does not get it

#### Scenario: a new tag in a category

- **WHEN** `奈良` is typed, and the category `地點` is chosen for it
- **THEN** the tag list has `地點|奈良`, and so has the photo
- **AND** where `地點` has a tag of that name already, the photo gets that one
- **AND** where `角色|原神` is a category, and `原神` is typed, `地點` and `角色|原神` are offered, and not `角色`

#### Scenario: a tag list that cannot be saved

- **WHEN** `奈良` is typed, `地點` is chosen for it, and nothing can be written in `_photocase`
- **THEN** a text has `還沒有存好`, and once that can be written again and the person tries again, the tag list and the photo have `地點|奈良`

### Requirement: EDITING-6.1 No restricted tag is offered while restricted photos are hidden

WHILE restricted photos are hidden, the app SHALL offer no restricted tag or category, and nothing inside one, where a tag is typed or picked, SHALL offer `新增「…」` for such a name as for one that nobody has, and WHEN a person adds the whole name of such a tag, and no tag that is not restricted has it, SHALL give the photo that tag.

#### Scenario: the name of a restricted tag

- **WHEN** restricted photos are hidden, `分級|限制級` is restricted, and `限` and `限制級` are typed
- **THEN** no tag is offered, `新增「限制級」` is, and the tree has no `限制級`
- **AND** after Return, the record has `分級|限制級`
- **AND** where the tag list has `分級|秘密`, which is restricted, before `作品|秘密`, Return after `秘密` adds `作品|秘密`

### Requirement: EDITING-7.3 A photo that the person makes private goes, and the app says why

WHEN a change gives the open photo a restricted tag while restricted photos are hidden, the app SHALL show the photo no longer, nor one that is hidden for looking like it, or like a raw or a video beside it (SEARCH-16.2), from that moment on and also before the change is saved, SHALL go on as VIEWER-4.1 says, and SHALL say `這張照片現在有私密標籤，所以不再顯示。關掉「隱藏私密照片」就看得到。` in the place of the text there.

#### Scenario: by the person

- **WHEN** restricted photos are hidden, `a.png` and `b.png` are shown, and the person gives `a.png` the tag `分級|限制級`, while the save is held
- **THEN** `b.png` is open at once, with that text, and at no moment after that does the app show `a.png`, its name, or a number that counts it
- **AND** the record has the tag, and `a.png` is there once the switch is off

#### Scenario: a photo that has a copy

- **WHEN** `b.png` is a copy of `a.png`, `c.png` is another photo, restricted photos are hidden, and the person gives `a.png` the tag `分級|限制級`, while the save is held
- **THEN** `c.png` is open at once, and at no moment after that does the app show `a.png` or `b.png`, the name of one of them, or a number that counts it

#### Scenario: a photo whose raw has a copy

- **WHEN** `a.CR2` is beside `a.jpg`, `匯出/a.CR2` is a copy of it, `c.png` is another photo, whose raw `c.CR2` has the size and the modification time of `a.CR2`, restricted photos are hidden, and the person gives `a.jpg` the tag `分級|限制級`, while the save is held
- **THEN** `c.png` is open at once, and at no moment after that does the app show `a.jpg` or `匯出/a.CR2`, the name of one of them, or a number that counts it, also after the save, before any refresh

### Requirement: EDITING-8.1 Rating with the keys

The app SHALL have, beside the commands of VIEWER-16.2, `評 1 顆星` to `評 5 顆星` with the keys ⌥1 to ⌥5, `清除星等` with ⌥0, and `少一顆星` and `多一顆星` with ⌥[ and ⌥], WHILE a photo is open whose record can be changed, whether or not its details are open; and WHILE a person is in the field of a text or of a tag, SHALL leave Space, ⌘↑, and the key of each command that has no ⌘ to the field, SHALL only leave the field at Esc, and SHALL let the buttons beside the photo (VIEWER-22.3) go on, as a swipe does.

#### Scenario: keys

- **WHEN** ⌥3, ⌥], ⌥], ⌥], ⌥[, and ⌥0 are pressed one after another
- **THEN** the photo has the ratings 3, 4, 5, 5, 4, and none

#### Scenario: while typing

- **WHEN** a person types a title, and presses Space, ⌘↑, ←, →, Z, ⌥3, and Esc
- **THEN** the photo stays open, its rating and its scale stay, the last leaves the field and saves the title, and Esc once more closes the photo
- **AND** it is the same in the field for a tag, but that nothing is saved
- **AND** where the person presses the button `下一張` beside the photo in place of Esc, the title is saved, and the next photo is open

### Requirement: EDITING-9.1 A photo whose record is not known

IF the record of the open photo is not known (PHOTOLIST-37.3), THEN the app SHALL ask when a person begins to change it, by a star, a tag, or going into the field of a text, with the name of the photo, that its tags cannot be read now, and that a change begins a new one (`新的記錄`), SHALL do what they began, and ask no more for this photo, only once they agree, and SHALL take the question away once the photo is not open any more; and where the tag file of its folder is there and cannot be read (RECORDS-5.1), SHALL let nothing be changed, and say so in the details. A change that was made or begun before that SHALL be kept as EDITING-11.1 says, and saved only once the person agrees, or the tag files have the record again, which the app SHALL also find out when it tries again without a refresh.

#### Scenario: a tag file that is gone

- **WHEN** `旅行/a.png` had a record of which only the tag file tells, `旅行/_photocase.json` was removed, the library was refreshed, and the person gives the photo 3 stars
- **THEN** the app asks, and nothing is written
- **AND** where they do not agree, the details say `現在讀不到` as before, and where they do, the record has 3 stars, and ⌥4 after that asks nothing, but ⌥3 on `旅行/b.png`, which has lost its record too, does

#### Scenario: a text, and a photo that is left

- **WHEN** the same person goes into the field of the title instead
- **THEN** the app asks before they can type, and they are in the field only once they agree
- **AND** where the photo is closed, restricted photos are hidden, or another library is opened, the question is gone, and no photo of the same path in that library is changed

#### Scenario: a tag file that cannot be read

- **WHEN** `旅行/_photocase.json` holds `{"records": [`, and `旅行/a.png` is open
- **THEN** neither a star, a tag, nor a text can be changed, and the file is as it was

#### Scenario: a record that is lost while a text is typed

- **WHEN** a title is typed for `旅行/a.png`, which has the tag `海邊`, `旅行/_photocase.json` is removed, or holds `{"records": [` by then, the library is refreshed, and the person leaves the field
- **THEN** the field had the title until then, a text has `還沒有存好`, and nothing is written into `旅行`, also where restricted photos are hidden, so that the photo went, which then stays hidden, with its folder, and the text names neither
- **AND** once the file is there again as it was, and the library is refreshed, or the person tries again, the record has the tag and the title
- **AND** where it stays away, the app asks once the person gives the photo 3 stars, and where they agree, the record has the title and the 3 stars

### Requirement: EDITING-10.1 A photo without a record that no device has read

WHEN a person changes an open photo that has no record and is pending (PHOTOLIST-22.1), the app SHALL show the change, SHALL go on with its download also after the person went on or the photo went (VIEWER-4.1), SHALL save the change only once what the photo carries is in its record (RECORDS-28.4), SHALL say, where BROWSE-24.2 says what takes long, while the photo is not open, that the change is saved only then, and that the app has to stay open until then (`下載完才會存好`), and IF the drive cannot fetch the photo, or the app cannot read it, THEN SHALL keep the change as EDITING-11.1 says.

#### Scenario: a photo that carries tags

- **WHEN** `b.jpg` is not downloaded, has no record, and carries the tag `海邊` and the rating 4, the person adds `地點|京都` to it, and the photo arrives
- **THEN** nothing was written before it arrived, and then the record has both tags and the rating 4
- **AND** it is the same where the person went on to another photo before it arrived, and until then a text has `b.jpg` and `下載完才會存好`
- **AND** where another program downloaded the photo after the last refresh, its record has what it carries too
- **AND** where `海邊` is restricted, and restricted photos are hidden, the photo is drawn at no moment (VIEWER-5.1), and once it is read, the next one is open
- **AND** where the app has no right to read the photo, a text has `還沒有存好`, and there is no record before it has

### Requirement: EDITING-11.1 A change that cannot be saved is not lost

IF a change cannot be saved, THEN the app SHALL keep it and show it, also after the person went on to another photo, place, or library and came back, or showed where the library is now (BROWSE-4.2), SHALL save it by itself after a second, twice at most, where another program held or changed the file, and otherwise say that the change is not saved (`還沒有存好`), with the name of the photo, that of its library where another one is open, and the reason in the words of BROWSE-26.2, and in the place that it gives a save that failed, until it is saved, and offer to try again, which SHALL save every change that is kept; SHALL try again also with the next change and after each refresh that succeeds, each time so that the tag file has the change also where only the log had it; where the photo is not there any more, SHALL say so with the text that was typed, in the place of the text of VIEWER-4.1, until the person closes a photo or goes to another place, and keep it no longer; and SHALL name in none of these a photo that is hidden, nor what was typed for it.

#### Scenario: another program holds the tag file

- **WHEN** another program holds `_photocase.json`, and the person gives `a.png` 4 stars and types the title `清水寺`
- **THEN** the details say both, and once the file is let go within two seconds the record has both, and the app said nothing

#### Scenario: a tag file that cannot be fetched

- **WHEN** `_photocase.json` is not downloaded and cannot be fetched, the person gives `a.png` 4 stars, and goes on to `b.png`
- **THEN** a text has `還沒有存好`, `a.png`, and `連上網路`, and the details of `a.png` say 4 stars when it is opened again
- **AND** once the file can be fetched and the person tries again, the record has them, and the text is gone

#### Scenario: a folder in which nothing can be written

- **WHEN** nothing can be written in `旅行`, the ratings of `旅行/a.png` and `旅行/b.png` are changed, and the folder can be written again
- **THEN** the app says that they are not saved, and after one try both records have them
- **AND** where the person opened another library before that, the app still says so there, and the same try saves them

#### Scenario: a photo that went

- **WHEN** the title `清水寺` is typed for `a.png`, another program deletes the photo, and the person leaves the field
- **THEN** a text has `a.png` and `清水寺`, also after a refresh, until the person goes to another place, and no record was made for `a.png`
- **AND** where `b.jpg` is deleted while its rating waits for its download, the app says so too, and waits for it no longer

#### Scenario: a hidden photo

- **WHEN** restricted photos are hidden, the person gives `a.png` a restricted tag, and the change cannot be saved
- **THEN** the text says that a change is not saved, without `a.png`, and the photo stays hidden, also where the change waits for a download (EDITING-10.1) and the person opened another library and came back
- **AND** where another program then deletes `a.png`, no text has its name, or the title that was typed for it

### Requirement: EDITING-12.1 Leaving for good with a change that is not saved

WHEN a person quits the app on a Mac, or takes a library from the list (BROWSE-2.1), while a change is not saved, the app SHALL save it first, without waiting for a refresh or a download, and IF it cannot, or has not after five seconds, THEN SHALL ask before it does so, with the number of photos whose changes would be lost; and WHEN the app starts, and changes that were not saved were lost as it ended, to which nobody had agreed, SHALL say of how many photos (`上次有 1 張照片的更改沒有存好`), without a name, in the place of the text of VIEWER-4.1, until the person goes to another place, or a change cannot be saved, whose text (EDITING-11.1) then has that place.

#### Scenario: quitting

- **WHEN** a title was typed a moment ago, and the app is quit
- **THEN** it quits without asking once the record has the title
- **AND** where nothing can be written in the library, or the photo is still being downloaded, it asks, with `1 張`, and stays open where the person does not agree
- **AND** it quits also while the drive holds a refresh, and asks where the drive does not answer while it saves

#### Scenario: a library that is taken from the list

- **WHEN** nothing can be written in the library, a photo in it is rated, and the library is to be taken from the list
- **THEN** the question whether to do so has `1 張` and `還沒有存好`

#### Scenario: an app that the system ended

- **WHEN** `b.jpg` is not downloaded, gets 2 stars, and the app is ended without being asked, and started again
- **THEN** a text has `上次有 1 張照片的更改沒有存好`, without `b.jpg`, until the person goes to another place, and after one more start there is none
- **AND** where `旅行/a.png` is rated then, and nothing can be written in `旅行`, the app says that this is not saved, and offers to try again
- **AND** there is none where every change was saved, or where the person quit and agreed to lose it, also where the app ends in the moment in which it may

### Requirement: EDITING-13.1 Changes never wait, and never make a person wait

WHILE a refresh or a save runs, the app SHALL take further changes, also of other photos, SHALL save them one save after another in the order in which they were made, without waiting for a refresh to end, or, for another photo, for a change that cannot be saved yet, and once a change is saved SHALL have the photo's record as it is then in every place, number, and cover without a refresh, and hide every photo with a tag that the library restricts by then.

#### Scenario: one photo after another

- **WHEN** a refresh is held by the drive after it brought the library up to date, and the person rates `a.png`, `b.png`, and `c.png` with ⌥1, →, ⌥2, →, ⌥3
- **THEN** all three records have their ratings before the refresh ends, and the details say each at once

#### Scenario: a number in the sidebar

- **WHEN** the same refresh is held, `地點` is pinned with 2 photos, and `地點|京都` is taken off one of them
- **THEN** the pin has 1 before the refresh ends, and also after it

#### Scenario: what another device restricted

- **WHEN** restricted photos are hidden, `c.png` has the tag `海邊`, another device restricts it, and gives it to `a.png`, no refresh has run since, and the person gives `a.png` 4 stars
- **THEN** `b.png` is open once that is saved, with the text of VIEWER-4.1, the grid has neither `a.png` nor `c.png`, and at no moment do the details show `海邊`

### Requirement: EDITING-14.1 (manual) Editing with every kind of input

The app SHALL let each change be made by touch, by pointer, by keyboard alone, and with VoiceOver, where the rating is one element that is raised and lowered, SHALL neither save nor break off a word that an input method has not finished, SHALL keep the field in which a person types on the screen above the keyboard of an iPhone or an iPad, SHALL let the text of every field grow with the size that the person has set, SHALL show each change at most 0.1 seconds after it is made, also in a library of 30,000 photos, and on an iPhone and an iPad SHALL ask the system for the time to finish a save when the person leaves the app.

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/editing.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each holds

### Requirement: EDITING-15.1 Photos are made private in one step

WHEN a person chooses `設為私密`, in the menu on a photo or as a command, the app SHALL give these photos the tag of EDITING-16.1, without a question, and SHALL save them as one change (RECORDS-7.2), but for those of the table. The command SHALL be of use WHILE a photo is open or at least one is selected, SHALL have no key, and SHALL stand in the menu `照片` of a Mac.

| A photo | What the app does |
|---|---|
| whose own record has a restricted tag | leaves it as it is |
| that waits for a download (EDITING-10.1) | saves it by itself once it is there |
| whose record is not known, or cannot be changed | leaves it out, without the question of EDITING-9.1, and says how many these are (`讀不到標籤`), for as long as SELECTION-8.1 says why a photo is left out |
| that is not saved (EDITING-11.1), with others | says how many these are, in one text |

#### Scenario: each way

- **WHEN** a library restricts nothing, `a` and `b` of `a`, `b`, and `c` are selected on a Mac, an iPhone, and an iPad, and `設為私密` is chosen in the menu on `b`, or as a command, or in the menu on `c`, or `c` is opened, and it is chosen in one of the two ways
- **THEN** the records of `a` and `b` have the tag `私密`, and in the other cases that of `c` alone, the app has asked nothing, and one change in the log has an entry for each of them

#### Scenario: photos of every kind together

- **WHEN** restricted photos are shown, `a.png` has the tag `地點|京都`, `b.png` the restricted tag `人物|家人`, `c.png` is a copy of `b.png`, `旅行/d.png` had a record of which only the tag file told that was removed, and all four are made private
- **THEN** `a.png` has the tags `地點|京都` and `私密`, `c.png` has `私密`, the record of `b.png` is as it was, `旅行/d.png` has none, and a text has `1 張` and `讀不到標籤`

#### Scenario: many photos

- **WHEN** 300 photos in three folders are selected and made private
- **THEN** each record has the tag, and one change in the log has 300 entries

#### Scenario: a photo that no device has read

- **WHEN** restricted photos are hidden, `b.jpg` is not downloaded, has no record, and carries the tag `海邊`, and it and `a.png` are made private
- **THEN** the grid has neither from that moment on, the record of `a.png` has the tag, and a text has `下載完才會存好`, and not `b.jpg`
- **AND** once `b.jpg` has arrived, its record has `海邊` and the private tag
- **AND** where the app is ended before that, and started again, a text has `上次有 1 張照片的更改沒有存好`

#### Scenario: a folder in which nothing can be written

- **WHEN** restricted photos are hidden, nothing can be written in `旅行`, and `旅行/a.png` and `旅行/b.png` are made private
- **THEN** a text has `還沒有存好` and `2 張`, and nothing on the screen has the name of one of them, also after a refresh
- **AND** once the folder can be written again, and the person tries again, both records have the tag, and the text is gone

### Requirement: EDITING-16.1 Which tag makes a photo private

WHEN photos are made private (EDITING-15.1), the app SHALL first bring the library up to date, and SHALL then give them the restricted tag `私密` at the top, or the one that took its place, by a new name, a move, or a merge (LIBRARY-34.1), and no other restricted tag, since that says something of the photo. Where the tag list has none, the app SHALL restrict `私密` before the tag list gets it, and the tag list SHALL have it before a record does (LIBRARY-26.2), so that no record has it where the settings could not be written. IF a category at the top is called `私密`, or a photo has a tag `私密` there that is not restricted, THEN the app SHALL take `私密 2` in its place, or `私密 3`, and so on, so that no other photo becomes private by it.

#### Scenario: what the library has

- **WHEN** a library has what a row of the table says, and `a.png` is made private
- **THEN** its record has the tag of the row, which is restricted then, and no photo but this one has become private

| Restricted, in this order | In the tag list | Else | The tag |
|---|---|---|---|
| nothing | nothing | | `私密` |
| `分級|限制級`, `家人` | both | | `私密` |
| `家人`, `私密` | both | | `私密` |
| `私密` | nothing, since the app ended before that | | `私密` |
| nothing | the tag `私密` | no photo has it | `私密` |
| nothing | the tag `私密` | `c.png` has it | `私密 2` |
| `私密 2` | the tags `私密` and `私密 2` | `c.png` has `私密` | `私密 2` |
| nothing | nothing | `c.png` has the tag `私密` | `私密 2` |
| nothing | the categories `私密` and `私密 2` | | `私密 3` |

#### Scenario: a tag that is called something else by now

- **WHEN** `a.png` is made private, the tag `私密` is renamed to `證件` in All Tags, or by another device, or moved into the category `文件` by it, no refresh has run since, and `b.png` is made private
- **THEN** both records have the tag `證件`, or `文件|私密`, and the tag list has no other

#### Scenario: settings that cannot be written

- **WHEN** a library restricts nothing, restricted photos are hidden, its settings cannot be written, but its tag list and its tag files can, and `a.png` is made private
- **THEN** the photo is not shown, also after a refresh, a text has `還沒有存好`, and neither the tag list nor a record has a tag `私密`
- **AND** once they can be written again, and the person tries again, the record has the tag `私密`, and this is the only restricted one

### Requirement: EDITING-17.1 A photo that was made private can be found again

WHEN photos are made private (EDITING-15.1), the app SHALL show none of them any more WHILE restricted photos are hidden, as EDITING-7.3 says of an open one, also where the grid is shown, SHALL leave them where they are WHILE restricted photos are shown, and SHALL say what the table says, in the place of the text of VIEWER-4.1 and for as long, but no longer once another app was in front on an iPhone or an iPad, and only after a text that a change is not saved (EDITING-11.1), since the photo is not private yet by then.

| Restricted photos are | The app says |
|---|---|
| hidden | `這張照片已設為私密，所以不再顯示。關掉「隱藏私密照片」就看得到。`, and `這 3 張照片` where they are several |
| shown | nothing, but the first time `已設為私密`, with the button `隱藏私密照片`, which turns the switch on, and after which the app says in the grid what the first row has |
| hidden or shown, the first time: where no photo of the library was private by its tags before | also that only it hides them (`只有相匣會藏起來`), and what still shows them: `在 Finder 和其他 App 裡還是看得到`, or on an iPhone and an iPad `在「檔案」和其他 App 裡還是看得到` |

#### Scenario: while private photos are hidden

- **WHEN** restricted photos are hidden, `c` is a copy of `a`, `a` and `b` of `a`, `b`, `c`, and `d` are selected and made private, and the save is held, in a library that restricts the tag `私密`, and in one that restricts none
- **THEN** the grid has only `d` at once, with a text that has `這 2 張照片`, `隱藏私密照片`, and `只有相匣會藏起來`, and at no moment after that does the app show one of the others, its name, the name of a private tag, or a number that counts it, also after the save and a refresh, or after one that began before
- **AND** all four are there once the switch is off, and the text is gone

#### Scenario: an open photo, and the one after it

- **WHEN** restricted photos are hidden, `a` of `a`, `b`, and `c` is open and is made private, and then `b`, which is open by then, on a Mac and on an iPhone
- **THEN** `c` is open, and the text is that of the first row alone
- **AND** on the iPhone it is gone once another app was in front

#### Scenario: every photo of a folder

- **WHEN** restricted photos are hidden, the folder `證件` is shown, and its two photos are made private
- **THEN** the app shows All Photos, with the text, and nothing on the screen has `證件`

#### Scenario: the first photo while private photos are shown

- **WHEN** restricted photos are shown, no photo of the library is private, and `a` is made private on a Mac, and on an iPhone
- **THEN** `a` is still in the grid, and a text has `已設為私密`, `只有相匣會藏起來`, and `Finder`, or `檔案`, and offers `隱藏私密照片`
- **AND** once that is pressed, the switch is on, `a` is gone, and the text is that of the first row alone
- **AND** where `b` is made private after `a` instead, the text is gone, and the app says nothing

### Requirement: EDITING-18.1 Photos are private no longer

WHERE each of the photos that the menu or the command is about is private by its tags, the app SHALL have `取消私密` there in the place of `設為私密`, and WHEN a person chooses it, SHALL take every restricted tag off these photos and off the files beside them, and change nothing else, and SHALL save this as EDITING-15.1 says. Where one of these tags is another than that of EDITING-16.1, the app SHALL ask before it changes anything, with how many photos it is about, the names of these others, and that this cannot be undone in the app (`在 App 裡不能還原`), and SHALL take the question away once restricted photos are hidden. A photo that only looks like a private one has `設為私密`, and what VIEWER-23.1 to VIEWER-30.1 offer.

#### Scenario: which of the two is offered

- **WHEN** `a` and `b` have a restricted tag, `c` is a copy of `a`, `d` is another photo, and the menu is opened on each, on `a` with `a` and `b` selected, and on `a` with `a` and `d` selected
- **THEN** it has `取消私密` for `a`, for `b`, and for these two together, and `設為私密` for `c`, for `d`, and for `a` and `d`, and so has the command

#### Scenario: a photo that was made private

- **WHEN** a library restricts `私密` and `人物|家人`, `a.jpg` has the tags `地點|京都` and `私密`, and `取消私密` is chosen
- **THEN** it has the tag `地點|京都` alone, and the app has asked nothing and says nothing

#### Scenario: several photos, and a raw with another private tag

- **WHEN** `c.jpg` in the same library has the tag `私密`, `b.jpg` has none, the raw `b.CR2` beside it has `相機|RAW` and `人物|家人`, both photos are selected, and `取消私密` is chosen as a command
- **THEN** the app asks, with `2 張`, `人物 › 家人`, and `在 App 裡不能還原`, and nothing has changed where the person does not agree, or hides restricted photos instead, which takes the question away
- **AND** where they agree, `b.CR2` has the tag `相機|RAW` alone, `b.jpg` has no record, `c.jpg` has no tag, one change in the log has both, and once restricted photos are hidden, both photos are shown

#### Scenario: a change that is not saved

- **WHEN** nothing can be written in the folder of `a`, which has the tag `私密`, `取消私密` is chosen for it, and restricted photos are hidden
- **THEN** a text has `還沒有存好`, and `a` is not shown
- **AND** once the folder can be written again, and the person tries again, `a` is shown

### Requirement: EDITING-19.1 Photos get a heart in one step

WHEN a person chooses `加入喜好項目`, in the menu on a photo or as a command, the app SHALL give a heart to each photo that it is about, and leave those that have one as they are, or, WHERE all of them have one, SHALL take it away from all, SHALL show this at once, without a question, SHALL leave an open photo open, and SHALL save it as one change (RECORDS-7.2), with what the table of EDITING-15.1 says of a photo that waits for a download, whose record is not known or cannot be changed, or that is not saved. The command SHALL have the key `.`, SHALL be of use WHILE a photo is open or at least one is selected, and WHILE all of these photos have a heart, SHALL be marked as on, and be called `從喜好項目中移除`, as the line of the menu is where the menu is about such photos. The heart and the stars SHALL change nothing of each other.

#### Scenario: each way

- **WHEN** `a` and `b` of `a`, `b`, and `c` are selected on a Mac, an iPhone, and an iPad, and `加入喜好項目` is chosen in the menu on `b`, or as a command, or in the menu on `c`, or `c` is opened, and it is chosen in one of the two ways
- **THEN** `a` and `b` have a heart, and in the other cases `c` alone, the app has asked nothing and says nothing, and one change in the log has an entry for each of them

#### Scenario: some of them have one

- **WHEN** `a.png` has a heart and the rating 4, `b.png` has neither, both are selected, and `.` is pressed three times
- **THEN** the command is `加入喜好項目` at first, and both have a heart after the first press, `從喜好項目中移除` and marked as on, and neither has one after the second, and `加入喜好項目` again, and both have one after the third
- **AND** the first of these changes has an entry for `b.png` alone, and `a.png` still has the rating 4

#### Scenario: at once

- **WHEN** `a` is open, `.` is pressed while the save is held, and is pressed again before it is let go
- **THEN** the command is marked as on at once, and then no longer, `a` is still open, and once it is saved the record of `a` has no heart

#### Scenario: photos of every kind together

- **WHEN** `a.png` has the tag `地點|京都`, `旅行/d.png` had a record of which only the tag file told that was removed, `e.jpg` is not downloaded, has no record, and carries the title `稻妻的雷`, and all three get a heart
- **THEN** `a.png` has the tag and a heart, `旅行/d.png` has no record, and a text has `1 張` and `讀不到`
- **AND** once `e.jpg` has arrived, its record has the title and a heart

#### Scenario: a folder in which nothing can be written

- **WHEN** nothing can be written in `旅行`, and `c.png`, `旅行/a.png`, and `旅行/b.png` get a heart
- **THEN** all three have one on the screen, the record of `c.png` has it, and a text has `還沒有存好` and `2 張`
- **AND** once the folder can be written again, and the person tries again, all records have it, and the text is gone

#### Scenario: a photo that turns out to be another one

- **WHEN** the details of a photo offer `這就是那張照片` (VIEWER-30.1), the missing photo has a heart, and the person presses it
- **THEN** the photo has the heart too

### Requirement: EDITING-20.1 (manual) The heart for everybody

The app SHALL draw the heart as Apple Photos does, SHALL have `加入喜好項目` in the places of the table, SHALL leave the key `.` to a text field WHILE the cursor is in it, the search field too, and with it to an input method, which can have a sign of its own on this key, SHALL take a press of `.` for one, however long the key is held, and SHALL tell assistive technology of a photo in the grid that has a heart that it has one.

| Place | What is there |
|---|---|
| in the grid | at the lower left of the thumbnail of each photo that has one, a small white heart, which can be seen on a white photo too, and covers neither the mark of a video nor the tick of a selected photo |
| with an open photo | a button with a heart, where VIEWER-22.3 has it, an outline while the photo has none, and filled while it has one |
| the menu bar of a Mac, and the list of an iPad while ⌘ is held | the command, in the menu `照片` |

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/editing.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each is as the requirement says

#### Scenario: a key that is held

- **WHEN** a photo without a heart is selected, `.` is held for two seconds, and is then pressed once more
- **THEN** the photo gets a heart as the key goes down, and has it until the second press, which takes it away, and the log has two changes

### Requirement: EDITING-25.1 A folder that is made a set is saved like a change of a photo

WHEN a person makes a folder a set, or the folders in a folder, or ends that (BROWSE-66.1, BROWSE-65.1), the app SHALL save it as one change (RECORDS-68.1), however many folders it is about, without waiting for a refresh to end, SHALL leave out those that are gone by then, or have no photo of their own any more, save the others, and say this in one text, and IF it cannot be saved, THEN SHALL keep it, say so, and save it later as EDITING-11.1 has it for a photo. Each of these texts SHALL have the name of the folder in the place of the photo's, or, where it is about several, their number, and not name a folder that is not shown. WHEN the person quits the app, or takes the library from the list, while this is not saved, the app SHALL save it first and, IF it cannot, or has not after five seconds, ask as EDITING-12.1 has it for photos, with the number of folders, and in one question where it asks about photos too.

#### Scenario: while a refresh is held

- **WHEN** a refresh is held by the drive after it brought the library up to date, `旅行` is made a set, and then `漫畫/第一話`, each with a photo of its own
- **THEN** both tag files say so before the refresh ends, in two changes of the log, and the refresh changes nothing of that

#### Scenario: a folder in which nothing can be written

- **WHEN** nothing can be written in `漫畫/第一話`, and it is made a set
- **THEN** a text has `還沒有存好` and `第一話`, and the folder is a set on the screen, also after a refresh
- **AND** once the folder can be written again, and the person tries again, its tag file says so, and the text is gone

#### Scenario: the app quits

- **WHEN** `漫畫/第一話` is made a set, and the person quits the app at once
- **THEN** the app quits once the tag file says so, and asks nothing
- **AND** where nothing can be written in that folder, or the drive does not answer while the app saves, it asks, with `1 個資料夾` and `還沒有存好`, and stays open where the person does not agree
- **AND** where the rating of a photo in that folder cannot be saved either, one question has `1 張照片` and `1 個資料夾`

#### Scenario: a library that is taken from the list

- **WHEN** nothing can be written in `漫畫/第一話`, it is made a set, and the library is to be taken from the list
- **THEN** the question whether to do so has `1 個資料夾` and `還沒有存好`

#### Scenario: a folder that is gone

- **WHEN** another program has renamed `漫畫/第一話` to `漫畫/01`, which the app has not heard of yet, and `漫畫/第一話` is made a set
- **THEN** a text has `第一話`, and after a refresh `漫畫/01` is no set, and nothing was made at the old place

#### Scenario: some of many folders are gone

- **WHEN** `漫畫` holds `第一話`, `第二話`, and `第三話`, each with a photo, another program has renamed one of them, or two, or all three, which the app has not heard of yet, and the folders in `漫畫` are made sets together
- **THEN** the tag files of the others say so, by one change of the log, or none is written where no other is left, and one text has the name of the one that is gone, or `2 個資料夾`, or `3 個資料夾`

#### Scenario: nothing can be written in one of many folders

- **WHEN** nothing can be written in `漫畫/第二話`, and the folders in `漫畫` are made sets together
- **THEN** a text has `還沒有存好`, and all three are sets on the screen, also after a refresh
- **AND** once the folder can be written again, and the person tries again, the tag files of all three say so, by one change of the log, and the text is gone
