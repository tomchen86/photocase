# Records

## Purpose

What is recorded for each photo, its tags, title, description, rating, and source, whether a person has given it a heart, and whether one has said that it is not restricted, in the tag file of its folder: how a record is changed, how the changes of two devices meet, what each device's log is for, and how a record follows its file and the tag list. Beside the records, a tag file says whether its folder is a set.

A photo here is any file under the library's folder, at any depth, other than the library's own files and those of a library inside it (every folder whose name is `_photocase` in any mix of capital and small letters, at any depth, with what it holds, and every tag file), the folder `_photo-agent` in the library's folder with everything inside it (LIBRARY-43.1), a package with everything inside it (RECORDS-44.1), a file whose name ends in `.xmp`, in any case, and a file or a folder whose name starts with `.`, with everything inside such a folder. A symbolic link is not a photo, and nothing is looked for behind one. A photo is named by its path from the library's folder, with `/` between the names: `旅行/京都/IMG_0001.jpg`. A name is a file's when it is written as the folder lists the file, canonical equivalence aside: a name that differs in case is another name, also on a volume that ignores case.

A device is one install of the app or of the tool.

A set is a folder of which a person has said that its photos are one, such as a comic, a scanned book, or a series of one scene. What is said of a folder is about the photos in it, and not about those of a folder inside it, and only a folder that has a photo of its own, and is not the library's own, can be made a set. Wherever a set is spoken of, a photo of its own is a photo or a video by its name (`docs/specs/photo-list/spec.md`, Purpose), which a text file beside the pages is not. Its mark is what its tag file, another version of that file, or a log says of this (RECORDS-68.1).

A photo has one identifier for good, whatever becomes of its name and its folder: the path, the size, and the modification time that its file had when the core first wrote about it, the time cut to whole seconds, with `/` between the three, as in `匯入/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z`, and with `/2`, `/3`, and so on after it where another photo has this identifier, with such a number or without one, or a logged move has brought another one with that size and time to that path. Whatever the core writes about a photo states it as `photo`: a record, an entry of a log, and a logged move. It also says there, as `"copies": 1`, how many other files of the library fit the photo (below) at that moment, where there are any. A record says this anew each time the library is brought up to date and the photo is there.

Another program can write a record or a line of a log without an identifier, or with a text that is none. Such a record is about the file at its place, where that file fits it, and the core leaves it as it is until it has something else to write to it, which another size of its file is too, or until a run or an undo names the photo: as soon as its line of the log is on the disk, the record gets the identifier, the size, the time, and the `copies` that this line states. A line, and a record that the file at its place does not fit, is about the photo whose identifier has this path and size, and this time where it states one, or else about the photo that the last earlier move with this size and time has brought to this path, or else about one of its own, which gets the path, the size, and the time that a line states as its identifier. For a record, which has no place in the order of the changes, every move is an earlier one.

Some volumes cut a time to two seconds. So two modification times are the same, here and in what follows, when they are at most two seconds apart, and identifiers that differ only by such times, or only in the composition of their characters, are one.

A file fits a photo when it has the size and the modification time that a record, a change, a move, or the identifier states for this photo. Where nothing states a time for the photo, the size is enough, but only for a file at a place that is stated for the photo, or, where a record of it has no file at its place, for one in the folder of this record or with its filename. A file that is no photo or video by its name (`docs/specs/photo-list/spec.md`, Purpose), such as the `IMG_0001.jpg_original` that exiftool leaves of a photo it edits, fits no photo that has the name of one at any place that is stated for it, nor a record of such a photo. A file fits a record that states no time by its size alone. A record without an identifier that states no size is about the file at its place, or, where there is none, about a photo of its own. In step 5, the file at the place of a record that states no size, or that it fits by times that are the same, is not given to a photo for which nothing states a time (RECORDS-50.1).

A raw or a video is a photo of its own here, with a record of its own, also where the photo list has it in the item of a photo (`docs/specs/photo-list/spec.md`, PHOTOLIST-7.1). The raws and the videos of a photo are those in the item whose main file it is, where it is no video itself. A photo of the name of a raw or a video is one that is neither of the two and has the same name up to the last `.`. A raw or a video has a tag from its photo where a photo of its name has a record with this tag in the same tag file, whether that photo is there or not.

The core finds out for all photos together which file each of them is, in the steps below. Each step looks only for photos that have no file yet, and only among files that are no photo's yet. A file that a step finds for two photos is that of the one that a later line of the logs is about, or else of the one whose identifier comes first in the order of its code points, but neither's where nothing states a time for either. A photo of which a person has said that it is not restricted, by the newest that the library holds for it, gives way there to one of which nobody has (RECORDS-49.1). In step 5, where a file also fits such another one, by times that are the same, only its filename can say that it is the first one's: where it is the one that the first one had last, and not the one that the other one had last, the first one gets the file, also where the step finds it for both. Otherwise, while the other one has no file, the file can be that one, and the first one does not get it. Where the other one has its file, the file can be a new copy of that one: the first one gets it, but from then on nobody has said of the first one that it is not restricted. Where a step looks at the places of a photo's records, it takes them in the order of their paths. A record of a photo is out of date where the last logged move about the photo that names the record's place took the photo away from there, and the photo has a record at another place too. Where it has no other, it can have been moved back in Finder. In steps 4 and 5, a file that fits no record of the photo, but only what else the library states, does not count where another one that is no photo's yet fits a record of it, or is at the place of a record of it that is not out of date: it is like what the photo was before another program changed it. Steps 1 to 5 are taken once with times that are equal, and then once with times that are the same.

1. The file where the last move about the photo ends, if it fits, unless a move of a later line has brought another photo there that it fits too. An identifier that is another name by a move (step 6) is no other photo here.
2. A file that fits at a place where a record states the photo.
3. Where a record of the photo that is not out of date states `copies`, the file at the place of this record, if another program has changed it since (RECORDS-23.5), it fits no other photo, and no more files of the library fit the photo than the record says. Those that fit are then the copies. In this step, times that are the same count the first time too.
4. A file that fits at another place that the logs name for the photo, the last first, and of a move its end before its start, or else at the path of the identifier.
5. The only other file of the library that fits the photo, but none for an identifier that is another name by a move (step 6). A file that fits a record at its own place is not given to another photo here. It counts where this record states no time of its last change, as a first record does, no log is about its photo, and the file is no photo's yet or that photo's already; else it does not count. Of several files whose time fits too, it is the only one with the filename that the photo had last, by its last move or else by a record.
6. An identifier that still has no file can be another name of another photo, since a device can write about a photo that another one has moved before it hears of the move. It is one by a move, if it has no number after it and a move that comes before the first line about it had brought another photo with its size and its time to its path: a new identifier avoids such a path (above), so its writer had not heard of the move. It then names the photo of the last such move. Else it names the photo whose file fits it too, where no other file of the library does, unless a person has said of only one of the two that it is not restricted (RECORDS-49.1). A record or a log that states the identifier with `copies` rules out this second case, since its own file may be one that was deleted or changed. After this all steps begin again, as long as they find such a name.
7. The file at the place of a record of the photo that is not out of date, whatever its size and time are now: another program can change a photo.
8. In the same way, the file where the last move about the photo ends, or else one at the place of any other record of the photo.
9. The only file with the filename that the photo had last, by its last move, or else by a record or a line of the logs, that is no photo's yet, came after the photo (`docs/specs/photo-list/spec.md`, Purpose), and was taken in the same second, where both state this second themselves: somebody can edit a photo in another program and then move it. The step finds none where the file has a record, or where another one with this filename and this second is gone too, a photo that still has no file or a file that one of the two photo lists has. Only these lists know when a photo without a file was taken, so this step is taken where the core goes by one.

A photo that has no file then is missing. A file in a folder whose tag file cannot be read becomes no photo's in any of this. But it can be each photo that it fits. For such a photo, step 4 looks only at the last place that the logs name for it, step 5 finds no file, though what counts in it is still reported (RECORDS-25.4), and step 6 finds another name only by a move.

Bringing a library up to date is one step that the app and the tool ask for. In it the core joins the versions a cloud drive kept of a file, gives each photo the newest record that the library holds for it, where the photo is, reads first records, and gives raws and videos the restricted tags of their photos (RECORDS-56.1), in this order. It gives no record a time of its own, so two devices that bring the same files up to date get the same result. The rules for the library's own files in that step are in `docs/specs/library/spec.md`.

A run of the tool, and the undo of one (`docs/specs/organize/spec.md`), moves photos from one place, a folder and a filename, to another, and logs each move before it makes it (RECORDS-38.1). The changes that the logs hold, and with them their moves, come one after another in the order of RECORDS-35.1, but an undo that would come before the change that it undoes comes right after that change, also where that change is an undo that comes later for this reason. The moves of one line come in the order in which the line states them.

An undo, as which a line that takes back what a run left (RECORDS-42.1) counts here too, undoes the line whose `id` it states. Somebody can undo an undo, and then the change counts again, and two devices can undo the same change. So a line goes back to a change when it is that change, undoes it, or undoes a line that goes back to it, and of all lines that go back to one change, the last in the order of RECORDS-39.2 says whether the change is undone.

The title, the description, the rating, and the source of a photo, and what a person has said of it (RECORDS-49.1), are each a value of its own here. A line of a log changes each value that its `before` and its `after` state differently, also where it empties it, and has only found one that both state alike. A change counts where its line is neither undone nor undoes another one.

The core goes back, line by line, to where a record has such a value from. What stands there counts as the value of the record, with the time from there. A `before` is a record here too, with the time that it states. At each record the core looks at the line that gave it its time, of several at the one that gave it the value, or else at one whose `after` has it, or else at each of them:

1. There is no such line. Then another program wrote the value, at the time of the record, or, where the record has no time, the photo carries it. A `before` that states `noRecord` (RECORDS-51.1) has no value and no time.
2. The `after` of the line has the value. If the line changed it and that counts, the value is from this line, at the time that it gave the record. If the line only found it, the core goes on with the `before` of the line. Else it goes on with the change to which the line goes back: with its `before` while it is undone, and with its `after` once it counts again. Where the logs do not have that change, the value is from this line. What another program wrote into the record while a run was under way that then left the photo, only the line that takes this back states (RECORDS-42.1): this value stays, with the time that the record had before the run.
3. The `after` of the line has another value. If a device has put the record together (RECORDS-61.1), the core goes on as in 2, with the value that the `after` has. Else another program wrote the value, at the time of the record, or, where the `after` states `noRecord`, the photo carries it.

A device has put a record together where the value can have been the latest that it knew of then. To find out, the core goes back from the value that the `after` has, by the lines until the time of the record. The value of the record is then the one to which this leads, or one from later than that: a line until then had left the photo with it, also an undo or one that is undone, but not one that left `noRecord`, or a `before` that is older than the record has it from another program or from the photo. In this last case the value of the record is from there. What an undo on the way takes back does not count, since the device knew of this undo. But where the undo left `noRecord`, that holds only for a record of the same device: another one can have seen `noRecord` before it heard of the undo.

A line gives a photo each tag that only its `after` has, takes off each that only its `before` has, and has only found each that both have, whether the line counts or not. From where a record has a tag, the core finds out in the same three steps, but a tag that a line gave is always from this line, also where that is an undo or is undone. In step 3, the tag always counts as written by another program, at the time of the record, also where a device put it there (RECORDS-39.2, RECORDS-55.1): the line that gave it can still be on its way.

## Requirements

### Requirement: RECORDS-1.2 A folder's records are in its `_photocase.json`

The core SHALL keep the records of the photos in a folder in that folder's tag file, `_photocase.json`, a JSON file that is not hidden, with one record for each photo, found by the photo's filename, and SHALL create a tag file only with its first record, or with the mark of the folder (RECORDS-68.1).

#### Scenario: the first record in a folder

- **WHEN** a library holds `旅行/京都/IMG_0001.jpg` and `旅行/IMG_0002.jpg`, and the tag `地點|京都` is put on `旅行/京都/IMG_0001.jpg`
- **THEN** `旅行/京都/_photocase.json` holds one JSON object whose `records` has one record, with the `filename` `IMG_0001.jpg`
- **AND** that file is not hidden
- **AND** neither `旅行` nor the library's folder has a tag file

#### Scenario: a photo at the top of the library

- **WHEN** a library holds `IMG_0001.jpg` in its folder, and the tag `待整理` is put on it
- **THEN** the record is in `_photocase.json` in the library's folder

#### Scenario: one record for each photo

- **WHEN** `旅行` holds `IMG_0001.jpg` and `IMG_0002.jpg`, each gets a tag, and `IMG_0001.jpg` then gets the rating 5
- **THEN** `旅行/_photocase.json` holds two records, one with the `filename` `IMG_0001.jpg` and one with `IMG_0002.jpg`

#### Scenario: a tag file written by hand

- **WHEN** `旅行/_photocase.json` holds `{"records": [{"filename": "IMG_0001.jpg", "tags": ["地點|京都"], "rating": 4}]}`
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都` and the rating 4
- **AND** `旅行/IMG_0002.jpg` has no record

#### Scenario: a filename written with combining characters

- **WHEN** `旅行` holds `ポスター.png`, `旅行/_photocase.json` holds a record whose `filename` writes the same name with `ホ` followed by the combining mark U+309A, and the photo gets the rating 5
- **THEN** the record of `旅行/ポスター.png` is that record, and the tag file still holds one record

#### Scenario: a folder without records

- **WHEN** a library holds only `旅行/IMG_0001.jpg`, a file that carries no tags, the record of that photo is read, and the library is brought up to date
- **THEN** the photo has no record, and the library still holds only `旅行/IMG_0001.jpg`
- **AND** once the photo gets the rating 5, `旅行` has a tag file

### Requirement: RECORDS-2.2 What a record holds

The core SHALL keep in a record the photo's filename, its file size in bytes, the time its file was last modified, cut to whole seconds, its identifier, with `copies` (Purpose), its tags as full paths written with `|`, its title, its description, its rating from 0 to 5, its source, and the time the record last changed, written in UTC to the nearest millisecond, and SHALL read a field that a record in the tag file does not state as empty: no tags, an empty text, the rating 0, no size, no time of modification, no identifier, and a time before every other time.

#### Scenario: every field

- **WHEN** `旅行/IMG_0001.jpg`, a file of 1,200 bytes last modified at 2026-08-14 15:30:05.750 UTC, gets the tags `角色|原神|雷電將軍` and `地點|京都`, the title `稻妻的雷`, the description `官方插畫`, the rating 4, and the source `https://example.com/art/1`, at 2026-12-20 09:00:00.000 UTC
- **THEN** its record in `旅行/_photocase.json` has the `filename` `IMG_0001.jpg`, the `size` 1200, the `modified` `2026-08-14T15:30:05.000Z`, the `photo` `旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z`, the `tags` `角色|原神|雷電將軍` and `地點|京都` as two texts in this order, the `title` `稻妻的雷`, the `description` `官方插畫`, the `rating` 4, the `source` `https://example.com/art/1`, and the `changed` `2026-12-20T09:00:00.000Z`
- **AND** the core reports the same for the photo, also after the folder is opened again

#### Scenario: a record that states only its filename

- **WHEN** `旅行/_photocase.json` holds `{"records": [{"filename": "IMG_0001.jpg"}]}`
- **THEN** the record of `旅行/IMG_0001.jpg` has no tags, an empty title, description, and source, the rating 0, no size, and no time

#### Scenario: a photo that changes its place, and a copy that comes to the old one

- **WHEN** `匯入/IMG_0001.jpg`, a file of 1,200 bytes last modified at 2026-08-14 15:30:05 UTC, gets the rating 4, is moved to `旅行` in Finder, gets the title `清水寺` there, the same file is then copied to `匯入` again, and the copy gets the rating 2
- **THEN** the record of `旅行/IMG_0001.jpg` still has the `photo` `匯入/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z`, and that of the copy has the same with `/2` after it
- **AND** where the record of another photo states this identifier with `/2` after it, and nothing states it without a number, `匯入/IMG_0001.jpg` gets it with `/3`

#### Scenario: a photo about which another program wrote a line

- **WHEN** a log has a line without a `photo` that gives `匯入/IMG_0001.jpg`, a file of 1,200 bytes last modified at 2026-08-14 15:30:05 UTC, the rating 4, the photo is moved to `旅行` in Finder, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating, and the `photo` `匯入/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z`

#### Scenario: a photo that was last modified before 1970

- **WHEN** `外婆.jpg`, last modified at 1969-12-31 23:59:58.500 UTC, gets the rating 4, is then renamed to `婚禮.jpg` and moved to `舊照` in Finder, and the library is brought up to date
- **THEN** its record there has the rating 4 and states the `modified` `1969-12-31T23:59:58.000Z`

#### Scenario: times written by hand

- **WHEN** the `changed` of three records are `2026-12-20T09:00:00Z`, `2026-12-20T17:00:00.250+08:00`, and `2026-12-20T09:00:00.250Z`
- **THEN** the core reports the times 2026-12-20 09:00:00.000 UTC, 09:00:00.250 UTC, and 09:00:00.250 UTC

### Requirement: RECORDS-3.1 A change replaces the tag file in one step, starting from the file as it is

WHEN a record changes, the core SHALL read the tag file as it is at that moment, SHALL replace it in one step, so that a reader never sees part of a file and every other record stays as the file had it, and SHALL leave no other file in the folder.

#### Scenario: a reader that opened the file before the change

- **WHEN** `旅行/_photocase.json` holds a record for `IMG_0001.jpg`, a reader opens the tag file, and `旅行/IMG_0002.jpg` then gets a tag
- **THEN** the reader reads the whole file as it was before the change
- **AND** a reader that opens the file afterwards reads both records

#### Scenario: a record another program wrote after the library was opened

- **WHEN** a library is opened, another program then writes a record for `IMG_0002.jpg` with the title `夜景` to `旅行/_photocase.json`, and `旅行/IMG_0001.jpg` gets the rating 5 through the library that was opened before
- **THEN** the tag file holds both records, and `IMG_0002.jpg` still has the title `夜景`

#### Scenario: no other file in the folder

- **WHEN** `旅行` holds `IMG_0001.jpg` and `IMG_0002.jpg`, and each gets a tag, one after the other
- **THEN** `旅行` holds exactly `IMG_0001.jpg`, `IMG_0002.jpg`, and `_photocase.json`

### Requirement: RECORDS-4.2 Fields the core does not recognize are kept

WHEN the core rewrites a tag file, the core SHALL keep every field it does not recognize at the top of that file and in each record, also when the record's values change, when the record is given to another file, and when it is moved to another folder's tag file, and WHEN a library is brought up to date, the core SHALL also give the record of each photo each such field that this record does not state and that another record of the photo states, in a tag file or in another version of one, or the record that the last move about it states, or the `after` of a logged change about it, of several the value of the newest of these in the order of RECORDS-18.3.

#### Scenario: at the top and in a record

- **WHEN** `旅行/_photocase.json` holds `{"x-folder": {"note": "手動整理過"}, "records": [{"filename": "IMG_0001.jpg", "x-agent": {"run": 3}, "tags": ["地點|京都"]}, {"filename": "IMG_0002.jpg", "x-agent": {"run": 4}}]}`, and `旅行/IMG_0001.jpg` gets the rating 5
- **THEN** the file's `x-folder` is still `{"note": "手動整理過"}`
- **AND** the record of `IMG_0001.jpg` still has `x-agent` with the value `{"run": 3}`, and that of `IMG_0002.jpg` with `{"run": 4}`

#### Scenario: a record given to another file

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200 and `"x-agent": {"run": 3}`, the folder holds no `IMG_0001.jpg` but one file of 1,200 bytes, `京都塔.jpg`, without a record, and the library is brought up to date
- **THEN** the record of `京都塔.jpg` has `x-agent` with the value `{"run": 3}`

#### Scenario: a record moved to another folder

- **WHEN** `_photocase.json` in the library's folder holds `"x-folder": 1` and a record for `IMG_0001.jpg` with the `size` 1200 and `"x-agent": {"run": 3}`, `旅行/_photocase.json` holds `"x-folder": 2` and no record, the only `IMG_0001.jpg` in the library is `旅行/IMG_0001.jpg`, of 1,200 bytes, and the library is brought up to date
- **THEN** the record in `旅行/_photocase.json` has `x-agent` with the value `{"run": 3}`
- **AND** the `x-folder` of `旅行/_photocase.json` is still 2, and that of `_photocase.json` in the library's folder is still 1

#### Scenario: two versions of a tag file

- **WHEN** `旅行/_photocase.json` holds `"x-folder": "mine"` and a record for `IMG_0001.jpg` with `"x-agent": "old"`, changed at 09:00, the cloud drive keeps another version that holds `"x-folder": "theirs"`, `"x-theirs": {"n": 1}`, and a record for the same photo with `"x-agent": "new"`, changed at 10:00, and the library is brought up to date
- **THEN** the record of `IMG_0001.jpg` has `x-agent` with the value `new`
- **AND** the file's `x-folder` is still `mine`, and it has `x-theirs` with the value `{"n": 1}`

#### Scenario: a device that had not heard of a field changed the record later

- **WHEN** `旅行/_photocase.json` holds a record for `IMG_0001.jpg` with the rating 5, changed at 10:00, the cloud drive keeps another version with a record for the same photo that has the rating 3 and `"x-people": ["小明"]`, changed at 09:00, or the two are the other way round, and in either case one more whose record has `"x-people": ["外婆"]`, changed at 08:00, and the library is brought up to date
- **THEN** the record has the rating 5, the time 10:00, and `x-people` with the value `["小明"]`
- **AND** it has no `x-people` where the older record states the identifier of another photo, which had this name before

#### Scenario: a record that another folder still holds

- **WHEN** `匯入/IMG_0001.jpg` gets the rating 3 at 09:00, somebody moves it to `旅行` in Finder, the library is brought up to date, the photo gets the rating 5 at 10:00, the cloud drive then brings another device's tag file of `匯入`, whose record of the photo, from 09:00, also has `"x-people": ["小明"]`, and the library is brought up to date
- **THEN** the record in `旅行/_photocase.json` has the rating 5, the time 10:00, and `x-people` with the value `["小明"]`, and `匯入/_photocase.json` holds none

#### Scenario: a field that only a log states

- **WHEN** the `iPhone`'s log holds a change of `旅行/IMG_0001.jpg` at 10:00 whose `after` states the rating 5 and `"x-people": ["小明"]`, the photo's record has the rating 3, changed at 09:00, or the rating 5, changed at 10:00, or the rating 4, changed at 11:00, and no `x-people`, and the library is brought up to date
- **THEN** the record has `x-people` with the value `["小明"]`, and the rating 5 with the time 10:00, or in the third case the rating 4 with the time 11:00
- **AND** no log has a new line

#### Scenario: a field that several state

- **WHEN** the `iPhone`'s log holds a change of `旅行/IMG_0001.jpg` at 09:00 whose `after` states `"x-people": ["小明"]` and `"x-place": "京都"`, and one at 10:00 whose `after` states `"x-people": ["小華"]`, and the photo's record, changed at 11:00, states neither field, or states `"x-people": ["外婆"]`
- **THEN** the record has `x-place` with the value `京都`, and `x-people` with the value `["小華"]`, or `["外婆"]` where it stated that

#### Scenario: the record that a move states

- **WHEN** a run moved `匯入/IMG_0001.jpg` to `旅行`, its line of the log states the photo's record with `"x-people": ["小明"]`, `旅行/_photocase.json` was lost and holds a record for the photo that states the rating 5 and no `x-people`, and the library is brought up to date
- **THEN** the record has the rating 5, and `x-people` with the value `["小明"]`

### Requirement: RECORDS-5.1 A tag file that cannot be read is reported and left alone

IF a tag file is not valid JSON, holds a value of another kind than the core expects there, `null` included, or holds two records with the same filename, THEN the core SHALL report which file, SHALL leave it unchanged, SHALL refuse as a whole every change and every undo that names a record of that folder, SHALL give no file of that folder a record, SHALL keep the other versions of that tag file, and SHALL go on with the other folders where it works on the whole library.

#### Scenario: a file cut off in the middle

- **WHEN** `旅行/_photocase.json` holds `{"records": [` and the record of `旅行/IMG_0001.jpg` is read, or the photo gets a tag
- **THEN** the core reports `旅行/_photocase.json`
- **AND** the file still holds `{"records": [`, and the device's log holds no change

#### Scenario: a value of the wrong kind

- **WHEN** `旅行/_photocase.json` holds `["IMG_0001.jpg"]`, `{"records": {"IMG_0001.jpg": {}}}`, `{"records": [{"tags": ["地點|京都"]}]}`, `{"records": [{"filename": "IMG_0001.jpg", "rating": 6}]}`, `{"records": [{"filename": "IMG_0001.jpg", "rating": 2.5}]}`, `{"records": [{"filename": "IMG_0001.jpg", "tags": "地點|京都"}]}`, `{"records": [{"filename": "IMG_0001.jpg", "size": "1200"}]}`, `{"records": [{"filename": "IMG_0001.jpg", "changed": "昨天"}]}`, or `{"records": [{"filename": "IMG_0001.jpg", "title": null}]}`, and the record of `旅行/IMG_0001.jpg` is read
- **THEN** the core reports `旅行/_photocase.json`, and the file is unchanged

#### Scenario: two records with the same filename

- **WHEN** `旅行/_photocase.json` holds `{"records": [{"filename": "IMG_0001.jpg", "rating": 4}, {"filename": "IMG_0001.jpg", "rating": 5}]}` and the record of `旅行/IMG_0001.jpg` is read
- **THEN** the core reports `旅行/_photocase.json`, and the file is unchanged

#### Scenario: the other folders of a change

- **WHEN** `旅行/_photocase.json` holds `not json`, and one change puts a tag on `旅行/IMG_0001.jpg` and on `京都/IMG_0002.jpg`
- **THEN** the core reports `旅行/_photocase.json` and refuses the whole change
- **AND** `京都/IMG_0002.jpg` has no record, and the device's log holds no change

#### Scenario: the other folders when the library is brought up to date

- **WHEN** `旅行/_photocase.json` holds `not json`, `京都/_photocase.json` holds a record for `IMG_0001.jpg` with the `size` 1200, `京都` holds no `IMG_0001.jpg` but one file of 1,200 bytes, `金閣寺.jpg`, without a record, and the library is brought up to date
- **THEN** the core reports `旅行/_photocase.json`, and that file still holds `not json`
- **AND** the record in `京都` is now that of `金閣寺.jpg`

#### Scenario: what would change the folder whose tag file cannot be read

- **WHEN** `旅行/_photocase.json` holds `not json`, the cloud drive keeps another version of it, a log holds a change to `旅行/IMG_0001.jpg`, `旅行/雷電將軍.jpg` carries tags, the record of `IMG_0007.jpg` in `奈良` states the `size` 700, `奈良` holds no such file, `旅行/IMG_0007.jpg` is 700 bytes, and the library is brought up to date
- **THEN** the cloud drive still keeps that version, `旅行/_photocase.json` still holds `not json`, and the record in `奈良` stays where it is, without a report

#### Scenario: an undo that names a record of that folder

- **WHEN** one change gave `旅行/IMG_0001.jpg` and `京都/IMG_0002.jpg` the rating 5, `旅行/_photocase.json` then holds `not json`, and the change is undone
- **THEN** the core reports `旅行/_photocase.json` and refuses the whole undo
- **AND** `京都/IMG_0002.jpg` still has the rating 5, and no log has a new line

### Requirement: RECORDS-6.1 The core never opens a photo file for writing

The core SHALL NOT open a photo file for writing.

#### Scenario: photo files that cannot be written

- **WHEN** every photo file of a library can only be read, and a photo gets tags, a title, and a rating, has them cleared, has that undone, a tag it carries is renamed in the tag list, a photo that was renamed outside the app takes its record, and a photo takes its first record from the tags its file carries
- **THEN** each of these is done
- **AND** every photo file has the bytes and the modification time it had before

### Requirement: RECORDS-7.2 A change writes each photo's new values to its record

WHEN the tags, title, description, rating, or source of photos are changed, the core SHALL first bring those photos' records up to date (RECORDS-18.3), SHALL then write each photo's new values to its record, creating the record where the photo has none, with the size and the modification time of the photo's file at that moment and the time of the change, and SHALL leave what was not changed as the record had it.

#### Scenario: photos in two folders in one change

- **WHEN** one change at 2026-12-20 09:00:00.000 UTC puts the tag `地點|京都` on `旅行/IMG_0001.jpg` and on `京都/IMG_0002.jpg`
- **THEN** each has a record with that tag and that time, in its own folder's tag file

#### Scenario: one value of a record that holds others

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都`, the title `清水寺`, and the source `https://example.com/1`, and the photo gets the rating 5
- **THEN** its record has the tag `地點|京都`, the title `清水寺`, the source `https://example.com/1`, and the rating 5

#### Scenario: the size of the file at the time of the change

- **WHEN** `旅行/IMG_0001.jpg` is a file of 1,200 bytes and gets a tag, is then replaced by a file of 1,500 bytes under the same name, and gets the rating 5
- **THEN** its record states the `size` 1200 after the first change and 1500 after the second

#### Scenario: a photo that is not downloaded

- **WHEN** `旅行/IMG_0001.jpg`, a file of 1,200 bytes, is in a cloud drive and not downloaded, and gets the tag `地點|京都`
- **THEN** its record has that tag and states the `size` 1200

#### Scenario: a newer record that waits under another name

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the tag `分級|限制級` at 09:00, and one of a device that had not heard of it, which gave the same photo, then `旅行/清水寺.jpg`, the title `清水寺` at 10:00, the tag file holds only the record that this one left, the photo is `旅行/IMG_0001.jpg` again, and it gets the rating 5 at 11:00 before the library is brought up to date
- **THEN** its record has the tag `分級|限制級`, the title, the rating 5, and the time 11:00

#### Scenario: a newer change that only a log holds

- **WHEN** another device's log holds a change that gave `旅行/IMG_0001.jpg` the tag `地點|京都` at 09:05:00.000, the tag file lost that change, the library was not brought up to date since, and this device gives the photo the rating 5 at 09:00:00.000 by its own clock
- **THEN** the record has the tag `地點|京都` and the rating 5, and its `changed` is `2026-12-20T09:05:00.001Z`
- **AND** the log's new change has a `before` with the tag `地點|京都`

#### Scenario: a photo named twice in one change

- **WHEN** one change names `旅行/IMG_0001.jpg` twice and gives it the rating 5
- **THEN** its record has the rating 5, and the log's change has one entry

### Requirement: RECORDS-8.1 A record's time only moves forward

WHEN a record changes, the core SHALL give it the time of the change, or the time one millisecond after the one the record had where the time of the change is not later than that.

#### Scenario: a clock that is behind

- **WHEN** the record of `旅行/IMG_0001.jpg` was changed at 2026-12-20 09:05:00.000 UTC by a device whose clock is ahead, and another device gives the photo the rating 5 at 09:00:00.000 by its own clock
- **THEN** the record's `changed` is `2026-12-20T09:05:00.001Z`

#### Scenario: two changes in the same millisecond

- **WHEN** `旅行/IMG_0001.jpg` gets the rating 4 at 09:00:00.000 and the rating 5 at 09:00:00.000
- **THEN** the record's `changed` is `2026-12-20T09:00:00.000Z` after the first change and `2026-12-20T09:00:00.001Z` after the second

#### Scenario: a clock that is ahead

- **WHEN** the record of `旅行/IMG_0001.jpg` was changed at 09:00:00.000 and the photo gets the rating 5 at 09:30:00.000
- **THEN** the record's `changed` is `2026-12-20T09:30:00.000Z`

### Requirement: RECORDS-9.1 A change that changes nothing leaves the record as it is

IF a change gives a photo the values its record already holds, or empty values to a photo without a record, THEN the core SHALL leave that record with its time, the tag file, and the log as they are.

#### Scenario: the same values again

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都` and the rating 4, changed at 09:00, and the photo is given the tag `地點|京都` and the rating 4 at 10:00
- **THEN** `旅行/_photocase.json` is unchanged, and the record's time is still 09:00
- **AND** the device's log holds no second change

#### Scenario: one photo of two changes

- **WHEN** `旅行/IMG_0001.jpg` and `旅行/IMG_0002.jpg` both have the rating 4, changed at 09:00, and one change at 10:00 gives `IMG_0001.jpg` the rating 4 and `IMG_0002.jpg` the rating 5
- **THEN** the time of `IMG_0001.jpg`'s record is still 09:00, and that of `IMG_0002.jpg`'s is 10:00
- **AND** the log's change at 10:00 holds only `IMG_0002.jpg`

#### Scenario: empty values for a photo without a record

- **WHEN** `旅行/IMG_0001.jpg` has no record and is given no tags, an empty title, description, and source, and the rating 0
- **THEN** `旅行` has no tag file, and the library has no log

#### Scenario: a change that names no photo

- **WHEN** a change names no photo
- **THEN** the library has no tag file and no log

### Requirement: RECORDS-10.1 Clearing a record keeps an empty record

WHEN everything recorded for a photo is cleared, the core SHALL keep the photo's record, empty, with the time of the change.

#### Scenario: tags, title, and rating are cleared

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都`, the title `清水寺`, and the rating 4, and all three are cleared at 2026-12-20 10:00:00.000 UTC
- **THEN** `旅行/_photocase.json` still holds a record with the `filename` `IMG_0001.jpg`, with no tags, an empty title, and the rating 0
- **AND** its `changed` is `2026-12-20T10:00:00.000Z`

### Requirement: RECORDS-11.1 A record carries a tag once

WHEN the core writes a record's tags, the core SHALL keep only the earliest of the tags whose paths have the same names (TAGS-5.1), as that one was written.

#### Scenario: the same tag twice

- **WHEN** a photo is given the tags `人物|家人`, `地點|京都`, `人物|家人`, in this order
- **THEN** its record has the tags `人物|家人`, `地點|京都`

#### Scenario: the same tag written another way

- **WHEN** a photo is given the tags `類型|Cosplay`, `地點|京都`, `类型|ｃｏｓｐｌａｙ`
- **THEN** its record has the tags `類型|Cosplay`, `地點|京都`

### Requirement: RECORDS-12.2 A change the core cannot record is refused as a whole

IF a change gives a rating below 0 or above 5, gives a tag whose path has a name that is empty or only white space, or names something that is not a photo of the library (Purpose), THEN the core SHALL refuse the whole change and SHALL write nothing.

#### Scenario: a rating outside 0 to 5

- **WHEN** `旅行/IMG_0001.jpg` is given the rating 6, or the rating -1
- **THEN** the core refuses, the photo has no record, and the library has no tag file and no log

#### Scenario: a tag with an empty name

- **WHEN** `旅行/IMG_0001.jpg` is given the tag `人物||家人`, the tag `人物|   ` (three spaces), or a tag with an empty path
- **THEN** the core refuses and names that tag, and the photo has no record

#### Scenario: not a photo of the library

- **WHEN** a tag is put on `旅行/IMG_0009.jpg`, which is not there, on the folder `旅行`, on `_photocase/settings.json`, on `旅行/_photocase.json`, on `旅行/.DS_Store`, on `.隱藏/IMG_0001.jpg`, on `旅行/.快取/縮圖/IMG_0001.jpg`, on `旅行/IMG_0001.xmp`, on `旅行/孤單.XMP`, or on `../外面.jpg`, a file beside the library's folder
- **THEN** the core refuses and names that path, and writes nothing

#### Scenario: a file of a library inside the library

- **WHEN** `內` is a library of its own, and a tag is put on `內/_photocase/cache/thumbnails/b.jpg`, or on `內/_photocase/settings.json`
- **THEN** the core refuses and names that path, and writes nothing
- **AND** the tag can be put on `內/b.jpg`

#### Scenario: a file in the core's own folder in other letters

- **WHEN** a library holds `_PHOTOCASE/a.jpg` and `旅行/_Photocase/b.jpg`, and a tag is put on one of them
- **THEN** the core refuses and names that path, and writes nothing

#### Scenario: one photo of two

- **WHEN** one change gives `旅行/IMG_0001.jpg` the rating 4 and `旅行/IMG_0002.jpg` the rating 6
- **THEN** the core refuses, neither photo has a record, and the library has no log

### Requirement: RECORDS-44.1 A package is neither a folder nor a photo

WHERE a library holds a package, which is a folder that the system of the device that asks shows as one file, as it does a library of Photos, or, whatever the system says of it, one whose name ends, in any case, in `.photoslibrary`, `.photolibrary`, `.migratedphotolibrary`, `.aplibrary`, `.migratedaplibrary`, `.lrlibrary`, `.lrdata`, `.cocatalog`, `.imovielibrary`, or `.fcpbundle`, the core SHALL take it for neither a folder nor a photo of the library, SHALL read and write nothing inside it, and SHALL take a photo that a log names inside it (RECORDS-18.3) for one whose file is not there (Purpose).

#### Scenario: packages beside folders

- **WHEN** a library holds `封面.jpg`, `2026.08 旅行/海邊.jpg`, `相片圖庫.photoslibrary/originals/A/1.jpg`, `旅行/手稿.rtfd/圖.jpg`, and `目錄 Previews.LRDATA/1/預覽.jpg`, each of which carries tags, and is refreshed
- **THEN** the items are `2026.08 旅行/海邊.jpg` and `封面.jpg`, both with their first record, and in the three packages no photo was read and there is no new file

#### Scenario: each of the endings

- **WHEN** a library holds `a.png` and, for each of the ten endings, a photo in `一<ending>`, one in `旅行/二<ending>` with the ending in capital letters, and one in a folder whose name is the ending without its `.`, and is refreshed
- **THEN** the items are `a.png` and the photo in the folder without the `.`, and no other

#### Scenario: a record inside a package

- **WHEN** `相片圖庫.photoslibrary/originals` holds `1.jpg` and a tag file with its record, the record of that photo, or the records of that folder, are read, and the photo is given a rating
- **THEN** there is no record, and the core refuses the rating and names the path, and writes nothing

#### Scenario: a log that names a photo inside a package

- **WHEN** one change in the `iPhone`'s log gave `a.png` and `相片圖庫.photoslibrary/originals/1.png` the rating 5, and the library is brought up to date
- **THEN** the record of `a.png` has the rating 5, there is no new file in the package, and nothing is reported as unreadable
- **AND** once the other photo is moved out of the package to `旅行`, and the library is brought up to date, its record there has the rating 5

### Requirement: RECORDS-13.1 Two versions of a tag file are merged photo by photo

WHEN a library is brought up to date and the cloud drive keeps other versions of a tag file, the core SHALL take those versions in the order the drive lists them and, for each photo, SHALL put a version's record in the place of the tag file's only where it changed later, SHALL add the records of the photos the tag file has no record for, SHALL add each field at the top of a version that the core does not recognize and the tag file, with what earlier versions added, does not have, SHALL replace the tag file only where that changed a record or added a field, and SHALL then remove the other versions.

#### Scenario: each device changed another photo

- **WHEN** `旅行/_photocase.json` holds a record for `IMG_0001.jpg` with the tag `地點|京都`, changed at 09:00, the cloud drive keeps another version that holds a record for `IMG_0002.jpg` with the rating 5, changed at 08:00, and the library is brought up to date
- **THEN** the tag file holds both records, each with its values and its time
- **AND** the cloud drive keeps no other version of the tag file

#### Scenario: both devices changed the same photo

- **WHEN** the tag file's record for `IMG_0001.jpg` has the tag `地點|京都` and the title `清水寺`, changed at 09:00, and the other version's record for it has the tag `地點|奈良` and no title, changed at 10:00
- **THEN** the record has the tag `地點|奈良`, no title, and the time 10:00

#### Scenario: the tag file's record changed later

- **WHEN** the tag file's record for `IMG_0001.jpg` has the rating 5, changed at 10:00, and the other version's has the rating 3, changed at 09:00
- **THEN** the record has the rating 5 and the time 10:00, the tag file is unchanged, and the other version is removed

#### Scenario: a record that was cleared later

- **WHEN** the tag file's record for `IMG_0001.jpg` is empty, changed at 10:00, and the other version's has the tag `地點|京都`, changed at 09:00
- **THEN** the record is empty, with the time 10:00

#### Scenario: the same time

- **WHEN** both records for `IMG_0001.jpg` changed at 09:00:00.000, the tag file's with the rating 5 and the other version's with the rating 3
- **THEN** the record has the rating 5

#### Scenario: a record without a time

- **WHEN** the tag file's record for `IMG_0001.jpg` states no time and has the rating 5, its record for `IMG_0002.jpg` states no time and has the rating 4, and the other version's records have the rating 3 with the time 09:00 for `IMG_0001.jpg` and the rating 2 with no time for `IMG_0002.jpg`
- **THEN** the record of `IMG_0001.jpg` has the rating 3 and the time 09:00, and that of `IMG_0002.jpg` has the rating 4 and no time

#### Scenario: two other versions

- **WHEN** the tag file's record for `IMG_0001.jpg` has the rating 1, changed at 08:00, the first other version's has the rating 2, changed at 10:00, and adds a record for `IMG_0002.jpg` with the rating 4, changed at 09:00, and the second other version's has the rating 3 for `IMG_0001.jpg`, changed at 10:00, and the rating 5 for `IMG_0002.jpg`, changed at 09:30
- **THEN** the record of `IMG_0001.jpg` has the rating 2, and that of `IMG_0002.jpg` has the rating 5
- **AND** the cloud drive keeps neither version

#### Scenario: a field at the top that only an other version has

- **WHEN** the tag file holds `"x-folder": "mine"` and a record for `IMG_0001.jpg` with the rating 5, changed at 10:00, the first other version holds `"x-folder": "theirs"`, `"x-cover": "IMG_0001.jpg"`, and a record for that photo with the rating 3, changed at 09:00, and the second holds `"x-cover": "IMG_0002.jpg"` and `"x-note": {"n": 2}`
- **THEN** the tag file has `x-folder` with the value `mine`, `x-cover` with `IMG_0001.jpg`, and `x-note` with `{"n": 2}`, and the record still has the rating 5

#### Scenario: the other version is removed after the tag file is replaced

- **WHEN** a merge changes a tag file
- **THEN** at the moment the other version is removed, the tag file already holds the merged records

#### Scenario: a folder without other versions

- **WHEN** the cloud drive keeps no other version of `旅行/_photocase.json` and the library is brought up to date
- **THEN** the tag file is unchanged

### Requirement: RECORDS-14.1 (manual) iCloud Drive's conflict versions are a file's other versions

WHERE a library is in iCloud Drive, the core SHALL take the unresolved conflict versions that iCloud Drive keeps of a file as that file's other versions, and SHALL mark them resolved and remove them once it has merged them.

#### Scenario: two devices, one offline

- **WHEN** an iPhone that is offline puts a tag on `旅行/IMG_0001.jpg`, a Mac puts a tag on `旅行/IMG_0002.jpg` a few seconds later, the iPhone goes online, both have synced, and the library is brought up to date on either device
- **THEN** `旅行/_photocase.json` holds both records on both devices
- **AND** the system lists no unresolved conflict version of that file

### Requirement: RECORDS-15.3 A device's changes go to its own log first

WHEN a device changes records, the core SHALL append one line to the file `_photocase/logs/<the device's identifier>/<the day of the change in UTC, as yyyy-mm-dd>.jsonl`, a JSON object with an `id` that no other change of any device has, the device's name as `device`, the `time` of the change, and in `records`, for each record that changed, its `folder`, `filename`, `size`, new time as `changed`, the time its photo's file was last modified, cut to whole seconds, as `modified`, and the photo's identifier as `photo`, with `copies` (Purpose), but no `modified`, and only the `photo` that the record states, where that file is missing, and its values from `before` and `after` the change, each an object that states the `tags`, `title`, `description`, `rating`, and `source` as a record writes them (RECORDS-2.2), the empty ones too, and `before` also, as `changed`, the time that the record had until then, where it had one, SHALL do so before it replaces a tag file, and SHALL read a value that a line does not state, or a `before` or `after` that it does not state, as empty.

#### Scenario: one change to two photos

- **WHEN** the device with the identifier `22222222-2222-4222-8222-222222222222` and the name `MacBook` gives `旅行/京都/IMG_0001.jpg`, a file of 1,200 bytes last modified at 2026-08-14 15:30:05.750 UTC whose record has the tag `地點|京都` and the time 08:00, the rating 4, and `IMG_0002.jpg` in the library's folder, a file of 800 bytes without a record, the title `封面`, in one change at 2026-12-20 09:00:00.000 UTC
- **THEN** `_photocase/logs/22222222-2222-4222-8222-222222222222/2026-12-20.jsonl` holds one line, a JSON object with the `device` `MacBook`, the `time` `2026-12-20T09:00:00.000Z`, and an `id` that is not empty
- **AND** its `records` has one entry with the `folder` `旅行/京都`, the `filename` `IMG_0001.jpg`, the `size` 1200, the `modified` `2026-08-14T15:30:05.000Z`, the `photo` `旅行/京都/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z`, the `changed` `2026-12-20T09:00:00.000Z`, a `before` with the tag `地點|京都` and no rating, and an `after` with the tag `地點|京都` and the rating 4
- **AND** it has one entry with an empty `folder`, the `filename` `IMG_0002.jpg`, the `size` 800, a `before` without values, and an `after` with the title `封面`
- **AND** every `before` and `after` states `tags`, `title`, `description`, `rating`, and `source`, and only the first `before` states a `changed`, `2026-12-20T08:00:00.000Z`
- **AND** the core lists that change, with that device, among the changes the logs hold

#### Scenario: a second change on the same day

- **WHEN** the device makes a change at 2026-12-20 00:30:00.000 UTC and a second at 23:59:59.999 UTC
- **THEN** the same file holds two lines, the first as it was, and the two `id`s differ

#### Scenario: the changes of two devices

- **WHEN** two devices each make their first change in a library
- **THEN** the two `id`s differ

#### Scenario: a change on the next day

- **WHEN** the device makes a change at 2026-12-21 00:00:00.000 UTC
- **THEN** the device's `2026-12-21.jsonl` holds that change, and its `2026-12-20.jsonl` is unchanged

#### Scenario: the time a record gets

- **WHEN** the record of `旅行/IMG_0001.jpg` was changed at 09:05:00.000 and the device gives the photo the rating 5 at 09:00:00.000
- **THEN** the log line's `time` is `2026-12-20T09:00:00.000Z`, its entry's `changed` is `2026-12-20T09:05:00.001Z`, and the `changed` of its `before` is `2026-12-20T09:05:00.000Z`

#### Scenario: a photo whose file is missing

- **WHEN** `旅行/_photocase.json` holds a record written by hand, which states no `photo`, for `IMG_0009.jpg`, a file that is missing, and one that the core wrote for `IMG_0001.jpg`, which is missing too, both with the tag `地點|京都`, and the tag is renamed to `Kyoto` and the tag list saved
- **THEN** the entry of the first states neither `modified` nor `photo`, and that of the second only the `photo` that the record states

#### Scenario: the tag file cannot be replaced

- **WHEN** nothing can be written in the folder `旅行`, and the device puts the tag `地點|京都` on `旅行/IMG_0001.jpg`
- **THEN** the core reports that the change failed, and the device's log holds the change
- **AND** once `旅行` can be written again and the library is brought up to date, the record of `旅行/IMG_0001.jpg` has that tag

### Requirement: RECORDS-16.1 The core writes only the device's own log

The core SHALL NOT write to, rename, or remove a log of another device.

#### Scenario: a second device works in the library

- **WHEN** the device `MacBook` has logged two changes, and the device `iPhone` then changes a record, undoes one of `MacBook`'s changes, renames a tag that records carry, and brings the library up to date after the tag file lost a change that `MacBook` logged
- **THEN** the folder of the `MacBook`'s log holds the same files with the same bytes as before
- **AND** each of the `iPhone`'s changes, and its undo, is in the folder of the `iPhone`'s log

### Requirement: RECORDS-17.1 A device has an identifier of its install and a name

The core SHALL name a device by an identifier, a random UUID written in lowercase that the core makes once for an install and keeps in the file `device-id`, which it marks as excluded from backups, in the folder that the app or the tool gives it for its own data on that device, outside every library and every cloud drive, making that folder and a new identifier where the file is missing or holds anything else, and by the name that the app or the tool gives it, and SHALL refuse a name that is empty or only white space.

#### Scenario: an install's first device

- **WHEN** the core is asked for the device of an install whose folder is not there yet, with the name `Tom 的 MacBook Air`, then again with the name `書房的 Mac`, and then for the device of another install with the name `Tom 的 MacBook Air`
- **THEN** the first device's identifier is a UUID in lowercase, and the install's `device-id` holds it and is marked as excluded from backups
- **AND** the second device has the same identifier and the name `書房的 Mac`
- **AND** the other install's device has another identifier

#### Scenario: an install that keeps an identifier

- **WHEN** an install's `device-id` holds `0f8fad5b-d9cb-469f-a165-70867728950e` and a line break
- **THEN** the device's identifier is `0f8fad5b-d9cb-469f-a165-70867728950e`, and the file holds what it held and is marked as excluded from backups

#### Scenario: a file that holds anything else

- **WHEN** an install's `device-id` is empty, or holds `MacBook`, `../../外面`, or `0F8FAD5B-D9CB-469F-A165-70867728950E`
- **THEN** the device's identifier is a new UUID in lowercase, and the file holds it and is marked as excluded from backups

#### Scenario: a device without a name

- **WHEN** a device is given an empty name, or the name `   ` (three spaces)
- **THEN** the core refuses, and writes no `device-id`

#### Scenario: two installs with the same name

- **WHEN** two installs are both given the name `家裡/MacBook Air`, and each changes a record
- **THEN** each change is in `_photocase/logs/<that install's identifier>`, in a line with the `device` `家裡/MacBook Air`
- **AND** the core lists the two changes with two devices that have the same name and different identifiers

### Requirement: RECORDS-18.3 A photo's record is the newest that the library holds for it

WHEN a library is brought up to date, the core SHALL take as the record of each photo the newest, by its time, of all that the library holds for this photo (Purpose), which is the record of it at its own place, those at other places in the order of their paths, the record that the last move about it states, and what each logged change about it gave, with the values from after the change, the size, and the time `changed`, SHALL take of those with the same time or without one the first in this order, and of two such changes that of the device whose identifier comes first in the order of its code points and then that of the earlier line, SHALL keep every field that the core does not recognize of the newest of these records, and SHALL log nothing.

#### Scenario: a device's upload replaced the tag file

- **WHEN** the device `MacBook` gave `旅行/IMG_0001.jpg` the tag `地點|京都` at 09:00, which its log holds, the cloud drive then replaced `旅行/_photocase.json` with the `iPhone`'s version, which holds only a record for `IMG_0002.jpg` with the rating 5, changed at 09:01, and the library is brought up to date
- **THEN** the record of `IMG_0001.jpg` has the tag `地點|京都` and the time 09:00
- **AND** the record of `IMG_0002.jpg` still has the rating 5 and the time 09:01
- **AND** no log has a new line

#### Scenario: the tag file's record is newer

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:00, and the photo's record in the tag file has the rating 5, changed at 10:00
- **THEN** the record has the rating 5 and the time 10:00, and the tag file is unchanged

#### Scenario: the same time

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:00:00.000, and the photo's record in the tag file has the rating 5, changed at 09:00:00.000
- **THEN** the record has the rating 5

#### Scenario: two records of one time

- **WHEN** a run moved `匯入/IMG_0001.jpg`, whose record has the title `清水寺` and the time 08:00, to `旅行` without a value, somebody corrects the title in `旅行/_photocase.json` to `音羽山清水寺` and leaves the time, the cloud drive brings back the old tag file of `匯入`, and the library is brought up to date
- **THEN** the photo's record still has the corrected title, and the tag file of `匯入` holds none

#### Scenario: two records of one time at other places

- **WHEN** a photo is in `旅行` without a record, the tag files of `京都` and `匯入` each hold one that states this photo and the time 08:00, with the titles `音羽山清水寺` and `清水寺`, and the library is brought up to date
- **THEN** the photo's record has the title `音羽山清水寺`, since `京都` comes before `匯入`, and neither of these two holds one

#### Scenario: several changes to one photo

- **WHEN** the `MacBook`'s log holds changes that gave `旅行/IMG_0001.jpg` the rating 1 at 09:00 and the rating 2 at 11:00, the `iPhone`'s log holds one that gave it the rating 3 at 10:00, and the photo has no record
- **THEN** the record has the rating 2 and the time 11:00

#### Scenario: two devices at the same time

- **WHEN** the log of the `iPhone`, whose identifier is `11111111-1111-4111-8111-111111111111`, holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:00:00.000, the log of the `MacBook`, whose identifier is `22222222-2222-4222-8222-222222222222`, holds one that gave it the rating 4 at 09:00:00.000, and the photo has no record
- **THEN** the record has the rating 3, because the `iPhone`'s identifier comes first

#### Scenario: two clocks that are behind

- **WHEN** the `MacBook`'s log holds a change of 09:00 that gave `旅行/IMG_0001.jpg` the rating 4 and the time 09:05:00.001, the `iPhone`'s log holds a change of 09:02 that gave it the rating 3 and the time 09:05:00.001, and the photo has no record
- **THEN** the record has the rating 3 and the time 09:05:00.001: the order is that of the times the records got, not of the times of the changes

#### Scenario: a record that was cleared

- **WHEN** a log holds a change that cleared the record of `旅行/IMG_0001.jpg` at 10:00, and the tag file's record for it has the tag `地點|京都`, changed at 09:00
- **THEN** the record is empty, with the time 10:00

#### Scenario: the photo is not there

- **WHEN** a log holds a change to `旅行/IMG_0001.jpg`, a file of 1,200 bytes, `旅行` holds no file and no record of that name, or holds a file of that name of 1,500 bytes, and `備份/IMG_0001.jpg` is a file of 1,200 bytes
- **THEN** no record is written for that name, and `備份/IMG_0001.jpg` has no record

#### Scenario: the photo was renamed before the library was brought up to date

- **WHEN** the tag file's record for `IMG_0001.jpg` states the `size` 1200 and has the rating 2, changed at 08:00, a log holds a change that gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes, the rating 5 and the tag `地點|京都` at 09:00, the file was then renamed to `清水寺.jpg`, and the library is brought up to date
- **THEN** the record of `旅行/清水寺.jpg` has the rating 5, the tag `地點|京都`, and the time 09:00

#### Scenario: a photo that was renamed and renamed back

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:00, the tag file holds only the record that the same photo had as `清水寺.jpg`, with the rating 5, changed at 10:00, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 5 and the time 10:00, and the tag file holds no other record
- **AND** it is the same where `旅行` also holds `b.jpg`, a file with the same size and modification time and without a record, which still has none

#### Scenario: a photo that was renamed and renamed back without a change

- **WHEN** a photo `旅行/IMG_0001.jpg` gets the rating 3 at 09:00, the file is renamed to `清水寺.jpg`, the library is brought up to date, the file gets its old name back, and the library is brought up to date again
- **THEN** the tag file holds one record, that of `IMG_0001.jpg`, with the rating 3 and the time 09:00

#### Scenario: a photo that was moved to another folder and back

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:00, `旅行` has no tag file, that of `京都` holds the record that the same photo had there as `IMG_0001.jpg`, with the rating 5, changed at 10:00, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 5 and the time 10:00, and `京都/_photocase.json` holds no record

#### Scenario: a record under another name that a log makes newer

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:45, and one that changed the rating of the same photo, then `旅行/清水寺.jpg`, from 4 to 5 at 10:00, the tag file holds only the record that it had as `清水寺.jpg`, with the rating 4, changed at 09:30, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 5 and the time 10:00

#### Scenario: the change under the photo's present name is the newer one

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 11:00, the tag file holds only the record that the same photo had as `清水寺.jpg`, with the rating 5, changed at 10:00, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 3 and the time 11:00, and the tag file holds no other record

#### Scenario: a newer record of another photo

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes and without a record, the rating 3 at 09:00, and a tag file holds a record of a file that is missing, with the rating 5, changed at 10:00: that of `旅行/清水寺.jpg`, which states the `size` 1500, or that of `京都/清水寺.jpg`, which states the `size` 1200
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 3 and the time 09:00

#### Scenario: a file that has a record of its own beside a newer one

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes, the rating 3 at 09:00, and the tag file holds its record, with the rating 1, changed at 08:00, and that of `清水寺.jpg`, a file that is missing, which states the `size` 1200 and has the rating 5, changed at 10:00
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 3 and the time 09:00

#### Scenario: a photo that was renamed twice and got its first name back

- **WHEN** a log holds changes that gave a photo the rating 3 as `旅行/IMG_0001.jpg` at 09:00, the rating 4 as `旅行/a.jpg` at 09:30, and the rating 5 as `旅行/清水寺.jpg` at 10:00, it has its first name again, and the tag file holds only its record as `清水寺.jpg`, with the rating 5, changed at 10:00
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 5 and the time 10:00

#### Scenario: the record of a copy that was deleted

- **WHEN** the `MacBook`'s log holds changes that gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes, the tag `分級|限制級` at 08:50 and the rating 5 at 09:00, the `iPhone`'s log holds one that gave `旅行/IMG_0001 2.jpg`, or `備份/IMG_0001.jpg`, then a copy of it, the rating 1 at 10:00, and only that copy's record is in a tag file, which states the `size` 1200, and its file is missing
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag `分級|限制級`, the rating 5, and the time 09:00, and the copy's record stays as it is
- **AND** this also holds where the first change to each of them started from the tag `地點|京都`, which the photo and its copy had as their first records, and where the copy was renamed to `清水寺.jpg`, and its record followed it, before it was deleted

#### Scenario: a copy that was tagged together with the photo

- **WHEN** one change gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes, and its copy `備份/IMG_0001.jpg` the tag `地點|京都` at 09:00, the photo then got the tag `分級|限制級` at 09:30 and the copy the rating 1 at 10:00, only the copy's record is in a tag file, and its file is missing
- **THEN** the record of `旅行/IMG_0001.jpg` has the tags `地點|京都` and `分級|限制級` and the time 09:30

#### Scenario: a photo or its copy that was renamed

- **WHEN** a log holds changes that gave the tag `地點|京都` to `旅行/IMG_0001.jpg`, a file of 1,200 bytes, at 09:00 and to its copy `備份/IMG_0001.jpg` at 09:10, and one that gave one of the two, then `旅行/清水寺.jpg`, also the tag `分級|限制級` at 10:00, only the record of `清水寺.jpg` is in a tag file, and only `旅行/IMG_0001.jpg` is still there
- **THEN** where the change of 10:00 was to the photo, the record of `旅行/IMG_0001.jpg` has the tags `地點|京都` and `分級|限制級` and the time 10:00
- **AND** where it was to the copy, that record has the tag `地點|京都` and the time 09:00, and that of `清水寺.jpg` stays as it is

#### Scenario: a photo that was cleared, renamed, tagged, and renamed back

- **WHEN** `旅行/IMG_0001.jpg` gets the tag `地點|京都` at 09:00 and has it cleared at 09:30, is renamed to `清水寺.jpg` outside the app, gets the tag `分級|限制級` at 10:00, is renamed back to `IMG_0001.jpg`, and the library is brought up to date after each rename
- **THEN** its record has the tag `分級|限制級` and the time 10:00

#### Scenario: an undo and a rename beside the record of a deleted copy

- **WHEN** a log holds changes that gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes, the tag `分級|限制級` at 08:00 and the rating 5 at 09:00, and one that gave its copy `備份/IMG_0001.jpg` the rating 1 at 10:00, only the copy's record is in a tag file, its file is missing, and before the library is brought up to date the change of 09:00 is undone, or `分級|限制級` is renamed to `R18` and the tag list saved
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag `分級|限制級` and no rating, or the tag `分級|R18` and the rating 5

#### Scenario: one change gave a photo and its copy their values

- **WHEN** a change of 09:00 gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes with the tag `分級|限制級`, and its copy `備份/IMG_0001.jpg`, which had no tag, the tag `地點|京都`, only the copy's record is in a tag file, and its file is missing
- **THEN** the record of `旅行/IMG_0001.jpg` has the tags `分級|限制級` and `地點|京都` and the time 09:00

#### Scenario: a record of that name that states another size

- **WHEN** the tag file's record for `IMG_0009.jpg` states the `size` 700, its file is missing, and a log holds a later change to `旅行/IMG_0009.jpg`, a file of 900 bytes
- **THEN** the record stays as it is

#### Scenario: the device's own log

- **WHEN** the tag file lost a change that the device's own log holds, and that device brings the library up to date
- **THEN** the record has the values from after that change

#### Scenario: brought up to date twice

- **WHEN** a library whose logs held a newer change is brought up to date a second time
- **THEN** the second time changes no file

### Requirement: RECORDS-19.1 A line of a log that cannot be read is left out and reported

IF a line of a log is not a JSON object that the core can read as a change, THEN the core SHALL leave that line out wherever it reads the logs, SHALL use the other lines of the log, SHALL report the log when the library is brought up to date, and SHALL leave the log unchanged.

#### Scenario: a line cut off in the middle

- **WHEN** the `iPhone`'s log of 2026-12-20 holds one line with a change that gave `旅行/IMG_0001.jpg` the rating 5 and a second line `{"id": "b2", "time": "2026-12-20T10:00`, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 5
- **AND** the core reports that file of the `iPhone`'s log, and the file is unchanged
- **AND** the core lists one change among the changes the logs hold

### Requirement: RECORDS-20.2 Undo puts back what a logged change changed

WHEN asked to undo a change that a log holds, whichever device logged it, the core SHALL first bring the records of that change's photos up to date (RECORDS-18.3), SHALL then, in each record that still has what the change gave it (RECORDS-21.3), put back the values that the change changed as they were before it, take off the tags that it gave, and put back those that it took off, as a change like any other (RECORDS-8.1), and SHALL log this as a change of the device that undoes, with the `id` of the undone change as `undoes`.

#### Scenario: a tag is replaced, and that is undone

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都` and the rating 4, the `MacBook` replaces the tag by `地點|奈良` at 09:00, and undoes that change at 10:00
- **THEN** the record has the tag `地點|京都` and the rating 4, and the time 10:00
- **AND** the `MacBook`'s log holds a second change, with the `time` `2026-12-20T10:00:00.000Z`, the first change's `id` as `undoes`, and one entry with a `before` that has the tag `地點|奈良` and an `after` that has the tag `地點|京都`

#### Scenario: a first change to a photo is undone

- **WHEN** `旅行/IMG_0001.jpg` has no record, gets the tag `地點|京都` at 09:00, and that change is undone at 10:00
- **THEN** the photo has an empty record with the time 10:00

#### Scenario: a change to several photos

- **WHEN** one change gave `旅行/IMG_0001.jpg` and `京都/IMG_0002.jpg` the rating 5, and it is undone
- **THEN** each record has the rating it had before, and the undo is one change in the log, with two entries

#### Scenario: another device's change

- **WHEN** the `iPhone` gave `旅行/IMG_0001.jpg` the rating 5, and the `MacBook` undoes that change
- **THEN** the record has the rating it had before
- **AND** the undo is in the `MacBook`'s log, and the `iPhone`'s log is unchanged

#### Scenario: a tag and a title that another device gave the photo meanwhile

- **WHEN** the `iPhone` gave `旅行/IMG_0001.jpg` the tag `分級|限制級` and the title `清水寺` at 09:55, the `MacBook`, which had not heard of this, gave it the tag `地點|京都` and the rating 5 at 10:00, both devices have synced since, and the change of 10:00 is undone at 11:00
- **THEN** the record has the tag `分級|限制級` alone, the title, no rating, and the time 11:00, and the core reports nothing

#### Scenario: an undo is undone

- **WHEN** a change replaced the tag `地點|京都` by `地點|奈良`, it is undone, and the undo is then undone
- **THEN** the record has the tag `地點|奈良`

#### Scenario: the tag file lost the change

- **WHEN** the `MacBook` gave `旅行/IMG_0001.jpg`, whose record had the rating 2, the rating 5 at 09:00, the cloud drive then put the tag file back as it was before that change, and the `MacBook` undoes the change at 10:00
- **THEN** the record has the rating 2 and the time 10:00
- **AND** bringing the library up to date afterwards leaves it so

#### Scenario: a clock that is behind

- **WHEN** the record of `旅行/IMG_0001.jpg` has the rating 2, changed at 09:05:00.000 by a device whose clock is ahead, the `MacBook` gives the photo the rating 5 at 09:00:00.000 by its own clock, which gives the record the time 09:05:00.001, and undoes that change at 09:01:00.000
- **THEN** the record has the rating 2, and its `changed` is `2026-12-20T09:05:00.002Z`
- **AND** the undo in the log has the `time` `2026-12-20T09:01:00.000Z`
- **AND** bringing the library up to date afterwards leaves the record so

### Requirement: RECORDS-21.3 What was changed again is left and reported

IF one of these holds for a photo of the change that is to be undone, THEN the core SHALL leave its record as it is, SHALL report it, and SHALL undo the rest of the change:

- The photo is no longer in that folder under that name and with that size.
- A value that the change changed is no longer as the change left it, or the record lacks a tag that the change gave it, or has one that the change took off.
- A later change that counts (Purpose), in the order of RECORDS-39.2, has changed one of these values too, or given the photo one of these tags or taken it off.
- For this photo, the change is undone already, or it is an undo itself, and what it made of the change to which it goes back, undone or counting again (Purpose), no longer holds, or another undo of the same change, which is not undone itself, gave the photo one of its tags too. An undo that left the photo has undone nothing for it.
- No logged change gave the record the time that it has, for example because another program has written it meanwhile, or because a log has not come yet. Or in such a record, or in one without a time, a later line has found a tag that the change gave: the photo has the tag from there too.

#### Scenario: a photo that got something else since

- **WHEN** one change takes the tag `分級|限制級`, which is restricted, off `旅行/IMG_0001.jpg` and `旅行/IMG_0002.jpg` at 09:00, `IMG_0002.jpg` gets the rating 5 at 09:30, and the change is undone at 10:00
- **THEN** both records have the tag again and the time 10:00, that of `IMG_0002.jpg` still has the rating 5, and the core reports nothing
- **AND** when the undo is undone at 11:00, neither has the tag, and that of `IMG_0002.jpg` still has the rating
- **AND** it is the same where the `iPhone` gave the rating, which had not heard of the change, both devices have synced since, and either of them undoes the change

#### Scenario: one of two records changed again

- **WHEN** one change gave `旅行/IMG_0001.jpg` and `旅行/IMG_0002.jpg` the tag `地點|京都` and the rating 5 at 09:00, `IMG_0002.jpg` got the rating 3 at 09:30, and the change is undone at 10:00
- **THEN** the record of `IMG_0001.jpg` has the rating it had before, and not the tag
- **AND** the record of `IMG_0002.jpg` still has the tag, the rating 3, and the time 09:30
- **AND** the core reports `旅行/IMG_0002.jpg`, and the undo in the log has one entry, for `IMG_0001.jpg`
- **AND** when the change of 09:30 is then undone too, and that of 09:00 once more, the record of `IMG_0002.jpg` has the rating it had before, too, and not the tag, and the core reports `旅行/IMG_0001.jpg`

#### Scenario: every record changed again

- **WHEN** a change gave `旅行/IMG_0001.jpg` the rating 5, the photo then got the rating 3, and the change is undone
- **THEN** the record still has the rating 3, the core reports `旅行/IMG_0001.jpg`, and the log holds no undo

#### Scenario: a record that changed again and holds the same values

- **WHEN** a change gave `旅行/IMG_0001.jpg` the rating 5 at 09:00, the photo then got the rating 3 at 09:10 and the rating 5 at 09:20, and the first change is undone
- **THEN** the record still has the rating 5 and the time 09:20, and the core reports `旅行/IMG_0001.jpg`
- **AND** it is the same with a title, a description, or a source, and with a tag that the change gave the photo, and that was then taken off and given again
- **AND** where the rating is 5 again at 09:20 because the change of 09:10 was undone, the record has the rating from before the first change

#### Scenario: a change is undone twice

- **WHEN** a change is undone, and then undone a second time
- **THEN** the second time changes no record, reports each photo of the change, and logs nothing
- **AND** it is the same where another program has put back in between what the change had given, and has left the time
- **AND** where the undo was undone in between, the second time undoes the change again, and the core still leaves the photo when the first undo is undone once more
- **AND** where a change took the tag `分級|限制級` off, the `MacBook` and the `iPhone` have both undone it without having heard of each other, both have synced since, and one of the two undos is undone, the photo keeps the tag, and the core reports it

#### Scenario: another device changed the record again, and only its log shows it

- **WHEN** the `MacBook` gave `旅行/IMG_0001.jpg` the rating 5 at 09:00, the `iPhone`'s log holds a change that gave it the rating 3 at 09:30, the tag file still holds the `MacBook`'s record, and the `MacBook` undoes its change at 10:00
- **THEN** the record has the rating 3 and the time 09:30, and the core reports `旅行/IMG_0001.jpg`

#### Scenario: the photo was renamed

- **WHEN** a change gave `旅行/IMG_0001.jpg` the rating 5, the file was then renamed to `清水寺.jpg` outside the app, the library was brought up to date, and the change is undone
- **THEN** the record of `旅行/清水寺.jpg` still has the rating 5, and the core reports `旅行/IMG_0001.jpg`

#### Scenario: the photo is no longer there, and the library was not brought up to date

- **WHEN** one change gave `旅行/IMG_0001.jpg`, a file of 1,200 bytes, and `旅行/IMG_0002.jpg` the rating 5 at 09:00, `IMG_0001.jpg` was then renamed to `清水寺.jpg`, or replaced by a file of 1,500 bytes under the same name, and the change is undone before the library is brought up to date
- **THEN** the record under `IMG_0001.jpg` still has the rating 5 and the time 09:00, and the core reports `旅行/IMG_0001.jpg`
- **AND** the record of `IMG_0002.jpg` is empty, and the undo in the log has one entry, for `IMG_0002.jpg`

#### Scenario: another photo that has the name now

- **WHEN** one change gave `旅行/IMG_0001.jpg`, which had no rating, and `旅行/IMG_0002.jpg`, a photo of the same size that had the rating 3, the rating 5, the first is then moved to `京都` in Finder and the second renamed to `IMG_0001.jpg`, the library is brought up to date, and the change is undone
- **THEN** both still have the rating 5, the core reports both, and the log holds no undo

#### Scenario: a title that somebody corrects in the tag file

- **WHEN** one change gave `旅行/IMG_0001.jpg` the title `清水寺` and the rating 5 at 09:00, another program makes `音羽山清水寺` of the title in the tag file and leaves the time, and the change is undone
- **THEN** the record still has that title, the rating 5, and the time 09:00, the core reports `旅行/IMG_0001.jpg`, and the log holds no undo
- **AND** where the other program only adds the description `夜景`, the record has this description alone, and the core reports nothing, but where it also gives the record the time 09:30, the record stays as it is, and the core reports it
- **AND** where the change put the tag `地點|奈良` in the place of `地點|京都`, and the other program takes the new one out or puts the old one back, the core leaves the record as it is and reports it

#### Scenario: a tag that the photo also has from elsewhere

- **WHEN** the `iPhone` has read the tag `分級|限制級` in `旅行/IMG_0001.jpg` itself, or has it in the record from another program, with the time 08:30, the `MacBook`, which has not heard of this, gives the photo the same tag at 09:00, the `iPhone` gives it the rating 5 at 09:30, both devices have synced since, and the change of 09:00 is undone at 10:00
- **THEN** the record still has the tag, the rating 5, and the time 09:30, the core reports `旅行/IMG_0001.jpg`, and the log holds no undo
- **AND** it is the same where another program has written the record with the tag at 09:10, before somebody gave the photo the rating

#### Scenario: a photo whose new tag file came first

- **WHEN** a run of the `iPhone` moved `匯入/IMG_0001.jpg`, which has the tag `限制級`, to `旅行` at 09:00, the `MacBook` has got the tag file from there, but neither the photo nor the log, deletes the tag from the tag list at 10:00, and undoes that at 11:00
- **THEN** the photo has the tag again, also once it and the log have come, and the library is brought up to date

#### Scenario: a newer record waits under another name

- **WHEN** the `MacBook`'s log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:00, the library holds one record, that which the same photo had as `旅行/清水寺.jpg`, or as `京都/IMG_0001.jpg`, with the rating 5, changed at 10:00, and the change of 09:00 is undone at 11:00 before the library is brought up to date
- **THEN** the core reports `旅行/IMG_0001.jpg`, the log holds no undo, and the record of `旅行/IMG_0001.jpg` has the rating 5 and the time 10:00
- **AND** once the library is brought up to date, it is the only one

#### Scenario: another device changed the record at the same time

- **WHEN** the `MacBook` gave `旅行/IMG_0001.jpg` the rating 5 at 09:00:00.000, the tag file then holds another device's record for the photo, with the rating 3 and the same time, and the `MacBook` undoes its change
- **THEN** the record still has the rating 3 and the time 09:00:00.000, the core reports `旅行/IMG_0001.jpg`, and the log holds no undo

### Requirement: RECORDS-22.1 A change that no log holds cannot be undone

IF asked to undo a change that no log holds, THEN the core SHALL report that and SHALL change nothing.

#### Scenario: an `id` no log has

- **WHEN** the logs hold one change, and the core is asked to undo a change with another `id`
- **THEN** the core reports that no log holds that change, no record changes, and no log has a new line

### Requirement: RECORDS-23.5 A record is where its photo is

WHEN a library is brought up to date, the core SHALL write the record of each photo (RECORDS-18.3) under the photo's filename to the tag file of the folder where the photo is (Purpose), with the size and the modification time that its file has now where the record states no time for it or another program has changed the file since, which shows in a later time, or in another size at a time that is not earlier, and with the `copies` that the photo has now (Purpose), SHALL then take every other record of this photo out of the tag files, but, where the photo had a record at its own place already, SHALL leave one whose place has no file, if it states a later time for the photo's file than that has now, or if it is not older than the newest and no log states its place for the photo with the size and the time that it states, since the file can have yet to come from another device, SHALL leave each record of a photo that is missing at its place, unless the file of another photo is there (RECORDS-48.1), as the newest that the library holds for this photo, SHALL give no file the record of another photo, and SHALL log nothing.

#### Scenario: a photo renamed outside the app

- **WHEN** the record of `旅行/IMG_0001.jpg` states the `size` 1200 and has the tag `地點|京都`, changed at 09:00, the file is renamed to `清水寺.jpg` in Finder, `旅行` also holds `IMG_0002.jpg`, of 1,500 bytes and without a record, and the library is brought up to date
- **THEN** the record of `旅行/清水寺.jpg` has the tag `地點|京都`, the `size` 1200, and the time 09:00
- **AND** `旅行/_photocase.json` holds one record, and none with the `filename` `IMG_0001.jpg`
- **AND** the record states the modification time of the file, and a `photo` that begins with `旅行/清水寺.jpg`, where it had stated neither
- **AND** the library has no log

#### Scenario: the only file of that size already has a record with a time

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and its only file of 1,200 bytes, `清水寺.jpg`, has a record of its own, changed at 09:00
- **THEN** both records stay as they are, and the core reports nothing

#### Scenario: another file of that size already has a record with a time

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, changed at 09:00, the folder holds no `IMG_0001.jpg`, and holds two files of 1,200 bytes, `清水寺.jpg` without a record and `金閣寺.jpg` with a record of its own, changed at 08:00
- **THEN** the record of `清水寺.jpg` is that record, the record of `金閣寺.jpg` stays as it is, and the core reports nothing

#### Scenario: a record without a size

- **WHEN** the record of `IMG_0001.jpg` states no size, the folder holds no `IMG_0001.jpg` and one file without a record, `清水寺.jpg`
- **THEN** the record stays under `IMG_0001.jpg`, and `清水寺.jpg` has no record

#### Scenario: a file that is not downloaded

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and its only file of 1,200 bytes, `清水寺.jpg`, is in a cloud drive and not downloaded
- **THEN** the record of `清水寺.jpg` is that record

#### Scenario: a file whose name starts with a dot

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and holds two files of 1,200 bytes, `清水寺.jpg` and `.暫存.jpg`
- **THEN** the record of `清水寺.jpg` is that record, and the core reports nothing

#### Scenario: an `.xmp` file

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and holds three files of 1,200 bytes, `清水寺.jpg`, `清水寺.xmp`, and `舊檔.XMP`
- **THEN** the record of `清水寺.jpg` is that record, and the core reports nothing

#### Scenario: a file that is no photo by its name

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and holds two files of 1,200 bytes, `清水寺.jpg` and `IMG_0001.jpg.bak`
- **THEN** the record of `清水寺.jpg` is that record, and the core reports nothing
- **AND** where the folder holds only `IMG_0001.jpg.bak`, the record stays where it is, and the core reports nothing
- **AND** the record of `底片.pef`, whose name is not that of a photo either, goes along when this file is renamed to `海邊.pef`

#### Scenario: a name that changed only in case

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200 and has the rating 4, changed at 09:00, the folder lists that file, of 1,200 bytes, as `img_0001.jpg`, and the library is brought up to date
- **THEN** the tag file holds one record, with the `filename` `img_0001.jpg`, the rating 4, and the time 09:00

#### Scenario: a photo moved to another folder

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200 and has the tag `地點|京都`, changed at 09:00, the file is moved to `旅行/京都/IMG_0001.jpg` in Finder, and the library is brought up to date
- **THEN** the record of `旅行/京都/IMG_0001.jpg` has the tag `地點|京都`, the `size` 1200, and the time 09:00
- **AND** `_photocase.json` in the library's folder is still there and holds no record
- **AND** the library has no log

#### Scenario: another folder and another name

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, and the only file of 1,200 bytes in the library is `旅行/清水寺.jpg`
- **THEN** where the record states the `modified` of that file, it is the record of `旅行/清水寺.jpg`, and the tag file of the library's folder holds none
- **AND** where it states another one or none, it stays where it is, and `旅行/清水寺.jpg` has no record

#### Scenario: the other folder's tag file cannot be written

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200 and has the rating 4, the file is moved to `旅行`, nothing can be written in `旅行`, and the library is brought up to date
- **THEN** the core reports that this failed, and `_photocase.json` in the library's folder still holds the record
- **AND** once `旅行` can be written again and the library is brought up to date, the record of `旅行/IMG_0001.jpg` has the rating 4

#### Scenario: two photos that exchanged their folders, and a tag file that cannot be written

- **WHEN** `京都/IMG_0001.jpg`, of 1,200 bytes and with the rating 4, was moved to `旅行`, and `旅行/IMG_0002.jpg`, of 900 bytes and with the rating 2, to `京都`, nothing can be written in one of the two folders, and the library is brought up to date
- **THEN** the core reports that this failed, and each of the two records is still in its old tag file
- **AND** once that folder can be written again and the library is brought up to date, each photo has its own rating

#### Scenario: a record that another program wrote at the photo's new place

- **WHEN** `匯入/IMG_0001.jpg` is moved to `旅行` in Finder, where another program writes a record for it with the title `清水寺`, the time 09:30, and no `photo`, or one that is no identifier, `旅行/IMG_0001.jpg`, the `iPhone`, which has not heard of this, gives `匯入/IMG_0001.jpg` the tag `分級|限制級` at 10:00, both have synced since, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has that tag, the title, and the time 10:00, and the tag file of `匯入` holds none

#### Scenario: the file elsewhere already has a record with a time

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, and `旅行/IMG_0001.jpg`, of 1,200 bytes, has the record with the rating 5, changed at 08:00
- **THEN** both records stay as they are, and the core reports nothing

#### Scenario: a first record that was read before the photo's own came

- **WHEN** a device has the photo `旅行/清水寺.jpg` and has read its first record, the cloud drive then brings the tag file of `匯入`, in which the photo's record as `IMG_0001.jpg`, with its size and modification time, has the tag `分級|限制級`, and the library is brought up to date
- **THEN** the record of `旅行/清水寺.jpg` has the tag
- **AND** once another photo comes to `匯入` as `IMG_0001.jpg` and the library is brought up to date, that photo has no record

#### Scenario: a photo that is moved, and the next one of its name

- **WHEN** `匯入/IMG_0001.jpg`, a file of 1,200 bytes, gets the rating 4, is moved to `旅行` in Finder, another photo of 1,200 bytes with another modification time comes to `匯入` as `IMG_0001.jpg`, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 4, and `匯入/IMG_0001.jpg` has no record

#### Scenario: photos of one second that are moved together

- **WHEN** `匯入` holds `DSC00001.ARW`, `DSC00002.ARW`, and `DSC00003.ARW`, all of 1,200 bytes and last modified in the same second, with the ratings 1, 2, and 3, all three are moved to `旅行` in Finder, and the library is brought up to date
- **THEN** each has its rating there, and the tag file of `匯入` holds no record

#### Scenario: photos that are a second apart

- **WHEN** three photos of 1,400 bytes in `匯入`, each last modified a second after the one before, have the ratings 1, 2, and 3, all three get other names and are moved to `旅行` in Finder, and the library is brought up to date
- **THEN** each has its own rating there

#### Scenario: photos of one second that a run renamed

- **WHEN** `甲/DSC00001.ARW` and `乙/DSC00001.ARW`, both of 1,400 bytes and last modified in the same second, have the ratings 1 and 2, a run moves both to `旅行`, where the second becomes `DSC00001 (2).ARW`, both are then moved to `京都` in Finder, and the library is brought up to date
- **THEN** `京都/DSC00001.ARW` has the rating 1, and `京都/DSC00001 (2).ARW` the rating 2

#### Scenario: a photo that is moved away, changed, and moved back

- **WHEN** `匯入/IMG_0001.jpg`, which has the rating 4, is moved to `旅行` in Finder, gets the tag `分級|限制級` there, is moved back, the cloud drive drops the tag file of `旅行`, and the library is brought up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the rating 4 and the tag

#### Scenario: a photo that another program changes, and that is then moved

- **WHEN** `匯入/IMG_0001.jpg`, a file of 1,200 bytes, gets the tag `分級|限制級` at 09:00, another program changes the file, so that it has 1,500 bytes, with a later modification time, with its old one, or with one that is two seconds earlier, or is only modified later, the library is brought up to date, the photo is moved to `旅行` in Finder, and the library is brought up to date again
- **THEN** after the first time its record states the size and the `modified` of the file as it is now, and still the time 09:00 and the same `photo`
- **AND** after the second time the record of `旅行/IMG_0001.jpg` has the tag

#### Scenario: a photo that another program changed, and of which only the logs are left

- **WHEN** `匯入/IMG_0001.jpg` gets the tag `分級|限制級`, another program changes the file so that it has a later modification time, the photo then gets the rating 2, or a run moves it to `旅行`, it is moved to `海邊` in Finder, the cloud drive drops the tag files, and the library is brought up to date
- **THEN** the record of `海邊/IMG_0001.jpg` has the tag, and the rating where the photo got one

#### Scenario: a photo that has a copy, and that another program changes

- **WHEN** `匯入/IMG_0001.jpg`, a file of 1,200 bytes, has the tag `分級|限制級`, the file, or the folder with its tag file, is copied to `備份` in Finder, or the file to `備份` and once more as `旅行/海邊.jpg`, the library is brought up to date, another program changes `匯入/IMG_0001.jpg`, so that it has 1,500 bytes, with a later modification time or with its old one, or is only modified later, and the library is brought up to date again
- **THEN** after the first time the record of `匯入/IMG_0001.jpg` states the `copies` 1, or 2
- **AND** after the second time it still has the tag, and a copy has what it had: the tag where the folder was copied, the rating 1 where it got one in the app meanwhile, or no record
- **AND** it still has it when it is changed once more, and when it is then moved to `京都`, or renamed to `海邊.jpg`, in Finder

#### Scenario: a photo that exiftool edits

- **WHEN** `匯入/IMG_0001.jpg` has the tag `分級|限制級`, exiftool edits it, so that it has another size and a later modification time, and leaves what it was beside it as `IMG_0001.jpg_original`, the library is brought up to date, exiftool edits the photo once more, which leaves the other file as it is, and the library is brought up to date again
- **THEN** each time the record of `匯入/IMG_0001.jpg` has the tag, and `IMG_0001.jpg_original` has no record, also where the photo carried tags
- **AND** it is the same where the library was brought up to date with a copy of the photo, `備份/IMG_0001.jpg`, before the first edit, and the copy does not have the tag
- **AND** when both files are then moved to `京都` in Finder, the record of `京都/IMG_0001.jpg` has the tag
- **AND** where they are moved before the library is brought up to date after an edit, and the photo does not state when it was taken (RECORDS-63.1), the record stays where it was, and `京都/IMG_0001.jpg` has none

#### Scenario: a tag from another device, and what exiftool left of a copy

- **WHEN** `匯入/IMG_0001.jpg`, which has the tag `地點|京都`, is moved to `旅行` in Finder, the library is brought up to date, exiftool edits a copy of the photo, `備份/IMG_0001.jpg`, and leaves `IMG_0001.jpg_original` there, the `iPhone`, which has the photo in `旅行`, but not its record yet, gives it the tag `分級|限制級`, both devices have synced since, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has both tags, and no other file has a record

#### Scenario: a photo that has a copy, and whose next change comes after the tag file

- **WHEN** `匯入/IMG_0001.jpg`, which has the tag `分級|限制級` and a copy, `備份/IMG_0001.jpg`, was changed by another program, both devices know of it, another program changes the photo once more on the `MacBook`, the cloud drive brings the `iPhone` the tag file of `匯入` before the photo, and the library is brought up to date there
- **THEN** the record of `匯入/IMG_0001.jpg` has the tag there, and `備份/IMG_0001.jpg` has no record
- **AND** this is also so once the photo has come, and where the program has changed the copy too

#### Scenario: a photo that is imported again, and that another program changes

- **WHEN** `匯入/IMG_0001.jpg`, a file of 1,200 bytes, has the tag `分級|限制級`, a run moves it to `旅行`, or somebody does in Finder and the library is brought up to date, the same photo is imported once more as `匯入/IMG_0001.jpg`, the library is brought up to date, another program changes `旅行/IMG_0001.jpg`, so that it has 1,500 bytes and a later modification time, and the library is brought up to date again
- **THEN** the record of `旅行/IMG_0001.jpg` still has the tag, and `匯入/IMG_0001.jpg` has no record
- **AND** when the photo is then moved to `京都` in Finder, its record goes along
- **AND** it is the same the other way round, where the run was undone, the copy comes to `旅行`, and the photo in `匯入` is changed

#### Scenario: a photo that is moved back after a run, and that another program changes

- **WHEN** a run moves `匯入/IMG_0001.jpg`, which has the tag `分級|限制級`, to `旅行`, somebody moves it back in Finder, the library is brought up to date, another photo comes to `旅行` as `IMG_0001.jpg`, another program changes `匯入/IMG_0001.jpg`, and the library is brought up to date again
- **THEN** the record of `匯入/IMG_0001.jpg` has the tag, and `旅行/IMG_0001.jpg` has no record
- **AND** this also holds where the photo has a copy, `備份/IMG_0001.jpg`, which has no record

#### Scenario: a photo at a place where a run had put another one, and that another program changes

- **WHEN** `匯入/IMG_0001.jpg` gets the tag `分級|限制級`, a run then moves another photo, `相機/IMG_0001.jpg`, to `旅行`, that one is deleted there, the first is moved to `旅行` in Finder, the library is brought up to date, another program changes the photo, and the library is brought up to date again
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag

#### Scenario: a photo that another device moved in Finder, and that comes after the tag files

- **WHEN** another program wrote the record of `匯入/IMG_0001.jpg`, with its `photo` and `modified` and the tag `分級|限制級`, both devices have the library, on the `iPhone` the photo is moved to `旅行` outside the app and the library is brought up to date, and the cloud drive then brings the `MacBook` the tag file of `旅行`, that of `匯入`, and the photo, with the library brought up to date after each
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag
- **AND** this also holds where another program has changed the photo in `旅行` too before the library was brought up to date again there, where the photo got the tag in the app, where a run had moved the photo from `旅行` to `匯入` before, and where the photo got the tag in the app in `旅行`, was moved to `匯入` in Finder, and was changed there before both devices had the library

#### Scenario: a photo that is changed and moved on another device, beside one that is like what it was

- **WHEN** `匯入/IMG_0001.jpg` got the tag `分級|限制級` in the app, `匯入/IMG_0002.jpg` has the same size and modification time, another program then changed the first, both devices know of it, the first is moved to `京都` in Finder on the `iPhone` and gets the rating 4 there, the cloud drive brings the `MacBook` the tag file of `匯入`, then the log, then the tag file of `京都`, and at last the photo, and the library is brought up to date after each
- **THEN** the record of `京都/IMG_0001.jpg` has the tag and the rating 4, and `匯入/IMG_0002.jpg` has no record
- **AND** this is also so where the tag file of `京都` comes before the log

#### Scenario: a photo whose record another program wrote, and that is then changed

- **WHEN** another program wrote the record of `匯入/IMG_0001.jpg`, a file of 1,200 bytes, with the tag `分級|限制級`, but with neither a `photo` nor a `modified`, `匯入/IMG_0002.jpg` has as many bytes and no record, another program changes the first, so that it has 1,500 bytes, and the library is brought up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the tag, and `匯入/IMG_0002.jpg` has no record
- **AND** when the first is then moved to `旅行` in Finder, its record goes along, and `匯入/IMG_0002.jpg` still has none

#### Scenario: a photo whose record another program wrote, and a copy that a run puts at its old place

- **WHEN** another program wrote the record of `京都/IMG_0001.jpg`, with its `photo` and `modified` and the tag `分級|限制級`, but no `changed`, the photo is moved to `大阪` in Finder, a run moves a copy of it, `匯入/IMG_0001.jpg`, to `京都`, and the library is brought up to date
- **THEN** the record of `大阪/IMG_0001.jpg` has the tag, and `京都/IMG_0001.jpg` has no record

#### Scenario: a photo whose record another program wrote again, and whose name another photo gets

- **WHEN** a run moves `匯入/IMG_0001.jpg`, which has the tag `分級|限制級`, to `旅行`, another program writes its record there again with the same tag and `size`, but without `photo` and `modified`, the cloud drive names the photo `旅行/IMG_0001 (1).jpg`, since a larger photo is `旅行/IMG_0001.jpg` now, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001 (1).jpg` has the tag, and `旅行/IMG_0001.jpg` has no record

#### Scenario: a photo that had a copy, and another one that gets its name

- **WHEN** the record of `匯入/IMG_0001.jpg` has the tag `分級|限制級` and states the `copies` 1, its copy `備份/IMG_0001.jpg` is deleted, the library is brought up to date, the photo is then moved to `旅行` in Finder, another photo, which was modified later, comes to `匯入` as `IMG_0001.jpg`, and the library is brought up to date again
- **THEN** after the first time the record states no `copies`
- **AND** after the second time `旅行/IMG_0001.jpg` has the tag, and `匯入/IMG_0001.jpg` has no record
- **AND** this also holds where the copy is not deleted and has another name, `備份/海邊.jpg`, where the photo got the tag in the app while it had the copy, and where the library is not brought up to date in between and the other photo was modified before the first

#### Scenario: a photo that is deleted, and not its copy

- **WHEN** the record of `匯入/IMG_0001.jpg` has the tag `分級|限制級` and states the `copies` 1, its copy `備份/IMG_0001.jpg` gets the rating 1 in the app, the photo is deleted, and the library is brought up to date
- **THEN** the copy has the rating 1 and no tag, and the record of the photo stays where it is
- **AND** when the photo comes back there, changed by another program, it has the tag

#### Scenario: a photo that is deleted, but not its copy, and another one that is moved to its place

- **WHEN** `旅行/IMG_0001.jpg`, which was modified later, has the tag `分級|限制級`, then `匯入/IMG_0001.jpg` gets the rating 4, it has a copy, `備份/IMG_0001.jpg`, the library is brought up to date, `匯入/IMG_0001.jpg` is deleted, `旅行/IMG_0001.jpg` is moved to `匯入` in Finder, and the library is brought up to date again
- **THEN** `匯入/IMG_0001.jpg` has the tag and no rating, and `備份/IMG_0001.jpg` has the rating 4 and no tag

#### Scenario: a photo that is moved on after a run, and another one where the run had put it

- **WHEN** a run moves `匯入/IMG_0001.jpg` to `旅行` with the tag `分級|限制級`, the photo is moved to `京都` in Finder, the library is brought up to date, another photo comes to `旅行` as `IMG_0001.jpg`, another program changes the first in `京都`, and the library is brought up to date again
- **THEN** the record of `京都/IMG_0001.jpg` has the tag, and `旅行/IMG_0001.jpg` has no record

#### Scenario: a file that is modified earlier than its record states

- **WHEN** the record of `旅行/IMG_0001.jpg` states a `modified` that is an hour later than the file's, as a device whose drive shows another time can find it, and the library is brought up to date
- **THEN** the photo has its record, and the tag file is unchanged
- **AND** when the photo then gets the rating 2 on that device, its record states the time that the file has there

#### Scenario: a photo that is missing, and a newer change

- **WHEN** the record of `旅行/IMG_0001.jpg` has the rating 2 and the time 08:00, the cloud drive has not brought the photo yet, a log holds a change of 09:00 that gave it the tag `分級|限制級`, and the library is brought up to date
- **THEN** the record at that place has the rating 2, the tag, and the time 09:00
- **AND** once the photo is there, that is its record

#### Scenario: a photo whose old record a drive brings back, and another one at its old place

- **WHEN** `匯入/IMG_0001.jpg` has the tag `分級|限制級`, a run moves it to `旅行`, the cloud drive brings back the tag file of `匯入` from before the run, another photo comes to `匯入` as `IMG_0001.jpg`, another program changes the first in `旅行`, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag, and `匯入/IMG_0001.jpg` has no record
- **AND** this also holds where the photo has a copy, `備份/IMG_0001.jpg`, which has no record

#### Scenario: a photo that is missing, and another one at the place of its record

- **WHEN** the `MacBook` moves `匯入/IMG_0001.jpg` to `旅行` in a run, and then `相機/IMG_0001.jpg`, another photo without a record, to `匯入`, the `iPhone`, which has not heard of this, gives `匯入/IMG_0001.jpg` the tag `分級|限制級`, the cloud drive brings the log and the tag file of the `iPhone`, but does not have the photo in `旅行` yet, and the library is brought up to date
- **THEN** `匯入/IMG_0001.jpg` has no tag
- **AND** once `旅行/IMG_0001.jpg` is there and the library is brought up to date, its record has the tag

#### Scenario: one name in two spellings

- **WHEN** `匯入` holds `Café.jpg` and a copy of it, `海邊.jpg`, the `iPhone`, which lists the first name with a decomposed `é`, gives that photo the tag `分級|限制級` at 09:55, the `MacBook`, which lists it with a composed one and has not heard of this, gives it the rating 5 at 10:00, both devices have synced since, and the library is brought up to date
- **THEN** its record has the tag and the rating 5, and `海邊.jpg` has no record

#### Scenario: a photo of a burst that is deleted, and another that gets its name

- **WHEN** `匯入` holds `DSC00001.ARW`, which has the tag `分級|限制級`, and `DSC00002.ARW`, which has the rating 2, both of 1,200 bytes and last modified in the same second, a run of 10:00 moves the first to `旅行` as `海邊.ARW`, `旅行` is deleted in Finder, a run of 11:00 moves the other to a new `旅行` as `海邊.ARW`, the cloud drive drops the tag file of `旅行`, and the library is brought up to date
- **THEN** the record of `旅行/海邊.ARW` has the rating 2 and no tag

#### Scenario: a volume that cuts the time of a file

- **WHEN** a run moved `匯入/IMG_0001.jpg`, last modified at 15:30:05 UTC, to `旅行` with the tag `分級|限制級`, another device sees the file there as last modified at 15:30:04 or at 15:30:06, has the log and not the tag file, and brings the library up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag there
- **AND** when the other device, which has not heard of the run and sees that time, gives `匯入/IMG_0001.jpg` the tag, the photo in `旅行` has it once both devices have synced

#### Scenario: a run that was cut off between a photo and its record

- **WHEN** the record of `匯入/IMG_0001.jpg` has the tag `地點|京都`, `"x-agent": {"run": 3}`, and the time 08:00, a log holds a run of 10:00 that moves the photo to `旅行/海邊.jpg` and gives it the rating 5, the photo is there, no tag file has changed yet, and the library is brought up to date
- **THEN** the record of `旅行/海邊.jpg` has the tag, the `x-agent`, the rating 5, and the time 10:00, and the tag file of `匯入` holds no record
- **AND** no log has a new line, and bringing the library up to date again changes no file

#### Scenario: a run that gave the photo no value

- **WHEN** the run was cut off at the same moment, but gave the photo no value
- **THEN** the record of `旅行/海邊.jpg` has the tag, the `x-agent`, and the time 08:00

#### Scenario: a drive that brings the photo after the tag files

- **WHEN** another device has the log, the tag file of `旅行` with the record of `海邊.jpg`, which has the tag, the rating 5, and the time 10:00, and the tag file of `匯入` without a record, but still has the photo as `匯入/IMG_0001.jpg`, and brings the library up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the tag, the rating 5, and the time 10:00
- **AND** once the photo is `旅行/海邊.jpg` there too and the library is brought up to date, its record is that one, and the tag file of `匯入` holds none
- **AND** it is the same where a second run at 11:00 has moved the photo on to `京都/夕陽.jpg`, whose record that is, and the device still has the photo as `匯入/IMG_0001.jpg`

#### Scenario: a drive that drops the new folder's tag file

- **WHEN** the run is done, the cloud drive then replaces `旅行/_photocase.json` with another device's version, which holds only a record for `b.jpg`, and the library is brought up to date
- **THEN** the record of `旅行/海邊.jpg` has the tag, the `x-agent`, the rating 5, and the time 10:00, and that of `b.jpg` is as it was

#### Scenario: a drive that brings back the old folder's record

- **WHEN** the run is done, the cloud drive keeps another version of `匯入/_photocase.json` that still holds the record of `IMG_0001.jpg`, `匯入` holds `IMG_0002.jpg`, which has the same size and no record, and the library is brought up to date
- **THEN** the tag file of `匯入` holds no record, and the record of `旅行/海邊.jpg` still has the rating 5 and the time 10:00

#### Scenario: a change that another device made under the old name meanwhile

- **WHEN** the `iPhone` gave `匯入/IMG_0001.jpg` the title `清水寺` at 10:30, before the drive had brought it the run, both devices have synced since, and the library is brought up to date
- **THEN** the record of `旅行/海邊.jpg` has the title, the rating 5 from the run, and the time 10:30, and the tag file of `匯入` holds no record
- **AND** it is the same where a second run at 11:00 has moved the photo on to `京都/夕陽.jpg`: its record there has these values

#### Scenario: a run that was undone

- **WHEN** the run of 10:00 was undone at 11:00, the photo is `匯入/IMG_0001.jpg` again, the cloud drive drops the records of both tag files, and the library is brought up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the tag, no rating, and the time 11:00

#### Scenario: a change before the library is brought up to date

- **WHEN** the run was cut off between the photo and its record, and before the library is brought up to date `旅行/海邊.jpg` gets the title `清水寺` at 11:00, or the tag `地點|京都` is renamed to `Kyoto` and the tag list saved
- **THEN** its record has the tag `地點|京都`, the rating 5, and the title `清水寺`, or the tag `地點|Kyoto` and the rating 5

#### Scenario: a folder for imports that is used again

- **WHEN** `匯入/DSC00001.ARW`, a file of 1,200 bytes, got the rating 4 at 09:00, a run moved it to `旅行` at 10:00, another photo of 1,200 bytes with another modification time comes to `匯入` as `DSC00001.ARW`, and the library is brought up to date
- **THEN** the photo in `匯入` has no record
- **AND** when it gets the rating 1 at 11:00, its entry in the log has a `before` without values
- **AND** when it is then removed, or another run moves it to `京都` at 12:00, and the library is brought up to date, the record of `旅行/DSC00001.ARW` still has the rating 4 and the time 09:00, also where the drive has brought the tag file with the rating 1 and not yet the log, and the clock of the device that gave this rating is behind
- **AND** when the `iPhone`, which had not seen that other run, gave the photo in `匯入` the rating 2 at 12:30, it is `京都/DSC00001.ARW` that has the rating 2 once the library is brought up to date
- **AND** where another program wrote a record for the new photo in `匯入` instead, with the rating 1 and the time 11:00 but neither a `photo` nor a `modified`, that photo keeps it, and `旅行/DSC00001.ARW` keeps the rating 4

#### Scenario: a device that has not heard of the run

- **WHEN** the first photo is `旅行/DSC00001.ARW` and the new one `匯入/DSC00001.ARW`, as in the last scenario, the `iPhone` gave `匯入/DSC00001.ARW` the rating 2 at 10:30, before the drive had brought it the log of the run, both devices have synced since, and the library is brought up to date
- **THEN** where the `iPhone` had the new photo there, the record of the new photo has the rating 2, and that of the first the rating 4 and the time 09:00
- **AND** where it still had the first photo there, the record of the first has the rating 2, and the new photo has no record, also where the drive brought the tag file of `匯入` as the `iPhone` wrote it, with that record

#### Scenario: two photos of one burst

- **WHEN** `旅行` held `海邊.ARW` and `海邊 (2).ARW`, both of 1,200 bytes and last modified in the same second, the first got the rating 4 at 09:00, a run of 10:00 renamed it to `夕陽.ARW`, one of 11:00 renamed the other to `海邊.ARW`, and the library is brought up to date
- **THEN** `夕陽.ARW` has the rating 4, and `海邊.ARW` has none
- **AND** when the `iPhone`, which had not heard of the runs, gave `海邊.ARW` the rating 2 at 10:30, it is `夕陽.ARW` that has the rating 2 once the library is brought up to date
- **AND** when `夕陽.ARW` is then removed and the library is brought up to date, `海邊.ARW` still has none

#### Scenario: a photo that was there before the one that a run brings

- **WHEN** `旅行/DSC00001.ARW`, a file of 1,200 bytes, got the rating 4 at 09:00 and was then renamed to `夕陽.ARW` in Finder, where its record followed it, a run moves `匯入/DSC00001.ARW`, another photo of 1,200 bytes with another modification time, to `旅行`, and the library is brought up to date
- **THEN** `夕陽.ARW` still has the rating 4, and `旅行/DSC00001.ARW` has no record

#### Scenario: a card that is imported twice

- **WHEN** a run of 10:00 moved `匯入/IMG_0001.jpg`, whose record has the rating 4, to `旅行` with the title `清水寺`, the same photo, with the same size and modification time, is then copied to `匯入` again, and the library is brought up to date
- **THEN** `旅行/IMG_0001.jpg` has the rating 4 and the title, and `匯入/IMG_0001.jpg` has no record
- **AND** when a run of 12:00 moves the copy to `旅行` too, as `IMG_0001 (2).jpg`, with the rating 2 or without a value, and the library is brought up to date, `旅行/IMG_0001.jpg` still has its two values, and the copy the rating 2 or no value
- **AND** when that run is then undone, or the copy is removed from `旅行`, and the library is brought up to date, `旅行/IMG_0001.jpg` still has its two values and no other, and a copy in `匯入` has none
- **AND** when an undo of the run of 10:00 was cut off once it was logged, with the photo still in `旅行`, before the copy came, and so to the very place where the undo was to put the photo, and a run then moves the copy to `京都` and the photo to `大阪`, both are there with the rating 4, the photo also with the title, and nothing was left

#### Scenario: photos that one change gave the same values

- **WHEN** `旅行/海邊.jpg` and `旅行/海邊 (2).jpg` got the rating 4 in one change at 09:00, a run of 10:00 renamed the first to `夕陽.jpg`, the second is then renamed to `海邊.jpg`, by a run of 11:00 or in Finder, and the library is brought up to date
- **THEN** both still have the rating 4 and the time 09:00

#### Scenario: two cards whose photos have the same names

- **WHEN** `匯入/DSC00001.ARW` and `匯入2/DSC00001.ARW`, both of 1,200 bytes and last modified at different times, got the rating 4 in one change at 09:00, a run of 10:00 moved the first to `旅行`, the second is then moved to `匯入` in Finder, and the library is brought up to date, once and again
- **THEN** both still have the rating 4 and the time 09:00
- **AND** when the second is then moved to `京都` or renamed to `清水寺.ARW` in Finder, and the library is brought up to date, its record goes with it, and that of the first is as it was

#### Scenario: a photo that comes to where a cut-off undo was to put another

- **WHEN** a run of 10:00 moved `IMG_0001.jpg` to `旅行` with the rating 4 and gave `匯入/IMG_0001.jpg`, a copy of it or another photo of that size, the rating 3, its undo was cut off once it was logged, with the first photo still in `旅行`, a run of 12:00 moves the other to the library's folder, and the library is brought up to date
- **THEN** neither has a rating, since the undo took back both

#### Scenario: a photo that another program changes after a run

- **WHEN** a run of 10:00 moved `匯入/IMG_0001.jpg`, whose record has the title `清水寺` and the time 08:00, to `旅行`, with the rating 5 or without a value, and was undone at 11:00 or was not, another program then changes the file, so that it has another size and modification time, and the library is brought up to date
- **THEN** the photo's record still has its values and its time, and states the size and the modification time that the file has now
- **AND** when it then gets the rating 1, its record and the entry in the log still state the identifier that it had
- **AND** where the run was cut off before it wrote the photo's record in `旅行`, and gave the rating 5, the record there has the title and this rating once the library is brought up to date, and the tag file of `匯入` holds none

#### Scenario: a change from a device whose clock is behind

- **WHEN** a run of 10:00 moved `匯入/IMG_0001.jpg` to `旅行` with the rating 5, an `iPhone` that has seen this, and whose clock is five minutes behind, gives the photo the rating 2 at 09:56, so that its record has the time 10:00:00.001, the cloud drive drops this record, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 2 and the time 10:00:00.001
- **AND** where a run of 10:01, of which the `iPhone` had not heard, has moved the photo on to `京都`, its record there has that rating and that time

#### Scenario: the old record, and a new photo in its place

- **WHEN** a run moved `匯入/IMG_0001.jpg`, whose record had the rating 4, to `旅行` and was cut off before it changed a tag file, another photo then comes to `匯入` as `IMG_0001.jpg`, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 4, and the photo in `匯入` has no record

#### Scenario: another photo where a run was to put one

- **WHEN** a log holds a run that was to move `匯入/IMG_0001.jpg`, a file of 1,200 bytes with the title `清水寺`, to `旅行` with the rating 5, the photo is still in `匯入`, `旅行` holds another `IMG_0001.jpg` of 1,200 bytes with another modification time, and the library is brought up to date
- **THEN** that photo has no record, and the record of `匯入/IMG_0001.jpg` has the title and the rating 5

#### Scenario: a run that is undone and then asked for again

- **WHEN** a log holds a run of 10:00 that moved `匯入/IMG_0001.jpg`, whose record had the title `清水寺`, to `旅行` with the rating 5, its undo of 11:00, and a run of 12:00 that was to do the same again and was cut off before it moved the photo, and the library is brought up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the title, the rating 5, and the time 12:00

#### Scenario: a photo that has not come yet, and one of the same size

- **WHEN** a log holds a run that moves `匯入/DSC00001.ARW`, a file of 1,200 bytes, to `旅行` with the rating 5, a device has both tag files as they are after the run, no longer has the photo in `匯入`, and does not have it in `旅行` yet, `旅行` holds `DSC00050.ARW` of 1,200 bytes with another modification time and without a record, and the library is brought up to date
- **THEN** `DSC00050.ARW` has no record, and the core reports nothing
- **AND** once `旅行/DSC00001.ARW` is there and the library is brought up to date, its record has the rating 5

#### Scenario: a photo of the same size that is gone

- **WHEN** the tag file of `旅行` holds the rating 4 for `DSC00001.ARW`, a photo of 1,200 bytes that is gone, a run moves `匯入/DSC00009.ARW`, which has the same size and no record, to `旅行`, and the library is brought up to date
- **THEN** `旅行/DSC00009.ARW` has no record, that of `DSC00001.ARW` is as it was, and the core reports nothing

#### Scenario: a photo that a run left and a later run moves elsewhere

- **WHEN** a log holds the rating 4 that `匯入/IMG_0001.jpg` got at 09:00, a run of 10:00 that was to move it to `旅行` and left it, and one of 11:00 that moved it to `京都`, the cloud drive drops the records of all tag files, and the library is brought up to date
- **THEN** the record of `京都/IMG_0001.jpg` has the rating 4 and the time 09:00

#### Scenario: a photo that is renamed in Finder after a run

- **WHEN** a run moved `IMG_0001.jpg` to `旅行` with the rating 5, the file is renamed to `清水寺.jpg` in Finder, `旅行` holds another photo of that size with another modification time and without a record, and the library is brought up to date
- **THEN** the record of `旅行/清水寺.jpg` has the rating 5

#### Scenario: a photo that comes back to where an earlier run put it

- **WHEN** a run moves `匯入/IMG_0001.jpg`, which has the rating 4, to `旅行`, it is moved to `海邊` in Finder, a run moves it on to `京都`, it is moved to `旅行` again in Finder, the same photo is copied from the card to `匯入` again, and the library is brought up to date
- **THEN** `旅行/IMG_0001.jpg` has the rating 4, and `匯入/IMG_0001.jpg` has no record

#### Scenario: a photo that comes back to the place in its identifier

- **WHEN** the record of `旅行/IMG_0001.jpg` states the `photo` `匯入/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z` and has the tag `分級|限制級`, that file is missing, no log names the photo, `匯入/IMG_0001.jpg` and `備份/IMG_0001.jpg` both have this size and time, and the library is brought up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the tag, and `備份/IMG_0001.jpg` has no record

#### Scenario: a photo that a run moved, and a copy that is moved in Finder

- **WHEN** a run moves `匯入/IMG_0001.jpg`, which has only a first record, with the title `清水寺`, to `旅行`, its copy `備份/IMG_0001.jpg`, which has the tag `分級|限制級`, is moved to `大阪` in Finder, and the library is brought up to date
- **THEN** the record of `大阪/IMG_0001.jpg` has the tag, and that of `旅行/IMG_0001.jpg` has the title and no tag

#### Scenario: one file that is left of two photos alike

- **WHEN** a run moves `匯入/IMG_0001.jpg`, which has the rating 4, to `旅行` and its copy `備份/IMG_0001.jpg`, which has the rating 2, to `京都`, either is then deleted, the other is moved to `海邊` in Finder, and the library is brought up to date
- **THEN** `海邊/IMG_0001.jpg` has the rating 2, since the identifier of the copy comes first, and the record in `旅行` stays where it is
- **AND** where no run moved them, and the copy got its rating at 09:00 and the photo at 10:00, `海邊/IMG_0001.jpg` has the rating 4, since the log is about the photo last, and the record in `備份` stays where it is

#### Scenario: two photos alike that two runs give one place

- **WHEN** `匯入` holds `DSC00001.ARW` and `DSC00002.ARW`, both of 1,400 bytes and last modified in the same second, the second with the tag `分級|限制級`, a run of 10:00 moves the first to `旅行` as `海邊.ARW`, it is moved to `京都` in Finder, a run of 11:00 moves the second to `旅行` as `海邊.ARW`, the first gets the rating 5 in the app at 12:00, and the library is brought up to date
- **THEN** the record of `京都/海邊.ARW` has the rating 5 and no tag, and that of `旅行/海邊.ARW` has the tag and no rating
- **AND** this also holds where the run of 10:00 was cut off before it moved the first photo, which is still in `匯入` then, and where a run that was to move the second on to `大阪` was cut off before it moved it

#### Scenario: a place that the runs of two devices give two photos

- **WHEN** `匯入/IMG_0001.jpg` has the tag `分級|限制級` and `大阪/IMG_0001.jpg`, a larger photo, the rating 2, a run moves the first to `旅行`, a run on another device that has not heard of it moves the second there a little later, the cloud drive names this one `旅行/IMG_0001 (1).jpg`, the first is copied to `匯入` once more, the log and the tag files of the other device arrive, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag and no rating, that of `旅行/IMG_0001 (1).jpg` has the rating 2 and no tag, and that of `匯入/IMG_0001.jpg` has the tag

#### Scenario: a photo that another device moves away and back before it hears of the run

- **WHEN** `匯入/IMG_0001.jpg` has the tag `分級|限制級`, a run moves it to `旅行`, it is copied to `匯入` once more, another device has both files, but neither the log nor the tag files yet, a run there moves `旅行/IMG_0001.jpg` to `京都`, this run is undone, the photo gets the rating 5 on the first device, the log and the tag files of the other one arrive, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag and the rating 5, and that of `匯入/IMG_0001.jpg` has the tag and no rating

#### Scenario: two devices that each run one photo

- **WHEN** the `MacBook` moves `匯入/IMG_0001.jpg` at 10:00 to `旅行` with the rating 5, the `iPhone`, which has not heard of this, moves it at 10:05 to `京都` with the tag `分級|限制級`, the cloud drive keeps the photo in `旅行`, or in `京都`, and brings everything else to both, and the library is brought up to date
- **THEN** the photo's record has the tag and the rating 5, no tag file holds another record, and it is the same on both devices

#### Scenario: two runs whose clocks disagree

- **WHEN** a run of 10:00 moves `匯入/IMG_0001.jpg` to `旅行`, an `iPhone` that has seen this, and whose clock is behind, moves it on to `京都` with the rating 5 at 09:59, another device that has heard of neither gives `匯入/IMG_0001.jpg` the tag `分級|限制級` at 10:05, and the library is brought up to date
- **THEN** the record of `京都/IMG_0001.jpg` has the tag and the rating 5, and no tag file holds another record

#### Scenario: a copy that is deleted

- **WHEN** the `MacBook` gave `旅行/IMG_0001.jpg` the tag `分級|限制級` at 08:50 and the rating 5 at 09:00, the photo was then copied to `備份`, the `iPhone` gave the copy the rating 1 at 10:00, in the app or with a run that moved it to `京都`, the copy is deleted, the cloud drive drops the tag file of `旅行`, and the library is brought up to date
- **THEN** the log of the `iPhone` states the `copies` 1 wherever it names the copy, and the record of `旅行/IMG_0001.jpg` has the tag, the rating 5, and the time 09:00

#### Scenario: a tag from a device that has the photo, but has not heard of the run

- **WHEN** a run on the `MacBook` moves `匯入/IMG_0001.jpg`, which has no record, to `旅行` at 10:00, an exact copy of it is `備份/IMG_0001.jpg`, or comes to `匯入` after the run, the `iPhone` has the photo as `旅行/IMG_0001.jpg`, but not the log of the run, and gives it the tag `分級|限制級` at 10:10, both devices have synced since, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag, and the copy has no record
- **AND** where another run moved the photo on to `京都` at 10:20, or the run was undone then, the photo has the tag there

#### Scenario: a copy that comes to where a run had put the photo

- **WHEN** `匯入/IMG_0001.jpg` has the tag `分級|限制級`, a run of 10:00 moves it to `旅行` and one of 10:05 on to `京都`, a copy of it comes to `旅行` as `IMG_0001.jpg` and gets the rating 1 on the `iPhone` at 10:10, both devices have synced since, and the library is brought up to date
- **THEN** `京都/IMG_0001.jpg` has the tag and no rating, and `旅行/IMG_0001.jpg` the rating 1 and no tag
- **AND** the `photo` of the copy is `旅行/IMG_0001.jpg/1200/2026-08-14T15:30:05.000Z` where the `iPhone` had not heard of the runs, and has `/2` after it where it had

#### Scenario: a tag from before the run

- **WHEN** `匯入/IMG_0001.jpg` and its copy `旅行/IMG_0001.jpg` have no records, the `iPhone` gives the copy the tag `分級|限制級` at 09:50, on the `MacBook`, which has not heard of this, the copy is moved to `京都` in Finder and a run of 10:00 moves the photo to `旅行`, both devices have synced since, and the library is brought up to date
- **THEN** `京都/IMG_0001.jpg` has the tag, and `旅行/IMG_0001.jpg` has no record

#### Scenario: two devices that give two photos one name

- **WHEN** the `MacBook` moves `匯入/IMG_0001.jpg` to `旅行` with the tag `分級|限制級`, the `iPhone` has put another photo there as `IMG_0001.jpg` before it hears of this, its cloud drive names the first photo `IMG_0001 (1).jpg`, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001 (1).jpg` has the tag, and `旅行/IMG_0001.jpg` has no record

#### Scenario: a photo whose time is a few seconds off

- **WHEN** `匯入/IMG_0001.jpg`, a file of 1,200 bytes, gets the tag `分級|限制級`, is moved to `旅行` as `清水寺.jpg` in Finder, and is there last modified one, two, or three seconds earlier or later, and the library is brought up to date
- **THEN** the record of `旅行/清水寺.jpg` has the tag where it is one or two seconds, and where it is three, the record stays in `匯入`, and `旅行/清水寺.jpg` has none

#### Scenario: a photo that is moved, and whose copy is a second younger

- **WHEN** `匯入/IMG_0001.jpg` gets the tag `分級|限制級` while `備份/IMG_0001.jpg` has its size and was modified a second later, the first is moved to `旅行` as `海邊.jpg` in Finder, a larger photo comes to `匯入` as `IMG_0001.jpg`, and the library is brought up to date
- **THEN** the record of `旅行/海邊.jpg` has the tag, and neither of the other two has a record

#### Scenario: a changed photo that has a copy, and a record that states only its size

- **WHEN** `匯入/IMG_0001.jpg` gets the tag `分級|限制級` while it has a copy, `備份/IMG_0001.jpg`, another program writes the record of an `IMG_0009.jpg` with the `size` 1500 and the rating 2, but no `modified`, the first photo is changed, so that it has 1,500 bytes, and the library is brought up to date
- **THEN** where the record is in `京都`, and no such file is there, or in `匯入`, where `IMG_0009.jpg` has 1,600 bytes, `匯入/IMG_0001.jpg` has the tag, the other record the rating, and the copy has none
- **AND** where the record is that of `匯入/IMG_0009.jpg` or of `相機/IMG_0001.jpg`, a file of 1,500 bytes, `匯入/IMG_0001.jpg` is deleted instead, and this file gets its place and its name, it has the rating and not the tag, and the copy has the tag

#### Scenario: a record that states no size, and a photo of that size that is missing

- **WHEN** the record of `旅行/IMG_0002.jpg`, a file of 1,200 bytes, has the tag `分級|限制級` and states no size, that of `旅行/IMG_0001.jpg`, which is missing, has the rating 1 and states the `size` 1200, but no `modified`, and the library is brought up to date
- **THEN** `旅行/_photocase.json` is as it was

#### Scenario: two files that fit, and the name that the photo had last

- **WHEN** a run moved `匯入/IMG_0001.jpg`, which has the tag `分級|限制級`, to `旅行` as `海邊.jpg`, the cloud drive keeps the tag file of `匯入` and drops that of `旅行`, the photo is moved to `京都` in Finder, a copy of it is `大阪/IMG_0001.jpg`, and the library is brought up to date
- **THEN** the record of `京都/海邊.jpg` has the tag, and `大阪/IMG_0001.jpg` has no record
- **AND** where no log names the photo, the tag files of `京都` and `旅行` state it as `a.jpg` and, at a later time, as `b.jpg`, neither file is there, and `大阪/a.jpg` and `海邊/b.jpg` both fit it, `大阪/a.jpg` has the record

#### Scenario: a copy that is gone from where a run had put the photo

- **WHEN** a run moved `匯入/IMG_0001.jpg`, which has the tag `分級|限制級`, to `旅行`, a later one moved it on to `京都`, the `iPhone`, which has heard of both, gave a copy of it in `旅行`, whose identifier ends in `/2`, the rating 1, the copy is deleted, and the library is brought up to date
- **THEN** the record of `京都/IMG_0001.jpg` has the tag and no rating

#### Scenario: a tag for a place to which two runs brought a photo

- **WHEN** runs moved `匯入/IMG_0001.jpg`, which has the rating 4, to `旅行` and on to `京都`, and then `備份/IMG_0001.jpg`, a copy of it, to `旅行`, an `iPhone` that has heard of none of them gives `旅行/IMG_0001.jpg` the tag `分級|限制級`, or another program does in a line without a `photo`, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag, and that of `京都/IMG_0001.jpg` the rating and no tag

#### Scenario: a photo of which only another device's changes tell how it is now

- **WHEN** a run moved `匯入/IMG_0001.jpg` to `旅行`, an `iPhone` that has not heard of the run gives the photo there the tag `分級|限制級`, and the rating 4 once another program has changed it, it is moved to `海邊` as `清水寺.jpg` in Finder, the cloud drive drops the tag files, and the library is brought up to date
- **THEN** the record of `海邊/清水寺.jpg` has the tag and the rating

#### Scenario: old records that a drive brings back

- **WHEN** a photo of 1,200 bytes with the tag `分級|限制級` was moved by runs and changed by another program, so that it has 1,500 bytes, two tag files hold its record from before that, there is another photo of 1,300 bytes, each has the filename `IMG_0001.jpg`, and the library is brought up to date
- **THEN** in each line of this table the photo has the tag where it is, and there is no other record

  | The runs moved it | The old records are in | It is in | The other photo is in |
  |---|---|---|---|
  | from `匯入` to `旅行` | `匯入` and `旅行` | `匯入` | |
  | from `匯入` to `京都`, and on to `旅行` | `匯入` and `京都` | `旅行` | `京都` |
  | from `匯入` to `旅行`, and back | `匯入` and `旅行` | `匯入` | `旅行` |
  | from `匯入` to `旅行`, once it was changed | `相機` and `匯入` | `京都` | `匯入` |

- **AND** where another program wrote the record of `匯入/IMG_0001.jpg`, the photo is moved to `旅行` in Finder and gets the rating 4 there, and the cloud drive then brings back the tag file of `匯入`, the photo has the tag and the rating, and the tag file of `匯入` holds no record

### Requirement: RECORDS-25.4 A record whose photo could be more than one file is reported

IF a photo that a record states is missing, no file of another photo is at the place of this record, and one file or more count for the photo in step 5 (Purpose) and have not gone to another photo in a later step, THEN the core SHALL leave the record where it is, SHALL give none of these files that record, and SHALL report the record with these files.

#### Scenario: two files of the same size in the folder

- **WHEN** the record of `旅行/IMG_0001.jpg` states the `size` 1200, that file is missing, and `旅行` holds two files of 1,200 bytes without records, `a.jpg` and `b.jpg`
- **THEN** the record stays under `IMG_0001.jpg`, and neither file has a record
- **AND** the core reports `旅行/IMG_0001.jpg` with `旅行/a.jpg` and `旅行/b.jpg`

#### Scenario: one of the two files gets a first record in the meantime

- **WHEN** the record of `旅行/IMG_0001.jpg` is missing its file, `旅行` holds two files of the size it states and without records, `a.jpg`, which carries tags as XMP, and `b.jpg`, which carries none, and the library is brought up to date three times
- **THEN** each time the record stays under `IMG_0001.jpg`, and the core reports it with `旅行/a.jpg` and `旅行/b.jpg`
- **AND** `a.jpg` has the first record that was read from it, and `b.jpg` has no record
- **AND** it is the same where the record states a `modified`, and both files have it

#### Scenario: both files have first records

- **WHEN** the record of `旅行/IMG_0001.jpg` is missing its file, and `旅行` holds two files of the size it states, `a.jpg` and `b.jpg`, each with a record that states no time
- **THEN** the three records stay as they are, and the core reports `旅行/IMG_0001.jpg` with both files

#### Scenario: only the file with a first record is left

- **WHEN** the record of `旅行/IMG_0001.jpg`, which states no `modified`, is missing its file, and the only file of the size it states, `旅行/a.jpg`, has a record that states no time
- **THEN** both records stay as they are, and the core reports `旅行/IMG_0001.jpg` with `旅行/a.jpg`

#### Scenario: a first record elsewhere

- **WHEN** the record of `IMG_0001.jpg` in the library's folder is missing its file, `旅行/IMG_0001.jpg` and `備份/IMG_0001.jpg` have the size it states, the first with a record that states no time and the second without a record
- **THEN** the record stays where it is, `備份/IMG_0001.jpg` has no record, and the core reports the record with both files

#### Scenario: two files of that name and size elsewhere

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, and `旅行/IMG_0001.jpg` and `備份/IMG_0001.jpg` are both 1,200 bytes and have no records
- **THEN** the record stays where it is, and the core reports it with both files

#### Scenario: two files, and a third that has a record of its own

- **WHEN** the record of `匯入/IMG_0001.jpg`, which states a `modified`, has the tag `分級|限制級`, that file is missing, and `旅行` holds three files of its size and modification time, `a.jpg` with a record of its own, and `b.jpg` and `c.jpg` without one
- **THEN** all records stay as they are, neither `b.jpg` nor `c.jpg` has one, and the core reports `匯入/IMG_0001.jpg` with these two
- **AND** it is the same where the third has a record that states another size and a later time, from before another program put an older version of the file there

#### Scenario: a file in the record's folder and a file elsewhere

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, the library's folder holds one file of 1,200 bytes without a record, `封面.jpg`, and `旅行/IMG_0001.jpg` is also 1,200 bytes and has no record
- **THEN** the record stays where it is, neither file has a record, and the core reports it with both files

#### Scenario: two records in two folders and one file

- **WHEN** the library's folder and `京都` each hold a record for `IMG_0001.jpg` that states the `size` 1200, both files are missing, and `旅行/IMG_0001.jpg` is 1,200 bytes and has no record
- **THEN** both records stay where they are, and the core reports each of them with `旅行/IMG_0001.jpg`

#### Scenario: two records and one file

- **WHEN** the records of `旅行/IMG_0001.jpg` and `旅行/IMG_0002.jpg` both state the `size` 1200, both files are missing, and `旅行` holds one file of 1,200 bytes without a record, `清水寺.jpg`
- **THEN** both records stay as they are, and `清水寺.jpg` has no record
- **AND** the core reports each of the two records with `旅行/清水寺.jpg`

#### Scenario: no file could take the record

- **WHEN** the record of `旅行/IMG_0001.jpg` states the `size` 1200, that file is missing, and no file in the library has 1,200 bytes
- **THEN** the record stays where it is, and the core reports nothing

### Requirement: RECORDS-63.1 A record follows a photo that was edited and then moved

WHEN a refresh finds by its filename and the second in which it was taken where a photo is that another program changed and somebody then moved in Finder (Purpose, step 9), the core SHALL give this file the photo's record, as to a photo that was only moved (RECORDS-23.5), and before it reads what the file carries (RECORDS-28.4), and where step 9 finds none, SHALL leave the record where it is.

#### Scenario: a photo that is cropped and moved

- **WHEN** `匯入/IMG_0001.jpg`, which states that it was taken on 2026-08-14 at 15:30:05, has the tag `地點|京都`, with or without `分級|限制級`, a title, and the rating 4, all from 09:00, the library is refreshed, another program crops the photo, which gives it another size and a later modification time, it is moved to `旅行` in Finder, and the library is refreshed
- **THEN** the record of `旅行/IMG_0001.jpg` has all of this and the time 09:00, states the size that the file has now, and is the only one
- **AND** another refresh writes nothing
- **AND** a device that has the photo in its new place, and else all as it was before, comes to the same tag files by itself
- **AND** it is the same where this device finds the photo list of another one three days later, which has refreshed the library without a list since the photo was moved, has not heard of the move, has not downloaded the photo since, or has only seen that it was gone
- **AND** it is the same where `匯入` is removed with its tag file after the photo was moved, since the log has the record

#### Scenario: a file that could be another photo

- **WHEN** the same is done, but as in a line of this table, and the library is refreshed twice
- **THEN** the record stays where it was, and the file in `旅行` has none, or still its own

| | |
|---|---|
| two files | `龍/IMG_0001.jpg`, another version, states the same second, and has no record either |
| two photos | `備份/IMG_0001.jpg`, taken in the same second, has the rating 2, and is deleted at the same time |
| another second | the file in `旅行` states 15:30:06 |
| no time | the photo is `匯入/image.png`, and neither it nor `旅行/image.png` states when it was taken |
| another name | the photo is moved to `旅行/清水寺.jpg` |
| a record of its own | another program wrote one of `旅行/IMG_0001.jpg`, with the rating 2 and no time |
| a photo that is still in its place | `匯入/IMG_0001.jpg` is there, another version, and states 15:30:06 |
| a file that was there | the photo is deleted, `旅行/IMG_0001.jpg`, another version, was there beside it, and another program changes that one too |
| a file that came before the photo went | another version comes to `旅行/IMG_0001.jpg`, a refresh on the `iPhone` finds both, and then the photo is deleted, before this device sees that version |
| another one that is gone | the photo is deleted, the library is refreshed, and `旅行/IMG_0001.jpg` is what `備份/IMG_0001.jpg` was, taken in the same second and without a record, which another program cropped |

#### Scenario: a photo that a drive has not brought yet

- **WHEN** `相機/IMG_0001.jpg`, which states when it was taken, has a record, on the `iPhone` it is copied to `精選`, the one in `相機` is cropped, and the library is refreshed, which gives the record to the copy, a drive brings the tag files, the log, and the cropped photo to the `MacBook`, but neither the copy nor the photo list, and the library is refreshed there
- **THEN** `精選/IMG_0001.jpg` still has the record, and `相機/IMG_0001.jpg` has none

#### Scenario: a photo that carries something itself

- **WHEN** the photo is cropped and moved as above, `旅行/IMG_0001.xmp` is beside it with the tag `海邊` and the rating 2, and the library is refreshed
- **THEN** the record of `旅行/IMG_0001.jpg` has what it had in `匯入`, and nothing of these

### Requirement: RECORDS-26.1 Records follow a tag that is renamed, moved, or merged

WHEN a tag list is saved in which a tag was renamed, moved, or merged into another, by itself or with a category it is in, and no earlier save applied that change, the core SHALL first bring the records up to date (RECORDS-18.3), SHALL then take the changes of that save in the order they were made and, for each, write the tag's new path in the place of each tag that names it at that point (TAGS-19.1) in every record of the library, also in a record whose file is missing, which keeps the size it states, and SHALL log what one save changed in the records as one change of the device.

#### Scenario: a tag is renamed

- **WHEN** the records of `旅行/IMG_0001.jpg` and `京都/IMG_0002.jpg` have the tags `人物|家人` and `地點|京都`, that of `旅行/IMG_0003.jpg` has the tag `地點|京都`, all changed at 09:00, the tag `人物|家人` is renamed to `親人`, and the tag list is saved at 10:00
- **THEN** the records of `旅行/IMG_0001.jpg` and `京都/IMG_0002.jpg` have the tags `人物|親人` and `地點|京都`, in this order, and the time 10:00
- **AND** the record of `旅行/IMG_0003.jpg` still has the time 09:00
- **AND** the device's log holds one new change, with the `time` `2026-12-20T10:00:00.000Z` and two entries, each with a `before` that has the tag `人物|家人` and an `after` that has the tag `人物|親人`

#### Scenario: a category is renamed

- **WHEN** a record has the tags `角色|原神|胡桃` and `角色|路人`, the category `角色|原神` is renamed to `Genshin`, and the tag list is saved
- **THEN** the record has the tags `角色|Genshin|胡桃` and `角色|路人`

#### Scenario: a tag is moved

- **WHEN** a record has the tag `人物|小明`, the tag is moved into `朋友`, and the tag list is saved
- **THEN** the record has the tag `朋友|小明`

#### Scenario: a tag is merged into another that the record also carries

- **WHEN** one record has the tags `地點|京都`, `人物|小明`, `朋友|阿明`, another has the tags `朋友|阿明`, `人物|小明`, the tag `人物|小明` is merged into `朋友|阿明`, and the tag list is saved
- **THEN** the first record has the tags `地點|京都`, `朋友|阿明`, and the second has the tag `朋友|阿明`

#### Scenario: a record writes the tag another way

- **WHEN** a record has the tag `类型|cosplay`, the tag list has the tag `類型|Cosplay`, that tag is renamed to `角色扮演`, and the tag list is saved
- **THEN** the record has the tag `類型|角色扮演`

#### Scenario: a tag the tag list does not have

- **WHEN** a record has the tags `角色|原神|胡桃` and `角色|原神|新角色`, the tag list has the tag `角色|原神|胡桃` and no `角色|原神|新角色`, the category `角色|原神` is renamed to `Genshin`, and the tag list is saved
- **THEN** the record has the tags `角色|Genshin|胡桃` and `角色|原神|新角色`

#### Scenario: a change is applied once

- **WHEN** the tag `人物|家人` is renamed to `親人` and the tag list is saved, a tag `家人` is then added to `人物` and the tag list is saved, `旅行/IMG_0003.jpg` gets the tag `人物|家人`, a tag `朋友` is then added to `人物`, and the tag list is saved
- **THEN** the record of `旅行/IMG_0003.jpg` has the tag `人物|家人`
- **AND** this holds whether each change is made to the tag list that was saved before or to the one the library has after the save

#### Scenario: two changes before one save

- **WHEN** a record has the tag `分級|限制級`, the tag is renamed to `R18`, the category `分級` is then moved into `其他`, and the tag list is saved once
- **THEN** the record has the tag `其他|分級|R18`, and the device's log holds one new change

#### Scenario: a name that is given away in the same save

- **WHEN** one record has the tag `人物|朋友`, another has the tag `人物|家人`, the tag `人物|家人` is renamed to `親人`, the tag `人物|朋友` is then renamed to `家人`, and the tag list is saved once
- **THEN** the first record has the tag `人物|家人`, and the second has the tag `人物|親人`

#### Scenario: a record that only a log holds

- **WHEN** another device's log holds a change that gave `旅行/IMG_0001.jpg` the tag `人物|家人` and the rating 4 at 09:00, the tag file lost that change, the library was not brought up to date since, the tag is renamed to `親人`, and the tag list is saved at 10:00
- **THEN** the record has the tag `人物|親人`, the rating 4, and the time 10:00

#### Scenario: a newer record that waits under another name

- **WHEN** a log holds a change that gave `旅行/IMG_0001.jpg` the tag `人物|家人` and the rating 3 at 09:00, the tag file holds only the record that the same photo had as `清水寺.jpg`, with the tag `人物|家人` and the rating 5, changed at 10:00, the tag is renamed to `親人`, and the tag list is saved at 11:00
- **THEN** the record of `旅行/IMG_0001.jpg` has the tag `人物|親人`, the rating 5, and the time 11:00, and the log's new line has one entry
- **AND** once the library is brought up to date, the tag file holds no other record

#### Scenario: a record whose file is missing

- **WHEN** `旅行/_photocase.json` holds a record for `不見了.jpg` that states the `size` 700 and one for `沒大小.jpg` that states no size, both with the tag `人物|家人`, `旅行` holds neither file, the tag is renamed to `親人`, and the tag list is saved
- **THEN** both records have the tag `人物|親人`, the first still states the `size` 700, and the second still states none
- **AND** the log's entry for `不見了.jpg` states the `size` 700, and the one for `沒大小.jpg` states no `size`

#### Scenario: no record carries the tag

- **WHEN** no record has the tag `人物|同事`, the tag is renamed to `同仁`, and the tag list is saved
- **THEN** no tag file changes, and the library has no log

#### Scenario: a tag file that cannot be read

- **WHEN** `旅行/_photocase.json` holds `not json`, the record of `京都/IMG_0002.jpg` has the tag `人物|家人`, the tag is renamed to `親人`, and the tag list is saved
- **THEN** the tag list is saved, and the record of `京都/IMG_0002.jpg` has the tag `人物|親人`
- **AND** the core reports `旅行/_photocase.json`, which still holds `not json`

### Requirement: RECORDS-27.1 A deleted tag leaves every record

WHEN a tag list is saved in which a tag was deleted, by itself or with a category it was in, and no earlier save applied that change, the core SHALL remove each tag that names it (TAGS-19.1) from every record of the library, and SHALL log this with what else that save changed in the records.

#### Scenario: a tag is deleted

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tags `人物|同事` and `地點|京都` and the rating 4, the tag `人物|同事` is deleted, and the tag list is saved at 10:00
- **THEN** the record has the tag `地點|京都`, the rating 4, and the time 10:00
- **AND** the device's log holds one new change, with one entry

#### Scenario: a category is deleted

- **WHEN** a record has the tags `場景|夜景`, `場景|戶外|海邊`, and `人物|家人`, the category `場景` is deleted, and the tag list is saved
- **THEN** the record has the tag `人物|家人`

#### Scenario: the tag was all the record held

- **WHEN** the record of `旅行/IMG_0001.jpg` has only the tag `人物|同事`, the tag is deleted, and the tag list is saved at 10:00
- **THEN** the photo has an empty record with the time 10:00

#### Scenario: deleted, then added again

- **WHEN** a record has the tag `分級|限制級`, the tag is deleted, a tag `限制級` is added to `分級`, and the tag list is saved
- **THEN** the record has no tags, and the tag list has the tag `分級|限制級`

### Requirement: RECORDS-28.4 A photo without a record takes its first record from what its file carries

WHEN a library is brought up to date and a photo has no record, and its file is a photo or a video by its name (Purpose), the core SHALL read the tags, title, description, rating, and source that the photo's file carries as XMP, from a JPEG, PNG, HEIC, WebP, GIF, MP4, or MOV file, SHALL keep what it read, where that is anything, as the photo's first record, with the size and the modification time of the file and the photo's identifier, and without the time of a change, and SHALL log nothing.

#### Scenario: each kind of file

- **WHEN** a library holds a JPEG, a PNG, a HEIC, a WebP, a GIF, an MP4, or a MOV file, written by exiftool with the `lr:hierarchicalSubject` `角色|原神|雷電將軍`, the `dc:subject`s `原神`, `雷電將軍`, and `海邊`, the `dc:title` `稻妻的雷`, the `dc:description` `官方插畫`, the `xmp:Rating` 4, and the `dc:source` `https://example.com/art/1`, and the library is brought up to date
- **THEN** the photo's record has the tags `角色|原神|雷電將軍` and `海邊`, the title `稻妻的雷`, the description `官方插畫`, the rating 4, and the source `https://example.com/art/1`
- **AND** the record states the size of the file, its modification time, and the photo's identifier, and no `changed`
- **AND** the library has no log

#### Scenario: a JPEG that also has IPTC keywords

- **WHEN** a JPEG file carries the `dc:title` `稻妻的雷` and the `dc:subject` `海邊` as XMP, and the IPTC keyword `沙灘` without an IPTC title
- **THEN** the photo's first record has the title `稻妻的雷` and the tag `海邊`, and no tag `沙灘`

#### Scenario: a file that carries none of them

- **WHEN** a library holds only `旅行/IMG_0001.jpg`, a JPEG file without XMP, and `筆記.txt`, and is brought up to date
- **THEN** neither has a record, and the library has no tag file

#### Scenario: a file that carries tags and is no photo by its name

- **WHEN** a library holds only `旅行/IMG_0001.jpg_original`, a JPEG file that carries tags, and is brought up to date
- **THEN** it has no record, and the library has no tag file

#### Scenario: a file inside a folder whose name starts with a dot

- **WHEN** `.隱藏/雷電將軍.jpg` and `收藏/.快取/雷電將軍.jpg` carry tags, and the library is brought up to date
- **THEN** neither folder has a tag file

#### Scenario: a library inside the library

- **WHEN** `內` is a library of its own, `內/b.jpg` and `內/_photocase/cache/thumbnails/b.jpg` carry tags, and the outer library is brought up to date
- **THEN** `內/b.jpg` has its first record, and `內/_photocase` holds no tag file at any depth

#### Scenario: the core's own folder in other letters

- **WHEN** `旅行/c.jpg`, `_PHOTOCASE/a.jpg`, and `旅行/_Photocase/b.jpg` carry tags, and the library is brought up to date
- **THEN** `旅行/c.jpg` has its first record, and the only tag file is that of `旅行`

#### Scenario: a photo that has a record

- **WHEN** `旅行/_photocase.json` holds a record for `IMG_0001.jpg` with the rating 2, changed at 09:00, the file carries the `xmp:Rating` 4 and a title, and the library is brought up to date
- **THEN** the record has the rating 2, no title, and the time 09:00

#### Scenario: a record that was cleared

- **WHEN** a photo took its first record from its file, everything recorded for it is then cleared, and the library is brought up to date again
- **THEN** the photo's record is still empty

#### Scenario: a file that takes the record of a file that went missing

- **WHEN** the record of `IMG_0001.jpg` states the `size` of a JPEG file that carries the `dc:title` `稻妻的雷`, has the title `清水寺`, the folder holds that file under the name `京都.jpg` and no `IMG_0001.jpg`, and the library is brought up to date
- **THEN** the record of `京都.jpg` has the title `清水寺`

#### Scenario: any later change is newer

- **WHEN** a photo took its first record from its file, and a log holds a change that gave the photo the rating 1 at 2020-01-01 00:00:00.000 UTC
- **THEN** bringing the library up to date gives the record the rating 1 and that time, and it keeps everything else that the file carries (RECORDS-39.2, RECORDS-61.1)

### Requirement: RECORDS-29.1 An `.xmp` file beside a photo comes before the photo's own file

WHERE a file in the photo's folder has the photo's name with `.xmp`, in any case, in the place of its extension, and carries tags, a title, a description, a rating, or a source as XMP, the core SHALL read the photo's first record from that file, from the first of them in the order of the code points of their names where the folder holds more than one, and not from the photo's file.

#### Scenario: a format that carries nothing itself

- **WHEN** a library holds `IMG_0002.CR2` and, beside it, `IMG_0002.xmp`, which Lightroom wrote with the tag `地點|京都` and the rating 3, and is brought up to date
- **THEN** the record of `IMG_0002.CR2` has the tag `地點|京都` and the rating 3
- **AND** `IMG_0002.xmp` has no record

#### Scenario: `.XMP` in capitals, and a name written another way

- **WHEN** `IMG_0002.CR2` has beside it `IMG_0002.XMP`, which carries the tag `地點|京都` and the rating 3, and `IMG_0003.CR2` has beside it `img_0003.xmp`, which carries the rating 5
- **THEN** the record of `IMG_0002.CR2` has the tag `地點|京都` and the rating 3, and `IMG_0003.CR2` has no record

#### Scenario: both carry something

- **WHEN** `IMG_0001.jpg` carries the title `稻妻的雷`, the rating 4, and tags, and `IMG_0001.xmp` beside it carries only the rating 2
- **THEN** the record of `IMG_0001.jpg` has the rating 2, no title, and no tags

#### Scenario: an `.xmp` file written by exiftool

- **WHEN** `影片.mkv` has beside it `影片.xmp`, which exiftool wrote, with `'` around its attributes, with the `lr:hierarchicalSubject` `角色|原神|雷電將軍`, the `dc:title` `稻妻的雷`, and the `xmp:Rating` 4
- **THEN** the record of `影片.mkv` has the tag `角色|原神|雷電將軍`, the title `稻妻的雷`, and the rating 4

#### Scenario: an `.xmp` file that carries nothing

- **WHEN** `IMG_0001.jpg` carries the title `稻妻的雷`, and `IMG_0001.xmp` beside it holds XMP without any of the five, or holds `not xmp`
- **THEN** the record of `IMG_0001.jpg` has the title `稻妻的雷`

### Requirement: RECORDS-30.1 How the core reads what a file carries

WHEN the core reads a first record, the core SHALL read the file's XMP and nothing else that the file carries, and SHALL take the title from `dc:title`, the description from `dc:description`, and the source from `dc:source`, each without the white space around it, the rating from `xmp:Rating` as the whole number at or below it, 5 where that is above 5 and 0 where it is below 1, and as tags each `lr:hierarchicalSubject`, as a path whose names have no white space around them and are not empty, followed by each `dc:subject` that is not a name in one of those paths.

#### Scenario: subjects that the paths cover

- **WHEN** a file carries the `lr:hierarchicalSubject`s `角色|原神|雷電將軍` and `地點|京都`, and the `dc:subject`s `原神`, `雷電將軍`, `京都`, `海邊`, and `夜景`
- **THEN** the first record's tags are `角色|原神|雷電將軍`, `地點|京都`, `海邊`, `夜景`, in this order

#### Scenario: a name that begins with a joining character

- **WHEN** a file carries the `lr:hierarchicalSubject` `私人|🏽`, whose second name is a skin tone alone, and the `dc:subject` `私人`
- **THEN** the first record's tag is `私人|🏽`, which is in the category `私人`

#### Scenario: ratings

- **WHEN** a file carries the `xmp:Rating` `3.7`, `7`, or `5`
- **THEN** the first record's rating is 3, 5, or 5

#### Scenario: a rating below 1

- **WHEN** a file carries the `xmp:Rating` `-1`, `0`, or `0.5`, and the title `封面`
- **THEN** the first record's rating is 0, and its title is `封面`

#### Scenario: white space

- **WHEN** a file carries the `dc:title` ` 稻妻的雷 ` and the `dc:source` ` 官網 `, each with a space on each side, a `dc:description` of three spaces, and the `lr:hierarchicalSubject` ` 角色 | 原神 ||雷電將軍`
- **THEN** the first record's title is `稻妻的雷`, its source is `官網`, its description is empty, and its tag is `角色|原神|雷電將軍`

#### Scenario: nothing is left

- **WHEN** a file carries only the `xmp:Rating` `-1` and a `dc:title` of three spaces
- **THEN** the photo has no record, and its folder has no tag file

### Requirement: RECORDS-31.2 A bare name read from a file becomes the full path of the one tag that has it

WHEN a tag read for a first record is one name, the core SHALL record the path of the one tag of the tag list that has that name (TAGS-5.1), or of the first of several that are all restricted, as the tag list writes it, or, where no tag of the tag list has it, that of the last of the restricted tags that have it, of one that this update stops restricting only where no other has it, and SHALL otherwise record the name as it was read.

#### Scenario: one tag has the name

- **WHEN** the tag list has the tags `場景|海邊` and `角色|原神|雷電將軍`, and a file carries the `lr:hierarchicalSubject` `角色|原神|雷電將軍` and the `dc:subject`s `原神`, `雷電將軍`, and `海邊`
- **THEN** the first record's tags are `角色|原神|雷電將軍` and `場景|海邊`

#### Scenario: the name is written another way

- **WHEN** the tag list has the tag `類型|Cosplay`, and a file carries the `dc:subject` `ｃｏｓｐｌａｙ`
- **THEN** the first record's tag is `類型|Cosplay`

#### Scenario: two tags have the name

- **WHEN** the tag list has the tags `場景|海邊`, `主題|海邊`, and `場景|夜景`, and a file carries the `dc:subject`s `海邊` and `夜景`
- **THEN** the first record's tags are `海邊` and `場景|夜景`
- **AND** they are `場景|海邊` and `場景|夜景` where `場景` and `主題|海邊` are restricted, since the photo is private whichever it has

#### Scenario: no tag has the name

- **WHEN** the tag list has the category `海邊`, no tag of that name, and the tag `場景|山`, and a file carries the `dc:subject`s `海邊`, `夜景`, and `山`
- **THEN** the first record's tags are `海邊`, `夜景`, and `場景|山`

#### Scenario: a restricted tag that the tag list lacks

- **WHEN** `分級|限制級` is restricted, the tag list has only the tag `場景|山`, or the library has no tag list, and a file carries the `dc:subject`s `限制級` and `夜景`
- **THEN** the first record's tags are `分級|限制級` and `夜景`

#### Scenario: a tag that another device has just restricted

- **WHEN** no tag of the tag list is `限制級`, a device opens the library, another device then restricts `分級|限制級`, a file carries the `dc:subject` `限制級`, and the first device brings the library up to date, or opens it again before that
- **THEN** the first record's tag is `分級|限制級`

#### Scenario: a restricted tag that has two names

- **WHEN** the category of the restricted tag `分級|限制級` was renamed to `Rating`, the library then lost its tag list, and a file carries the `dc:subject` `限制級`
- **THEN** the first record's tag is `Rating|限制級`, which is restricted as the older name is

#### Scenario: a tag outside every category

- **WHEN** the tag list has the tag `Cosplay` at the top level and no other of that name, and a file carries the `dc:subject` `cosplay`
- **THEN** the first record's tag is `Cosplay`

#### Scenario: a path of two names

- **WHEN** the tag list has the tags `主題|場景|海邊` and `場景|夜景`, and a file carries the `lr:hierarchicalSubject` `場景|海邊` and the `dc:subject` `夜景`
- **THEN** the first record's tags are `場景|海邊` and `場景|夜景`

### Requirement: RECORDS-32.2 A photo that is not downloaded is not read, and an `.xmp` file is fetched

IF the file that a photo's first record would be read from (RECORDS-29.1) is in a cloud drive and not downloaded, THEN the core SHALL have the drive fetch it where it is an `.xmp` file, SHALL NOT read or download it where it is the photo, and SHALL leave the photo without a record, and go on with everything else, until it can read that file.

#### Scenario: a photo that is not downloaded

- **WHEN** `旅行/IMG_0001.jpg` carries tags, is in a cloud drive and not downloaded, and the library is brought up to date
- **THEN** the photo has no record
- **AND** once the file is downloaded and the library is brought up to date again, the photo has its first record

#### Scenario: the `.xmp` file is downloaded and the photo is not

- **WHEN** `IMG_0002.CR2` is not downloaded, and `IMG_0002.xmp` beside it is downloaded and carries the tag `地點|京都`
- **THEN** the record of `IMG_0002.CR2` has the tag `地點|京都`

#### Scenario: the `.xmp` file is not downloaded

- **WHEN** `IMG_0001.jpg`, `IMG_0002.jpg`, and `IMG_0003.jpg` are downloaded and carry the title `稻妻的雷`, the `.xmp` files beside them carry the ratings 2, 3, and 5 and are not downloaded, the drive cannot fetch `IMG_0002.xmp`, `IMG_0003.jpg` has a record with the rating 1, and the library is brought up to date
- **THEN** the record of `IMG_0001.jpg` has the rating 2 and no title, `IMG_0002.jpg` has no record, `IMG_0003.jpg` has the rating 1, `IMG_0003.xmp` was not read, and nothing is reported
- **AND** once the drive can fetch `IMG_0002.xmp` and the library is brought up to date again, the record of `IMG_0002.jpg` has the rating 3 and no title

### Requirement: RECORDS-33.1 (manual) Bringing a library up to date downloads no photo

WHILE a library in iCloud Drive or in Google Drive holds photos that are not downloaded, the core SHALL NOT download any of them when the library is brought up to date.

#### Scenario: a library whose photos are in the cloud

- **WHEN** a library in iCloud Drive, and one in Google Drive, holds photos that carry tags and are not downloaded, and each library is brought up to date on a Mac
- **THEN** every such photo is still not downloaded, and has no record

### Requirement: RECORDS-34.1 A library opened without a device changes no record

IF a library was opened without naming a device, THEN the core SHALL refuse, through that library, a change to records, an undo, and a save of a tag list that would change a record, SHALL write nothing, and SHALL still read records and bring the library up to date.

#### Scenario: a library opened without a device

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `人物|家人`, the folder is opened without naming a device, and through that library the photo is given a rating, a logged change is undone, or the tag `人物|家人` is renamed and the tag list saved
- **THEN** the core refuses each, and no file of the library changes
- **AND** the library reads the record of `旅行/IMG_0001.jpg`
- **AND** bringing it up to date gives `旅行/IMG_0002.jpg` the values of a change that a log holds and the tag file lost

#### Scenario: a tag list whose change no record carries

- **WHEN** no record has the tag `人物|同事`, the folder is opened without naming a device, the tag is renamed to `同仁`, and the tag list is saved
- **THEN** the tag list is saved

### Requirement: RECORDS-35.1 The core lists the changes that the logs hold

The core SHALL list the changes that the logs of every device hold, in the order of their times, those of the same time in the order of the code points of the devices' identifiers and then of the lines of the log, each with the identifier and the name of the device that logged it, its `id`, its time, the `id` of the change it undoes, what it did to the restricted tags (LIBRARY-22.3), and for each of its records the photo, the size, the time it gave the record, and the values from before and after.

#### Scenario: the logs of two devices

- **WHEN** the `MacBook`'s log holds the change `m0` of 2026-12-19 23:00 UTC, and of 2026-12-20 the change `m1` of 09:00 and the change `m2` of 11:00, which undoes `p1`, and the `iPhone`'s log holds the change `p1` of 10:00
- **THEN** the core lists `m0`, `m1`, `p1`, `m2`, in this order, with the devices `MacBook`, `MacBook`, `iPhone`, `MacBook`
- **AND** `m2` is listed with the time 11:00, as undoing `p1`, and with its one record: the photo `旅行/IMG_0001.jpg`, the size 1200, the time 11:00, a `before` with the rating 3, and an `after` with the rating 1

#### Scenario: changes of the same time

- **WHEN** the `MacBook`'s log holds the changes `m1` and `m2`, both of 09:00:00.000, in this order, and the log of the `iPhone`, whose identifier comes first, holds the change `p1` of 09:00:00.000, whose one entry states no `before` and an `after` with only the title `夜景`
- **THEN** the core lists `p1`, `m1`, `m2`, in this order
- **AND** `p1`'s record has a `before` without values and an `after` with the title `夜景`

#### Scenario: a library without logs

- **WHEN** a library has no log
- **THEN** the core lists no change

### Requirement: RECORDS-36.1 The log says which tag took the place of which

WHEN a save of a tag list replaces tags in records by others (RECORDS-26.1), or an undo takes such a change back, the core SHALL state in the line of that change (RECORDS-15.3), as `tagChanges`, each tag that it replaced in those records, with its path from before as `from` and the path of the tag that took its place as `to`, which for an undo are those of the undone change with `from` and `to` exchanged, also where a record had both tags.

#### Scenario: a tag is renamed, and that is undone

- **WHEN** a record has the tags `人物|家人` and `地點|京都`, the tag `人物|家人` is renamed to `親人`, the tag list is saved, and that change is undone
- **THEN** the line of the save has the `tagChanges` `[{"from": "人物|家人", "to": "人物|親人"}]`
- **AND** the line of the undo has the `tagChanges` `[{"from": "人物|親人", "to": "人物|家人"}]`

#### Scenario: a category is renamed

- **WHEN** a record has the tag `角色|原神|胡桃`, the category `角色|原神` is renamed to `Genshin`, and the tag list is saved
- **THEN** the line has the `tagChanges` `[{"from": "角色|原神|胡桃", "to": "角色|Genshin|胡桃"}]`

#### Scenario: several changes in one save

- **WHEN** a record has the tags `分級|限制級` and `人物|同事`, another has the tag `分級|R18`, which the tag list does not have, none has the tag `地點|京都`, the tag `分級|限制級` is renamed to `R18`, the category `分級` is moved into `其他`, the tag `人物|同事` is deleted, the tag `地點|京都` is renamed to `奈良`, and the tag list is saved once
- **THEN** the line's `tagChanges` hold `{"from": "分級|限制級", "to": "其他|分級|R18"}` and `{"from": "分級|R18", "to": "其他|分級|R18"}`, in any order, and nothing else

#### Scenario: a record with both tags of a merge

- **WHEN** a record has the tags `分級|限制級` and `分級|成人`, the tag `分級|限制級` is merged into `分級|成人`, the tag list is saved, and that change is undone
- **THEN** the line of the save has the `tagChanges` `[{"from": "分級|限制級", "to": "分級|成人"}]`
- **AND** the line of the undo has the `tagChanges` `[{"from": "分級|成人", "to": "分級|限制級"}]`

#### Scenario: an undo that leaves a record

- **WHEN** one record has the tag `人物|家人` and another the tag `地點|京都`, one save of the tag list renames them to `人物|親人` and `地點|奈良`, the second record then loses its tag, and that save is undone
- **THEN** the undo leaves the second record (RECORDS-21.3), and its line has the `tagChanges` `[{"from": "人物|親人", "to": "人物|家人"}]`

#### Scenario: a tag that a record writes another way

- **WHEN** a record has the tag `分級|限制级`, the tag list has the tag `分級|限制級`, that tag is renamed to `R18`, the tag list is saved, and that change is undone
- **THEN** the line of the save has one entry in `tagChanges`, with one of the two ways to write that tag (TAGS-5.1) as `from`, and `分級|R18` as `to`
- **AND** the line of the undo has one entry, with `from` and `to` exchanged

#### Scenario: a tag that a person replaced

- **WHEN** a person replaces the tag `地點|京都` of a photo by `地點|奈良`
- **THEN** the line in the log has no `tagChanges`

### Requirement: RECORDS-37.1 A record that another program changes during a change is reported

IF another program changes a record after the core has read its tag file for a change to that record and before the core replaces that file, THEN the core SHALL report the tag file as changed meanwhile, SHALL leave it as the other program wrote it, and SHALL keep the change in the device's log, from which it is applied when the library is brought up to date (RECORDS-18.3).

#### Scenario: a rating given by two programs

- **WHEN** the record of `旅行/IMG_0001.jpg` has the rating 2, changed at 08:00, the photo gets the rating 5 at 09:00, and while that change is made another program gives the record the rating 3 and the time 08:30
- **THEN** the core reports `旅行/_photocase.json` as changed meanwhile, the record has the rating 3 and the time 08:30, and the device's log holds the change to the rating 5
- **AND** once the library is brought up to date, the record has the rating 5 and the time 09:00

### Requirement: RECORDS-38.1 A run logs every move before it makes the first

WHEN a run or its undo moves files, the core SHALL state in its one line of the log (RECORDS-15.3), as `moves`, for each of these files, item by item and the main file first, its `folder`, `filename`, and `size`, the time it was last modified, cut to whole seconds, as `modified`, the photo's identifier as `photo`, with `copies` (Purpose), its new folder and filename as `toFolder` and `toFilename`, and as `record` its record as the tag file holds it, with every field, where it has one, SHALL name a photo that it moves by its new place in `records`, SHALL have that line on the disk before it changes any other file or folder, and SHALL list the moves with the change (RECORDS-35.1).

#### Scenario: a Live Photo that is moved, renamed, and rated

- **WHEN** `匯入` holds `IMG_0001.HEIC`, a file of 1,200 bytes last modified at 2026-08-14 15:30:05.250 UTC, and `IMG_0001.MOV`, one of 900 bytes, the record of the first states the `size` 1200, the tag `地點|京都`, `"x-agent": {"run": 3}`, and the `changed` `2026-12-20T08:00:00.000Z`, and a run of the `MacBook` at 2026-12-20 10:00:00.000 UTC moves the item to `旅行` under the name `海邊` and gives it the rating 5
- **THEN** the `MacBook`'s log has one line, with an `id`, the `device` `MacBook`, the `time` `2026-12-20T10:00:00.000Z`, and two `moves`
- **AND** the first has the `folder` `匯入`, the `filename` `IMG_0001.HEIC`, the `size` 1200, the `modified` `2026-08-14T15:30:05.000Z`, the `photo` `匯入/IMG_0001.HEIC/1200/2026-08-14T15:30:05.000Z`, the `toFolder` `旅行`, the `toFilename` `海邊.HEIC`, and as `record` the whole record from before the run, with its `x-agent`
- **AND** the second is that of `IMG_0001.MOV` to `海邊.MOV`, without a `record`
- **AND** the line's `records` has one entry, with the `folder` `旅行`, the `filename` `海邊.HEIC`, the `size` 1200, the `modified` `2026-08-14T15:30:05.000Z`, the same `photo`, the `changed` `2026-12-20T10:00:00.000Z`, a `before` with the tag, and an `after` with the tag and the rating 5
- **AND** the core lists that change with these moves

#### Scenario: a run that only moves

- **WHEN** a run moves `IMG_0001.jpg`, whose record has the rating 4, to `旅行`, gives it no value, and gives `封面.png`, which it does not move, the title `封面`
- **THEN** its line has one move, that of `IMG_0001.jpg`, and one entry in `records`, that of `封面.png`

#### Scenario: the undo of a run

- **WHEN** that run is undone
- **THEN** the log has a second line, with the `id` of the first as `undoes`, and with one move, from `旅行/IMG_0001.jpg` to `IMG_0001.jpg` in the library's folder

#### Scenario: the log comes first

- **WHEN** a run or its undo is about to make its first change to another file or folder than the log
- **THEN** the log file already holds the whole line

### Requirement: RECORDS-45.1 Bringing a library up to date starts over where a record changes meanwhile

IF another program changes a record, or takes its tag file away, after the core has read that file to bring the library up to date and before the core writes that record, THEN the core SHALL leave the file as the other program left it and SHALL start over from the beginning, with what the files then hold, and where the same happens once more, SHALL stop and report the tag file as changed meanwhile.

#### Scenario: a tag given meanwhile

- **WHEN** the record of `旅行/IMG_0001.jpg` has the rating 2, changed at 08:00, the `iPhone`'s log holds a change of 09:00 to the rating 5, the library is brought up to date, by itself or in a refresh, and while it is, another program gives the record the tag `地點|京都` and the time 08:30
- **THEN** nothing is reported, and the record has the tag `地點|京都`, the rating 5, and the time 09:00

#### Scenario: a tag file that goes meanwhile

- **WHEN** the same happens, but the other program removes `旅行/_photocase.json` instead
- **THEN** nothing is reported, and the record has the rating 5

#### Scenario: a record that changes each time

- **WHEN** the same happens, and the other program gives the record another tag each time that the core has read it
- **THEN** the core reports `旅行/_photocase.json` as changed meanwhile, and the record has the second tag and the rating 2
- **AND** once the library is brought up to date and nobody changes the record meanwhile, it has the second tag and the rating 5

### Requirement: RECORDS-39.2 A tag stays until a change takes it off

WHERE a logged change gave the newest that the library holds for a photo its time (RECORDS-18.3), the core SHALL keep with it, after its own tags and in the order in which the photo got them, each tag that this change, or one of several that gave it this time, states neither in its `before` nor in its `after`, and that the logged changes about the photo leave with it, taken in the order of the times that they gave its record, and those of one time in the order of RECORDS-18.3: before the first of them it has the tags of that change's `before` and of every older record, and each of them gives it the tags that only its `after` states, and those that it states in both and no change before it states, and takes off those that only its `before` states.

#### Scenario: a device that has not heard of a tag

- **WHEN** the `iPhone` gives `匯入/IMG_0001.jpg` the tag `分級|限制級` at 09:55, the `MacBook`, which has not heard of this, gives it the rating 5 at 10:00, where it is or in a run that moves it to `旅行`, both devices have synced since, and the library is brought up to date
- **THEN** the photo's record has the tag, the rating 5, and the time 10:00

#### Scenario: a tag from before the first change in the logs

- **WHEN** another program wrote the record of a photo, with the tag `分級|限制級`, the `MacBook` gives the photo the rating 5 at 10:00, the `iPhone`, to which the cloud drive has not brought the record yet, gives it the title `清水寺` at 10:05, both devices have synced since, and the library is brought up to date
- **THEN** the photo's record has the tag, the title, the rating 5, and the time 10:05

#### Scenario: a change at the new place, before the log has come

- **WHEN** a run of the `MacBook` moved `匯入/IMG_0001.jpg` to `旅行` with the tag `分級|限制級` and the title `清水寺` at 10:00, the `iPhone` has the photo there, but neither the log nor the tag file, and gives it the rating 4 at 10:05, both devices have synced since, and the library is brought up to date
- **THEN** the photo's record has the tag, the title, the rating 4, and the time 10:05

#### Scenario: a tag that is taken off

- **WHEN** a photo got the tag `分級|限制級` at 09:55 and the rating 5 at 10:00 from two devices, as in the first scenario, somebody then takes the tag off at 11:00, and the library is brought up to date, once and again
- **THEN** the record has the rating 5 and no tag
- **AND** when it then gets the title `夜景` at 12:00, it still has no tag

#### Scenario: a tag that an undo gave back by a clock that is behind

- **WHEN** a photo got the tag `分級|限制級` at 09:00, the `MacBook` takes it off at 10:00, the `iPhone`, whose clock is behind, undoes this at 09:58, another device, which has heard of none of this, gives the photo the rating 4 at 10:05, all have synced since, and the library is brought up to date
- **THEN** the record has the tag, the rating 4, and the time 10:05

#### Scenario: a tag that somebody takes out of the tag file

- **WHEN** a photo got the tag `分級|限制級` at 09:00 and the rating 5 at 10:00, somebody then takes the tag out of its record in the tag file by hand and leaves the time, and the library is brought up to date
- **THEN** the record has the rating 5 and no tag, since the newest change knew of the tag

#### Scenario: a tag that a device passes on after another has taken it off

- **WHEN** a photo has the tags `地點|京都` and `場景|夜景`, the `MacBook` takes `地點|京都` off at 10:00, the `iPhone`, which has not heard of this, gives the photo the rating 4 at 10:05, the `MacBook`, which has not heard of that, gives it the title `清水寺` at 10:10, both devices have synced since, and the library is brought up to date
- **THEN** the record has the tag `場景|夜景`, the title, the rating 4, and the time 10:10, and no tag `地點|京都`

#### Scenario: a tag that two devices replaced

- **WHEN** a photo has the tag `地點|京都`, the `MacBook` replaces it by `地點|奈良` at 10:00 and adds `場景|夜景` at 10:01, the `iPhone`, which has not heard of this, replaces it by `地點|大阪` at 10:05, and the library is brought up to date
- **THEN** the record has the tags `地點|大阪`, `地點|奈良`, and `場景|夜景`, in this order

#### Scenario: two changes that gave the record one time

- **WHEN** the record of a photo has the rating 1 and the time 09:05, from a device whose clock is ahead, the `iPhone` gives the photo the tag `分級|限制級` at 09:00, the `MacBook`, which has not heard of this, gives it the rating 4 at 09:01, so that the record gets the time 09:05:00.001 from each of them, the cloud drive keeps the tag file of one of the two, both logs have come, and the library is brought up to date
- **THEN** the record has the tag and the rating 4, whichever tag file was kept

#### Scenario: a tag that a photo got under another name

- **WHEN** the `MacBook` moves `匯入/IMG_0001.jpg` to `旅行` in Finder and gives it the rating 4 there, the `iPhone`, which has not heard of this, gives it the tag `分級|限制級` at its old place, then hears of it and gives the photo the title `清水寺`, another program changes the photo on the `MacBook`, which still has heard of nothing and gives it the tag `地點|京都`, both devices have synced since, and the library is brought up to date
- **THEN** the photo's record has both tags, the title, and the rating, although nothing says any more that the two names are one photo's (step 6)

#### Scenario: a newer record that was written by hand

- **WHEN** a log holds a change that gave a photo the tag `地點|京都` at 09:00, and another program writes a record of it with the time 10:00 and without a tag into the tag file
- **THEN** the record has no tag once the library is brought up to date

### Requirement: RECORDS-64.1 A tag that was taken off does not come back with a change that only found it

WHERE a logged change gave the newest that the library holds for a photo its time (RECORDS-18.3), WHEN the library is brought up to date, the core SHALL leave out of this record each tag that this change, or one of several that gave it this time, only found, and that was taken off wherever the photo had it from: from each line that gave it the tag, and from another program or the photo, for each time at which a `before` has it from there (Purpose). A line takes a tag off from where its `before` has it. Where such a tag was taken off from where the change had found it, but not from everywhere, and this record lacks it, the core SHALL put it in again, after the others: a device can have left it out before it had heard of all.

#### Scenario: a tag that one device takes off

- **WHEN** a photo has the tag `場景|夜景` and got the restricted tag `限制級` from the `MacBook` at 09:00, the `MacBook` takes this one off at 10:00, or undoes the change that gave it, the `iPhone`, which has not heard of that, gives the photo the rating 4 at 10:05 and the title `清水寺` at 10:06, both devices have synced since, and each of them brings the library up to date
- **THEN** on both, the record has the tag `場景|夜景` alone, the rating, the title, and the time 10:06, whichever of the two tag files the cloud drive has kept, and no log has a new line
- **AND** it is the same for a tag that is not restricted, where another program wrote the tag into the record, or the photo carries it, and where both changes get one time, since the clock that gave the tag was ahead

#### Scenario: a tag that gets another name in the tag list

- **WHEN** a photo has the tags `地點|京都` and `限制級`, which is restricted, a save of the tag list on the `MacBook` at 10:00 renames `限制級` to `成人`, moves it to `場景`, merges it into `地點|大阪`, or deletes it, the `iPhone`, which has not heard of this, gives the photo the rating 4 at 10:05, both devices have synced since, and the library is brought up to date
- **THEN** the record has `地點|京都`, the tag that took the place of `限制級`, if there is one, the rating, and the time 10:05
- **AND** `限制級` is still a restricted tag, and so is the one that took its place (LIBRARY-32.1)

#### Scenario: a tag that two devices gave

- **WHEN** the `iPhone` gives a photo the tag `限制級` at 09:50, the `MacBook`, which has not heard of this, gives it the same tag at 09:55 and takes it off at 10:05, or undoes its change, the `iPhone`, which has heard of nothing, gives the photo the rating 4 at 10:10, both devices have synced since, and the library is brought up to date
- **THEN** the record has the tag, the rating, and the time 10:10

#### Scenario: a tag that the photo gets back

- **WHEN** a photo got the tag `限制級` from the `MacBook` at 09:00, the `MacBook` takes it off at 10:00, and at 10:02 undoes that or gives the photo the tag again, the `iPhone`, which has heard of neither, gives the photo the rating 4 at 10:05, both devices have synced since, and the library is brought up to date
- **THEN** the record has the tag, the rating, and the time 10:05
- **AND** it is the same where the cloud drive brings the `iPhone` the log of the `MacBook` first as it was at 10:01, and the library is brought up to date there before the rest comes
- **AND** where the `MacBook` gives it the rating instead, and somebody then takes the tag out of the record in the tag file by hand and leaves the time, the record has no tag once the library is brought up to date

#### Scenario: a tag that an undo gives back after two devices took it off

- **WHEN** a photo got the tag `限制級` from the `MacBook` at 09:00, the `MacBook` takes it off at 10:00, the `iPhone`, which has not heard of that, takes it off at 10:05, then hears of it and undoes its own change at 10:20, both devices sync, and the `MacBook` gives the photo the rating 4 at 11:00
- **THEN** the record has the tag, before the rating and with it
- **AND** where the `MacBook` then takes the tag off at 11:30, the `iPhone`, which has not heard of that, gives the photo the title `清水寺` at 11:35, and both devices have synced since, the record has the rating, the title, and no tag

#### Scenario: a tag that another program gives back

- **WHEN** a photo got the tag `限制級` from the `MacBook` at 09:00, lost it at 10:00, and got the rating 4 at 10:30, another program then writes the tag into its record, with the time 11:00 or the one that is there, the `MacBook` gives the photo the title `清水寺` at 12:00, the `iPhone`, which has heard of nothing since 09:00, gives it the description `京都` at 12:05, both devices have synced since, and the library is brought up to date
- **THEN** the record has the tag, the rating, the title, the description, and the time 12:05

#### Scenario: a tag whose log is still on its way

- **WHEN** a photo got the tag `限制級` from the `MacBook` at 09:00, the `iPhone` takes it off at 09:30, both devices sync, the `iPhone` gives the photo the tag again at 10:00, the `MacBook`, which has not heard of that, gives it the rating 4 at 10:05, the `iPhone` hears of the rating, and the cloud drive brings the `MacBook` the tag file of the `iPhone`, but not its log
- **THEN** the record has the tag, the rating, and the time 10:05 once the library is brought up to date, and also after the log has come
- **AND** it is the same where both devices had given the photo the title `清水寺` before that, without having heard of each other

### Requirement: RECORDS-40.1 The name from before the first run that renamed a photo is kept

WHILE an item has, through runs, another name than before the first of them, the core SHALL state in the record of its main file, as `originalFilename`, the filename that its main file had then, also where a newer record comes without it (RECORDS-18.3), SHALL make a record for this, without a time, where the file has none, SHALL take a photo whose record states nothing else for one without a record where it chooses the record of the photo (RECORDS-13.1, RECORDS-18.3), reads first records (RECORDS-28.4), says what is known of a record (PHOTOLIST-6.4, PHOTOLIST-37.3), and checks a plan (ORGANIZE-2.1), and SHALL state no `originalFilename`, and keep no record that states nothing else, once the item has its first name again.

#### Scenario: renamed twice

- **WHEN** a run renames `IMG_0001.HEIC`, whose record has the rating 4 and the time 08:00, to `2026-08-14 海邊 IMG_0001.HEIC`, and another renames it to `2026-08-14 夕陽 IMG_0001.HEIC`
- **THEN** after each of them its record has the `originalFilename` `IMG_0001.HEIC`, the rating 4, and the time 08:00

#### Scenario: a name that only got a number

- **WHEN** a run moves `IMG_0001.jpg` to `旅行`, where it becomes `IMG_0001 (2).jpg`, and moves `IMG_0002.jpg` there under its own name
- **THEN** the record of the first has the `originalFilename` `IMG_0001.jpg`, and the second has no record

#### Scenario: a photo without a record that is not downloaded

- **WHEN** a run renames `IMG_0003.jpg`, which carries the title `稻妻的雷`, is not downloaded, and has no record, to `海邊.jpg`
- **THEN** its record has the `originalFilename` `IMG_0003.jpg`, the size of the file, no value, and no time, and a plan that gives the photo a rating is refused (ORGANIZE-2.1)
- **AND** once the photo is downloaded and the library is brought up to date, the record also has that title

#### Scenario: a photo whose `.xmp` file the drive cannot fetch

- **WHEN** a library restricts `分級|限制級`, `a.png` has no record, `a.xmp` beside it carries this tag and is not downloaded, the drive cannot fetch it, and a run renames the item to `海邊`
- **THEN** after a refresh the record of `海邊.png` is not known (PHOTOLIST-6.4), so that the photo is left out while restricted items are hidden (SEARCH-16.2), and a plan that gives it a rating is refused, also with restricted photos asked for (ORGANIZE-2.1)
- **AND** once the drive can fetch `海邊.xmp` and the library is refreshed, the photo has the tag, and its record the `originalFilename` `a.png`

#### Scenario: a run that is undone

- **WHEN** the first of two runs named `IMG_0001.HEIC`, which has the rating 4, `海邊.HEIC`, and `IMG_0004.jpg`, which has no record and carries nothing, `夜景.jpg`, the second named the first photo `夕陽.HEIC`, and the second is undone, and then the first
- **THEN** after the first undo the record of `海邊.HEIC` still has the `originalFilename` `IMG_0001.HEIC`
- **AND** after the second the record of `IMG_0001.HEIC` has the rating 4 and no `originalFilename`, and `IMG_0004.jpg` has no record

#### Scenario: photos that only got a name

- **WHEN** a library restricts `分級|限制級`, a run renames two photos that have no record and carry nothing, the library is refreshed, the run is undone, and the library is refreshed twice
- **THEN** each time the two are known to have no record (PHOTOLIST-6.4), so that they are shown while restricted items are hidden (SEARCH-16.2)
- **AND** it is the same where the folder's `_photocase.json` is removed instead of the undo

#### Scenario: a copy of a photo that only got a name

- **WHEN** a run named `a.png`, which has no record and carries nothing, `海邊.png`, somebody copies it to `b.png` and renames it to `c.png`, and a plan gives `b.png` the rating 5
- **THEN** the run is done, though the record with the first name could be that of either (RECORDS-25.4)

#### Scenario: a record without a time that comes after the name

- **WHEN** a library restricts `分級|限制級`, a run moved `匯入/a.png`, which has no record and carries nothing, to `旅行` as `海邊.png`, the cloud drive then brings a tag file of `匯入` whose record of `a.png` has this tag and states no time, as another program can write it, or keeps another version of the tag file of `旅行` with such a record of `海邊.png`, and the library is refreshed
- **THEN** `旅行/海邊.png` has the tag, and its record the `originalFilename` `a.png`

#### Scenario: a newer record without the name

- **WHEN** a run renamed `IMG_0001.jpg` to `海邊.jpg`, the cloud drive then replaces the tag file with one whose record of `海邊.jpg` has only the rating 3, changed later, and the library is brought up to date
- **THEN** the record has the rating 3 and the `originalFilename` `IMG_0001.jpg`

### Requirement: RECORDS-41.1 A copy that came with a record keeps one

WHEN a library is brought up to date and a file that is no other photo fits the record at its place, but the photo that this record states is another file (Purpose), the core SHALL give this file a record of its own, with an identifier of its own, the values and the time that the record at its place has, and the tags that either photo's record has.

#### Scenario: a folder that is copied

- **WHEN** `旅行/IMG_0001.jpg` has the tag `分級|限制級`, the folder is copied to `備份` in Finder with its tag file, `旅行/IMG_0001.jpg` gets the rating 5, and the library is brought up to date
- **THEN** both photos have the tag, only `旅行/IMG_0001.jpg` has the rating 5, and their records state two identifiers: that in `備份`, whose path comes first, the one from before, and the other a new one, which is the same with `/2` after it
- **AND** when `備份/IMG_0001.jpg` then gets the rating 1, that of `旅行/IMG_0001.jpg` is still 5
- **AND** it is the same where the copy is called `複本`, which comes after `旅行`, but the new identifier is then that of the copy, with its path in `複本` and no number

#### Scenario: a folder that is copied, and a device that has not heard of it

- **WHEN** `旅行/IMG_0001.jpg` gets the rating 4 at 09:00, the folder is copied to `備份` in Finder with its tag file, the `iPhone`, which has not heard of this, gives `旅行/IMG_0001.jpg` the tag `分級|限制級` at 10:00, its log has come and its tag file has not, and the library is brought up to date
- **THEN** both photos have the tag and the rating 4, since nobody can say which of them the `iPhone` had, the one in `備份` with the time 10:00 and the other with 09:00
- **AND** where the copy is called `複本`, it is the one with the time 09:00

### Requirement: RECORDS-42.1 What a run leaves is taken back in the log

WHEN a run or an undo has left items that its line of the log states (ORGANIZE-9.1, ORGANIZE-13.3), also where RECORDS-37.1 would keep what the line gave them, the core SHALL log at its end one more line with the `id` of the first as `undoes`, which states for each of these items the moves back of all its files but those that stay at their new place, also where somebody has taken a file elsewhere, and for its record an entry with the values that the first line gives it as `before`, and as `after` those that the photo's record would have then without that first line (RECORDS-18.3), for which a record with the time that the line gives it does not count, since the line has then been applied already, and the one from before the run does.

#### Scenario: an item that a run leaves

- **WHEN** a run of 10:00 moves `IMG_0001.jpg` to `旅行` and gives it and `封面.png`, which it does not move, the rating 5, and leaves both, because the first is locked in Finder and the second got the tag `分級|限制級` from another device meanwhile
- **THEN** the log has a second line, with the `id` of the first as `undoes`, one move from `旅行/IMG_0001.jpg` to `IMG_0001.jpg`, and two entries
- **AND** once the library is brought up to date, neither has a rating, and `封面.png` has the tag
- **AND** when a run of 11:00 moves `IMG_0001.jpg` to `旅行` without a value, it has no rating there either
- **AND** it is the same where the app has the library open and brings it up to date as soon as the run is logged
- **AND** when the run is then undone, what it did is put back, and neither of these two is reported
- **AND** where a run gave a photo a tag and moved it, and the undo of the run leaves the photo, because it is locked in Finder, the photo still has the tag

#### Scenario: a photo that is gone at its turn

- **WHEN** a run of 09:00 has moved `京都/a.jpg`, which has the title `甲`, to `匯入`, and `旅行/a.jpg`, which has the same size and modification time and the title `乙`, to `存檔`, and is undone at 10:00, just when a run of 10:01 that moves `匯入/a.jpg` to `旅行` has checked its plan
- **THEN** the core reports `匯入/a.jpg`, and the last line of the log has the `id` of the run of 10:01 as `undoes`, and one move from `旅行/a.jpg` to `匯入/a.jpg`
- **AND** once the library is brought up to date, `京都/a.jpg` has the title `甲`, and `旅行/a.jpg` the title `乙`

#### Scenario: what another device said meanwhile

- **WHEN** a run moved `IMG_0001.jpg` to `旅行` at 09:00, an iPhone that has not heard of it gives the photo the title `夜景` at 09:55, and its log and its tag files arrive just after a run of 10:00 has logged that it moves the photo to `京都` with the rating 5, and that run leaves the photo, because it was locked in Finder
- **THEN** the photo is in `旅行`, and its record has the title `夜景` and no rating, also once the library is brought up to date
- **AND** it is the same where only the iPhone's log arrives, and where the iPhone sees the photo's modification time one second later

### Requirement: RECORDS-43.2 When the tag files are left as they are

WHEN a library is brought up to date, and what this would change in the tag files is just what the core has changed in them twice already since it opened the library, or the drive cannot fetch one of the tag files that this would change, the core SHALL leave the tag files and their other versions (RECORDS-13.1) as they are, and SHALL take the records that it would have written for those of the photos, also in the photo list (PHOTOLIST-6.4).

#### Scenario: a drive that brings another device's tag file each time

- **WHEN** the app of the `MacBook` has the library open, its log holds a change that gave `匯入/IMG_0001.jpg` the tag `分級|限制級`, the cloud drive brings a tag file of `匯入` without a record, from a device that takes the photo for another one, and the library is refreshed, and this happens four times
- **THEN** the core writes the record twice and then leaves the tag file as the drive brought it, and each time the photo has the tag in the photo list
- **AND** when the photo then gets the rating 5 in the app, its record in the tag file has the tag and the rating

#### Scenario: a tag file that the drive cannot fetch

- **WHEN** the core knows what the tag files of `旅行` and `京都` hold (LIBRARY-36.1), the tag `私人|日記` in the one and `地點|京都` in the other, the `iPhone`'s log then arrives with a change that gave each photo the other's tag, the tag file of `旅行` is not downloaded, the drive cannot fetch it, and the library is refreshed
- **THEN** each photo has the other's tag in the photo list, and both tag files are as they were
- **AND** once the drive can fetch the file and the library is brought up to date, the records have these tags

#### Scenario: another version of a tag file that the drive cannot fetch

- **WHEN** the core knows what the tag file of `京都` holds, a record with the tag `地點|京都`, the cloud drive keeps another version of it in which that record changed later and has the tag `私人|日記`, the file is not downloaded, the drive cannot fetch it, and the library is refreshed
- **THEN** the photo has the tag `私人|日記` in the photo list, the tag file is as it was, and the cloud drive still keeps that version
- **AND** once the drive can fetch the file and the library is brought up to date, the record has the tag `私人|日記`, and the cloud drive keeps no other version

### Requirement: RECORDS-46.1 A photo that can be in a folder whose tag file cannot be read

WHEN a library is brought up to date, and a file in a folder whose tag file cannot be read (RECORDS-5.1) fits a photo (Purpose), the core SHALL give what the library holds for this photo to no file elsewhere that only looks like it, but only to one that is at the place of a record of the photo, where the last move about it ends, or at the last place that the logs name for it (steps 1 to 4, 7, and 8), and SHALL leave a record of the photo that has no file then where it is (RECORDS-25.4, RECORDS-48.1).

#### Scenario: a photo that is like one in that folder

- **WHEN** `秘密/b.png` gets the tag `分級|限制級` in the app, `龍/a.png`, which has the same size and modification time and no record, then comes into the library, `秘密/_photocase.json` holds `not json`, and the library is brought up to date
- **THEN** `龍/a.png` has no record, and the core reports `秘密/_photocase.json` alone
- **AND** once `秘密/_photocase.json` holds again what it did, and the library is brought up to date, `秘密/b.png` has the tag, and `龍/a.png` has no record
- **AND** where `龍/a.png` has a record of its own, with the rating 3, it has this rating and no tag, both times
- **AND** it is the same where both photos then have a modification time that is two seconds later, as on a volume that cuts it

#### Scenario: a photo at the path from which a run moved the other

- **WHEN** a run moved `匯入/b.png`, whose record has the tag `分級|限制級`, to `秘密`, a file with the same size and modification time is at `匯入/b.png` again, `秘密/_photocase.json` holds `not json`, and the library is brought up to date
- **THEN** `匯入/b.png` has no record, also once `秘密/_photocase.json` holds again what it did and the library is brought up to date, and `秘密/b.png` then has the tag

#### Scenario: a photo that was moved into that folder

- **WHEN** the record of `旅行/c.png` has the tag `分級|限制級`, the photo is moved to `秘密` in Finder, `龍/a.png` has the same size and modification time and no record, `旅行/d.png`, which has the same size, another modification time, and the rating 3, is moved to `京都`, `秘密/_photocase.json` holds `not json`, and the library is brought up to date
- **THEN** the record stays in `旅行`, `龍/a.png` has none, `京都/d.png` has its rating, and the core reports `秘密/_photocase.json`, and `旅行/c.png` with `龍/a.png`
- **AND** once `秘密/_photocase.json` can be read and the library is brought up to date, `秘密/c.png` has the tag, and `龍/a.png` has no record

#### Scenario: a photo that another program changed, and its copies

- **WHEN** `旅行/a.png`, which has the tag `分級|限制級`, is copied to `龍/a.png` and to `秘密/b.png` in Finder, another program then changes `旅行/a.png`, `秘密/_photocase.json` holds `not json`, and the library is brought up to date
- **THEN** `龍/a.png` has no record, and when `旅行/a.png` then gets the rating 4, it has the tag and the rating
- **AND** it is the same where the photo got the tag as `龍/a.png`, was then moved to `旅行` in Finder, and the library was brought up to date after that and after the copies were made

#### Scenario: a photo of which only a log knows

- **WHEN** `旅行/a.png` and `秘密/b.png` have the same size and modification time and no record, the `iPhone`'s log comes, which gave `旅行/a.png` the tag `分級|限制級`, but not yet its tag file, `秘密/_photocase.json` holds `not json`, and the library is brought up to date
- **THEN** `旅行/a.png` has the tag
- **AND** once `秘密/_photocase.json` holds again what it did, and the library is brought up to date, `旅行/a.png` still has the tag, and `秘密/b.png` has no record

### Requirement: RECORDS-48.1 The record of a missing photo is kept where another photo takes its place

WHEN a photo that has a record is missing, the files of other photos are at the places of all its records, a file of the library fits it (Purpose), and the library is brought up to date, or one of these other photos is changed, the core SHALL keep the newest record that the library holds for this photo in the tag file that has the first of these records in the order of their paths, under the filename of that one with ` (2)` after it, or with the first number from 2 on for which the folder has neither a file nor a record of that name, SHALL report it there where files count for it (RECORDS-25.4), and SHALL take it out of that tag file once the photo has a file, also where it is not older than the newest (RECORDS-23.5), since no photo has yet to come to such a place.

#### Scenario: a photo in a folder whose tag file cannot be read, and another one in its place

- **WHEN** `旅行/a.png`, which has the tag `分級|限制級`, is moved to `秘密/c.png` in Finder, `京都/a.png`, a larger photo with the rating 3, is moved to `旅行`, `秘密/_photocase.json` holds `not json`, and the library is brought up to date
- **THEN** `旅行/a.png` has the rating 3 and no tag, `旅行/_photocase.json` holds a record for `a.png (2)` with the tag, and the core reports `秘密/_photocase.json` alone
- **AND** once `秘密/_photocase.json` can be read, and the library is brought up to date, `秘密/c.png` has the tag, and no tag file holds another record with it
- **AND** it is the same where no log holds the tag, and where `旅行/a.png` gets the rating 4 before the library is brought up to date, which it then has

#### Scenario: a photo that can be two files, and another one in its place

- **WHEN** `旅行/a.png`, which has the tag `分級|限制級`, is moved to `龍/b.png` in Finder, `秘密/c.png` has the same size and modification time and no record, `京都/a.png`, a larger photo with the rating 3, is moved to `旅行`, and the library is brought up to date, once and again
- **THEN** each time the core reports `旅行/a.png (2)` with `秘密/c.png` and `龍/b.png`, the record there has the tag, and neither file has a record
- **AND** where `旅行` has a file `a.png (2)`, it is `旅行/a.png (3)`
- **AND** when `秘密/c.png` is deleted, and the library is brought up to date, `龍/b.png` has the tag, and no tag file holds another record with it

#### Scenario: a photo whose files have records of their own, and another one in its place

- **WHEN** `旅行/a.png`, which has the tag `分級|限制級`, is moved to `龍/b.png` in Finder, `秘密/c.png` with the same size and modification time comes to the library, another device that has not heard of the tag gives both the rating 4, `京都/a.png`, a larger photo with the rating 3, is moved to `旅行`, and the library is brought up to date, once and again
- **THEN** each time `旅行/_photocase.json` holds a record for `a.png (2)` with the tag, and the core reports nothing
- **AND** when `秘密/c.png` is deleted, and the library is brought up to date, `龍/b.png` has the rating 4 and the tag, and no tag file holds another record with it
- **AND** it is the same where the tag was given after the rating

#### Scenario: a photo that is gone, and another one in its place

- **WHEN** `旅行/a.png`, which has the tag `分級|限制級`, is deleted, `京都/a.png`, a larger photo with the rating 3, is moved to `旅行`, and the library is brought up to date
- **THEN** `旅行/a.png` has the rating 3 and no tag, and no tag file holds another record

### Requirement: RECORDS-47.1 A saved tag list says how far it is

WHILE the core saves a tag list that changes records (RECORDS-26.1, RECORDS-27.1), it SHALL report how many records it writes and how many of them are written, once the change is in the device's log and the tag list, before it writes the first tag file, and after each tag file.

#### Scenario: a tag that three photos have

- **WHEN** two photos in `旅行` and one in `京都` have the tag `人物|家人`, `地點|京都` is the only tag of another one, `人物|家人` is renamed to `親人`, and the tag list is saved
- **THEN** the core reports 0 of 3 while the log and the tag list have the new name and no tag file has it, then 1 or 2 of 3 once one of the two tag files has it, and then 3 of 3

#### Scenario: a save that is made again

- **WHEN** the same save fails, since the tag file of `京都` cannot be written, and the same tag list is saved again once it can be
- **THEN** the second save reports 0 of the records that lack the new name, and at the end all of them

#### Scenario: no record changes

- **WHEN** a tag that no photo has is renamed, or one is added, and the tag list is saved
- **THEN** the core reports nothing

### Requirement: RECORDS-49.1 A person can say that a photo is not restricted

WHERE a person has said that a photo is not restricted, the core SHALL state it with the photo's values, as `"notRestricted": true` in its record and in each `before` and `after` of a log that has it, SHALL state no such field where nobody has said it, SHALL otherwise treat it as it does the title, but for what RECORDS-61.1 says of it, SHALL give this photo no file by its size and its time that could be another one of which nobody has said it, nor take the two for one photo by these, SHALL no longer state it, and log nothing, once the photo gets a file that could be a new copy of such another one (Purpose), and, where the photo has a file that could be such another one by its size and its time, SHALL state it only if a tag file or a log states it at the place of this file, or under its filename and no such other one had this filename last, and, while the photo is missing, SHALL state it in a record of it (RECORDS-23.5) only on this same condition for the place of that record, since the file that comes there could be such a copy.

#### Scenario: in the record and in the log

- **WHEN** one change gives `a.png` and `b.png` the rating 4, and another says of `b.png` that it is not restricted
- **THEN** the record of `b.png` has the rating and `"notRestricted": true`, and so has the `after` of that change, whose `before` has only the rating
- **AND** neither the record of `a.png` nor the line of the first change has such a field
- **AND** the core reports it of `b.png` alone, also after the folder is opened again

#### Scenario: a person who takes it back

- **WHEN** the change that said it of `b.png` is undone, or another one says of `b.png` that it can be restricted
- **THEN** the record of `b.png` has no such field

#### Scenario: another device

- **WHEN** the `iPhone` says of `b.png` that it is not restricted, only the log of the `iPhone` comes, and the library is brought up to date
- **THEN** the record of `b.png` says so
- **AND** where the `MacBook`, which had not heard of this, gave the photo the rating 5 later, the record has the rating and no such field

#### Scenario: a field that another program wrote

- **WHEN** a tag file holds a record with `"notRestricted": false`, or one with `"notRestricted": "yes"`
- **THEN** nobody has said it of the first photo, and the second tag file cannot be read (RECORDS-5.1)

#### Scenario: a copy that is deleted, and the restricted photo renamed

- **WHEN** `c.png` has the tag `分級|限制級`, a person has said of `b.png`, a copy of it, that it is not restricted, `b.png` is deleted, `c.png` is renamed to `d.png` or moved to `旅行` in Finder, and the library is brought up to date
- **THEN** the photo has the tag there, and nobody has said of it that it is not restricted
- **AND** it is the same where `_photocase.json` is gone, so that only the log tells of the two, and where the logs are gone, so that only `_photocase.json` does

#### Scenario: a copy that is deleted, and the restricted photo copied again

- **WHEN** `a.png` has the tag `分級|限制級`, a person has said of `b.png`, a copy of it with the title `清水寺`, that it is not restricted, `b.png` is deleted, the library is brought up to date, `a.png` is copied to `a (1).png`, `旅行/a.png`, or `旅行/夜景.png` in Finder, and the library is brought up to date, once and again
- **THEN** each time `a.png` has the tag alone, and the new copy has the title, but nobody has said of it that it is not restricted
- **AND** the logs state no change for this

#### Scenario: an answer that comes when another file has the record

- **WHEN** `a.png` has the tag `分級|限制級`, the `iPhone` says of a copy of it with the title `清水寺`, `b.png` or `旅行/a.png`, that it is not restricted, the `MacBook` has not heard of this, the copy is deleted there, `a.png` is copied to `a (1).png` or `京都/a.png`, the library is brought up to date, the log of the `iPhone` comes, and the library is brought up to date, once and again
- **THEN** each time the new copy has the title, but nobody has said of it that it is not restricted
- **AND** on a device on which the first copy is still there, its record says so once the log has come

#### Scenario: a drive that brings the record of a new copy before the copy

- **WHEN** `a.png` has the tag `分級|限制級`, a person has said of `b.png`, a copy of it with the title `清水寺`, that it is not restricted, the `MacBook` deletes `b.png`, copies `a.png` to `旅行/c.png`, and brings the library up to date, the `iPhone`, where `b.png` is gone but not yet its record, gets `旅行/_photocase.json` and is brought up to date, `旅行/c.png` comes, and the library is brought up to date there, once and again
- **THEN** each time the new copy has the title, but nobody has said of it that it is not restricted
- **AND** it is the same where the person said it on the `iPhone`, and the `MacBook` had not heard of this

#### Scenario: a copy that is moved or renamed

- **WHEN** `a.png` has the tag `分級|限制級`, a person has said of `b.png`, a copy of it with the title `清水寺`, that it is not restricted, the library is brought up to date, `b.png` becomes `旅行/b.png`, `旅行/a.png`, or `夜景.png` in Finder, and the library is brought up to date, once and again
- **THEN** each time `a.png` has the tag alone, and the other photo has the title
- **AND** its record says that it is not restricted only at `旅行/b.png`

#### Scenario: a frame that is deleted, and a volume that cuts times

- **WHEN** `a.png` has the tag `分級|限制級`, a person has said of `b.png`, which has its size and a modification time one second earlier, that it is not restricted, `b.png` is deleted, a volume cuts the modification time of `a.png` by this second, and the library is brought up to date, once and again
- **THEN** each time `a.png` has the tag, and nobody has said of it that it is not restricted

#### Scenario: a device that has only the other photo for a while

- **WHEN** `a.png` has the tag `分級|限制級`, a person has said of `b.png`, a copy of it, that it is not restricted, another device gets `b.png` and `_photocase.json` first and is brought up to date, `b.png` is deleted there, `a.png` comes, and the library is brought up to date there, once and again
- **THEN** each time `a.png` has the tag, and nobody has said of it that it is not restricted, also once the log has come

#### Scenario: a restricted photo that comes last

- **WHEN** `a.png` has the tag `分級|限制級`, a person has said of `b.png`, a copy of it, that it is not restricted, `b.png` is moved to `旅行` on another device, alone or with `a.png`, the drive brings `旅行/b.png` while `a.png` is not there, the library is brought up to date, and so it is once the other photo has come, too
- **THEN** each time the record of `旅行/b.png` says that it is not restricted, and once the other photo is there, it has the tag, and nobody has said it of that one

### Requirement: RECORDS-50.1 A photo whose time a volume cut keeps its record

WHEN a library is brought up to date, and a file fits the record at its place by times that are the same (Purpose), the core SHALL not take it in step 5 for a photo for which nothing states a time.

#### Scenario: a missing photo of the same size, of which another program wrote

- **WHEN** `匯入/IMG_0001.jpg`, a file of 1,200 bytes, has the tag `分級|限制級`, another program writes a record of `匯入/a.jpg`, which is missing, with the `size` 1200, the title `清水寺`, and no time, a volume cuts the modification time of the photo by one second, and the library is brought up to date, once and again
- **THEN** each time the photo has the tag and no title, and the record of `匯入/a.jpg` still has the title

### Requirement: RECORDS-51.1 An undone first change leaves a photo without a record

WHEN a change is logged for a photo that has no record, or one that says so, the core SHALL state this as `"noRecord": true` in the `before` of its entry (RECORDS-15.3), WHEN an undo, or a line that takes back what a run left (RECORDS-42.1), gives a photo that state back, the core SHALL state it also in the `after` of its entry and in the photo's record, which stays, without a value and with its new time, and WHERE a record without a value states it, the core SHALL take the photo for one without a record where it reads first records (RECORDS-28.4), says what is known of a record (PHOTOLIST-6.4), and checks a plan (ORGANIZE-2.1), SHALL give the photo's first record the time of that record, also where it was read before that one came, SHALL keep its tags like those of a record that is older than every change (RECORDS-39.2), and SHALL prefer to it a record of the photo with the same time that does not state it (RECORDS-13.1, RECORDS-18.3).

#### Scenario: a rating that is undone, and a tag that the photo carries

- **WHEN** `旅行/a.png` has no record and carries nothing, gets the rating 5 at 09:00, and that change is undone at 10:00
- **THEN** its record has no value, the time 10:00, and `"noRecord": true`, the entry of the change states that in `before` and not in `after`, and the entry of the undo in `after` and not in `before`
- **AND** when `旅行/a.xmp`, which carries the tag `分級|限制級`, then comes beside it (RECORDS-29.1), and the library is brought up to date, the record has this tag, the time 10:00, what a later version of the core wrote into it since the undo (RECORDS-4.2), and no `noRecord`

#### Scenario: a rating that is given once more

- **WHEN** in the first scenario the photo gets the rating 5 again at 11:00, before `旅行/a.xmp` comes, and somebody undoes that at 12:00, or takes the rating away then
- **THEN** the entry of the change from 11:00 states `"noRecord": true` in `before`, too, and once `旅行/a.xmp` has come and the library is brought up to date, the record has its tag, or no value and no `noRecord`

#### Scenario: a run that is undone

- **WHEN** a run gives `匯入/a.png`, which has no record, the rating 5, and moves it to `旅行`, or moves only `匯入/b.png`, or breaks off before it comes to either file, the run is undone, `匯入/a.xmp`, which carries the tag `分級|限制級`, then comes, and the library is brought up to date
- **THEN** the entry of the undo states `"noRecord": true` in `after`, and the record of `匯入/a.png` has this tag and no rating

#### Scenario: a photo that a run leaves

- **WHEN** a run is to move `匯入/a.png`, which has no record, to `旅行` with the rating 5, and leaves it, since another file takes its new name just before, `匯入/a.xmp`, which carries the tag `分級|限制級`, then comes, and the library is brought up to date
- **THEN** the photo has this tag and no rating
- **AND** the line that takes back what the run left states `"noRecord": true` in the `after` of its entry, and in `before` the time that the line of the run gave (RECORDS-42.1)

#### Scenario: a record that somebody cleared

- **WHEN** `旅行/a.png` has the rating 5, somebody takes the rating away at 10:00, or did so at 08:00, gives it the rating 5 at 09:00, and undoes that at 10:00, `旅行/a.xmp`, which carries the tag `分級|限制級`, then comes, and the library is brought up to date
- **THEN** its record is still empty, with the time 10:00, and has no `noRecord`

#### Scenario: what is known of the photo

- **WHEN** a library restricts `分級|限制級`, `a.png` has no record, gets the rating 5, that change is undone, an `a.xmp` that is not downloaded and that the drive cannot fetch comes beside it, and the library is refreshed
- **THEN** the record of `a.png` is not known (PHOTOLIST-6.4), so that the photo is left out while restricted items are hidden (SEARCH-16.2), and a plan that gives it a rating is refused, also with restricted photos asked for (ORGANIZE-2.1)
- **AND** where no `a.xmp` comes and `a.png` itself is no longer downloaded, before the library was refreshed for the first time, the photo has no record, and such a plan is refused as well

#### Scenario: another version of the tag file with the first record

- **WHEN** the record of `旅行/a.png` in the tag file has no value, the time 10:00, and `"noRecord": true`, the photo is not downloaded, the cloud drive keeps another version whose record of it has the tag `分級|限制級` and the time 10:00, or the two are the other way round, and the library is brought up to date
- **THEN** the record has this tag, the time 10:00, and no `noRecord`
- **AND** it is the same where the one with the tag is the record of the photo in the folder from which somebody moved it to `旅行` in Finder

#### Scenario: a photo that another device had not read

- **WHEN** the record of `旅行/IMG_0001.jpg` in the tag file has the title `稻妻的雷`, the tag `分級|限制級`, and no time, since the MacBook has read them from the photo, the log of the iPhone comes, which had not read them, and at 10:00 gave the photo only the `originalFilename` `DSC_0001.jpg`, or only a field of a later version, with `"noRecord": true` in `before` and `after`, and the library is brought up to date
- **THEN** the record has that title, that tag, what the iPhone gave, and the time 10:00, and no `noRecord`
- **AND** where the iPhone, which has not heard of that, gives the photo the rating 4 at 11:00, the record has that title, that tag, the rating, and the time 11:00

#### Scenario: nothing older comes back

- **WHEN** `旅行/a.png` has no record, gets the title `夜景` at 09:00, that change is undone at 10:00, the cloud drive brings back the tag file from 09:00, and the library is brought up to date
- **THEN** the record has no title, the time 10:00, and `"noRecord": true`

### Requirement: RECORDS-61.1 Each value is as its last change left it

WHERE a logged change gave the newest that the library holds for a photo its time (RECORDS-18.3), WHEN the library is brought up to date, the core SHALL give the photo, with this time and beside its tags, the title, the description, the rating, and the source that are each the latest in the list below, by the times that they are from (Purpose); SHALL do the same with what a person has said of the photo (RECORDS-49.1), but keep it only where the newest that counts states it too; and SHALL take the photo for one without a record (RECORDS-51.1) where no change that counts left it one, none of these values is from one, and it has no tag.

1. What the newest has, also where that is empty.
2. What another record of the photo, a version of one (RECORDS-13.1), the record that a move states, or a `before` has from another program or from the photo. Where the core goes on from a line to get there, only the `before` of that line counts. Where no line gave this record its time, an empty value does not count, nor one that a line before it states: a device can have only found it, and its log may not have come yet.
3. What each change that counts has left, also where that is empty.

Of one time the first counts: what is from another program or from the photo, in the order of this list, then what the changes left, in the order of RECORDS-18.3, and last an empty value without a time. Where no line gave what a person has said of the photo, and a change that is undone had given it by then, it does not count: in doubt the photo is hidden. The newest that counts is the newest of all that the library holds for the photo, of one time a record or a `before` first, but without undone changes, undos, and records with the time of one of these.

#### Scenario: a title from one device and a rating from another

- **WHEN** the `iPhone` gives `旅行/IMG_0001.jpg`, which has no record, the title `清水寺` at 09:55, the `MacBook`, which has not heard of this, gives it the rating 5 at 10:00, both devices have synced since, and each of them brings the library up to date
- **THEN** on both, the record has the title, the rating, and the time 10:00, whichever of the two tag files the cloud drive has kept, and no log has a new line
- **AND** it is the same for a description, a rating, and a source from the `iPhone`, and where the `iPhone`'s change is the later one, at 10:05, and that is the time

#### Scenario: one value from both devices

- **WHEN** the `iPhone` gives the photo the title `清水寺`, the description `夜景`, and the rating 3 at 09:55, the `MacBook`, which has not heard of this, gives it the title `音羽山` and the rating 4 at 10:00, both devices have synced since, and the library is brought up to date
- **THEN** the record has the title `音羽山`, the description `夜景`, the rating 4, and the time 10:00

#### Scenario: a clock that is behind

- **WHEN** the `iPhone` gives the photo the title `清水寺` at 10:00, the `MacBook`, which has heard of this and whose clock is ten minutes behind, gives it the title `音羽山` at 09:50, the `iPad`, which has heard of neither, gives it the rating 5 at 10:05, all three have synced since, and the library is brought up to date
- **THEN** the record has the title `音羽山`, the rating, and the time 10:05

#### Scenario: a title that one device takes away

- **WHEN** the record of the photo has the title `音羽山` and the rating 2, the `iPhone` takes the title away at 09:55, or at 10:05, the `MacBook`, which has not heard of this, gives the photo the rating 5 at 10:00, both devices have synced since, and the library is brought up to date
- **THEN** the record has the rating 5 and no title

#### Scenario: a photo that one device clears

- **WHEN** the record of the photo has the title `音羽山` and the rating 2, the `iPhone` gives it the title `清水寺` and the description `夜景` at 09:55, the `MacBook`, which has not heard of this, clears it at 10:00, both devices have synced since, and the library is brought up to date
- **THEN** the record has the description, neither a title nor a rating, and the time 10:00, since the `MacBook` did not know of a description

#### Scenario: a record that only one device had found

- **WHEN** the tag file of the `MacBook` has a record of the photo with the title `音羽山`, the source `https://example.com/1`, and the time 08:00, or no time, as a first record (RECORDS-28.4), which the `iPhone` does not have yet, the `MacBook` gives the photo the rating 5 at 10:00, the `iPhone` gives it the description `夜景` at 10:05, both devices have synced since with the tag file of the `iPhone`, and the library is brought up to date
- **THEN** the record has all four, and the time 10:05
- **AND** where the `MacBook` gives the photo the title `清水寺` at 10:00 instead, and its tag file from before that is the first thing that comes to the `iPhone`, the record has the title `清水寺`, the source, the description, and the time 10:05
- **AND** it also has all four where each of the two has a record from another program that the other one does not have, that of the `MacBook` with the title and the time 08:00, that of the `iPhone` with the description and the time 07:50, and the `iPhone` gives the photo the source at 10:05
- **AND** where the `MacBook` has only read the title `清水寺`, which the photo carries, the `iPhone` gives the photo the rating 5 at 10:00, and the cloud drive keeps the tag file of the one as another version of that of the other (RECORDS-13.1), the record has the title, the rating, and the time 10:00

#### Scenario: a newer record that was written by hand

- **WHEN** the `iPhone` gave the photo the title `清水寺` and the source `https://example.com/1` at 09:55, the `MacBook` the title `音羽山` and the rating 5 at 10:00, another program writes a record of it with the rating 3 and the time 10:30 into the tag file, and the library is brought up to date with both logs
- **THEN** the record has the rating 3 alone, and the time 10:30
- **AND** when the `MacBook` gives the photo the rating 4 at 11:00, it has this rating alone
- **AND** when the log of the `iPhone` then brings the description `夜景`, given at 10:40, it has this too, and the time 11:00

#### Scenario: a title that somebody corrects or empties by hand

- **WHEN** the record of the photo has the title `音羽山`, the `iPhone` gives it the title `清水寺` and the description `夜景` at 09:55, the `MacBook`, which has not heard of this, gives it the rating 5 at 10:00, another program then makes `音羽山清水寺` of the title in the tag file, or empties it, and leaves the time, the log of the `iPhone` comes, and the library is brought up to date
- **THEN** the record has the corrected title, or none, the description, the rating 5, and the time 10:00
- **AND** it keeps them when the photo gets the source `https://example.com/1` at 11:00

#### Scenario: a title from the photo that somebody empties by hand

- **WHEN** a change gives `旅行/夕陽.jpg`, which carries the title `稻妻的雷`, only the name that it had before, as the conversion of an older library does (RECORDS-54.1), the library is brought up to date, the photo gets the description `夜景` at 10:00, another program then takes the title out of the tag file and leaves the time, and the library is brought up to date
- **THEN** the record has the description, no title, and the time 10:00
- **AND** it still has no title when the photo gets the source `https://example.com/1` at 11:00

#### Scenario: a title that somebody puts back by hand

- **WHEN** the photo has the title `音羽山` from another program, or from the `MacBook` at 09:00, the `MacBook` gives it the title `清水寺` at 10:00, another program puts `音羽山` back in the tag file and leaves the time, and the library is brought up to date
- **THEN** the record has the title `音羽山` and the time 10:00
- **AND** it keeps this title when the photo gets the rating 5 at 11:00

#### Scenario: three devices, in whatever order

- **WHEN** the record of the photo has the title `音羽山`, the `iPhone` gives it the title `清水寺` and the rating 4 at 09:50, the `iPad`, which has heard of this, takes the title away and gives it the description `夜景` at 10:00, the `iPhone` undoes its change at 10:05, the `MacBook`, which has heard of nothing, gives it the source `https://example.com/1` at 10:10, and the lines of the other two come one after another, in any order, with an update after each
- **THEN** at the end the record has the description, the source, neither a title nor a rating, and the time 10:10

#### Scenario: a title that only the log still has

- **WHEN** the `iPhone` gave the photo the title `清水寺` at 09:55, the `MacBook` the rating 5 at 10:00, the logs of both are there, the tag file holds the record with the rating alone and the time 10:00, and the library is brought up to date
- **THEN** the record has the title too, still the time 10:00, and no log has a new line
- **AND** when a person takes the title away at 11:00, it stays away

#### Scenario: a photo that a run moves meanwhile

- **WHEN** the `iPhone` gives `旅行/IMG_0001.jpg` the title `清水寺` at 09:55, a run of the `MacBook`, which has not heard of this, moves the photo to `京都` with the rating 5 at 10:00, both devices have synced since, and the library is brought up to date
- **THEN** the record of `京都/IMG_0001.jpg` has the title, the rating, and the time 10:00

#### Scenario: an answer that the newest change had not heard of

- **WHEN** the `iPhone` says of the photo at 09:55 that it is not restricted (RECORDS-49.1), or that it can be restricted, which a person had denied before, and gives it the title `清水寺`, the `MacBook`, which has not heard of this, gives it the rating 5 at 10:00, both devices have synced since, and the library is brought up to date
- **THEN** the record has the title and the rating, and does not say that the photo is not restricted
- **AND** it still does not once the `MacBook` has given the photo the description `夜景` at 10:10 and undone that at 10:20
- **AND** it does not either where the record said so, the `MacBook` took it back at 10:00, undid that at 10:15, and gave the photo the description `夜景` at 10:16, and the `iPhone`, which has heard of the first alone, gave it the title at 10:20: the record then has the title and the description
- **AND** it does not either where the `iPhone` said so at 09:00, the `MacBook` undid that at 10:00, the `iPad`, which has heard of the first alone, gave the photo the rating at 10:30, its tag file comes before its log, and the `MacBook` gives the photo the title at 11:00, neither before that log comes nor after it

#### Scenario: a title that comes after an undo

- **WHEN** the record of `旅行/IMG_0001.jpg` has the rating 2 and the time 08:00, the `iPhone` gives the photo the title `清水寺` at 09:00, the `MacBook`, which has not heard of this, gives it the rating 5 at 10:00 and undoes that change at 11:00, the `iPhone`'s log then comes, and the library is brought up to date
- **THEN** the record has the title `清水寺`, the rating 2, and the time 11:00
- **AND** it is the same where the `iPhone` gave the title at 10:30, between the two, or at 11:00, as the undo, where its version of the tag file comes before its log, and where the photo had no record, but then without a rating
- **AND** in the last case it is also the same where only a run of the `iPhone`, which moved the photo there, states the title, in the photo's record from 08:00, whether the `MacBook`'s change only gave the rating or is a run that moved the photo on to `京都`, too, and where the `iPhone` then took the title away at 09:30 and gave the photo the rating 4, and that line comes only once the record has the title, the record has this rating and no title
- **AND** where the photo had no record, and the `iPhone` had found the rating 5 in it before the `MacBook` gave it, the record has the title and this rating

#### Scenario: a title that is older than what the photo had

- **WHEN** the record of `旅行/IMG_0001.jpg` has the title `音羽山` and the time 09:30, the `MacBook` gives the photo the rating 5 at 10:00 and undoes that change at 11:00, and the log of the `iPhone` then comes, which gave it the title `清水寺` at 09:00
- **THEN** the record has the title `音羽山` and the time 11:00

#### Scenario: a photo that a run leaves

- **WHEN** the `iPhone` gives `匯入/IMG_0001.jpg`, which has no record, the title `清水寺` at 09:00, a run of the `MacBook`, which has not heard of this, is to move the photo to `旅行` with the rating 5 at 10:00 and leaves it, the `iPhone`'s log then comes, and the library is brought up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the title `清水寺` and no rating

#### Scenario: a run that is undone

- **WHEN** the `iPhone` gives `匯入/IMG_0001.jpg`, whose record has the rating 2, the title `清水寺` at 09:00, a run of the `MacBook`, which has not heard of this, moves the photo to `旅行` with the rating 5 at 10:00, the run is undone at 11:00, the `iPhone`'s log then comes, and the library is brought up to date
- **THEN** the record of `匯入/IMG_0001.jpg` has the title `清水寺`, the rating 2, and the time 11:00
- **AND** where that undo leaves the photo, which is locked in Finder, and the run is undone once more at 12:00, it has them, too, with the time 12:00

#### Scenario: what another device undid meanwhile

- **WHEN** a title comes after an undo, as above, but the `iPhone`, which gave it, has heard of the rating by then, and also undoes that change at 10:30, or gives the photo the description `夜景` at 10:20 and undoes this at 10:40, neither of which the `MacBook` has heard of at 11:00
- **THEN** the record has the title `清水寺`, the rating 2, no description, and the time 11:00

#### Scenario: what another device only found

- **WHEN** the record of `旅行/IMG_0001.jpg` has the rating 2 and the time 08:00, the `MacBook` gives the photo the title `音羽山`, the description `夜景`, the rating 5, and the source `https://example.com/1` and says of it that it is not restricted (RECORDS-49.1) at 10:00, the `iPhone`, which has heard of this, gives it the tag `地點|京都` at 10:20, the `MacBook`, which has not heard of that, undoes its change at 11:00, the `iPhone`'s log then comes, and the library is brought up to date
- **THEN** the record has the tag, the rating 2, none of the other values, and the time 11:00
- **AND** where the `iPhone` had given the photo the title `清水寺` at 09:00, of which the `MacBook` had not heard, the record has this title, too
- **AND** where the photo had all these values, and the change at 10:00 took them away, the record has them, and the tag, but does not say that the photo is not restricted, since the newest that counts, that of the `iPhone`, does not
- **AND** where the `iPhone`'s tag file comes before its log, it is the same but for the tag and the title `清水寺`, which come with the log
- **AND** where the `iPhone` also gave the photo the rating 4 at 10:40 and the rating 3 at 10:50, and these two lines come only then, one after the other, the record has the rating 4, then the rating 3, and otherwise the same

#### Scenario: an answer that is undone

- **WHEN** a library restricts `分級|限制級`, `a.png` has this tag, the `MacBook` says of a copy of it, `b.png`, at 10:00 that it is not restricted (RECORDS-49.1), the `iPhone`, which has heard of this, gives the copy the rating 4 at 10:20, the `MacBook`, which has not heard of that, undoes its change at 11:00, the `iPhone`'s log then comes, and the library is refreshed
- **THEN** `b.png` has the rating 4, and both photos are left out while restricted items are hidden (SEARCH-16.2)

#### Scenario: a photo for which nothing is left

- **WHEN** the `iPhone` gives `旅行/IMG_0001.jpg`, which has no record, the title `清水寺` at 09:00, the `MacBook`, which has heard of this, gives it the rating 5 at 10:00 and undoes that change at 11:00, the `iPhone` had undone the title at 10:30, and its log then comes
- **THEN** the record has no value, the time 11:00, and `"noRecord": true`
- **AND** it is the same where the `iPhone` gives the photo the tag `地點|京都` instead and undoes that at 11:00, and the `MacBook`, which has only heard of the tag, undoes its own change at 10:30
- **AND** where nothing is undone, but a person takes off the only tag that a photo without a record got, the record stays empty and does not state `noRecord` (RECORDS-10.1), also where the photo carries values

#### Scenario: what another device did after the title

- **WHEN** a title comes after an undo, as above, and the `iPhone`, which has still not heard of the `MacBook`, also gives the photo the description `夜景`, the rating 4, and the source `https://example.com/1` and says of it that it is not restricted (RECORDS-49.1) at 09:30, or undoes the title at 12:00, and that line comes only once the record has the title
- **THEN** the record has all of this, the title `清水寺`, and the time 11:00, or no title, the rating 2, and the time 12:00

#### Scenario: an undo that is undone

- **WHEN** a title comes after an undo, as above, but the `MacBook` also undoes the undo at 12:00, before the `iPhone`'s log comes
- **THEN** the record has the title `清水寺`, the rating 5, and the time 12:00
- **AND** where it undoes that as well at 13:00, before the log comes, the record has the title `清水寺`, the rating 2, and the time 13:00
- **AND** it is the same where the `iPhone` had undone the rating as well at 10:30, since the last of these lines decides
- **AND** where the `iPhone` undoes the title at 09:30, and that line comes only once the record has it, the record then has the rating 2, no title, and the time 13:00

#### Scenario: two devices that undo a change in turn

- **WHEN** `旅行/IMG_0001.jpg` has no record, the `MacBook` gives it the rating 5 at 10:00, undoes that at 11:00, and undoes this undo at 12:00, the `iPhone`, which has heard of the rating alone, undoes it at 10:30, undoes that at 10:40, and undoes this at 13:00, its log then comes, and the library is brought up to date
- **THEN** the record has no value, the time 13:00, and `"noRecord": true`

#### Scenario: a record that somebody corrected by hand

- **WHEN** a title comes after an undo, as above, but the photo also had the title `音羽山` from the start, and another program makes `音羽山清水寺` of it in the tag file after the undo and leaves the time, before the `iPhone`'s log comes
- **THEN** the record still has the title `音羽山清水寺` and the rating 2
- **AND** where nobody changes the title after the undo, the record has the title `清水寺`

#### Scenario: a photo that carries what the undone change gave it

- **WHEN** `旅行/a.png` has no record, gets the rating 5 at 09:00, that change is undone at 10:00, `旅行/a.xmp`, which carries the rating 5, comes, a device brings the library up to date, and another one, on which neither of the two files is downloaded and to which the drive cannot bring them, does so after it
- **THEN** the record has the rating 5 and the time 10:00, and the second device writes nothing
- **AND** it is the same where the change at 09:00 gave the title `夜景`, and one at 07:00, which was undone at 08:00, the rating 5, and where `旅行/a.xmp` carries the tag `分級|限制級` alone, which the record then has

#### Scenario: an answer about another file

- **WHEN** `a.png` has the tag `分級|限制級`, the `iPhone` says at 09:30 of a copy of it with the title `清水寺`, `b.png` or `旅行/a.png`, that it is not restricted, the `MacBook` has not heard of this, the copy is deleted there, `a.png` is copied to `a (1).png` or `京都/a.png`, the library is brought up to date, the new copy gets the rating 5 at 10:00, that change is undone at 11:00, the log of the `iPhone` comes, and the library is brought up to date, once and again
- **THEN** each time the new copy has the title, but nobody has said of it that it is not restricted (RECORDS-49.1)
- **AND** where the first copy is still there and got the rating instead, its record says so

### Requirement: RECORDS-53.1 What is put back overwrites nothing that another program wrote

WHEN the core puts tag files back because another one cannot be written (RECORDS-23.5), the core SHALL put back only the records that such a file still holds as the core wrote them, and SHALL keep everything else in it as it is then.

#### Scenario: a title that another program writes in that moment

- **WHEN** `京都/x.png` and `旅行/x.png` exchanged their folders in Finder and `匯入/c.png` was moved to `旅行`, each with a title in its record, `京都/_photocase.json` cannot be written, the library is brought up to date, and another program gives the record of `旅行/c.png` the title `改過`, and writes the fields of each record in another order or leaves them as they are, after the core has written `旅行/_photocase.json` and before it finds out about `京都`
- **THEN** the record of `旅行/c.png` still has the title `改過`, and that of `旅行/x.png` the title that it had before the update
- **AND** once `京都/_photocase.json` can be written and the library is brought up to date, both photos named `x.png` have their own titles, and `旅行/c.png` the title `改過`

### Requirement: RECORDS-54.1 A change can state the name that a photo had before

WHEN a change gives the filename that a photo had before, as the conversion of an older library does, the core SHALL refuse the whole change where that is no filename, and SHALL state it, unless the photo has that name now but for what comes after its last dot, as `originalFilename` in the `after` of the photo's entry and in its record, which gets the time of the change (RECORDS-8.1), both with `"noRecord": true` (RECORDS-51.1) where the photo had none and gets no value, SHALL give it from then on, also where only the log has come, to the record of the photo as if a run had renamed it (RECORDS-40.1), and SHALL leave it when the change is undone.

#### Scenario: photos with and without values

- **WHEN** a change at 09:00 gives `旅行/海邊.jpg` the title `海邊` and the name `IMG_0001.jpg`, `旅行/夕陽.jpg`, which has no record and carries the title `稻妻的雷`, only the name `IMG_0002.jpg`, and `旅行/IMG_0003.jpg` only the name `IMG_0003.HEIC`
- **THEN** the record of the first has the title `海邊` and the `originalFilename` `IMG_0001.jpg`, that of the second has the `originalFilename` `IMG_0002.jpg`, no value, and `"noRecord": true`, as has the `after` of its entry, each with the time 09:00, and the third has none
- **AND** once the library is brought up to date, the second has the title `稻妻的雷`, and still that `originalFilename`
- **AND** when the change is undone at 10:00, the first has no title, and both still have their `originalFilename`, also where the tag file is lost then

#### Scenario: a device to which only the log comes

- **WHEN** the change above is logged, the tag file of `旅行` is lost, and the library is brought up to date
- **THEN** both records have their `originalFilename` again
- **AND** it is the same where the tag file has a record of `海邊.jpg` with the time 09:00, or a later one, that states none

#### Scenario: a name of a photo that has a record

- **WHEN** the record of `旅行/海邊.jpg` has the rating 4 and the time 08:00, and a change at 09:00 gives only the name `IMG_0001.jpg`
- **THEN** the record has the rating 4, the time 09:00, and the `originalFilename` `IMG_0001.jpg`
- **AND** a second change that gives the same name changes nothing (RECORDS-9.1)
- **AND** when the first is undone at 10:00, the record has the rating 4 and still that `originalFilename`

#### Scenario: a text that is no filename

- **WHEN** a change gives `旅行/海邊.jpg` the name `匯入/IMG_0001.jpg`, or an empty one, and another photo a title
- **THEN** the core refuses it, and no record and no log changes

### Requirement: RECORDS-55.1 An undo takes off no tag that the photo also has from elsewhere

WHERE a logged change gave the newest that the library holds for a photo its time (RECORDS-18.3), and the logs have lines about the photo that undo other ones that they have, the core SHALL also keep with the newest, after its other tags, each tag that the logged changes would leave with the photo (RECORDS-39.2) if no change that is undone (Purpose) had given it a tag or taken one off, and no line that undoes one had taken that back, unless the change that gave the newest its time, or each of several that gave it this time, states the tag in its `after`.

#### Scenario: a tag that two devices gave

- **WHEN** the `iPhone` gives `旅行/IMG_0001.jpg`, which has no record, the tag `分級|限制級` at 09:00, the `MacBook`, which has not heard of this, gives it the same tag at 10:00 and undoes that change at 11:00, the `iPhone`'s log then comes, and the library is brought up to date
- **THEN** the record has the tag and the time 11:00
- **AND** it is the same where the `iPhone` had undone its change at 09:20, and undone that at 09:40
- **AND** where the `MacBook` also gave the photo the title `清水寺` at 12:00, before the log came, the record has the tag, the title, and the time 12:00
- **AND** where the log comes before the undo, also where the photo then gets the rating 4 at 10:30, the record has the tag as soon as the change is undone, not only after the next update

#### Scenario: a tag that the photo had already

- **WHEN** it is the same, but the `iPhone` found the tag in the photo's record at 09:00 and gave the photo only the rating 2, which it undid at 09:30 or not, or changed nothing, and the cloud drive replaces the tag file by the `iPhone`'s, in which the photo has the tag since its first record (RECORDS-28.4)
- **THEN** the record has the tag and the time 11:00, or 12:00 with the title

#### Scenario: a tag that only the undone change gave

- **WHEN** it is as in the first scenario, but the `iPhone` undid its change at 09:30, or took the tag off then, or had heard of the tag from the `MacBook` and only gave the photo the rating 2 at 10:30
- **THEN** the record has no tag
- **AND** it is the same, with the time 13:00, where only the `MacBook` gives the tag, and the two devices undo that in turn, as the rating in RECORDS-61.1

#### Scenario: a tag that somebody took out of the tag file

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都` and the time 08:00, the `iPhone` also gives the photo the tag `分級|限制級` at 09:00, the `MacBook`, which has not heard of this, gives it the same tag at 10:00 and undoes that change at 11:00, another program then takes `地點|京都` out of the record and leaves the time, the `iPhone`'s log comes, and the library is brought up to date
- **THEN** the record has the tag `分級|限制級`, no other, and the time 11:00

#### Scenario: a tag that a run was to give too

- **WHEN** the record of `匯入/IMG_0001.jpg` has the tag `地點|京都`, the `iPhone` also gives the photo the tag `分級|限制級` at 09:00, a run of the `MacBook`, which has not heard of this, is to give it the same tag at 10:00 and move it to `旅行`, and leaves it (RECORDS-42.1), in that moment another program takes `地點|京都` out of the record, and the `iPhone`'s log then comes
- **THEN** the record has the tag `分級|限制級` and no other, since nobody undid what the other program did

### Requirement: RECORDS-56.1 A raw or a video has the restricted tags of its photo

WHEN the record of a photo is changed, or a library is brought up to date, the core SHALL give each restricted tag that the photo's record then has to each record of a raw or a video of the photo (Purpose) that lacks it, after its other tags, or to a new record where the raw or the video has none, and with such a tag the time of the photo's record, where that is the later one. It SHALL leave a record that lacks none as it is, and everything else in the others, SHALL write them together with the photo's record, and SHALL log nothing of this.

#### Scenario: a raw or a video that is parted from its private photo

- **WHEN** a library restricts the category `分級`, `旅行/a.jpg` has the raw `旅行/a.CR2` beside it and gets the tag `分級|限制級`, the library is refreshed, and then somebody copies the raw to `匯出` in Finder, moves it there, copies it there and deletes the folder `旅行` before the next refresh, deletes `旅行/a.jpg`, or moves `旅行/a.jpg` to `匯出`
- **THEN** once the library is refreshed, on this device or another, the raw that is alone now is an item, and it is hidden while restricted items are (SEARCH-16.2)
- **AND** it is the same for `旅行/a.HEIC` and the video of this Live Photo, `旅行/a.MOV`, and for the raws `旅行/a.CR2` and `旅行/a.DNG`, of which the first is the main file (PHOTOLIST-8.1)

#### Scenario: a photo that was private before

- **WHEN** a tag file has a record of `a.jpg` with the tags `分級|限制級` and `地點|京都` and the time 08:00, or without a time, and no record of `a.CR2` beside it, as an app without this rule leaves it, and the library is refreshed
- **THEN** the record of `a.CR2` has the tag `分級|限制級` alone, and the time of the other one, the library has no log, and the photo list still has one item for the two, with no tag of other files (PHOTOLIST-34.1)
- **AND** the raw is hidden as above once it is parted from the photo

#### Scenario: a raw that comes later

- **WHEN** `a.jpg` has the tag `分級|限制級`, a drive then brings `a.CR2` without downloading it, and the library is refreshed
- **THEN** the record of `a.CR2` has the tag, and the raw is hidden once `a.jpg` is deleted

#### Scenario: two photos beside one video

- **WHEN** `a.HEIC`, `a.jpg`, and `a.MOV` are in one folder, and `a.jpg` gets the tag `分級|限制級`
- **THEN** the video, which is in the item of `a.HEIC` (PHOTOLIST-9.1), has no record, and `a.HEIC` shows while restricted items are hidden
- **AND** where `a.HEIC` has the tag, and `a.jpg` does not, the video has it, and `a.jpg` shows

#### Scenario: written with the change

- **WHEN** `a.jpg`, with `a.CR2` and `a.MOV` beside it, gets the tags `地點|京都` and `分級|限制級` and the rating 4 at 09:00
- **THEN** the tag file also has a record of `a.CR2` and one of `a.MOV`, each with the tag `分級|限制級` alone, the size of its file, and the time 09:00, before any refresh, and the log has one change with one entry, that of `a.jpg`
- **AND** neither this device nor another one changes a file when it then brings the library up to date

#### Scenario: a raw that has a record

- **WHEN** the record of `a.CR2` has the tag `相機|RAW`, the rating 3, `"x-agent": {"run": 3}`, and the time 07:00, or 11:00, and `a.jpg` gets the tag `分級|限制級` at 09:00
- **THEN** the record of `a.CR2` has the tags `相機|RAW` and `分級|限制級`, the rating, the `x-agent`, and the time 09:00, or still 11:00
- **AND** it is the same, before any refresh, where the raw got its record in another folder and somebody then moved it beside `a.jpg`

### Requirement: RECORDS-57.1 A raw or a video loses a restricted tag with its photo

WHEN the record of a photo is changed, or a library is brought up to date, the core SHALL take off the record of each raw and each video of the photo, and of each missing one of its name (Purpose) in the same tag file, each restricted tag that the photo's record then lacks, but had when the other record last changed. Of the changes of the photo in the logs that state the tag, in their `before` or their `after`, the last one until then tells that by its `after`, or, where there is none, the first one by its `before`. With such a tag, the core SHALL give that record the time of the photo's record, where that is the later one. It SHALL keep a record that has no value left, and SHALL log nothing of this.

#### Scenario: a tag that is taken off

- **WHEN** `a.jpg`, with `a.CR2` beside it, gets the tags `分級|限制級` and `地點|京都` at 09:00 and the rating 2 at 09:05, and loses `分級|限制級` at 10:00
- **THEN** the record of `a.CR2` has no tag, before any refresh, the last change in the log has one entry, and the photo shows while restricted items are hidden
- **AND** so does the raw once it is copied or moved to `匯出`, or `a.jpg` is deleted or moved there

#### Scenario: a change that is undone

- **WHEN** the change that gave `a.jpg` the tag is undone, and then the undo
- **THEN** the record of `a.CR2` has no tag after the first, and the tag after the second

#### Scenario: a tag of which the last change says nothing

- **WHEN** the `iPhone` gives `a.HEIC`, with `a.MOV` beside it, the tag at 09:55, and the `MacBook`, which has not heard of this, gives it the rating 5 at 10:00 (RECORDS-39.2), or it gets the rating in the app, and then another program writes the tag into the record, the library is refreshed, and a person takes the tag off `a.HEIC`
- **THEN** both records had the tag after the refresh, neither has it from then on, and the photo shows while restricted items are hidden

#### Scenario: an app without this rule takes it off

- **WHEN** `a.jpg` and `a.CR2` have the tag, the `iPhone`, whose app does not have this rule, takes it off `a.jpg` alone at 10:00, and the library is refreshed
- **THEN** the record of `a.CR2` has no tag, and the photo shows while restricted items are hidden

#### Scenario: a raw that was deleted

- **WHEN** `a.jpg` and `a.CR2` have the tag, the raw is deleted, the library is refreshed, and the tag is then taken off `a.jpg`, by this app, or by the one on the `iPhone` and the library is refreshed
- **THEN** no record has the tag

#### Scenario: a tag of its own

- **WHEN** a library also restricts `私人`, another program wrote a record of `a.CR2` with the tags `私人` and `相機|RAW`, and one of `c.CR2` with the tag `分級|限制級`, both with the time 08:00, or both with none, and `a.jpg` and `c.jpg` get the tag `分級|限制級` at 09:00 and lose it at 10:00
- **THEN** the record of `a.CR2` has the tags `私人`, `相機|RAW`, and `分級|限制級` after the first change, and `私人` and `相機|RAW` from the second on, also after a refresh, and that of `c.CR2` always has its tag

#### Scenario: a tag that an `.xmp` file carries, too

- **WHEN** `a.jpg` and `a.CR2` have no record, `a.xmp` beside them carries the tag `分級|限制級` (RECORDS-29.1), the library is refreshed, and a person takes the tag off `a.jpg`
- **THEN** both records had it, and neither has it from then on, also after two more refreshes

#### Scenario: a run, and its undo

- **WHEN** a run gives `旅行/a.jpg`, with `旅行/a.CR2` beside it, the tag `分級|限制級`, and moves both to `京都` or leaves them where they are, and the run is then undone
- **THEN** both records have the tag after the run, and neither has it after the undo, each time before any refresh and after one, and the line of the run has one entry

### Requirement: RECORDS-59.1 A raw or a video whose photo is gone gets the restricted tags of its record

WHEN a library is brought up to date, and a raw or a video has no photo of its name (Purpose) beside it, and no record, or one without a time, the core SHALL give it the restricted tags of another photo as if that were there (RECORDS-56.1). This is each photo of its name of which the tag file of its folder has a record when that begins, and the one with which a run or an undo was to move it from where it still is: the main file of its item, where that is no video. As long as this last one is where the run or the undo took it, it gives no tag, and the record of the raw or the video is not known (PHOTOLIST-38.2).

#### Scenario: a photo that was deleted before

- **WHEN** a tag file has a record of `a.jpg` with the tag `分級|限制級`, and none of `a.CR2`, or one with the rating 3 and no time, only the raw is there, and the library is refreshed
- **THEN** the raw is hidden while restricted items are
- **AND** once a person takes the tag off the raw, it shows, also after two more refreshes, and after the tag gets another name in the tag list, which the record of `a.jpg` then has
- **AND** it is the same for `a.HEIC` and the video `a.MOV`

#### Scenario: a raw that comes before its photo

- **WHEN** a drive brings the tag file of a folder, in which `a.jpg` has the tag `分級|限制級`, then `a.CR2`, and last `a.jpg`, and the library is refreshed after each of the two
- **THEN** the raw is hidden at first, and then the photo
- **AND** once the tag is taken off `a.jpg`, both show

### Requirement: RECORDS-60.1 Raws and videos follow their photo where the tag list changes

WHEN a save of the tag list renames, moves, merges, or deletes a restricted tag (RECORDS-26.1, RECORDS-27.1), the core SHALL first have all raws and videos follow their photos (RECORDS-56.1, RECORDS-57.1). Where a raw or a video of a photo, or a missing one of its name, then has the tag from that photo (Purpose), the core SHALL change it as in the photo's record, with the time of that record, where that is the later one, and SHALL log the change of the photo alone, other than RECORDS-26.1 and RECORDS-27.1 say. This also holds where the photo is a raw itself, and both have the tag. The core SHALL log the change of a raw or a video whose photo is gone like that of every other photo.

#### Scenario: a tag that is renamed, merged, or deleted

- **WHEN** `a.jpg` with `a.CR2`, or `a.HEIC` with `a.MOV`, has the tag `分級|限制級`, and this is renamed to `秘密`, merged into `分級|私人`, or deleted
- **THEN** the record of the raw or the video has the new path, or no tag, as that of the photo has, and the change in the log has one entry, also where the raw or the video was deleted before
- **AND** once the new tag is taken off the photo, the other record has none either
- **AND** where `a.jpg` was deleted before, and not the raw, the tag is deleted, and this change is undone, the raw has the tag again
- **AND** where a person gave the raw the tag at 08:00, before `a.jpg` got it, the raw has the new path alone, or no tag, too, also after two refreshes

#### Scenario: an app without this rule took the tag off before

- **WHEN** `a.jpg` and `a.CR2` have the tag `分級|限制級`, the `iPhone`, whose app does not have this rule, takes it off `a.jpg` alone, and the `MacBook` renames the tag to `秘密` before it has brought the library up to date
- **THEN** neither record has a restricted tag, and the photo shows while restricted items are hidden

### Requirement: RECORDS-62.1 What a raw or a video has from its photo takes nothing else away

WHERE the newest that the library holds for a raw or a video (RECORDS-18.3) is a record that only follows its photo, WHEN the library is brought up to date, the core SHALL take the record that there would be without those that only follow, if there is any, and SHALL change it as follows:

- it loses the restricted tags that the photo lost between its time and that of the newest, also one that the photo got only in between; where no log says that, the record of the photo that has the time of the newest does,
- it gets those restricted tags of the newest that the photo has or had, or that no logged change of the raw or the video states,
- it gets the time of the newest, and each field of it that the core does not recognize (RECORDS-4.2),
- it keeps what a person has said of it (RECORDS-49.1) only where the newest states it too.

The records that give way where two versions of a tag file are joined (RECORDS-13.1) count here too, also one whose identifier states another place, but the same size and modification time. A record that is later than every logged change of the raw or the video SHALL NOT count while it lacks a restricted tag that the newest has, that these changes leave, and that the photo never had: the change that took the tag off, or did not know of it, can still come. A raw or a video counts as one also where somebody gave it the name of a photo. A record only follows the photo where

- another photo, which can be a raw too, has or had in any folder the name that the raw or the video has or had up to the last `.`, has or had a restricted tag, and has or had a record of the same time, or, like this one, without a time,
- and this one has, besides restricted tags that this other photo has or had, no tag and no value, or just what the `before` or the `after` of a logged change of the raw or the video has besides such tags.

#### Scenario: a raw that is moved alone

- **WHEN** a library also restricts `私人`, another program wrote a record of `旅行/a.CR2` with the tags `相機|RAW` and `私人`, the title `清水寺`, the rating 3, and `"x-agent": {"run": 3}`, `a.jpg` beside it gets the tag `分級|限制級` at 09:00 and the rating 4 at 09:30, somebody moves the raw alone to `匯出` in Finder, where it keeps its name or gets another one, and the library is refreshed; the cloud drive first brings the `iPhone` the tag file of `旅行`, where a refresh then gives the raw a record with the tag `分級|限制級` alone, and after that the tag file of `匯出` and then the raw, or the raw and then the tag file as another version (RECORDS-13.1), with a refresh after each
- **THEN** on both devices the record of the raw in `匯出` has all three tags, the title, the rating 3, the `x-agent`, and the time 09:30, the raw is hidden while items with `分級|限制級` are, and no log has a new line
- **AND** where a person takes the tag off `a.jpg` on the `iPhone` at 10:00, before the rest has come, the record has the other two tags and the time 10:00
- **AND** it is the same for the video `a.MOV` of `a.HEIC`, or of the raw `a.CR2`

#### Scenario: a raw that is moved to its photo

- **WHEN** a person, or another program, gives the raw `匯出/a.CR2` these values at 08:00, `旅行/a.jpg` gets the tag `分級|限制級` at 09:00, and somebody moves the raw to `旅行` in Finder; the cloud drive brings the `iPhone` the new file first, and a refresh gives it a record with this tag alone while the old one is still there; after that the old file goes, before or after the tag file of `旅行` comes as another version (RECORDS-13.1)
- **THEN** on both devices the record of `旅行/a.CR2` has all three tags, the title, the rating 3, and the time 09:00, and no log has a new line

#### Scenario: a raw of which another device knows more

- **WHEN** the `MacBook` gives `a.CR2` the tag `私人` at 08:30, or another program there writes a record of it as above, or both devices have this record and the `MacBook` changes the rating to 5 at 08:30, the `iPhone`, which has not heard of it, gives `a.jpg` the tag `分級|限制級` at 09:00 and the rating 4 at 09:10, another program adds `"x-people": ["小明"]` to the record that `a.CR2` has there then, and after that the log comes, or the tag file as another version (RECORDS-13.1)
- **THEN** on both devices the record of `a.CR2` has what the `MacBook` had, the tag `分級|限制級`, the `x-people`, and the time 09:00
- **AND** it still has what the `MacBook` had, and not this tag, once the tag is taken off `a.jpg`
- **AND** where both devices have this record, and the `iPhone` gives it the title `音羽山` at 08:40, before its tag, the record has this title and the rating 5
- **AND** where a person at the `MacBook` only said of `a.CR2` that it is not restricted, its record has the tag alone, and says nothing of this any more

#### Scenario: a private tag of its own, and a log that comes late

- **WHEN** a library also restricts `私人`, a person at the `MacBook` gives `a.CR2` this tag at 08:30, the `iPhone`, which has not heard of it, gives `a.CR2` the rating 3 at 08:40, `a.jpg` gets the tag `分級|限制級` at the `MacBook` at 09:00, and the cloud drive brings the `iPhone`'s tag file as another version (RECORDS-13.1), and its log only later
- **THEN** the record of `a.CR2` has both tags and the time 09:00, and once the log has come, the rating 3 too
- **AND** where the tag is taken off `a.jpg` at 10:00, before the log has come, the record has the tag `私人` and the time 10:00, and then the rating 3 too

#### Scenario: other versions of the tag file

- **WHEN** another program wrote a record of `a.CR2` with the tag `相機|RAW`, the title `清水寺`, and the rating 3, `a.jpg` gets the tag `分級|限制級` at 09:00 and `分級|私人` too at 09:30 where nobody has heard of that, and the cloud drive then keeps this record and that of 09:00 as versions of the tag file
- **THEN** the record of `a.CR2` has all three tags, the title, the rating 3, and the time 09:30
- **AND** it is the same where a person already gave `a.CR2` the rating 3, while it had the first private tag
- **AND** where no record states a time, and `a.jpg` has the tag `分級|限制級` by another program, the record of `a.CR2` has this tag, the other three values, and no time
- **AND** where the version is about another raw, which was `a.CR2` before and had another size, the record of `a.CR2` has the tags of `a.jpg` alone

#### Scenario: what a person took off a raw

- **WHEN** a person at the `MacBook` gives `a.CR2` these values, with the private tag `私人`, at 08:00 and clears it at 08:30, `a.jpg` gets the tag `分級|限制級` at 09:00, and the cloud drive keeps an older version of the tag file, or brings the `iPhone`, which has only heard of the first change, the tag file and, after a refresh, the log
- **THEN** the record of `a.CR2` has the tag `分級|限制級` alone, and the time 09:00
- **AND** it is the same where the `iPhone` gives `a.jpg` the tag, and then the log comes

#### Scenario: what another program wrote

- **WHEN** a person gives `a.CR2` these values at 08:00, another program takes the title off with the time 08:30, and `a.jpg` gets the tag `分級|限制級` at 09:00
- **THEN** the record of `a.CR2` has the three tags, the rating 3, no title, and the time 09:00
- **AND** where `a.jpg` had the tag before, and the program leaves `a.CR2` this tag alone with the time 09:30, or `a.jpg` was never private, and the program empties the record of `a.CR2` and gives both files the time 09:00, the record of `a.CR2` stays as the program wrote it

### Requirement: RECORDS-65.1 A person can give a photo a heart

WHERE a person has given a photo a heart, the core SHALL state it with the photo's values, as `"favorite": true` in its record and in each `before` and `after` of a log that has it, SHALL state `"favorite": false` there once the heart is taken away, also by an undo, and no such field where nobody has given the photo one, SHALL read a record, a `before`, and an `after` without the field as one that says nothing of a heart, and SHALL otherwise treat the heart as a value of its own, wherever a requirement says what becomes of the rating, but read none from a photo (RECORDS-28.4). A version of the app that does not know of hearts leaves in a record the `favorite` that it finds there, gives this record a new time with its next change, and says nothing of a heart in the log. So, WHERE a line has given the photo a heart or taken one away, the core SHALL find out whether it has one (RECORDS-61.1) by the lines that say something of it alone, and SHALL take a record or a `before` to which only other lines gave its time for one that says nothing of a heart; a line that states the same in `before` and `after` has only found it. WHILE a photo that had no record has nothing but a heart, or nothing but one that was taken away, the core SHALL state `"noRecord": true` beside it, and SHALL do with the photo, as the same versions do, what RECORDS-51.1 says of one without a record: read what it carries, keep that with it, and not know its record while that cannot be read. Where the record is known, the core SHALL say that the photo has one WHILE it has the heart (PHOTOLIST-6.4).

#### Scenario: in the record and in the log

- **WHEN** `a.png` has the rating 4, `b.png` and `c.png` have no record, one change gives `a.png` and `b.png` a heart, another gives `c.png` the rating 3, and a third takes the heart of `b.png` away
- **THEN** the record of `a.png` has the rating 4 and `"favorite": true`, that of `b.png` `"favorite": false`, and that of `c.png` no such field
- **AND** in the log, each `before` of the first change has no such field and each `after` has `true`, the third has `true` in its `before` and `false` in its `after`, and the second has no such field
- **AND** the core reports a heart of `a.png` alone, also after the folder is opened again

#### Scenario: an undo

- **WHEN** one change gives `a.png`, which has the rating 4, and `b.png` a heart, the heart of `b.png` is taken away and given again, `a.png` gets the rating 5, and the first change is undone
- **THEN** the record of `a.png` has the rating 5 and `"favorite": false`, and that of `b.png` still has its heart and is reported as left (RECORDS-21.3)
- **AND** once this undo is undone, `a.png` has its heart again, and the rating 5

#### Scenario: two devices

- **WHEN** the `iPhone` does with the heart of `旅行/IMG_0001.jpg` what a row says, the `MacBook`, which has not heard of this, gives the photo the rating 5 at 10:00, both devices have synced since, with the tag file of either, and the library is brought up to date
- **THEN** the photo has the rating 5, and a heart or none as in its row, on both devices, and no log has a new line

| The photo had | The `iPhone` | The photo has |
|---|---|---|
| no heart | gives it one at 09:55 | a heart |
| no heart | gives it one at 10:05 | a heart |
| a heart | takes it away at 09:55 | none |
| a heart | takes it away at 10:05 | none |

#### Scenario: a version that does not know of hearts

- **WHEN** an older version of the app on the `iPhone` gives `旅行/IMG_0001.jpg` the rating 5 at 10:05, in a line that says nothing of a heart, and in a record with the `favorite` of its row, which it had found there, both devices have synced since, and the library is brought up to date, twice
- **THEN** the photo has the rating 5, the time 10:05, and a heart or none as in its row, and no log has a new line

| What the other device had done, and the `iPhone` had heard of only as far as its record says | The record of the `iPhone` | The photo has |
|---|---|---|
| gave the photo a heart at 09:00 | `true` | a heart |
| gave it one at 09:00, and took it away at 10:00 | `true` | none |
| gave it one at 08:00, took it away at 09:00, and gave it again at 10:00 | `false` | a heart |
| gave it one at 09:00, and undid that at 10:00 | `true` | none |
| gave it one at 10:00 | no such field | a heart |
| nothing: another program wrote the `favorite` into the record | `true` | a heart |

#### Scenario: nothing but a heart

- **WHEN** `a.png` has no record and gets a heart at 09:00, and `a.xmp`, which carries the title `清水寺` and the tag `分級|限制級`, comes beside it after that, and the library is brought up to date
- **THEN** its record and the `after` of the change had `"favorite": true` and `"noRecord": true`, and the record then has the heart, the title, the tag, and the time 09:00, and no `noRecord`
- **AND** once the heart is taken away, it still has the title and the tag
- **AND** where it gets the rating 3 before `a.xmp` comes, its record has the heart, the rating, and no `noRecord`
- **AND** where the library restricts `分級|限制級`, and the drive cannot fetch `a.xmp`, the record of `a.png` is not known (PHOTOLIST-6.4), so that the photo is left out while restricted items are hidden (SEARCH-16.2)

#### Scenario: a photo that only the other device had read

- **WHEN** the record of `旅行/IMG_0001.jpg` has the title `稻妻的雷`, the tag `分級|限制級`, and no time, since the `MacBook` has read them from the photo, the `iPhone`, which had not, gives the photo a heart at 10:00, its log comes, the library is brought up to date, and the `iPhone`, which has not heard of that, gives the photo the rating 4 at 11:00, with this version of the app or with one that does not know of hearts
- **THEN** the record has that title, that tag, the heart, and the time 10:00, and once the second line has come and the library is brought up to date, also the rating, and the time 11:00

#### Scenario: a heart from one device, and a tag from another

- **WHEN** the `MacBook` gives `旅行/IMG_0001.jpg`, which has no record, or the tag `海邊` and the rating 2, a heart at 09:55, or at 10:05, the `iPhone`, which has not heard of this, gives it the tag `分級|限制級` and the title `夜景` at 10:00, both devices have synced since, with the tag file of either, the library is brought up to date, and then the heart is undone
- **THEN** the photo has the heart until it is undone, and before and after that the tags and the rating that it had, `分級|限制級`, and the title `夜景`

#### Scenario: a heart of which no line tells

- **WHEN** the `MacBook` gives `旅行/IMG_0001.jpg` a heart at 09:00, an older version of the app on the `iPhone`, which had found it, gives the photo the rating 5 at 10:05, the tag file and the log of the `iPhone` come to the `iPad`, but not yet the log of the `MacBook`, and the `iPad` gives the photo the rating 3 at 11:00
- **THEN** the photo has the heart and the rating 3 on the `iPad`, also once the log of the `MacBook` has come and the library is brought up to date

#### Scenario: a photo that is moved and changed

- **WHEN** `a.png` has a heart and no other value, is moved to `旅行` in Finder, is then changed by another program there, is moved to `京都` by a run that gives it the title `清水寺`, and this run is undone, and the library is brought up to date after each step
- **THEN** it has the heart each time

### Requirement: RECORDS-68.1 A person can say that a folder is a set

WHEN asked to make folders sets, or to end that they are, the core SHALL do so as one change, which it adds to the device's log first, as a line with an empty `records` and with `pictureSets` (RECORDS-15.3), and then states in the tag file of each folder, in the field `pictureSet` beside its records, each with the fields of the table and with a time that only goes forward (RECORDS-8.1), SHALL leave out a folder that is already what was asked, and write nothing where none is left (RECORDS-9.1), and SHALL refuse all of them, and name the folder, where one cannot be made a set (Purpose), and all where the library was opened without a device (RECORDS-34.1). A folder of which nothing is said is no set, and so is one whose mark has no `is`.

| Field | What it states | Where |
|---|---|---|
| `is` | `true` for a set, `false` once that has ended | in the tag file and in the log |
| `changed` | when this was said, as the time of a record | in both |
| `folder` | the path of the folder at that moment | in both |
| `before` | the mark that the folder had until then, with these three; absent where it had none | in the log |

#### Scenario: said, and ended

- **WHEN** `漫畫/第一話` holds `1.png` without a record and `2.png` with the rating 4, `漫畫/第二話` holds `1.png`, and neither photo of it has a record, both folders are made sets at 09:00, and `漫畫/第一話` is ended at 09:30
- **THEN** after the first, the tag file of each has `pictureSet` with `is` `true`, `changed` `2026-12-20T09:00:00.000Z`, and its own path as `folder`, beside the same records as before, of which `漫畫/第二話` has none, and the log has one line, with an empty `records` and with two entries in `pictureSets`, which have these three and no `before`
- **AND** then `漫畫/第一話` has `is` `false` and 09:30, and the entry of the second line has as its `before` what the tag file had
- **AND** `漫畫` has no tag file, and is no set

#### Scenario: what is so already

- **WHEN** `漫畫/第一話` is a set since 09:00, and it and `漫畫/第二話`, which is none, are made sets at 09:10, and then once more, and `旅行`, of which nothing is said, is ended
- **THEN** the second change names `漫畫/第二話` alone, and nothing is written after it

#### Scenario: a clock that is behind

- **WHEN** a folder is made a set at 09:05, and this is ended at 09:00 by the clock of another device
- **THEN** it is none, and its mark has the time 09:05:00.001

#### Scenario: what cannot be a set

- **WHEN** `旅行` is to be made a set together with the library's own folder, `不在`, which is not there, `空的`, which holds nothing, `漫畫`, whose photos are all in the folders inside it, `筆記`, which holds only `說明.txt`, `樂譜.pages`, `.隱藏`, `_photocase`, or `旅行/a.png`
- **THEN** the core refuses it with an error that names that folder, in Chinese, and nothing has changed

#### Scenario: beside other changes

- **WHEN** a tag file has `"x-folder": 1`, its folder is made a set, and a photo in it then gets the rating 5, also through a library that was opened before
- **THEN** the tag file has all three
- **AND** where `{"pictureSet": {"is": true}, "records": []}` was written by hand, the folder is a set, and one that ends it at 09:00 has this mark as its `before`

### Requirement: RECORDS-69.1 The last thing that was said of a folder counts

WHEN a library is brought up to date, the core SHALL take for each folder with a photo of its own the mark with the latest time of those that its tag file, the other versions of this file, and the logs state for it, of two with one time the one that says that it is a set, and SHALL have the tag file state it; and SHALL take a mark of a log for that of the folder at its path, but not where the tag file of another folder states the same `folder` and `changed`, since the folder of which this was said is elsewhere by now, nor where a later entry of the logs has it as its `before`.

#### Scenario: two devices

- **WHEN** the `MacBook` says of `漫畫/第一話` what a row says, and the `iPhone`, which has not heard of it, what the row says of that one, both logs have come, with the tag file of either, and the library is brought up to date on both
- **THEN** the folder is on both what the row says, the tag file states it, and no log has a new line

| The `MacBook` | The `iPhone` | The folder is |
|---|---|---|
| a set at 09:00 | none at 09:10, after it had been a set since 08:00 | none |
| a set at 09:20 | none at 09:10, after it had been a set since 08:00 | a set |
| a set at 09:00 | nothing, but it gave a photo in it the rating 5 at 09:10 | a set |
| none at 09:00, after it had been a set since 08:00 | a set at 09:00 | a set |

#### Scenario: another version of the tag file

- **WHEN** the tag file of a folder says that it is a set since 09:00, the drive keeps another version of it, which says that this ended at 09:30 and holds a record that the first one lacks, or the two are the other way round, no log says anything, and the library is brought up to date
- **THEN** the folder is none, the tag file has the later mark and the record, and the drive keeps no other version

#### Scenario: a folder that is moved in Finder

- **WHEN** `漫畫/第一話` is made a set, Finder renames it to `漫畫/01`, or moves it to `書櫃/第一話`, another folder with photos comes to `漫畫/第一話`, and the library is brought up to date
- **THEN** the first is a set at its new place, and the other one is none, also where the first is ended there and the library is brought up to date once more
- **AND** where two sets take each other's names, and one of them had ended, each still is what it was

#### Scenario: a copy

- **WHEN** Finder copies a set, and the copy is ended
- **THEN** the first is still a set, and the copy is none

#### Scenario: a mark that the drive has dropped

- **WHEN** a folder is made a set, the drive puts an older version of its tag file, without the mark, in the place of this one, or removes the file, and the library is brought up to date
- **THEN** the tag file has the mark again, with its time and its `folder`

#### Scenario: a folder that is gone

- **WHEN** a set is deleted in Finder, or all its photos are moved out of it and its tag file is removed, and the library is brought up to date
- **THEN** no folder and no tag file has come back
- **AND** where a photo comes to that path again, the folder is a set

#### Scenario: nothing to say

- **WHEN** a library with a set, a folder that was one, and a folder of which nothing is said is brought up to date twice
- **THEN** no file has changed, and no log has a new line

### Requirement: RECORDS-70.1 What was said of folders is undone

WHEN asked to undo a change that made folders sets, or ended that, whichever device made it, the core SHALL give each of these folders back what the change found, a folder that had no mark `is` `false`, with a new time and as one change with `undoes` (RECORDS-20.2), which can be undone in the same way, and SHALL leave a folder whose mark is no longer that of the change, or that has none any more at this path, and report it (RECORDS-21.3).

#### Scenario: two folders, and back again

- **WHEN** the `MacBook` makes `漫畫/第一話`, which had ended at 08:00, and `漫畫/第二話`, of which nothing was said, sets at 09:00, and the `iPhone` undoes this at 10:00, and then undoes the undo at 10:10
- **THEN** both are none after the first, with the time 10:00, and sets after the second, with 10:10, and the log of the `iPhone` has two lines, each with `undoes`, an empty `records`, and two entries in `pictureSets`

#### Scenario: what changed since

- **WHEN** three folders are made sets, the first is ended and made a set again, the second is renamed in Finder, and the change is undone
- **THEN** the third is none, the other two are still sets, and the core reports the path of both as the change has it
