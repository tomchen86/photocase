# Records

## Purpose

What is recorded for each photo, its tags, title, description, rating, and source, in the tag file of its folder: how a record is changed, how the changes of two devices meet, what each device's log is for, and how a record follows its file and the tag list.

A photo here is any file under the library's folder, at any depth, other than the library's own files (the folder `_photocase` with what it holds, and every tag file) and other than a file or a folder whose name starts with `.`. A photo is named by its path from the library's folder, with `/` between the names: `旅行/京都/IMG_0001.jpg`.

Bringing a library up to date is one step that the app and the tool ask for. In it the core joins the versions a cloud drive kept of a file, applies the logs, lets records follow files that moved, and reads first records, in this order. It gives no record a time of its own, so two devices that bring the same files up to date get the same result. The rules for the library's own files in that step are in `docs/specs/library/spec.md`.

## Requirements

### Requirement: RECORDS-1.1 A folder's records are in its `_photocase.json`

The core SHALL keep the records of the photos in a folder in that folder's tag file, `_photocase.json`, a JSON file that is not hidden, with one record for each photo, found by the photo's filename, and SHALL create a tag file only with its first record.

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

### Requirement: RECORDS-2.1 What a record holds

The core SHALL keep in a record the photo's filename, its file size in bytes, its tags as full paths written with `|`, its title, its description, its rating from 0 to 5, its source, and the time the record last changed, written in UTC to the nearest millisecond, and SHALL read a field that a record in the tag file does not state as empty: no tags, an empty text, the rating 0, no size, and a time before every other time.

#### Scenario: every field

- **WHEN** `旅行/IMG_0001.jpg`, a file of 1,200 bytes, gets the tags `角色|原神|雷電將軍` and `地點|京都`, the title `稻妻的雷`, the description `官方插畫`, the rating 4, and the source `https://example.com/art/1`, at 2026-12-20 09:00:00.000 UTC
- **THEN** its record in `旅行/_photocase.json` has the `filename` `IMG_0001.jpg`, the `size` 1200, the `tags` `角色|原神|雷電將軍` and `地點|京都` as two texts in this order, the `title` `稻妻的雷`, the `description` `官方插畫`, the `rating` 4, the `source` `https://example.com/art/1`, and the `changed` `2026-12-20T09:00:00.000Z`
- **AND** the core reports the same for the photo, also after the folder is opened again

#### Scenario: a record that states only its filename

- **WHEN** `旅行/_photocase.json` holds `{"records": [{"filename": "IMG_0001.jpg"}]}`
- **THEN** the record of `旅行/IMG_0001.jpg` has no tags, an empty title, description, and source, the rating 0, no size, and no time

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

### Requirement: RECORDS-4.1 Fields the core does not recognize are kept

WHEN the core rewrites a tag file, the core SHALL keep every field it does not recognize at the top of that file and in each record, also when the record's values change, when the record is given to another file, and when it is moved to another folder's tag file.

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

- **WHEN** `旅行/_photocase.json` holds `"x-folder": "mine"` and a record for `IMG_0001.jpg` with `"x-agent": "old"`, changed at 09:00, the cloud drive keeps another version that holds `"x-folder": "theirs"` and a record for the same photo with `"x-agent": "new"`, changed at 10:00, and the library is brought up to date
- **THEN** the record of `IMG_0001.jpg` has `x-agent` with the value `new`
- **AND** the file's `x-folder` is still `mine`

### Requirement: RECORDS-5.1 A tag file that cannot be read is reported and left alone

IF a tag file is not valid JSON, holds a value of another kind than the core expects there, `null` included, or holds two records with the same filename, THEN the core SHALL report which file, SHALL leave it unchanged, SHALL refuse every change to a record of that folder, and SHALL go on with the other folders where it works on the whole library.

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

### Requirement: RECORDS-6.1 The core never opens a photo file for writing

The core SHALL NOT open a photo file for writing.

#### Scenario: photo files that cannot be written

- **WHEN** every photo file of a library can only be read, and a photo gets tags, a title, and a rating, has them cleared, has that undone, a tag it carries is renamed in the tag list, a photo that was renamed outside the app takes its record, and a photo takes its first record from the tags its file carries
- **THEN** each of these is done
- **AND** every photo file has the bytes and the modification time it had before

### Requirement: RECORDS-7.1 A change writes each photo's new values to its record

WHEN the tags, title, description, rating, or source of photos are changed, the core SHALL write each photo's new values to its record, creating the record where the photo has none, with the size of the photo's file at that moment and the time of the change, and SHALL leave what was not changed as the record had it.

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

### Requirement: RECORDS-12.1 A change the core cannot record is refused as a whole

IF a change gives a rating below 0 or above 5, gives a tag whose path has a name that is empty or only white space, or names something that is not a photo of the library, THEN the core SHALL refuse the whole change and SHALL write nothing.

#### Scenario: a rating outside 0 to 5

- **WHEN** `旅行/IMG_0001.jpg` is given the rating 6, or the rating -1
- **THEN** the core refuses, the photo has no record, and the library has no tag file and no log

#### Scenario: a tag with an empty name

- **WHEN** `旅行/IMG_0001.jpg` is given the tag `人物||家人`, the tag `人物|   ` (three spaces), or a tag with an empty path
- **THEN** the core refuses and names that tag, and the photo has no record

#### Scenario: not a photo of the library

- **WHEN** a tag is put on `旅行/IMG_0009.jpg`, which is not there, on the folder `旅行`, on `_photocase/settings.json`, on `旅行/_photocase.json`, on `旅行/.DS_Store`, or on `../外面.jpg`, a file beside the library's folder
- **THEN** the core refuses and names that path, and writes nothing

#### Scenario: one photo of two

- **WHEN** one change gives `旅行/IMG_0001.jpg` the rating 4 and `旅行/IMG_0002.jpg` the rating 6
- **THEN** the core refuses, neither photo has a record, and the library has no log

### Requirement: RECORDS-13.1 Two versions of a tag file are merged photo by photo

WHEN a library is brought up to date and the cloud drive keeps other versions of a tag file, the core SHALL take those versions in the order the drive lists them and, for each photo, SHALL put a version's record in the place of the tag file's only where it changed later, SHALL add the records of the photos the tag file has no record for, SHALL replace the tag file only where that changed a record, and SHALL then remove the other versions.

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

### Requirement: RECORDS-15.1 A device's changes go to its own log first

WHEN a device changes records, the core SHALL append one line to the file `_photocase/logs/<the device's name>/<the day of the change in UTC, as yyyy-mm-dd>.jsonl`, a JSON object with an `id` that no other change has, the `time` of the change, and in `records`, for each record that changed, its `folder`, `filename`, `size`, new time as `changed`, and values from `before` and `after` the change, and SHALL do so before it replaces a tag file.

#### Scenario: one change to two photos

- **WHEN** the device `MacBook` gives `旅行/京都/IMG_0001.jpg`, a file of 1,200 bytes whose record has the tag `地點|京都`, the rating 4, and `IMG_0002.jpg` in the library's folder, a file of 800 bytes without a record, the title `封面`, in one change at 2026-12-20 09:00:00.000 UTC
- **THEN** `_photocase/logs/MacBook/2026-12-20.jsonl` holds one line, a JSON object with the `time` `2026-12-20T09:00:00.000Z` and an `id` that is not empty
- **AND** its `records` has one entry with the `folder` `旅行/京都`, the `filename` `IMG_0001.jpg`, the `size` 1200, the `changed` `2026-12-20T09:00:00.000Z`, a `before` with the tag `地點|京都` and no rating, and an `after` with the tag `地點|京都` and the rating 4
- **AND** it has one entry with an empty `folder`, the `filename` `IMG_0002.jpg`, the `size` 800, a `before` without values, and an `after` with the title `封面`
- **AND** the core lists that change, with the device `MacBook`, among the changes the logs hold

#### Scenario: a second change on the same day

- **WHEN** the device makes a second change at 2026-12-20 23:59:59.999 UTC
- **THEN** the same file holds two lines, the first as it was, and the two `id`s differ

#### Scenario: a change on the next day

- **WHEN** the device makes a change at 2026-12-21 00:00:00.000 UTC
- **THEN** `_photocase/logs/MacBook/2026-12-21.jsonl` holds that change, and `2026-12-20.jsonl` is unchanged

#### Scenario: the time a record gets

- **WHEN** the record of `旅行/IMG_0001.jpg` was changed at 09:05:00.000 and the device gives the photo the rating 5 at 09:00:00.000
- **THEN** the log line's `time` is `2026-12-20T09:00:00.000Z`, and its entry's `changed` is `2026-12-20T09:05:00.001Z`

#### Scenario: the tag file cannot be replaced

- **WHEN** nothing can be written in the folder `旅行`, and the device puts the tag `地點|京都` on `旅行/IMG_0001.jpg`
- **THEN** the core reports that the change failed, and the device's log holds the change
- **AND** once `旅行` can be written again and the library is brought up to date, the record of `旅行/IMG_0001.jpg` has that tag

### Requirement: RECORDS-16.1 The core writes only the device's own log

The core SHALL NOT write to, rename, or remove a log of another device.

#### Scenario: a second device works in the library

- **WHEN** the device `MacBook` has logged two changes, and the device `iPhone` then changes a record, undoes one of `MacBook`'s changes, renames a tag that records carry, and brings the library up to date after the tag file lost a change that `MacBook` logged
- **THEN** `_photocase/logs/MacBook` holds the same files with the same bytes as before
- **AND** each of the `iPhone`'s changes, and its undo, is in `_photocase/logs/iPhone`

### Requirement: RECORDS-17.1 A device's name can be a folder's name

IF the name a device is given is empty, is only white space, starts with `.`, or contains `/`, THEN the core SHALL refuse it.

#### Scenario: names that are refused

- **WHEN** a device is given an empty name, the name `   ` (three spaces), `.MacBook`, or `家裡/MacBook`
- **THEN** the core refuses

#### Scenario: a name that is taken

- **WHEN** a device is given the name `Tom 的 MacBook Air`
- **THEN** its log is in `_photocase/logs/Tom 的 MacBook Air`

### Requirement: RECORDS-18.1 A newer change in a log is applied to the tag file

WHEN a library is brought up to date, the core SHALL take the changes that every device's log holds in the order of the times they gave their records, those of the same time in the order of the code points of the devices' names, and for each record in them whose photo, a file of that folder, name, and size, is in the library and whose time is later than the time of the photo's record in the tag file, SHALL write the values from after the change to the photo's record, with that size and the time the change gave it, and SHALL log nothing.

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

#### Scenario: several changes to one photo

- **WHEN** the `MacBook`'s log holds changes that gave `旅行/IMG_0001.jpg` the rating 1 at 09:00 and the rating 2 at 11:00, the `iPhone`'s log holds one that gave it the rating 3 at 10:00, and the photo has no record
- **THEN** the record has the rating 2 and the time 11:00

#### Scenario: two devices at the same time

- **WHEN** the `iPhone`'s log holds a change that gave `旅行/IMG_0001.jpg` the rating 3 at 09:00:00.000, the `MacBook`'s log holds one that gave it the rating 4 at 09:00:00.000, and the photo has no record
- **THEN** the record has the rating 4, because `MacBook` comes before `iPhone`

#### Scenario: a record that was cleared

- **WHEN** a log holds a change that cleared the record of `旅行/IMG_0001.jpg` at 10:00, and the tag file's record for it has the tag `地點|京都`, changed at 09:00
- **THEN** the record is empty, with the time 10:00

#### Scenario: the photo is not there

- **WHEN** a log holds a change to `旅行/IMG_0001.jpg`, a file of 1,200 bytes, and `旅行` holds no file of that name, or holds a file of that name of 1,500 bytes
- **THEN** no record is written for that name

#### Scenario: the device's own log

- **WHEN** the tag file lost a change that the device's own log holds, and that device brings the library up to date
- **THEN** the record has the values from after that change

#### Scenario: brought up to date twice

- **WHEN** a library whose logs held a newer change is brought up to date a second time
- **THEN** the second time changes no file

### Requirement: RECORDS-19.1 A line of a log that cannot be read is left out and reported

IF a line of a log is not a JSON object that the core can read as a change, THEN the core SHALL leave that line out, SHALL use the other lines of the log, SHALL report the log, and SHALL leave the log unchanged.

#### Scenario: a line cut off in the middle

- **WHEN** `_photocase/logs/iPhone/2026-12-20.jsonl` holds one line with a change that gave `旅行/IMG_0001.jpg` the rating 5 and a second line `{"id": "b2", "time": "2026-12-20T10:00`, and the library is brought up to date
- **THEN** the record of `旅行/IMG_0001.jpg` has the rating 5
- **AND** the core reports `_photocase/logs/iPhone/2026-12-20.jsonl`, and that file is unchanged
- **AND** the core lists one change among the changes the logs hold

### Requirement: RECORDS-20.1 Undo puts back the values from before a logged change

WHEN asked to undo a change that a log holds, whichever device logged it, the core SHALL first apply to that change's photos the newer changes that the logs hold (RECORDS-18.1), SHALL then give each record whose time is the one that change gave it the values from before the change, and SHALL log this as a change of the device that undoes, with the `id` of the undone change as `undoes`.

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

#### Scenario: an undo is undone

- **WHEN** a change replaced the tag `地點|京都` by `地點|奈良`, it is undone, and the undo is then undone
- **THEN** the record has the tag `地點|奈良`

#### Scenario: the tag file lost the change

- **WHEN** the `MacBook` gave `旅行/IMG_0001.jpg`, whose record had the rating 2, the rating 5 at 09:00, the cloud drive then put the tag file back as it was before that change, and the `MacBook` undoes the change at 10:00
- **THEN** the record has the rating 2 and the time 10:00
- **AND** bringing the library up to date afterwards leaves it so

### Requirement: RECORDS-21.1 A record that changed again is left and reported

IF a record changed again after the logged change, or its photo is no longer in that folder under that name and with that size, THEN the core SHALL leave that record as it is, SHALL report it, and SHALL undo the rest of the change.

#### Scenario: one of two records changed again

- **WHEN** one change gave `旅行/IMG_0001.jpg` and `旅行/IMG_0002.jpg` the rating 5 at 09:00, `IMG_0002.jpg` got the title `夜景` at 09:30, and the change is undone at 10:00
- **THEN** the record of `IMG_0001.jpg` has the rating it had before
- **AND** the record of `IMG_0002.jpg` still has the rating 5, the title `夜景`, and the time 09:30
- **AND** the core reports `旅行/IMG_0002.jpg`, and the undo in the log has one entry, for `IMG_0001.jpg`

#### Scenario: every record changed again

- **WHEN** a change gave `旅行/IMG_0001.jpg` the rating 5, the photo then got the rating 3, and the change is undone
- **THEN** the record still has the rating 3, the core reports `旅行/IMG_0001.jpg`, and the log holds no undo

#### Scenario: a record that changed again and holds the same values

- **WHEN** a change gave `旅行/IMG_0001.jpg` the rating 5 at 09:00, the photo then got the rating 3 at 09:10 and the rating 5 at 09:20, and the first change is undone
- **THEN** the record still has the rating 5 and the time 09:20, and the core reports `旅行/IMG_0001.jpg`

#### Scenario: a change is undone twice

- **WHEN** a change is undone, and then undone a second time
- **THEN** the second time changes no record, reports each photo of the change, and logs nothing

#### Scenario: another device changed the record again, and only its log shows it

- **WHEN** the `MacBook` gave `旅行/IMG_0001.jpg` the rating 5 at 09:00, the `iPhone`'s log holds a change that gave it the rating 3 at 09:30, the tag file still holds the `MacBook`'s record, and the `MacBook` undoes its change at 10:00
- **THEN** the record has the rating 3 and the time 09:30, and the core reports `旅行/IMG_0001.jpg`

#### Scenario: the photo was renamed

- **WHEN** a change gave `旅行/IMG_0001.jpg` the rating 5, the file was then renamed to `清水寺.jpg` outside the app, the library was brought up to date, and the change is undone
- **THEN** the record of `旅行/清水寺.jpg` still has the rating 5, and the core reports `旅行/IMG_0001.jpg`

### Requirement: RECORDS-22.1 A change that no log holds cannot be undone

IF asked to undo a change that no log holds, THEN the core SHALL report that and SHALL change nothing.

#### Scenario: an `id` no log has

- **WHEN** the logs hold one change, and the core is asked to undo a change with another `id`
- **THEN** the core reports that no log holds that change, no record changes, and no log has a new line

### Requirement: RECORDS-23.1 A record follows its file to another name in the folder

WHEN a library is brought up to date, the file of a record is missing, and exactly one file in the same folder has the size the record states and no record, the core SHALL give that file the record, with the record's values and time under the file's name, and SHALL log nothing.

#### Scenario: a photo renamed outside the app

- **WHEN** the record of `旅行/IMG_0001.jpg` states the `size` 1200 and has the tag `地點|京都`, changed at 09:00, the file is renamed to `清水寺.jpg` in Finder, `旅行` also holds `IMG_0002.jpg`, of 1,500 bytes and without a record, and the library is brought up to date
- **THEN** the record of `旅行/清水寺.jpg` has the tag `地點|京都`, the `size` 1200, and the time 09:00
- **AND** `旅行/_photocase.json` holds one record, and none with the `filename` `IMG_0001.jpg`
- **AND** the library has no log

#### Scenario: the only file of that size already has a record

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and its only file of 1,200 bytes, `清水寺.jpg`, has a record of its own
- **THEN** both records stay as they are, and the core reports nothing

#### Scenario: a record without a size

- **WHEN** the record of `IMG_0001.jpg` states no size, the folder holds no `IMG_0001.jpg` and one file without a record, `清水寺.jpg`
- **THEN** the record stays under `IMG_0001.jpg`, and `清水寺.jpg` has no record

#### Scenario: a file that is not downloaded

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and its only file of 1,200 bytes, `清水寺.jpg`, is in a cloud drive and not downloaded
- **THEN** the record of `清水寺.jpg` is that record

#### Scenario: a file whose name starts with a dot

- **WHEN** the record of `IMG_0001.jpg` states the `size` 1200, the folder holds no `IMG_0001.jpg`, and holds two files of 1,200 bytes, `清水寺.jpg` and `.暫存.jpg`
- **THEN** the record of `清水寺.jpg` is that record, and the core reports nothing

### Requirement: RECORDS-24.1 A record follows its file to another folder

WHEN a library is brought up to date, the file of a record is missing, no file in the same folder has the size the record states and no record, and exactly one file elsewhere in the library has the record's filename, the size the record states, and no record, the core SHALL move the record, with its values and time, to the tag file of that file's folder, and SHALL log nothing.

#### Scenario: a photo moved to another folder

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200 and has the tag `地點|京都`, changed at 09:00, the file is moved to `旅行/京都/IMG_0001.jpg` in Finder, and the library is brought up to date
- **THEN** the record of `旅行/京都/IMG_0001.jpg` has the tag `地點|京都`, the `size` 1200, and the time 09:00
- **AND** `_photocase.json` in the library's folder is still there and holds no record
- **AND** the library has no log

#### Scenario: another name elsewhere

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, and the only file of 1,200 bytes in the library is `旅行/清水寺.jpg`
- **THEN** the record stays where it is, and `旅行/清水寺.jpg` has no record

#### Scenario: the file elsewhere already has a record

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, and `旅行/IMG_0001.jpg`, of 1,200 bytes, has the record with the rating 5
- **THEN** both records stay as they are

#### Scenario: a file in the same folder comes first

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, the library's folder holds one file of 1,200 bytes without a record, `封面.jpg`, and `旅行/IMG_0001.jpg` is also 1,200 bytes and has no record
- **THEN** the record of `封面.jpg` is that record, and `旅行/IMG_0001.jpg` has no record

### Requirement: RECORDS-25.1 A record that more than one file could take stays where it is

IF more than one file could take a record whose file is missing, or more than one such record could take the same file, THEN the core SHALL leave each of those records where it is and SHALL report it with the files that could take it.

#### Scenario: two files of the same size in the folder

- **WHEN** the record of `旅行/IMG_0001.jpg` states the `size` 1200, that file is missing, and `旅行` holds two files of 1,200 bytes without records, `a.jpg` and `b.jpg`
- **THEN** the record stays under `IMG_0001.jpg`, and neither file has a record
- **AND** the core reports `旅行/IMG_0001.jpg` with `旅行/a.jpg` and `旅行/b.jpg`

#### Scenario: two files of that name and size elsewhere

- **WHEN** the record of `IMG_0001.jpg` in the library's folder states the `size` 1200, that file is missing, and `旅行/IMG_0001.jpg` and `備份/IMG_0001.jpg` are both 1,200 bytes and have no records
- **THEN** the record stays where it is, and the core reports it with both files

#### Scenario: two records and one file

- **WHEN** the records of `旅行/IMG_0001.jpg` and `旅行/IMG_0002.jpg` both state the `size` 1200, both files are missing, and `旅行` holds one file of 1,200 bytes without a record, `清水寺.jpg`
- **THEN** both records stay as they are, and `清水寺.jpg` has no record
- **AND** the core reports each of the two records with `旅行/清水寺.jpg`

#### Scenario: no file could take the record

- **WHEN** the record of `旅行/IMG_0001.jpg` states the `size` 1200, that file is missing, and no file in the library has 1,200 bytes
- **THEN** the record stays where it is, and the core reports nothing

### Requirement: RECORDS-26.1 Records follow a tag that is renamed, moved, or merged

WHEN a tag list is saved in which a tag was renamed, moved, or merged into another, by itself or with a category it is in, and no earlier save applied that change, the core SHALL write the tag's new path in the place of each tag that names it (TAGS-19.1) in every record of the library, and SHALL log what one save changed in the records as one change of the device.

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

### Requirement: RECORDS-28.1 A photo without a record takes its first record from what its file carries

WHEN a library is brought up to date and a photo has no record and takes none from a file that went missing, the core SHALL read the tags, title, description, rating, and source that the photo's file carries as XMP, from a JPEG, PNG, HEIC, WebP, GIF, MP4, or MOV file, SHALL keep what it read, where that is anything, as the photo's first record, with the size of the file and without a time, and SHALL log nothing.

#### Scenario: each kind of file

- **WHEN** a library holds a JPEG, a PNG, a HEIC, a WebP, a GIF, an MP4, or a MOV file, written by exiftool with the `lr:hierarchicalSubject` `角色|原神|雷電將軍`, the `dc:subject`s `原神`, `雷電將軍`, and `海邊`, the `dc:title` `稻妻的雷`, the `dc:description` `官方插畫`, the `xmp:Rating` 4, and the `dc:source` `https://example.com/art/1`, and the library is brought up to date
- **THEN** the photo's record has the tags `角色|原神|雷電將軍` and `海邊`, the title `稻妻的雷`, the description `官方插畫`, the rating 4, and the source `https://example.com/art/1`
- **AND** the record states the size of the file and no `changed`
- **AND** the library has no log

#### Scenario: a JPEG that also has IPTC keywords

- **WHEN** a JPEG file carries the `dc:title` `稻妻的雷` and the `dc:subject` `海邊` as XMP, and IPTC keywords without an IPTC title
- **THEN** the photo's first record has the title `稻妻的雷` and the tag `海邊`

#### Scenario: a file that carries none of them

- **WHEN** a library holds only `旅行/IMG_0001.jpg`, a JPEG file without XMP, and `筆記.txt`, and is brought up to date
- **THEN** neither has a record, and the library has no tag file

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
- **THEN** bringing the library up to date gives the record the rating 1 and that time

### Requirement: RECORDS-29.1 An `.xmp` file beside a photo comes before the photo's own file

WHERE a file in the photo's folder has the photo's name with `.xmp` in the place of its extension and carries tags, a title, a description, a rating, or a source as XMP, the core SHALL read the photo's first record from that file and not from the photo's file, and SHALL give the `.xmp` file no record of its own.

#### Scenario: a format that carries nothing itself

- **WHEN** a library holds `IMG_0002.CR2` and, beside it, `IMG_0002.xmp`, which Lightroom wrote with the tag `地點|京都` and the rating 3, and is brought up to date
- **THEN** the record of `IMG_0002.CR2` has the tag `地點|京都` and the rating 3
- **AND** `IMG_0002.xmp` has no record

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

WHEN the core reads a first record, the core SHALL take the title from `dc:title`, the description from `dc:description`, and the source from `dc:source`, each without the white space around it, the rating from `xmp:Rating` as the whole number at or below it, 5 where that is above 5 and 0 where it is below 1, and as tags each `lr:hierarchicalSubject`, as a path whose names have no white space around them and are not empty, followed by each `dc:subject` that is not a name in one of those paths.

#### Scenario: subjects that the paths cover

- **WHEN** a file carries the `lr:hierarchicalSubject`s `角色|原神|雷電將軍` and `地點|京都`, and the `dc:subject`s `原神`, `雷電將軍`, `京都`, `海邊`, and `夜景`
- **THEN** the first record's tags are `角色|原神|雷電將軍`, `地點|京都`, `海邊`, `夜景`, in this order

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

### Requirement: RECORDS-31.1 A bare name read from a file becomes the full path of the one tag that has it

WHEN a tag read for a first record is one name and exactly one tag of the tag list has that name (TAGS-5.1), the core SHALL record that tag's path as the tag list writes it, and SHALL record the name as it was read where no tag or more than one tag has it.

#### Scenario: one tag has the name

- **WHEN** the tag list has the tags `場景|海邊` and `角色|原神|雷電將軍`, and a file carries the `lr:hierarchicalSubject` `角色|原神|雷電將軍` and the `dc:subject`s `原神`, `雷電將軍`, and `海邊`
- **THEN** the first record's tags are `角色|原神|雷電將軍` and `場景|海邊`

#### Scenario: the name is written another way

- **WHEN** the tag list has the tag `類型|Cosplay`, and a file carries the `dc:subject` `ｃｏｓｐｌａｙ`
- **THEN** the first record's tag is `類型|Cosplay`

#### Scenario: two tags have the name

- **WHEN** the tag list has the tags `場景|海邊`, `主題|海邊`, and `場景|夜景`, and a file carries the `dc:subject`s `海邊` and `夜景`
- **THEN** the first record's tags are `海邊` and `場景|夜景`

#### Scenario: no tag has the name

- **WHEN** the tag list has the category `海邊`, no tag of that name, and the tag `場景|山`, and a file carries the `dc:subject`s `海邊`, `夜景`, and `山`
- **THEN** the first record's tags are `海邊`, `夜景`, and `場景|山`

#### Scenario: a tag outside every category

- **WHEN** the tag list has the tag `Cosplay` at the top level and no other of that name, and a file carries the `dc:subject` `cosplay`
- **THEN** the first record's tag is `Cosplay`

#### Scenario: a path of two names

- **WHEN** the tag list has the tags `主題|場景|海邊` and `場景|夜景`, and a file carries the `lr:hierarchicalSubject` `場景|海邊` and the `dc:subject` `夜景`
- **THEN** the first record's tags are `場景|海邊` and `場景|夜景`

### Requirement: RECORDS-32.1 A file that is not downloaded is not read

IF the file that a photo's first record would be read from is in a cloud drive and not downloaded, THEN the core SHALL NOT read or download it, and SHALL leave the photo without a record until that file is downloaded.

#### Scenario: a photo that is not downloaded

- **WHEN** `旅行/IMG_0001.jpg` carries tags, is in a cloud drive and not downloaded, and the library is brought up to date
- **THEN** the photo has no record
- **AND** once the file is downloaded and the library is brought up to date again, the photo has its first record

#### Scenario: the `.xmp` file is downloaded and the photo is not

- **WHEN** `IMG_0002.CR2` is not downloaded, and `IMG_0002.xmp` beside it is downloaded and carries the tag `地點|京都`
- **THEN** the record of `IMG_0002.CR2` has the tag `地點|京都`

#### Scenario: the `.xmp` file is not downloaded

- **WHEN** `IMG_0001.jpg` is downloaded and carries the title `稻妻的雷`, and `IMG_0001.xmp` beside it carries the rating 2 and is not downloaded
- **THEN** the photo has no record
- **AND** once `IMG_0001.xmp` is downloaded and the library is brought up to date again, the record has the rating 2 and no title

### Requirement: RECORDS-33.1 (manual) Bringing a library up to date downloads nothing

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

The core SHALL list the changes that the logs of every device hold, in the order of their times, each with the device that logged it, its `id`, its time, the `id` of the change it undoes, and for each of its records the photo, the size, the time it gave the record, and the values from before and after.

#### Scenario: the logs of two devices

- **WHEN** the `MacBook`'s log holds the change `m0` of 2026-12-19 23:00 UTC, and of 2026-12-20 the change `m1` of 09:00 and the change `m2` of 11:00, which undoes `p1`, and the `iPhone`'s log holds the change `p1` of 10:00
- **THEN** the core lists `m0`, `m1`, `p1`, `m2`, in this order, with the devices `MacBook`, `MacBook`, `iPhone`, `MacBook`
- **AND** `m2` is listed with the time 11:00, as undoing `p1`, and with its one record: the photo `旅行/IMG_0001.jpg`, the size 1200, the time 11:00, a `before` with the rating 3, and an `after` with the rating 1

#### Scenario: a library without logs

- **WHEN** a library has no log
- **THEN** the core lists no change
