# Editing

## Purpose

What a person changes of an open photo, in its details (VIEWER-8.1): its tags, title, description, rating, and source. How a record is written, brought up to date, and merged is the core's (`docs/specs/records/spec.md`), and what a photo's details and the shown photos are, and which of them could be restricted, is in `docs/specs/viewer/spec.md` and `docs/specs/browse/spec.md`.

A change is what a person did to one of these five: gave a rating, added or took off a tag, or left other words in a text than were there. It is saved once the photo's record has it. Texts on the screen are in Traditional Chinese, as they stand here in code marks.

## Requirements

### Requirement: EDITING-1.1 A change is saved at once

WHILE the details are open, the app SHALL let a person change the tags, the title, the description, the rating, and the source there, SHALL show each change at once, and SHALL save it, without being asked, at the moment of the table.

| Change | Saved when |
|---|---|
| a rating, a tag that is added or taken off | it is made |
| a text | the person leaves its field, presses Return in the title or the source, goes on to another photo, closes the photo, goes to another place or library, or to another app, or has typed nothing for two seconds |

#### Scenario: each kind

- **WHEN** the details of `旅行/a.png`, which has the tag `海邊`, are open, and the person gives it 4 stars, adds `地點|京都`, takes `海邊` off, and types the title `清水寺`, the description `雨後`, and the source `https://example.com/1`, and leaves each field
- **THEN** the details say each of these at once
- **AND** the record in `旅行/_photocase.json` has all of them, and the change is in the device's log

#### Scenario: a text that is still being typed

- **WHEN** a title is typed, and the person then does one thing of the second row, or nothing for two seconds
- **THEN** the record has the title, also where the library was left for another one, and less than two seconds after the last key it has not

### Requirement: EDITING-2.1 Only what the person touched is written

WHEN a change is saved, the app SHALL give the record only what the person changed, on top of what the record holds at that moment (RECORDS-7.2), whatever the app showed.

#### Scenario: two devices

- **WHEN** `a.png` is shown with the tag `海邊` and the title `甲`, another device gives it the tag `夜景`, takes `海邊` off, and gives it the title `乙`, no refresh has run since, and the person adds `地點|京都`
- **THEN** the record has the tags `夜景` and `地點|京都` and the title `乙`, and so have the details once it is saved

#### Scenario: a text that was only looked at

- **WHEN** a person goes into the field of the title and leaves it without a change, or writes the same text again
- **THEN** neither the tag file nor the log changes

### Requirement: EDITING-3.1 What is being typed stays

WHILE a person types a text, the app SHALL leave that text as it is, whatever a refresh or a save brings, and SHALL show the rest of the details as the record has it.

#### Scenario: a refresh in the middle of a description

- **WHEN** the description `雨` is typed, another device gives the photo 5 stars and the description `晴`, the library is refreshed, and the person goes on to `雨後` and leaves the field
- **THEN** the field had `雨` after the refresh, and the rating was 5
- **AND** the record has the description `雨後` and the rating 5

### Requirement: EDITING-4.1 Tags are offered while a name is typed

WHEN a person types in the field for a tag, the app SHALL offer at most eight tags of the tag list and of the shown photos that the photo does not have: first those whose name begins with the text (SEARCH-5.1), then those whose name has it, then those that have it in the name of a category they are in, each group in the order of All Tags (BROWSE-8.1), each with the category it is in; WHEN they press Return, SHALL add the tag that has exactly this name (TAGS-5.1), the first of them where there are several, and otherwise a tag of this name in no category; and SHALL offer `新增「…」` with the name only where neither the photo nor a tag that it could offer has it.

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

WHEN a person asks for the tag list in the details (`從標籤清單選擇`), the app SHALL show the categories and tags of All Tags as a tree, with those marked that the photo has, and SHALL add, or take off, the tag that they press, and only tags; and WHEN they choose a category for a name that was typed (`新增到某個分類…`), SHALL put the new tag into the tag list there and give it to the photo.

#### Scenario: picking

- **WHEN** the tag list has `地點|京都` and `地點|大阪`, the photo has `地點|京都`, and `地點`, `地點|大阪`, and `地點|京都` are pressed
- **THEN** nothing happens at the first, and then the photo has both, and then only `地點|大阪`

#### Scenario: a new tag in a category

- **WHEN** `奈良` is typed, and the category `地點` is chosen for it
- **THEN** the tag list has `地點|奈良`, and so has the photo
- **AND** where `地點` has a tag of that name already, the photo gets that one

### Requirement: EDITING-6.1 No restricted tag is offered while restricted photos are hidden

WHILE restricted photos are hidden, the app SHALL offer no restricted tag or category, and nothing inside one, where a tag is typed or picked, SHALL offer `新增「…」` for such a name as for one that nobody has, and WHEN a person adds the whole name of such a tag, SHALL give the photo that tag.

#### Scenario: the name of a restricted tag

- **WHEN** restricted photos are hidden, `分級|限制級` is restricted, and `限` and `限制級` are typed
- **THEN** no tag is offered, `新增「限制級」` is, and the tree has no `限制級`
- **AND** after Return, the record has `分級|限制級`

### Requirement: EDITING-7.1 A photo that the person makes private goes, and the app says why

WHEN a change gives the open photo a restricted tag while restricted photos are hidden, the app SHALL show the photo no longer, from that moment on and also before the change is saved, SHALL go on as VIEWER-4.1 says, and SHALL say `這張照片現在有私密標籤，所以不再顯示。關掉「隱藏私密照片」就看得到。` in the place of the text there.

#### Scenario: by the person

- **WHEN** restricted photos are hidden, `a.png` and `b.png` are shown, and the person gives `a.png` the tag `分級|限制級`, while the save is held
- **THEN** `b.png` is open at once, with that text, and at no moment after that does the app show `a.png`, its name, or a number that counts it
- **AND** the record has the tag, and `a.png` is there once the switch is off

### Requirement: EDITING-8.1 Rating with the keys

The app SHALL have, beside the commands of VIEWER-16.1, `評 1 顆星` to `評 5 顆星` with the keys ⌥1 to ⌥5, `清除星等` with ⌥0, and `少一顆星` and `多一顆星` with ⌥[ and ⌥], WHILE a photo is open whose record can be changed, whether or not its details are open; and WHILE a person is in the field of a text or of a tag, SHALL leave Space, and the key of each command that has no ⌘, to the field, and SHALL only leave the field at Esc.

#### Scenario: keys

- **WHEN** ⌥3, ⌥], ⌥], ⌥], ⌥[, and ⌥0 are pressed one after another
- **THEN** the photo has the ratings 3, 4, 5, 5, 4, and none

#### Scenario: while typing

- **WHEN** a person types a title, and presses Space, ←, →, Z, ⌥3, and Esc
- **THEN** the photo stays open, its rating and its scale stay, the last leaves the field and saves the title, and Esc once more closes the photo
- **AND** it is the same in the field for a tag, but that nothing is saved

### Requirement: EDITING-9.1 A photo whose record is not known

IF the record of the open photo is not known (PHOTOLIST-37.1), THEN the app SHALL ask before the first change to it is saved, with the name of the photo and that its tags cannot be read now and that a change begins a new record, and SHALL change nothing where the person does not agree; and where the tag file of its folder is there and cannot be read (RECORDS-5.1), SHALL let nothing be changed, and say so in the details.

#### Scenario: a tag file that is gone

- **WHEN** `旅行/a.png` had a record of which only the tag file tells, `旅行/_photocase.json` was removed, the library was refreshed, and the person gives the photo 3 stars
- **THEN** the app asks, and nothing is written
- **AND** where they do not agree, the details say `現在讀不到` as before, and where they do, the record has 3 stars, and ⌥4 after that asks nothing

#### Scenario: a tag file that cannot be read

- **WHEN** `旅行/_photocase.json` holds `{"records": [`, and `旅行/a.png` is open
- **THEN** neither a star, a tag, nor a text can be changed, and the file is as it was

### Requirement: EDITING-10.1 A photo that is not downloaded and has no record

WHEN a person changes an open photo that is not downloaded and has no record, the app SHALL show the change, SHALL go on with the download also after the person went on, and SHALL save the change only once the photo is there and what it carries is in its record (RECORDS-28.4), and IF the drive cannot fetch the photo, THEN SHALL keep the change as EDITING-11.1 says.

#### Scenario: a photo that carries tags

- **WHEN** `b.jpg` is not downloaded, has no record, and carries the tag `海邊` and the rating 4, the person adds `地點|京都` to it, and the photo arrives
- **THEN** nothing was written before it arrived, and then the record has both tags and the rating 4
- **AND** it is the same where the person went on to another photo before it arrived

### Requirement: EDITING-11.1 A change that cannot be saved is not lost

IF a change cannot be saved, THEN the app SHALL keep it and show it, also after the person went on to another photo, place, or library, SHALL save it by itself after a second, twice at most, where another program held or changed the file, and otherwise say that the change is not saved (`還沒有存好`), with the name of the photo and the reason in the words of BROWSE-26.2, and in the place that it gives a save that failed, until it is saved, and offer to try again, which SHALL save every change that is kept; SHALL try again also with the next change and after each refresh that succeeds; and where the photo is not there any more, SHALL say so with the text that was typed, and keep it no longer.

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
- **THEN** a text has `a.png` and `清水寺`, and no record was made for `a.png`

#### Scenario: a hidden photo

- **WHEN** restricted photos are hidden, the person gives `a.png` a restricted tag, and the change cannot be saved
- **THEN** the text says that a change is not saved, without `a.png`, and the photo stays hidden

### Requirement: EDITING-12.1 Quitting with a change that is not saved

WHEN a person quits the app on a Mac while a change is not saved, the app SHALL save it first, and IF it cannot, THEN SHALL ask before it quits, with the number of photos whose changes would be lost.

#### Scenario: quitting

- **WHEN** a title was typed a moment ago, and the app is quit
- **THEN** it quits without asking once the record has the title
- **AND** where nothing can be written in the library, it asks, with `1 張`, and stays open where the person does not agree

### Requirement: EDITING-13.1 Changes never wait, and never make a person wait

WHILE a refresh or a save runs, the app SHALL take further changes, also of other photos, SHALL save them one save after another in the order in which they were made, without waiting for a refresh to end, and once a change is saved SHALL have it in every place, number, and cover without a refresh.

#### Scenario: one photo after another

- **WHEN** a refresh is held by the drive after it brought the library up to date, and the person rates `a.png`, `b.png`, and `c.png` with ⌥1, →, ⌥2, →, ⌥3
- **THEN** all three records have their ratings before the refresh ends, and the details say each at once

#### Scenario: a number in the sidebar

- **WHEN** the same refresh is held, `地點` is pinned with 2 photos, and `地點|京都` is taken off one of them
- **THEN** the pin has 1 before the refresh ends, and also after it

### Requirement: EDITING-14.1 (manual) Editing with every kind of input

The app SHALL let each change be made by touch, by pointer, by keyboard alone, and with VoiceOver, where the rating is one element that is raised and lowered, SHALL keep the field in which a person types on the screen above the keyboard of an iPhone or an iPad, SHALL let the text of every field grow with the size that the person has set, SHALL show each change at most 0.1 seconds after it is made, also in a library of 30,000 photos, and on an iPhone and an iPad SHALL ask the system for the time to finish a save when the person leaves the app.

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/editing.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each holds
