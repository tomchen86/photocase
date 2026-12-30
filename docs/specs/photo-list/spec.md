# Photo list

## Purpose

One list of the photos and videos in a library, with what is known about each and a thumbnail: what the list holds, how it stays current without reading files again, and how the Mac notices changes. Why the list and the thumbnails are in the library is in ADR-0010.

A refresh is one step that the app and the tool ask for. The files it looks at are the ones that can have a record (`docs/specs/records/spec.md`, Purpose) and the `.xmp` files beside them. So the library's own files, those of a library inside it, whatever is in a folder whose name is `_photocase` in any mix of capital and small letters, whatever is in the prototype's folder (LIBRARY-43.1) or in a package (RECORDS-44.1), whatever is hidden behind a name that starts with `.`, and symbolic links are never in the list.

A photo or a video is such a file whose name ends in one of these, in any case:

- a photo: `jpg`, `jpeg`, `heic`, `heif`, `hif`, `png`, `apng`, `tif`, `tiff`, `gif`, `webp`, `avif`, `jxl`, `bmp`, `psd`;
- a raw photo: `dng`, `cr2`, `cr3`, `nef`, `arw`, `raf`, `orf`, `rw2`;
- a video: `mov`, `mp4`, `m4v`, `3gp`, `3g2`, `avi`, `mkv`, `webm`, `mpg`, `mpeg`, `wmv`, `flv`, `mts`, `m2ts`.

An item is one entry of the list: a main file, which is a photo or a video, and the files that belong to it. What the list says about an item is about its main file, except its files and their tags (PHOTOLIST-7.1, PHOTOLIST-34.1), and the photos that it looks like (PHOTOLIST-39.2).

An item looks like a photo that is none of its files when a photo or a video of the item has the size and, within two seconds, the modification time of that photo's file, or those that the library states for that photo in a record, a change, a move, or its identifier (`docs/specs/records/spec.md`, Purpose). A copy looks like what it was made of, and the frames that a camera takes within two seconds look like each other where it writes every file with one size, as many do with raw photos. That photo can be missing. An item also looks like a photo that its main file could be after another program changed it (PHOTOLIST-41.1).

The system supports a format when it opens files of that format. The answer is that of the device that asks. The core tells it by the file's name, without reading the file, so it is the same for a file that is not downloaded.

The cache is the folder `_photocase/cache`. A file is unchanged when it has the size and the modification time, in whole seconds, that it had at the last refresh, or, where the core kept what it knows of a file that was not listed (PHOTOLIST-36.1), at the last one that found it.

The photo list that the core goes by is the one in the cache. Where the last refresh on this device could not replace that one (PHOTOLIST-32.3), it is the one that this refresh gave, as long as the cache still holds the list that could not be replaced. While the core does not know what the one in the cache holds, and the drive cannot fetch it, it is the one that the last refresh on this device gave, where there is one (LIBRARY-36.1).

When a file came, and when a photo went, two photo lists say together: the one that the core goes by, and the one that the last refresh on this device gave (LIBRARY-36.1), since the first can be that of a device that has not heard of a change yet.

- A file came when the first refresh began that found it. A photo went when the first refresh began that did not find its file any more. Where the lists state different times, the earlier one counts, since a device that is new to a library finds old files today. Where none states one, as in the first refresh with a list of an app without this rule, it is when this refresh began.
- A file is one that a list has, or keeps what the core knows of (PHOTOLIST-36.1), when it has the size and the modification time of that one, at its place or elsewhere. It is so too when it is at the place of that one while no photo or video has this size and this time any more: another program has changed it, and what exiftool leaves beside it, such as `a.jpg_original`, is no copy.
- A file came after a missing photo when at least one of the two lists knows the photo, by its file or as a missing one (PHOTOLIST-41.1), and each that does either does not have the file, or states both that the photo went and that the file came then or later.
- Else it came beside that photo when it came later than the photo itself, and at most a day before the photo went.
- What a list keeps as a file that came after a photo, or beside it, stays that, and came after it where the two lists differ. It came neither after it nor beside it only where the other list knows the photo too, does not keep the file so, and says that it was there for more than a day before the photo went.

What the core knows of a file is what refreshes have recorded of it, on whichever device: its facts (PHOTOLIST-2.1 to PHOTOLIST-5.1, and how a video is coded) or that it is damaged, its thumbnail or that none can be made, and that it carries nothing for a first record (RECORDS-28.4). It can know one of these and not another: of a raw that came with its JPEG, it knows only the last. The core knows them for as long as the file is unchanged. Where none can be made because the system cannot decode the codec, that is, like the support of a format, the answer of the device that asks. The core tells it by how the video is coded, without reading the file again.

The core also knows the record that a refresh, this one included, last found for a file, whether the file has changed since or not, for as long as the photo list names the file, or keeps what the core knows of it (PHOTOLIST-36.1). It knows that of a raw or a video which had a restricted tag, and no tag but those of its photo, as long as this photo is there, although the file is gone. Where the list does not name that file at its path with its size and its modification time, as when another device wrote it while the file was not there, or where there is no list, as while a drive replaces it, the one that the last refresh on this device gave (LIBRARY-36.1) counts for this, and otherwise only for PHOTOLIST-40.1, as long as the folder of the cache is there. That record is lost when the core does not find it any more once the library is up to date:

- A file that is gone from its path, or changed there, is the same photo as a photo or a video that appeared at another path since the list that has this record, also at a later refresh while the record is lost, whatever the name is there, with its size and the same modification time, within two seconds (`docs/specs/records/spec.md`, Purpose), unless that one's record states the identifier of another photo that the list had and that was not itself missing. Unless the core finds the record for such a one, the file that is at its path now is the same photo too, changed. Where the file is gone, the same photo is also one that appeared at another path beside a file that has this size and time, is no photo or video by its name, and begins with the name of that photo, such as the `b.png_original` that exiftool leaves of `b.png`, or, where it begins with the name of none, is in its item. Changed or not, it is also the one that runs and undos have moved from its path since, as the logs say (RECORDS-38.1). Where there is none of these, it is the one whose record states the identifier that the lost one had, as an edited photo that took its record along (RECORDS-63.1). Otherwise, this identifier makes no other file the same photo, since a copy can have it too (RECORDS-41.1). In doubt, two more files with this size and time are the same photo: one whose record states an identifier with the file's own path, while the photo that had this identifier is still as it was at another path, and one that is there again as it was in a folder that listed nothing (PHOTOLIST-36.1), where it has no record, or where the identifier of the lost one names its path.
- The core finds the record where a tag file that it can read has one for the photo, or would have one but for RECORDS-43.2: under the name that the file has, or, while the core reports that record with the file (RECORDS-25.4), under one that the file had. The record may have changed. For the item of a photo, the photo's own record, under the name that the photo has, is enough where the lost one is that of a raw or a video which had no tag but those of that photo, and so gave the item none (PHOTOLIST-34.1). For every other item, that one is still lost.
- Where the known record had a restricted tag and several files can be the photo, a record counts for all of them only where it states the identifier that the known one had, or has that tag and is the record of a file with the size and the time that the photo had. Any other counts for its own file alone: it can be that of another photo at the old path. One record that is found counts for one known record, as in a burst.
- A record that states no time of its last change (RECORDS-2.2), and lacks a tag which the known one had and which was restricted at a refresh since, is not that record, and does not take its place. A first record (RECORDS-28.4) can be such a one.

Watching is asked for by the app. Opening a library does not start it.

## Requirements

### Requirement: PHOTOLIST-1.2 A refresh lists every photo and video

WHEN asked to refresh a library, the core SHALL list every photo and video under the library's folder, at any depth, and nothing else, except that PHOTOLIST-36.1 says what it does where it finds none.

#### Scenario: photos, videos, and other files

- **WHEN** a library holds `封面.png`, `旅行/IMG_0001.JPG`, `旅行/京都/影片.mp4`, `旅行/筆記.txt`, `旅行/孤兒.xmp`, `旅行/.隱藏.jpg`, and `.快取/a.jpg`, has settings, a tag list, and a tag file in `旅行`, and is refreshed
- **THEN** the items are `封面.png`, `旅行/IMG_0001.JPG`, and `旅行/京都/影片.mp4`

#### Scenario: the thumbnails are not photos

- **WHEN** a library that holds `封面.png` is refreshed twice
- **THEN** the one item is `封面.png`

#### Scenario: symbolic links

- **WHEN** a library holds `旅行/IMG_0001.jpg`, the symbolic link `捷徑.jpg` to that file, and the symbolic link `捷徑` to the folder `旅行`, and is refreshed
- **THEN** the one item is `旅行/IMG_0001.jpg`

#### Scenario: a library inside the library

- **WHEN** a library holds `封面.png` and `內/b.png`, `內` is a library of its own, whose `_photocase` holds the thumbnail `cache/thumbnails/b.jpg` and `旅行/c.jpg`, and the outer library is refreshed
- **THEN** the items are `封面.png` and `內/b.png`

#### Scenario: the core's own folder in other letters

- **WHEN** a library holds `封面.png`, `旅行/c.png`, `_PHOTOCASE/a.jpg`, and `旅行/_Photocase/b.jpg`, and is refreshed twice
- **THEN** the items are `封面.png` and `旅行/c.png` each time, and neither of the other two has a record

#### Scenario: a photo that is gone

- **WHEN** a library held `封面.png` and `旅行/b.png` at the last refresh, `旅行` is removed, and the library is refreshed
- **THEN** the one item is `封面.png`

### Requirement: PHOTOLIST-2.1 What an item's name and file tell

The core SHALL record for each item its folder, its filename, its format, which is the extension in lowercase with `jpeg` as `jpg`, `heif` and `hif` as `heic`, `tif` as `tiff`, `mpeg` as `mpg`, and `m2ts` as `mts`, its file size in bytes, and its kind: a video, a raw, an animated image, which is a GIF, or a PNG, APNG, or WebP with more than one frame, or else a photo.

#### Scenario: folder, filename, and size

- **WHEN** `旅行/京都/IMG_0001.jpg` is a file of 1,200 bytes
- **THEN** the item has the folder `旅行/京都`, the filename `IMG_0001.jpg`, and the size 1200

#### Scenario: formats

- **WHEN** a library holds `a.JPG`, `b.jpeg`, `c.HEIF`, `d.hif`, `e.tif`, `f.mpeg`, `g.m2ts`, `h.png`, and `i.CR2`
- **THEN** their formats are `jpg`, `jpg`, `heic`, `heic`, `tiff`, `mpg`, `mts`, `png`, and `cr2`

#### Scenario: kinds

- **WHEN** a library holds a JPEG, a PNG with one frame, a TIFF with two pages, a GIF with one frame, a GIF, a PNG, and a WebP with two frames each, `raw.CR2`, and `影片.mp4`
- **THEN** the JPEG, the PNG with one frame, and the TIFF are photos, the two GIFs, the PNG with two frames, and the WebP are animated images, `raw.CR2` is a raw, and `影片.mp4` is a video

### Requirement: PHOTOLIST-3.1 What is read from an item's file

The core SHALL record for each item that it can read the width and the height in pixels after the rotation that the file states, for a video its duration in seconds, and, where the file names it, the camera as its maker and model, and as the model alone where the model starts with the maker's name, in capitals or not.

#### Scenario: a photo that is shown turned

- **WHEN** a JPEG stores 800 x 600 pixels and states the orientation 6, and another stores 800 x 600 pixels and states none
- **THEN** the first is 600 wide and 800 high, and the second is 800 wide and 600 high

#### Scenario: a video that is shown turned

- **WHEN** a video of 1.5 seconds stores 64 x 48 pixels and states a rotation by 90 degrees
- **THEN** the item is 48 wide and 64 high, and its duration is 1.5 seconds

#### Scenario: cameras

- **WHEN** a photo names the maker `Apple` and the model `iPhone 15 Pro`, another the maker `Canon` and the model `Canon EOS R5`, a third the maker `samsung` and the model `SAMSUNG SM-G991B`, a video the maker `Apple` and the model `iPhone 15 Pro`, and a fourth photo names none
- **THEN** their cameras are `Apple iPhone 15 Pro`, `Canon EOS R5`, `SAMSUNG SM-G991B`, `Apple iPhone 15 Pro`, and none

### Requirement: PHOTOLIST-4.1 When a photo was taken, and what says so

The core SHALL record for each item that is not pending the date and the time it was taken as a clock at that place showed them, without a time zone and to the second, with what says so: the photo, where its file states the original date of EXIF, or else the date of TIFF, or for a video the date it was created, each only where its year is 1 to 9999, and otherwise the file, whose modification time it takes, and SHALL turn a time that is known only in UTC, or only as the file's, into the time zone of the device that first records it.

#### Scenario: a photo's date is kept as it is written

- **WHEN** a photo states the original date `2026:08:14 23:30:05`, with the time zone `+09:00` or without one, and the TIFF date `2026:09:01 08:00:00`
- **THEN** it was taken at 2026-08-14 23:30:05, in every time zone the device can be in, and the photo says so

#### Scenario: only a TIFF date

- **WHEN** a photo states only the TIFF date `2026:09:01 08:00:00`
- **THEN** it was taken at 2026-09-01 08:00:00, and the photo says so

#### Scenario: a video that states the time zone of the place

- **WHEN** a video states that it was created at 2026-08-14 23:30:00 with the time zone `+09:00`, and in UTC at 2026-08-14 14:30:00
- **THEN** it was taken at 2026-08-14 23:30:00, and the photo says so

#### Scenario: a video that states only UTC

- **WHEN** a video states only that it was created at 2026-08-14 17:05:00 UTC
- **THEN** it was taken at that moment's date and time in the time zone of the device that reads it, and the photo says so

#### Scenario: a file that states no date

- **WHEN** a PNG, an MP4, and an MKV that state no date, and a JPEG that states the original date `0000:00:00 00:00:00`, were last modified at 2026-03-05 20:15:30 UTC
- **THEN** each was taken at that moment's date and time in the time zone of the device that refreshes the library, and the file says so

#### Scenario: a video that states a year past 9999

- **WHEN** an MP4 that states that it was created in the year 36746 was last modified at 2026-03-05 20:15:30 UTC, and the library is refreshed
- **THEN** it was taken at that moment's date and time in the time zone of the device that refreshes the library, and the file says so
- **AND** the list can be read afterwards

#### Scenario: another device in another time zone

- **WHEN** a library that holds a PNG and an MKV that state no date, a video that states only UTC, and a damaged JPEG is refreshed, and is then refreshed in another time zone
- **THEN** the second refresh gives the same dates, and writes no file of the cache

### Requirement: PHOTOLIST-5.1 Where a photo was taken

WHERE an item's file states coordinates, the core SHALL record the latitude and the longitude in degrees, negative in the south and in the west.

#### Scenario: a photo in the south, a photo in the west, and a video

- **WHEN** a photo states 33.9 S and 151.2 E, another 40.7 N and 74.0 W, a video 35.6586 N and 139.7454 E, and a third photo states none
- **THEN** the coordinates are -33.9 and 151.2, 40.7 and -74.0, 35.6586 and 139.7454, and none

### Requirement: PHOTOLIST-6.4 An item has what its record holds

The core SHALL give each item the tags, title, description, rating, and source of its main file's record, as bringing the library up to date left it (PHOTOLIST-26.2), or, where a tag file or a log has come or changed since the core read them for that, as bringing the library up to date once more, when the core makes the list, would leave it for the files that the refresh listed, where a record that has gone meanwhile counts as it was, SHALL give it what another photo's record holds instead, where a tag file has that one for the main file's place by then and it has a restricted tag, SHALL do the same with the tags of the item's other files (PHOTOLIST-34.1), SHALL have the library that was refreshed restrict each tag that the settings and the logs restrict by then (LIBRARY-23.3, LIBRARY-32.1), SHALL say so where the main file has no record, and SHALL say that the record is not known where the folder's tag file cannot be read, where a record is lost (PHOTOLIST-37.3), and where a photo or a video of the item has no record and an `.xmp` file that its first record would come from (RECORDS-29.1) cannot be read, also where the drive cannot fetch it (RECORDS-32.2), or one of these two files has changed since the refresh listed them, unless the core knows that the `.xmp` file carries nothing (Purpose).

#### Scenario: a record, and none

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都`, the title `清水寺`, the description `清晨`, the rating 4, and the source `https://example.com/1`, and `旅行/IMG_0002.jpg` has no record and carries nothing
- **THEN** the first item has these values, and the second has no record

#### Scenario: a raw with a record beside a JPEG without one

- **WHEN** the record of `a.CR2` has the title `清水寺`, the tag `地點|京都`, and the rating 4, and `a.jpg` beside it has no record
- **THEN** the item `a.jpg` has no record

#### Scenario: a tag that is given during a refresh

- **WHEN** a library that holds `a.png` and `旅行/b.png` is refreshed, and both get the tag `地點|京都` once the first of the two items is done
- **THEN** both items have the tag in the list of that refresh

#### Scenario: a log that comes during a refresh

- **WHEN** the record of `旅行/a.png` has the restricted tag `朋友|阿明`, the library is refreshed, and once the first item is done, the `iPhone`'s log comes, with its settings or before them, with a change of 10:00 that restricted `私人` and gave the photo this tag in the place of the other, and one of 10:05 that took `朋友|阿明` off the restricted tags
- **THEN** the photo has the tag `私人` in the list of that refresh, and the library that was refreshed restricts it, so that the photo is left out while restricted items are hidden (SEARCH-16.2)

#### Scenario: a first tag from a log that comes during a refresh

- **WHEN** neither `旅行/a.png` nor the raw `旅行/a.CR2` beside it has a record, the library is refreshed, and once the item is done, the `iPhone`'s log comes, with a change that restricted `私人` and gave one of the two files this tag
- **THEN** in the list of that refresh the item has the tag, that of the raw among the tags of its other files (PHOTOLIST-34.1), and the library that was refreshed restricts it, so that the photo is left out while restricted items are hidden

#### Scenario: an older tag file that comes during a refresh

- **WHEN** a library restricts `分級|限制級`, `旅行/a.png` has the rating 3 and then gets this tag in the app, the library is refreshed, and once the first item is done, the drive puts the tag file from before the tag back
- **THEN** the photo has the rating and the tag in the list of that refresh, so that it is left out while restricted items are hidden
- **AND** it is the same where the `iPhone` gave the tag, its log is not there, and the drive keeps the tag file that has the tag as another version (RECORDS-13.1)

#### Scenario: a tag file that cannot be read

- **WHEN** `旅行/_photocase.json` holds `{"records": [`, `旅行` holds `IMG_0001.jpg`, and the library is refreshed
- **THEN** the list has the item `旅行/IMG_0001.jpg`, and its record is not known

#### Scenario: records that go away during a refresh

- **WHEN** a library restricts `分級|限制級`, the record of the raw `旅行/b.CR2`, which is beside `旅行/b.jpg`, has this tag, a refresh gives it to `旅行/a.png` too, from the `iPhone`'s log, and once the items of that refresh are done, `旅行/_photocase.json` is removed, or is replaced by one that holds only a record of `c.png`, or `旅行` is moved to another folder with all that it holds
- **THEN** in the list of this refresh `旅行/a.png` has the tag, and `旅行/b.jpg` has it among the tags of its other files, so that both are left out while restricted items are hidden (SEARCH-16.2)

#### Scenario: another device moves a photo with its record during a refresh

- **WHEN** the record of `a.png` has the tag `分級|限制級`, and once the items of a refresh are done, `a.png` is moved to `旅行`, and its record from the tag file of the library's folder to that of `旅行`
- **THEN** in the list of that refresh the item `a.png` has the tag, and in that of the next one the item `旅行/a.png`

#### Scenario: a restricted photo comes to the place of another one during a refresh

- **WHEN** a library restricts `分級|限制級`, `匯入/a.png` has the rating 3, `旅行/a.png` has this tag, and once the items of a refresh are done, `匯入/a.png` is moved to `夜` and `旅行/a.png` to `匯入`, each with its record
- **THEN** in the list of that refresh both items have the tag, so that both are left out while restricted items are hidden (SEARCH-16.2)
- **AND** in that of the next one `匯入/a.png` has the tag, and `夜/a.png` the rating 3

#### Scenario: a record that is cleared during a refresh

- **WHEN** the record of `a.png` has the tag `地點|京都`, and is cleared once the items of a refresh are done
- **THEN** the item `a.png` has a record without tags in the list of that refresh

#### Scenario: an `.xmp` file that the drive cannot fetch

- **WHEN** a library that restricts `分級|限制級` holds `a.png`, `b.png`, `c.png`, and `d.jpg`, of which only `b.png` has a record, with the rating 4, `a.xmp` and `b.xmp`, which carry that tag, and `d.jpg` are not downloaded, the drive cannot fetch `a.xmp`, and the library is refreshed
- **THEN** the record of `a.png` is not known, `b.png` has the rating 4, and `c.png` and `d.jpg` have no record
- **AND** only `a.png` is left out while restricted items are hidden (SEARCH-16.2), and it is not untagged (PHOTOLIST-27.1)
- **AND** once the drive can fetch `a.xmp`, a refresh gives `a.png` the tag

#### Scenario: an `.xmp` file that only the raw of an item waits for

- **WHEN** a library restricts `分級|限制級`, the record of `a.jpg` has the rating 4, another program puts `a.CR2` and `a.xmp`, which carries that tag, beside it, `a.xmp` is not downloaded, the drive cannot fetch it, and the library is refreshed
- **THEN** the record of the item `a.jpg` is not known, so that it is left out while restricted items are hidden (SEARCH-16.2)
- **AND** once the drive can fetch `a.xmp`, a refresh gives the item its rating again, and the tag among those of its other files (PHOTOLIST-34.1)

#### Scenario: an `.xmp` file that cannot be read, and one that carries nothing

- **WHEN** nobody has the right to read `a.xmp`, which carries the rating 3 and is beside `a.png`, a photo without a record, `c.xmp` beside `c.png` carried nothing when the library was refreshed, is then not downloaded, and the library is refreshed
- **THEN** the record of `a.png` is not known, `c.png` has no record, and `c.xmp` was not read
- **AND** once `a.xmp` can be read again, a refresh gives `a.png` the rating 3

#### Scenario: another program saves the `.xmp` file, or the photo, during a refresh

- **WHEN** `a.png` has no record, `a.xmp` beside it carries the tag `分級|限制級`, and once a refresh has found the items, another program replaces `a.xmp` by one that also carries the rating 3, or `a.png` by a photo of another size
- **THEN** in the list of that refresh the record of `a.png` is not known, and in that of the next one it has the tag
- **AND** it is the same where `a.xmp` carried nothing, and another program puts the tag in it only once the items of that refresh are done

### Requirement: PHOTOLIST-7.1 Files whose names differ only in the extension are one item

The core SHALL make one item of the files in a folder whose names are the same up to the last `.`, where one of them is a photo or a video, whatever the others are, SHALL name every one of them in the item, and SHALL give a file whose name has no `.` to no item.

#### Scenario: files that belong together

- **WHEN** `旅行` holds `IMG_0001.HEIC`, `IMG_0001.MOV`, and `IMG_0001.AAE`, holds `IMG_0002.CR2`, `IMG_0002.jpg`, and `IMG_0002.xmp`, and holds `影片.mkv`, `影片.mp4`, and `影片.srt`
- **THEN** the items are `IMG_0001.HEIC`, `IMG_0002.jpg`, and `影片.mp4`, and each names its three files

#### Scenario: names that differ in more than the extension

- **WHEN** a library holds `IMG_0001.jpg`, `旅行/IMG_0001.mov`, `img_0001.mov`, and `IMG_0001.edit.mov`
- **THEN** they are four items

#### Scenario: a name without an extension

- **WHEN** `旅行` holds `IMG_0001.jpg` and the file `IMG_0001`
- **THEN** the item `旅行/IMG_0001.jpg` names only `IMG_0001.jpg`

#### Scenario: the tag file belongs to no photo

- **WHEN** `旅行` holds `_photocase.jpg` and the tag file `_photocase.json`
- **THEN** the item `旅行/_photocase.jpg` names only `_photocase.jpg`

#### Scenario: a file that comes later

- **WHEN** a library that holds `IMG_0001.jpg` is refreshed, `IMG_0001.mov` is put beside it, and the library is refreshed again
- **THEN** the one item is `IMG_0001.jpg`, and it names both files

### Requirement: PHOTOLIST-8.1 Which file of an item is the main file

The core SHALL take as an item's main file a photo that is not raw, or else a raw, or else a video, of several raws the first in the order of the code points of their names, and of several videos one that the system plays before one that is not known yet, that before one it does not play, that before one whose format it does not support, and otherwise the first in the same order, and SHALL keep the main file that the list names until a file of the item comes, goes, or changes, except that all its files are moved to one folder together (PHOTOLIST-19.1), or is read for the first time.

#### Scenario: a raw with its JPEG and a video

- **WHEN** a library holds `IMG_0001.CR2`, `IMG_0001.jpg`, and `IMG_0001.mov`, and holds `IMG_0002.CR2`, `IMG_0002.DNG`, and `IMG_0002.MOV`
- **THEN** the main files are `IMG_0001.jpg` and `IMG_0002.CR2`

#### Scenario: a video and its converted copy

- **WHEN** a library holds `a.mkv` and an `a.mp4` that the system plays, `b.m4v` in VP9, which the system does not play, and a `b.mp4` that it plays, and `c.mov` and `c.mp4`, both of which it plays
- **THEN** the main files are `a.mp4`, `b.mp4`, and `c.mov`

#### Scenario: a converted copy that is not downloaded

- **WHEN** a library holds `a.3gp`, which is damaged, `a.m4v` in VP9, and an `a.mp4` that the system plays, and the last two are not downloaded
- **THEN** the main file is `a.m4v`
- **AND** once both are downloaded and the library is refreshed, the main file is `a.mp4`

#### Scenario: a converted copy that comes later

- **WHEN** a library that holds `a.mkv`, and `b.m4v` in VP9, is refreshed, an `a.mp4` and a `b.mp4` that the system plays are put beside them, and the library is refreshed
- **THEN** the main files are `a.mp4` and `b.mp4`

#### Scenario: a good video beside an empty one

- **WHEN** a library holds `c.m2ts` of 0 bytes and a `c.mp4` that the system plays
- **THEN** the main file is `c.mp4`

#### Scenario: two videos in the cloud, one of a format without support

- **WHEN** a library holds `影片.mkv` with the rating 2 and `影片.mp4` with the rating 5, neither of them downloaded
- **THEN** the main file is `影片.mp4`, the item is pending, and its record has the rating 5

### Requirement: PHOTOLIST-9.1 Two photos that are not raw are two items

IF files whose names differ only in the extension hold more than one photo that is not raw, THEN the core SHALL make an item of each of these photos and SHALL give the other files to the first of them, one of the format `heic` before one of the format `jpg`, that before any other, and otherwise in the order of the code points of their names.

#### Scenario: a JPEG and a PNG

- **WHEN** a library holds `a.jpg`, `a.apng`, `a.mov`, and `a.CR2`
- **THEN** the items are `a.jpg`, which names `a.jpg`, `a.mov`, and `a.CR2`, and `a.apng`, which names only `a.apng`

#### Scenario: a HEIC and its JPEG copy

- **WHEN** a library holds `IMG_0001.HEIC`, `IMG_0001.JPG`, and `IMG_0001.MOV`
- **THEN** the items are `IMG_0001.HEIC`, which names itself and `IMG_0001.MOV`, and `IMG_0001.JPG`, which names only itself
- **AND** it is the same for `IMG_0002.heic`, `IMG_0002.JPG`, and `IMG_0002.MOV`, and for `IMG_0003.hif`, `IMG_0003.JPG`, and `IMG_0003.MOV`

### Requirement: PHOTOLIST-10.1 A file that cannot be opened is listed, and the list says why

IF no device has read an item's file, and the system does not support its format or finds the file damaged, which includes a video in which it finds neither pictures nor sound, THEN the core SHALL list the item with everything that needs no opening, SHALL leave out the width, the height, the duration, and the thumbnail, and SHALL say which of the two it is.

#### Scenario: videos the system has no support for

- **WHEN** a library holds an MKV file and a WebM file, and the MKV has a record with the rating 4
- **THEN** both are items with their folder, filename, kind, format, size, and date, the MKV has the rating 4, and neither has a width, a height, a duration, or a thumbnail
- **AND** the list says for both that the system does not support the format

#### Scenario: a file that is not downloaded

- **WHEN** a library holds one file of each of the 37 extensions (Purpose), none of them downloaded, and is refreshed on macOS 27
- **THEN** the list says that the system does not support the format of the `mkv`, `webm`, `wmv`, and `flv` files, and gives their dates
- **AND** each of the others is pending (PHOTOLIST-22.1)

#### Scenario: a photo under a name that the system has no type for

- **WHEN** a library holds `a.apng`, which is a PNG of 80 x 60 pixels, and is refreshed
- **THEN** the item is 80 wide and 60 high, and has a thumbnail

#### Scenario: damaged files

- **WHEN** a library holds a JPEG and an MP4 whose bytes are neither, and an MPG and an MTS of 0 bytes
- **THEN** all four are items without a width, a height, a duration, or a thumbnail, and the list says for each that the file is damaged

### Requirement: PHOTOLIST-11.1 Whether the system plays a video

WHERE an item's main file is a video that is not pending, the core SHALL report whether the system plays it, and where it does not, that the system does not support the format, that it cannot decode the codec, with the name the file gives the codec, or that the file is damaged, also where its data can be read and a device that has a decoder for it gets no picture from it.

#### Scenario: videos that play

- **WHEN** a library holds a MOV and an MP4 in H.264 with 8 bits
- **THEN** the core reports that the system plays both

#### Scenario: a codec the system cannot decode

- **WHEN** a library holds MP4 files in VP9, in HEVC with the tag `hev1`, and in H.264 with 10 bits
- **THEN** the core reports that the system cannot decode `vp09`, `hev1`, and `avc1`
- **AND** the VP9 file still has the width 64, the height 48, and the duration 1.5 seconds
- **AND** the core reports the same once the folder is opened again, and after another refresh

#### Scenario: a format the system does not support, and a damaged file

- **WHEN** a library holds an MKV file, a WebM file, and an MP4 whose bytes are not a video
- **THEN** the core reports that the system does not support the format of the first two, and that the third is damaged

#### Scenario: a video that was broken off

- **WHEN** a library holds an MP4 in H.264 that was broken off while it was copied, so that its header is whole and its first picture is not
- **THEN** the item has the width, the height, and the duration that the header states, and no thumbnail, and the core reports that the file is damaged

#### Scenario: a photo

- **WHEN** a library holds a JPEG
- **THEN** the core reports nothing about playing it

### Requirement: PHOTOLIST-12.1 (manual) The device that asks decides whether a video plays

WHILE two devices use one library, the core SHALL report on each whether that device's system supports a format and plays a video, whichever device read the file, and SHALL give everything else of an item on both alike, its main file included.

#### Scenario: AV1 on a Mac and an iPhone

- **WHEN** a Mac whose chip decodes AV1 refreshes a library in iCloud Drive that holds a video in AV1, and an iPhone whose chip does not decode it opens the library
- **THEN** the core reports on the Mac that the video plays, and on the iPhone that the system cannot decode `av01`

#### Scenario: AV1 and H.264 under one name

- **WHEN** `a.mov` in AV1, which has the rating 4, and `a.mp4` in H.264 are in that library, the Mac refreshes it, and then the iPhone does
- **THEN** the main file is `a.mov` on both, with the rating 4 and the same thumbnail, and the iPhone's refresh writes no file of the cache

#### Scenario: AV1 and H.264 under one name are moved together

- **WHEN** the Mac has refreshed that library, both files are then moved to `旅行`, and the iPhone refreshes the library
- **THEN** the main file is `旅行/a.mov`, with the rating 4 and the thumbnail it had

#### Scenario: a format that only the newer system supports

- **WHEN** a device whose system does not support a format refreshes a library that holds a file of it, and then a device whose system does
- **THEN** on the second device the file is read, and the item has its data and its thumbnail
- **AND** the first device then gives the same data and thumbnail, without another refresh that writes the list

#### Scenario: AV1 that the iPhone refreshes first

- **WHEN** the iPhone whose chip does not decode AV1 refreshes a library that holds a video in AV1, downloaded on both devices, and then the Mac whose chip does
- **THEN** the item has no thumbnail after the first refresh, and the Mac makes it
- **AND** the iPhone then shows this thumbnail, and another refresh on the iPhone leaves it there

### Requirement: PHOTOLIST-13.2 One thumbnail for each item

The core SHALL make for each item whose file it can decode one thumbnail, a JPEG file that shows the photo, or a frame of the video, upright and whole, with 400 pixels on the longer side, or in the photo's own size where that is smaller, and SHALL keep no thumbnail but that of each item's main file as the file is now (PHOTOLIST-35.1), which it SHALL keep and give also where this device has not downloaded the file or cannot decode it, those for a list of another format (PHOTOLIST-33.1), and those that stay because nothing was listed (PHOTOLIST-36.1).

#### Scenario: sizes

- **WHEN** a library holds photos of 800 x 600, 600 x 1200, and 80 x 60 pixels
- **THEN** their thumbnails are JPEG files of 400 x 300, 200 x 400, and 80 x 60 pixels

#### Scenario: a photo that carries a small thumbnail of its own

- **WHEN** a JPEG of 1600 x 1200 pixels carries a thumbnail of 160 x 120 pixels
- **THEN** its thumbnail is 400 x 300 pixels

#### Scenario: a photo that is shown turned

- **WHEN** a JPEG stores 800 x 600 pixels, blue with a red quarter at the top left, and states the orientation 6
- **THEN** its thumbnail stores 300 x 400 pixels, with the red quarter at the top right, and states no other orientation

#### Scenario: a video that is shown turned

- **WHEN** a video stores 64 x 48 pixels and states a rotation by 90 degrees
- **THEN** its thumbnail is 48 x 64 pixels, and shows a frame of the video as the system shows it

#### Scenario: an item of several files

- **WHEN** a library holds `a.jpg` in red with `a.mov`, and `b.png` in blue, and is refreshed
- **THEN** the cache holds two thumbnails, one red and one blue

#### Scenario: a photo that is gone

- **WHEN** a library holds `a.png` and `b.png` and is refreshed, `a.png` is removed, and the library is refreshed again
- **THEN** the cache holds one thumbnail, and it is that of `b.png`
- **AND** it is the same where `photo-list-<format>.json` is removed together with `a.png`

#### Scenario: a video that only another device can decode

- **WHEN** the cache has a thumbnail of `a.mp4` as the file is now, but no photo list, the system cannot decode the video, and the library is refreshed
- **THEN** the item has this thumbnail
- **AND** it is the same where the thumbnail comes after a list that was made without it, and after the video is then moved to `旅行` and the library is refreshed again

### Requirement: PHOTOLIST-14.2 The list and the thumbnails are kept in the library

The core SHALL keep the photo list in `_photocase/cache/photo-list-<format>.json`, a JSON file whose name has the number of the list's format, such as `photo-list-1.json`, and the thumbnails in `_photocase/cache/thumbnails`, SHALL write nothing else in `_photocase/cache`, and SHALL give the list of the last refresh that found an item (PHOTOLIST-36.1) from there to whoever opens the library, without reading a photo.

#### Scenario: a library opened again

- **WHEN** a library is refreshed, and the folder is opened again as another device, or without a device
- **THEN** the photo list is the one the refresh gave, each item has its thumbnail, and no photo was read
- **AND** the only files in `_photocase/cache` are one `photo-list-<format>.json` and the files in `thumbnails`

#### Scenario: a library that was never refreshed

- **WHEN** a folder is opened that has no cache
- **THEN** the core has no photo list for it, and writes nothing

### Requirement: PHOTOLIST-15.1 A cache that is deleted or cannot be used is built again

WHEN a library is refreshed and a file of the cache is missing, or the photo list of the core's own format is damaged, the core SHALL build what is missing again from the library's files, SHALL take nothing from a damaged list, and SHALL report no file as unreadable for it.

#### Scenario: the whole cache is deleted

- **WHEN** a library with photos, videos, records, settings, and a tag list is refreshed, `_photocase/cache` is deleted, and the library is refreshed again
- **THEN** the list is the same as before, each item has the thumbnail it had, and no file outside `_photocase/cache` changed

#### Scenario: only the thumbnails are deleted

- **WHEN** `_photocase/cache/thumbnails` is deleted and the library is refreshed
- **THEN** each item has its thumbnail again

#### Scenario: a damaged list

- **WHEN** the file of the photo list holds `{"items": [`, holds `[]`, or has the number 5 in the place of each of its values, a photo was since replaced by one of other pixels with the same size in bytes and the same modification time, and the library is opened
- **THEN** the core has no photo list for it
- **AND** after a refresh the list has the width and the height of the new photo, and no file is reported as unreadable

#### Scenario: a photo replaced while the list was gone

- **WHEN** a library that holds `a.png` in red is refreshed, the photo list is deleted, `a.png` is replaced by a photo in blue, and the library is refreshed
- **THEN** the thumbnail of `a.png` is blue

### Requirement: PHOTOLIST-16.2 Other versions of the photo list are removed

WHEN a library is refreshed and the cloud drive keeps other versions of the photo list of the core's own format, the core SHALL take nothing from them and SHALL remove them, and it SHALL NOT ask the drive for other versions of a thumbnail.

#### Scenario: two devices refreshed the library

- **WHEN** a library that holds `a.png` is refreshed, the cloud drive keeps another version of the photo list that lists `b.png`, and another version of the thumbnail of `a.png`, and the library is refreshed again
- **THEN** the one item is `a.png`, with the thumbnail it had, the cloud drive keeps no other version of the list, and nobody has asked it for one of the thumbnail

#### Scenario: a version that cannot be read

- **WHEN** the cloud drive keeps another version of the photo list that holds `{"items": [`, and the library is refreshed
- **THEN** the cloud drive keeps no other version of the list, and no file is reported as unreadable

#### Scenario: a version of a list of another format

- **WHEN** the cloud drive keeps another version of `photo-list-9999.json`, and the library is refreshed
- **THEN** the cloud drive still keeps it

### Requirement: PHOTOLIST-17.1 A file that did not change is not read again

WHEN a library is refreshed, the core SHALL reuse what it knows of each unchanged file (Purpose), and SHALL read such a file only for what the refresh needs and the core does not know: the facts or the thumbnail of a main file, whether a video plays where that decides the main file, or the first record of a photo that has none (RECORDS-28.4, RECORDS-29.1).

#### Scenario: nothing changed

- **WHEN** a library holds a JPEG that carries tags, a JPEG that carries nothing beside an `.xmp` file that carries nothing, a PNG, a GIF, a MOV, an MKV, a damaged JPEG, a raw beside its JPEG, a video that does not play beside one that plays, a video in VP9 alone, and `筆記.txt`, is refreshed, and is then opened again and refreshed
- **THEN** the second refresh reads none of these files, and gives the same list

#### Scenario: the same size and modification time

- **WHEN** `a.jpg`, in red, is refreshed, is replaced by a file in blue with the same size and a modification time in the same second, and the library is refreshed
- **THEN** the thumbnail of `a.jpg` is still red

#### Scenario: a tag file that is gone

- **WHEN** a photo took its first record from its file at the last refresh, the folder's tag file is deleted, and the library is refreshed
- **THEN** the item has the values that the file carries

#### Scenario: a raw whose JPEG is gone

- **WHEN** `a.CR2` and `a.jpg` are refreshed, `a.jpg` is removed, and the library is refreshed
- **THEN** the item `a.CR2` is not pending, and has its width, height, and thumbnail

#### Scenario: an `.xmp` file that comes later

- **WHEN** `a.jpg`, which carries nothing, is refreshed, `a.xmp`, which carries the rating 3, is put beside it, and the library is refreshed
- **THEN** the item has the rating 3

#### Scenario: tags that come later

- **WHEN** `a.jpg`, which carries nothing, and `b.jpg`, which carries nothing beside a `b.xmp` that carries nothing, are refreshed, another program writes tags into `a.jpg` and the rating 3 into `b.xmp`, and the library is refreshed
- **THEN** `a.jpg` has the values that its file now carries, and `b.jpg` has the rating 3

#### Scenario: a raw that was read before its JPEG came

- **WHEN** `a.CR2` is refreshed, `a.jpg` is put beside it, the library is refreshed, `a.jpg` is removed, `a.CR2` is not downloaded any more, and the library is refreshed
- **THEN** the item `a.CR2` is not pending, and has its width and height

#### Scenario: a first record that could not be read before

- **WHEN** `旅行/IMG_0001.jpg` carries tags, `旅行/_photocase.json` holds `{"records": [` at the first refresh and `{"records": []}` at the second
- **THEN** after the second refresh the item has the values that the file carries

### Requirement: PHOTOLIST-18.1 A file that changed is read again

WHEN a library is refreshed and the main file of an item is downloaded, has another size or another modification time than at the last refresh, and is not a file that was moved there (PHOTOLIST-19.1), the core SHALL read it again, SHALL make its thumbnail again, SHALL keep both under the size and the modification time that the file had before it was read, and SHALL keep nothing of what it read where the file has another size or modification time after it was read.

#### Scenario: another modification time

- **WHEN** `a.jpg`, 80 x 60 pixels in red, is refreshed, is replaced by a photo of 60 x 80 pixels in blue with the same size in bytes and a modification time one second later, or one second earlier, and the library is refreshed
- **THEN** the item is 60 wide and 80 high, and its thumbnail is blue

#### Scenario: another size

- **WHEN** `a.jpg`, 80 x 60 pixels in red, is replaced by a photo of 60 x 80 pixels in blue with another size in bytes and the same modification time, and the library is refreshed
- **THEN** the item is 60 wide and 80 high, and its thumbnail is blue

#### Scenario: a file that is replaced while it is read

- **WHEN** `a.jpg` in red is replaced by a photo in blue with another modification time while a refresh reads it, and the library is refreshed again
- **THEN** its thumbnail is blue

#### Scenario: two photos change places during a refresh

- **WHEN** `甲/001.jpg`, 80 x 60 pixels in red, and `乙/001.jpg`, 60 x 80 pixels in blue, have other modification times, and once a refresh has found them the first is moved to `丙` and the second takes its place in `甲`
- **THEN** after the next refresh `丙/001.jpg` is 80 wide and 60 high with a red thumbnail, and `甲/001.jpg` is 60 wide and 80 high with a blue one

### Requirement: PHOTOLIST-19.1 A file that appears at another path is not read again

WHEN a library is refreshed and a file is at a path where the last refresh found no file with its size and modification time, and found one with the same name, size, and modification time at another path, the core SHALL take what it knows of that file for this one, its thumbnail included, and SHALL read this one only for what an unchanged file is read for (PHOTOLIST-17.1).

#### Scenario: a photo that was moved

- **WHEN** `a.png` and the video `b.mov` are refreshed, both are moved to `旅行`, and the library is refreshed
- **THEN** the items are `旅行/a.png` and `旅行/b.mov`, with the data and the thumbnails they had, and neither file was read

#### Scenario: a photo that was copied

- **WHEN** `a.png` is refreshed, is copied to `旅行/a.png` with its modification time, the library is refreshed, `a.png` is removed, and the library is refreshed again
- **THEN** after the first of these refreshes both items have the thumbnail, and after the second `旅行/a.png` still has it

#### Scenario: a photo that was moved and is not downloaded

- **WHEN** `a.png` is refreshed, is moved to `旅行`, is not downloaded there, and the library is refreshed
- **THEN** the item `旅行/a.png` has the data and the thumbnail it had, and is not pending

#### Scenario: a moved photo whose thumbnail is in the cloud

- **WHEN** `a.png` in red is refreshed and is moved to `旅行`, neither the photo nor its thumbnail is downloaded, whether the thumbnail can be fetched or not, and the library is refreshed
- **THEN** the item `旅行/a.png` is not pending, the cache holds one thumbnail, and it is the red one of this item

#### Scenario: two photos of one name change places

- **WHEN** `甲/001.jpg` in red and `乙/001.jpg` in blue have other modification times and are refreshed, each is moved to where the other was, and the library is refreshed
- **THEN** `甲/001.jpg` has the blue thumbnail and `乙/001.jpg` the red one

#### Scenario: a new photo with another name

- **WHEN** `a.jpg` in red is refreshed, `b.jpg` in blue comes with the same size and modification time, and the library is refreshed
- **THEN** the thumbnail of `b.jpg` is blue

#### Scenario: a copy of a photo that carries tags

- **WHEN** `a.jpg`, which carries tags, is refreshed, is copied to `旅行/a.jpg` with its modification time, and the library is refreshed
- **THEN** the item `旅行/a.jpg` has the values that its file carries

#### Scenario: the video of a Live Photo is moved away alone

- **WHEN** `IMG_0001.HEIC` and `IMG_0001.MOV` are refreshed, the video is moved to `旅行`, and the library is refreshed
- **THEN** the item `旅行/IMG_0001.MOV` is not pending, and has its width, height, duration, and thumbnail

#### Scenario: a pending photo that is moved and then downloaded

- **WHEN** a library is refreshed while `a.jpg` is not downloaded, the photo is moved to `旅行` and downloaded, and the library is refreshed
- **THEN** the item `旅行/a.jpg` is not pending, and has its width, height, and thumbnail

#### Scenario: a moved photo in the place of another

- **WHEN** `a.png` in red and `旅行/a.png` in blue have other modification times and are refreshed, `旅行/a.png` is removed, `a.png` is moved into its place, and the library is refreshed
- **THEN** the one item is `旅行/a.png`, and its thumbnail is red

### Requirement: PHOTOLIST-20.1 Files that cannot be told apart are read

IF a file could be one of several that the last refresh found at other paths with the same name, size, and modification time (PHOTOLIST-19.1), and what the core knows of them, thumbnails included, is not the same, THEN the core SHALL reuse nothing of them.

#### Scenario: two photos with the same name, size, and time

- **WHEN** `甲/001.jpg` in red and `乙/001.jpg` in blue have the same size and modification time and are refreshed, either of them is moved to `丙`, and the library is refreshed
- **THEN** `丙/001.jpg` has the thumbnail of the photo that was moved, and the other photo keeps its own

#### Scenario: a copy of one while the other goes

- **WHEN** the same two photos are refreshed, `乙/001.jpg` is copied to `丙` with its modification time, `甲/001.jpg` is removed, and the library is refreshed
- **THEN** the thumbnail of `丙/001.jpg` is blue

#### Scenario: two copies of one photo

- **WHEN** `甲/a.png` and its copy `乙/a.png`, with the same modification time, are refreshed, `甲/a.png` is moved to `丙`, and the library is refreshed
- **THEN** `丙/a.png` has its thumbnail, and was not read

### Requirement: PHOTOLIST-21.1 A change of a record keeps the thumbnail

WHEN a library is refreshed and only the record of an item changed, the core SHALL give the item the record's new values, SHALL leave the thumbnail's file as it is, and SHALL NOT read the photo.

#### Scenario: a photo gets tags

- **WHEN** a library is refreshed, `旅行/IMG_0001.jpg` gets the tag `地點|京都` and the rating 5, and the library is refreshed
- **THEN** the item has the tag and the rating, its thumbnail is the same file as before, and the photo was not read

### Requirement: PHOTOLIST-22.1 A file that is not downloaded, or cannot be read, is pending

IF an item's main file is in a cloud drive and not downloaded, or is here and cannot be read at the moment, the system supports its format, and the core knows neither facts of it that can be reused (PHOTOLIST-17.1, PHOTOLIST-19.1) nor that it is damaged, THEN the core SHALL list the item with its folder, filename, kind, format, size, and record, and with the thumbnail that the cache has of the file as it is now (PHOTOLIST-35.1), SHALL mark the rest as pending, with a kind that is a photo where only the file could tell that it is animated, SHALL NOT read or download the file in this refresh, and SHALL read it at the next refresh at which it can be read.

#### Scenario: photos and videos that are not downloaded

- **WHEN** a library holds `旅行/a.jpg`, `旅行/b.mov`, `旅行/c.CR2`, `旅行/d.gif`, and a `旅行/e.png` with two frames, none of them downloaded, `旅行/a.jpg` has a record with the rating 4, and the library is refreshed
- **THEN** the five items have their folder, filename, format, and size, the kinds photo, video, raw, animated image, and photo, and the first has the rating 4
- **AND** each is pending, without a date, a width, a height, a duration, a camera, coordinates, a thumbnail, or a word on whether it plays
- **AND** none of the files was read

#### Scenario: another device read the photo

- **WHEN** a library is refreshed on a device that has `a.jpg` downloaded, and then on a device that has not
- **THEN** on the second device too the item has its data and its thumbnail, is not pending, and the file was not read

#### Scenario: a photo that another device replaced

- **WHEN** `a.jpg`, in red, is refreshed, is replaced by a photo in blue with another modification time that is not downloaded, and the library is refreshed
- **THEN** the item is pending, and has no width, height, or thumbnail

#### Scenario: a damaged photo that is not downloaded any more

- **WHEN** a library that holds a damaged JPEG is refreshed, and then refreshed on a device where the file is not downloaded
- **THEN** the second refresh gives the same list, in which the file is damaged, and writes no file of the cache

#### Scenario: a photo in the cloud, with a thumbnail and without a list

- **WHEN** `a.jpg` in red is refreshed, the photo list is removed, is damaged, or is removed while `photo-list-9999.json` is in the cache, the photo is not downloaded, and the library is refreshed
- **THEN** the item is pending, without a date, a width, or a height, and has the red thumbnail
- **AND** it is the same after the photo is moved to `旅行`, still not downloaded, and the library is refreshed again

#### Scenario: a photo that may not be read

- **WHEN** nobody has the right to read `a.jpg`, 80 x 60 pixels in red, and the library is refreshed
- **THEN** the item is pending, not damaged, without a width, a height, or a thumbnail
- **AND** after the right is back, the first refresh gives it its width, height, and thumbnail

#### Scenario: the other files of an item

- **WHEN** `IMG_0001.HEIC` is downloaded and `IMG_0001.MOV` is not, and the library is refreshed
- **THEN** the item is not pending, and `IMG_0001.MOV` was not read

### Requirement: PHOTOLIST-23.1 (manual) A refresh downloads nothing

WHILE a library in iCloud Drive or in Google Drive holds photos and videos that are not downloaded, the core SHALL NOT download any of them when the library is refreshed.

#### Scenario: a library whose photos are in the cloud

- **WHEN** a library in iCloud Drive, and one in Google Drive, holds photos and videos that are not downloaded, and each library is refreshed on a Mac
- **THEN** every such file is still not downloaded, and each item whose main file is one of them, of a format that the system supports, and was read by no device is pending

### Requirement: PHOTOLIST-24.1 A pending file is read once it is downloaded

WHEN a library is refreshed and the file of a pending item has been downloaded, the core SHALL read it and SHALL record what was pending, with the first record that the file carries (RECORDS-32.2).

#### Scenario: a photo that was downloaded

- **WHEN** a library is refreshed while `a.jpg`, 800 x 600 pixels, taken at 2026-08-14 23:30:05, and `b.mov` are not downloaded, both are then downloaded with the same size and modification time, and the library is refreshed
- **THEN** neither item is pending, `a.jpg` has its date, width, height, and thumbnail, and `b.mov` has its duration and plays

#### Scenario: a photo that carries tags

- **WHEN** a library is refreshed while `a.jpg`, which carries tags, is not downloaded, the photo is downloaded, and the library is refreshed
- **THEN** the item had no record, and now has the values that the file carries

### Requirement: PHOTOLIST-25.1 A list that did not change is not written

WHEN a library is refreshed, nothing changed since the last refresh, and this device can add nothing to what the core knows (PHOTOLIST-17.1), the core SHALL NOT write the photo list or a thumbnail.

#### Scenario: nothing changed

- **WHEN** a library with photos, a video, a file that is not downloaded, and a damaged file is refreshed, and is opened as another device and refreshed again
- **THEN** no file of the cache was written or replaced, and none was added

### Requirement: PHOTOLIST-26.2 A refresh brings the library up to date first

WHEN asked to refresh a library, the core SHALL bring it up to date (`docs/specs/records/spec.md`, Purpose) before it builds the list, and SHALL report what that step reports, except that PHOTOLIST-36.1 says when it fails before that.

#### Scenario: a change that only a log holds, a renamed photo, and a first record

- **WHEN** a log holds a change that gave `a.jpg` the rating 5 and that the tag file lacks, the record of `舊名.jpg` with the title `清水寺` states the size of the file that is now `清水寺.jpg`, `c.jpg` carries tags and has no record, and the library is refreshed once
- **THEN** the item `a.jpg` has the rating 5, `清水寺.jpg` has the title `清水寺`, and `c.jpg` has the values that its file carries

#### Scenario: what could not be read

- **WHEN** `旅行/_photocase.json` holds `{"records": [`, and the library is refreshed
- **THEN** the refresh reports `旅行/_photocase.json` as unreadable

#### Scenario: settings that another device changed

- **WHEN** a library is opened, another program then writes the folder rule `{yyyy}/{mm}` to its settings, and the library is refreshed
- **THEN** the library that was refreshed has the folder rule `{yyyy}/{mm}`

### Requirement: PHOTOLIST-27.1 Unfiled and untagged items

The core SHALL report as unfiled the items whose files are in the library's folder itself, and as untagged the items that have no record or whose record has no tags, whatever the records of their other files hold, and SHALL NOT report as untagged an item whose record is not known.

#### Scenario: unfiled

- **WHEN** a library holds `a.png`, `旅行/b.png`, and `旅行/京都/c.png`
- **THEN** the unfiled item is `a.png`

#### Scenario: untagged

- **WHEN** `旅行/a.png` has the tag `地點|京都`, `旅行/b.png` has a record with only the title `夜景`, `旅行/c.png` has a record that was cleared, `d.png` has no record, and `壞/e.png` is in a folder whose tag file cannot be read
- **THEN** the untagged items are `旅行/b.png`, `旅行/c.png`, and `d.png`

#### Scenario: a raw with tags

- **WHEN** `a.CR2` has the tag `地點|京都`, and `a.jpg` beside it has no record
- **THEN** the item `a.jpg` is untagged

### Requirement: PHOTOLIST-28.1 The folders as a tree, with counts

The core SHALL report the folders that hold an item at any depth as a tree under the library's folder, each with the number of items in the folder alone and with the folders inside it.

#### Scenario: nested folders

- **WHEN** a library holds `a.png`, `旅行/b.png`, `旅行/c.jpg` with `旅行/c.mov`, `旅行/2026/京都/d.png`, `旅行記/e.png`, the empty folder `空的`, and `文件/說明.txt`
- **THEN** the library's folder has 1 item alone and 5 in all, and holds the folders `旅行` and `旅行記`
- **AND** `旅行` has 2 alone and 3 in all, `旅行/2026` has 0 and 1, `旅行/2026/京都` has 1 and 1, and `旅行記` has 1 and 1

### Requirement: PHOTOLIST-29.2 A refresh says how far it is

WHILE a refresh runs, the core SHALL report how many files it has found so far of those that it looks at (Purpose), at least after each folder and after every 100 files of one, and then how many items there are and how many are done, once the items are found, before it brings the library up to date (PHOTOLIST-26.2), and after each item.

#### Scenario: many files

- **WHEN** a library holds the photo `a.jpg`, 250 text files in the folder `甲`, and 250 in `乙`, and is refreshed
- **THEN** the core reports numbers of files that only grow, none more than 100 above the one before, the last one 501, and then 0 and 1 items done of 1
- **AND** where a file is added to each of the two folders once the core has reported 100 files, the last number is 502 or 503, since it lists one of them, at least, only afterwards

#### Scenario: three items

- **WHEN** a library with three items is refreshed, and is refreshed again without a change
- **THEN** the core reports each time 0, 1, 2, and 3 items done, in this order, each of 3

#### Scenario: before the first records are read

- **WHEN** a library that holds `a.jpg`, which carries tags and has no record, is refreshed
- **THEN** the core reports 0 of 1 while the library has no tag file yet

### Requirement: PHOTOLIST-30.3 A watched library is refreshed when its files change

WHILE a library is watched on a Mac, the core SHALL refresh it once at the start, and SHALL start to refresh it again within 5 seconds of the last change that another program, or a cloud drive, made to a file of an item, a folder, the settings, the tag list, a tag file, or a log, and of the moment at which a file is downloaded for want of which the last refresh failed (LIBRARY-31.2, PHOTOLIST-32.3), whether or not the system tells of that as a change, or, where the core rests then or after the refresh that runs then, within 5 seconds of the end of that rest, also after a refresh that failed, which it reports. After the end of a refresh during which such a change came, the core SHALL rest for as long as that refresh took, without the time that the Mac slept, but for a minute at most, so that it does not refresh all the time while another program works on a large library for an hour. It SHALL NOT rest where the last refresh failed for want of a file that is not downloaded, or went without a photo list that is not (PHOTOLIST-32.3).

#### Scenario: files are added, removed, moved, renamed, and changed

- **WHEN** a library is watched, and another program adds a photo, removes one, moves one to another folder, replaces one, or renames a folder
- **THEN** the core refreshes the library, and the list has the change

#### Scenario: how soon

- **WHEN** a library of a few photos is watched, and another program adds a photo
- **THEN** the core gives the library with the new photo less than 5 seconds later

#### Scenario: the files that belong to a photo

- **WHEN** a library that holds `a.jpg`, which carries nothing, is watched, and another program puts `a.xmp` with the rating 3, `a.aae`, or `a.srt` beside it
- **THEN** the core refreshes the library, and the item names the file, and with `a.xmp` has the rating 3

#### Scenario: another device or the tool changes the library's files

- **WHEN** a library is watched, and another program writes a rating to `旅行/_photocase.json`, a folder rule to `_photocase/settings.json`, a tag to `_photocase/tag-list.json`, or a change of a record to another device's log
- **THEN** the core refreshes the library, and gives it with the new record, rule, or tag

#### Scenario: a file that the core wrote itself before

- **WHEN** a library is watched whose first refresh wrote a first record to `旅行/_photocase.json`, and another program then writes the rating 2 to that file
- **THEN** the core refreshes the library, and the item has the rating 2

#### Scenario: a change during a refresh

- **WHEN** a library is watched, and another program adds `晚到.png` while a refresh is at its last item
- **THEN** the core refreshes the library again, and the list has `晚到.png`

#### Scenario: a change long before a refresh ends

- **WHEN** a library is watched, and another program adds `晚到.png` more than 5 seconds before the refresh at the start ends, and `更晚.png` right after its end
- **THEN** that refresh ends and gives its list, and the next one, which lists both, starts once as much time again has gone by as that one took, and less than 5 seconds after that

#### Scenario: a change after a refresh during which nothing came

- **WHEN** a library is watched whose refresh at the start takes 6 seconds, and another program adds a photo right after its end
- **THEN** the core gives the library with the new photo less than 5 seconds after that change

#### Scenario: a refresh that fails

- **WHEN** a library is watched, another program writes `{"folderRule": ` to `_photocase/settings.json`, and later the whole settings with the folder rule `{yyyy}`
- **THEN** the core reports `_photocase/settings.json` as unreadable, and then gives the library with the folder rule `{yyyy}`

#### Scenario: a file that the drive brings after a refresh that failed for want of it

- **WHEN** a library is watched whose settings, tag list, tag file in `旅行`, or log of the `iPhone` is not downloaded and cannot be read, so that the refresh at the start fails, and the cloud drive then brings the file, which the system does not tell of
- **THEN** the core reports that file as not downloaded, and gives the library less than 5 seconds after the file came
- **AND** it is the same where that refresh took 6 seconds before it failed

### Requirement: PHOTOLIST-31.2 Changes that come together cause one refresh

WHILE a library is watched, the core SHALL refresh it once for changes that follow each other by less than one second, after the last of them, and SHALL NOT refresh it for what the core itself writes through this program, for a change in a package (RECORDS-44.1), or for a change that another program makes to the cache, except that the photo list comes after a refresh that failed for want of it (PHOTOLIST-32.3), for which it SHALL refresh as for a change of any other file (PHOTOLIST-30.3).

#### Scenario: photos are copied one after another for longer than five seconds

- **WHEN** a library is watched, and another program copies 28 photos into it, one every 0.2 seconds
- **THEN** the core refreshes the library once, the list has all 28, and no other refresh follows

#### Scenario: the core's own writes

- **WHEN** a library is watched whose first refresh writes the cache and a first record, and the program that watches it then gives a photo a tag through the core
- **THEN** neither causes a refresh

#### Scenario: another program changes the cache

- **WHEN** a library is watched, and another program removes the thumbnails and writes `_photocase/cache/photo-list-9999.json`
- **THEN** the core does not refresh the library for it

#### Scenario: packages that change

- **WHEN** a library is watched that holds `相片圖庫.photoslibrary` and `旅行/手稿.rtfd`, and another program writes `相片圖庫.photoslibrary/database/Photos.sqlite`, and puts a photo in `相片圖庫.photoslibrary/originals` and one in `旅行/手稿.rtfd`
- **THEN** the core does not refresh the library for it

#### Scenario: the photo list comes after a refresh that failed for want of it

- **WHEN** a library is watched whose photo list is not downloaded and cannot be read, so that the refresh at the start fails, and the cloud drive then brings the list
- **THEN** the core refreshes the library

### Requirement: PHOTOLIST-32.3 A cache file that is not downloaded is still there

IF a file of the cache is in a cloud drive and not downloaded, THEN the core SHALL fetch the photo list before it uses it, unless it knows what the list holds (LIBRARY-36.1), SHALL fail the refresh and write nothing where a list that it does not know cannot be fetched and no refresh on this device has given one, SHALL give the list that it would have written, go by that one from then on (Purpose), and leave the one in the cache and its thumbnails as they are, except that a file that was moved takes its thumbnail along (PHOTOLIST-19.1), where one that it knows cannot be fetched, or one that it does not know and in the place of which it goes by its own, SHALL in the latter case also say that the record of each item is not known (PHOTOLIST-6.4) whose main file has none, or one that states no time of its last change, since only the list in the cache could tell that a restricted one is lost (PHOTOLIST-37.3), and refresh a library that is watched once this list is downloaded, as after a refresh that failed for want of it (PHOTOLIST-30.3, PHOTOLIST-31.2), SHALL NOT make a thumbnail again because it is not downloaded, and SHALL make a missing thumbnail only once its photo is downloaded.

#### Scenario: a new device, with everything in the cloud

- **WHEN** a library that holds `a.jpg` is refreshed, and then opened and refreshed on a device where neither the photo, nor the photo list, nor the thumbnail is downloaded
- **THEN** that device has the list and the thumbnail that the first refresh gave, before its refresh and after it, writes no file of the cache, and did not read the photo

#### Scenario: a list that cannot be fetched

- **WHEN** the photo list is not downloaded and cannot be read, the library has a new photo that carries tags, and the library is refreshed
- **THEN** the refresh fails and says that the photo list is not downloaded, and no file of the library was written
- **AND** once the list can be read, a refresh lists both photos

#### Scenario: a known list that cannot be fetched

- **WHEN** the core knows what the photo list holds, `a.png` and `b.png`, the list is not downloaded, the drive cannot fetch it, `b.png` is deleted, `c.png` is added, and an app opens the library and refreshes it
- **THEN** the refresh gives `a.png` and `c.png`, each with its thumbnail, so does whoever opens the library on this device after it, and the photo list in the cache is as it was
- **AND** once the drive can fetch it, a refresh gives the same, and so does whoever opens the library then

#### Scenario: a newer list that cannot be fetched

- **WHEN** an app has refreshed a library in which `a.png` has no record, since its only change was undone (RECORDS-51.1), `b.png` the rating 3 since 08:50, and `c.png` a record with the rating 4 that states no time, the `iPhone` adds `d.png` and `f.png` and refreshes the library, the photo list and `d.png` are not downloaded, the drive can fetch neither, and of `f.png` it has only brought the thumbnail, `e.png` is added, and the app opens the library and refreshes it
- **THEN** the refresh gives all five, `b.png` with its rating and its thumbnail, and says that the records of the other four are not known, also that of `c.png`, and so does whoever opens the library on this device after it
- **AND** the photo list in the cache is as it was, and no thumbnail is gone
- **AND** once the drive can fetch the list and the photo, a refresh says that `a.png`, `d.png`, and `e.png` have no record, and gives `c.png` its rating, and the list in the cache names all five

#### Scenario: a private photo that only a newer list knows

- **WHEN** a library restricts `分級|限制級`, an app has refreshed it when `旅行/a.png` had no record, another program then gives the photo this tag, the `iPhone` refreshes the library, `旅行/_photocase.json` is removed, the photo list is not downloaded, the drive cannot fetch it, and the app opens the library and refreshes it twice
- **THEN** each time the record of `旅行/a.png` is not known, and it is not once the drive can fetch the list either (PHOTOLIST-37.3)
- **AND** it is the same where the list comes while the first of these refreshes is under way

#### Scenario: a newer list that comes while the library is watched

- **WHEN** an app has refreshed a library that holds `a.png`, the `iPhone` adds `b.png` and refreshes it, the photo list is not downloaded, the drive cannot fetch it, the app opens the library and watches it, and the cloud drive then brings the list, which the system does not tell of
- **THEN** the core says that no record of the two is known, and refreshes the library less than 5 seconds after the list came, and then neither of them has a record

#### Scenario: a private photo that only the list knows which could not be written

- **WHEN** the core knows that the photo list holds `大阪/IMG_0004.jpg` without a record, the drive cannot fetch the list, a tag file comes that gives the photo the restricted tag `私人`, the library is refreshed, the tag file is gone again, and the library is refreshed, or opened and refreshed
- **THEN** the photo's record is not known (PHOTOLIST-37.3), and is not once the drive can fetch the list either, on whichever device

#### Scenario: a missing thumbnail of a photo in the cloud

- **WHEN** `a.jpg` is refreshed, its thumbnail is deleted, the photo is not downloaded, and the library is refreshed
- **THEN** the item keeps its data, is not pending, and has no thumbnail, and the photo was not read
- **AND** once the photo is downloaded, a refresh gives it its thumbnail

### Requirement: PHOTOLIST-33.1 A list of another format is left alone

WHILE `_photocase/cache` holds a photo list of another format, the core SHALL take nothing from it, SHALL leave it as it is, and SHALL remove a thumbnail only where it can tell that this list cannot need it: the library no longer has the file that the thumbnail was made from, as that file was then.

#### Scenario: another version of the app keeps its own list

- **WHEN** `_photocase/cache/photo-list-9999.json` holds `{"items": 5}`, the core has no list of its own, and the library is opened and refreshed twice
- **THEN** the core has no photo list before the first refresh, has its own beside the other one after it, and the second refresh writes no file of the cache
- **AND** `photo-list-9999.json` is as it was, and no file is reported as unreadable

#### Scenario: which thumbnails go

- **WHEN** a library that holds `a.png`, `b.mov`, and `c.png` is refreshed, `photo-list-9999.json` and the file `thumbnails/另一種.bin` are in the cache, `a.png` is removed, `b.jpg` comes beside `b.mov`, which is no main file any more, and the library is refreshed
- **THEN** the thumbnail of `a.png` is gone, and that of `b.mov` and `另一種.bin` are still there
- **AND** once `photo-list-9999.json` is removed and the library is refreshed, the only thumbnails are those of `b.jpg` and `c.png`

### Requirement: PHOTOLIST-34.1 The tags of an item's other files

The core SHALL give with each item, apart from its record, the tags that the records of its other files have and its main file's record does not have, each once.

#### Scenario: a raw and its JPEG

- **WHEN** the record of `a.CR2` has the tags `分級|限制級`, `地點|京都`, and `类型|ｃｏｓｐｌａｙ`, that of `a.mov` has `分級|限制級`, and that of `a.jpg` has `地點|京都` and `類型|Cosplay`
- **THEN** the item `a.jpg` has the tags `地點|京都` and `類型|Cosplay`, and the one tag `分級|限制級` of its other files

#### Scenario: a main file without a record

- **WHEN** `a.CR2` has the tag `分級|限制級`, and `a.jpg` and `b.jpg` have no record
- **THEN** the item `a.jpg` has no record, and the tag `分級|限制級` of its other files, and `b.jpg` has none of either

#### Scenario: a file that is no photo

- **WHEN** the record of `a.AAE` has the tag `分級|限制級`, and `a.jpg` is beside it
- **THEN** the item `a.jpg` has the tag `分級|限制級` of its other files

#### Scenario: a tag that comes later

- **WHEN** a library that holds `a.CR2` and `a.jpg` is refreshed, `a.CR2` gets the tag `分級|限制級`, and the library is refreshed
- **THEN** the item `a.jpg` has the tag `分級|限制級` of its other files, also in the list that whoever opens the library is given

#### Scenario: two photos of one name

- **WHEN** `a.png` has the tag `分級|限制級`, and `a.jpg` beside it has no record
- **THEN** the item `a.jpg` has no tag of other files

### Requirement: PHOTOLIST-35.1 A thumbnail is used only for the file it was made from

The core SHALL keep with each thumbnail, apart from the photo list, the size and the modification time of the file it was made from, and SHALL give no item a thumbnail that was made from a file with another size or modification time.

#### Scenario: the drive brings the list before the thumbnail

- **WHEN** `a.jpg` in red is refreshed, is replaced by a photo in blue with another modification time, or with another size and the same modification time, and is refreshed again, the thumbnails' folder is then as it was after the first refresh, with the list of the second, and the library is opened and refreshed
- **THEN** the item never has the red thumbnail, and after the refresh it has the blue one

### Requirement: PHOTOLIST-36.1 What lists nothing keeps its cache

WHEN a refresh finds no item in the library, or finds a folder that lists nothing at all, not even a hidden file, although the last photo list has files in it or in a folder inside it, the core SHALL do what the table says.

| The refresh finds | The refresh | The cache |
|---|---|---|
| no item, and the last photo list has one | fails, says that it found no photo, and writes nothing in the library | stays as it is |
| no item, and there is no last photo list, or one without an item | gives a list without items | stays as it is |
| an item, and a folder that lists nothing | gives the items that it found | keeps what the core knows of the files that the folder had and that are at no other path now, with their thumbnails and their records (PHOTOLIST-37.3), until the folder lists something or is gone |

#### Scenario: a drive that does not list the photos

- **WHEN** a library that holds `a.png` and `旅行/b.png` is refreshed, neither the photo nor the folder `旅行` is listed any more, a log arrives that restricted `私人`, which the settings lack, and the library is refreshed
- **THEN** the refresh fails and says that it found no photo, no file of the library has changed, and whoever opens the library is given the list from before
- **AND** once both are listed again, a refresh gives the same list with the same thumbnails, and reads neither photo

#### Scenario: a person removed every photo

- **WHEN** a library that held `a.png` and `b.png` at the last refresh holds only `筆記.txt`, is refreshed, `_photocase/cache/photo-list-<format>.json` is deleted, and the library is refreshed again
- **THEN** the first refresh fails, and the second gives a list without items
- **AND** where `c.png` is put into the library in the place of that deletion, the second refresh gives `c.png` as the one item, and the cache holds one thumbnail

#### Scenario: a folder without photos

- **WHEN** a folder that holds nothing, or only `筆記.txt`, is opened and refreshed, also where nothing can be written in it
- **THEN** the list has no item, and the folder holds what it held, without a `_photocase`
- **AND** once `a.png` is in it, a refresh gives this item, and so does the next one, also where nothing can be written in the folder by then

#### Scenario: the thumbnails come before the photos

- **WHEN** a drive has brought the thumbnails of a library that holds `a.png` and `旅行/b.png`, and neither its photo list nor its photos, and the library is refreshed
- **THEN** the list has no item, and both thumbnails are still there
- **AND** once the photos have come, not downloaded yet, a refresh gives both items, each with its thumbnail

#### Scenario: a folder that lists nothing

- **WHEN** a library that holds `a.png`, `旅行/b.png`, whose record the logs know, and `旅行/京都/c.png` is refreshed, `旅行` then lists nothing, its tag file neither, and the library is refreshed twice
- **THEN** the one item is `a.png` each time, the cache still holds the three thumbnails, and `旅行` holds nothing
- **AND** once `旅行` lists its files again, a refresh gives the list from before, and reads neither of the two photos

#### Scenario: a folder that a person emptied, or removed

- **WHEN** the same happens, but `旅行` still holds a `.DS_Store`, or `_photocase.json`, or a new `筆記.txt`, or is gone itself
- **THEN** the one item is `a.png`, and the one thumbnail is that of `a.png`
- **AND** it is the same where `旅行` first lists nothing, and is then removed

#### Scenario: a photo that was moved out of a folder that lists nothing

- **WHEN** `a.png`, `旅行/b.png`, and `旅行/c.png` are refreshed, `旅行/b.png` is moved to `京都`, `旅行/c.png` is not listed any more, so that `旅行` lists nothing, and the library is refreshed
- **THEN** the items are `a.png` and `京都/b.png`, each with the thumbnail it had, no photo was read, and the only other thumbnail is that of `旅行/c.png`
- **AND** once `旅行` is removed, a refresh leaves the thumbnails of the two items alone
- **AND** where `b.png` is moved back to `旅行` instead, a refresh gives the item `旅行/b.png` its thumbnail without reading it, and the thumbnail of `旅行/c.png` goes

### Requirement: PHOTOLIST-37.3 A lost record is not known

IF the record of an item's main file, or one with tags of another file that the item has or had (PHOTOLIST-34.1), is lost (Purpose), THEN the core SHALL say that the item's record is not known, in the list of this refresh and of each later one, until it finds that record again, the main file's record states a later change than at the refresh that first missed the record and at any later one at which that other file came beside the main file, or the core does not know the lost one any more (Purpose), as once the folder of the cache is deleted (PHOTOLIST-15.1).

#### Scenario: a tag file that is gone

- **WHEN** a library restricts `分級|限制級`, `旅行/a.png` and the raw `旅行/b.CR2`, which is beside `旅行/b.jpg`, have this tag, which only the tag file says, the library is refreshed, `旅行/_photocase.json` is removed, and the library is refreshed twice
- **THEN** each time the records of `旅行/a.png` and `旅行/b.jpg` are not known, so that both are left out while restricted items are hidden (SEARCH-16.2), also in the list that whoever opens the library is given, and there is no new tag file
- **AND** once the tag file is back, a refresh gives both items the tag
- **AND** where the folder `_photocase/cache` is deleted instead, a refresh says that they have no record
- **AND** it is the same where the tag file held `{"records": [` at one more refresh before it was removed

#### Scenario: what this device knew, and the photo list does not say

- **WHEN** an app has refreshed a library that restricts `私人`, a tag that `大阪/IMG_0004.jpg` has, which only the tag file says, `大阪/_photocase.json` is removed, the app refreshes the library once more, or does not, something of the table happens, and the app opens the library and refreshes it twice
- **THEN** each time the record of `大阪/IMG_0004.jpg` is as the table says

| What happens | The record |
|---|---|
| the photo list is removed, and not the folder `_photocase/cache` | not known |
| the photo list of the `iPhone` comes, which refreshed the library while the folder `大阪` was not there | not known |
| the same, and that list names a copy of the photo in `備份`, which has its size and its modification time | not known |
| the photo list of the `iPhone` comes, which refreshed the library without a list while another file was at the path of the photo | not known |
| the photo is moved into the folder `京都`, and the photo list of the `iPhone` comes, which refreshed the library while the photo was at neither place, and again once it was at the new one | not known, at its new path |
| the folder `_photocase/cache` is removed | none |
| the photo list of the `iPhone` comes, which removed the folder `_photocase/cache` and then refreshed the library | none |

#### Scenario: a photo that carries tags of its own

- **WHEN** the same happens to `旅行/c.jpg`, which carries tags, and whose record has them and `分級|限制級`, and the library is brought up to date before it is refreshed, or not
- **THEN** each time its record is not known, though the tag file is there again with a first record
- **AND** it stays so where the library restricts no tag at one refresh, and `分級|限制級` again at the next
- **AND** once a person gives the photo the rating 5, a refresh gives the item the tags that it carries, and this rating

#### Scenario: another program edits a record that states no time

- **WHEN** the record of `a.png` states no time and has the tag `地點|大阪`, the library is refreshed, another program writes `地點|京都` in the place of that tag, and the library is refreshed
- **THEN** the item has the one tag `地點|京都`

#### Scenario: a photo that goes on without its record

- **WHEN** a library restricts `分級|限制級`, `旅行/a.png` has this tag, which only the tag file says, the library is refreshed, and something of the table happens
- **THEN** at each of the next two refreshes the record of the photo is not known

| What happens | The photo |
|---|---|
| `a.png` is moved to `京都`, and `旅行` is removed with its tag file | `京都/a.png` |
| the same, and the modification time of `a.png` is two seconds later in `京都` | `京都/a.png` |
| `a.png` is moved to `京都`, and `旅行/_photocase.json` then holds `{"records": [` | `京都/a.png` |
| `a.png` is renamed to `b.png`, and `旅行/_photocase.json` is removed | `旅行/b.png` |
| another program edits `a.png`, which gives it another size, and `旅行/_photocase.json` is removed | `旅行/a.png` |
| `a.png` is copied to `b.png`, another program then edits `a.png`, which gives it another size, and `旅行/_photocase.json` is removed | `旅行/a.png` |
| another program writes the record anew, with nothing but the tag, and `a.png` is renamed to `b.png`, which a record without a size does not follow (RECORDS-23.5) | `旅行/b.png` |
| `旅行` is copied to `備份` with its tag file, and `旅行/_photocase.json` is removed | `旅行/a.png` |
| the same, and another program edits both photos, which gives them other sizes | `旅行/a.png` |
| another program edits `a.png`, which gives it another size, leaves what it was beside it as `a.png_original`, and gives the record that name | `旅行/a.png` |
| `a.png` is renamed to `b.png`, and exiftool then edits it, which leaves `b.png_original` | `旅行/b.png` |
| exiftool edits `a.png`, and it is then moved to `京都` together with `a.png_original` | `京都/a.png` |
| another program edits `a.png`, which gives it another size, `旅行/_photocase.json` is removed, and a run moves the photo to `京都` | `京都/a.png` |
| the same, and the run is undone | `旅行/a.png` |

#### Scenario: a program that keeps a copy of what it edits

- **WHEN** the record of `旅行/a.png` has the tag `分級|限制級` and states the photo's modification time, the library is refreshed, and exiftool edits the photo, which leaves what it was beside it as `a.png_original`
- **THEN** at each of the next two refreshes `旅行/a.png` has the tag
- **AND** where `旅行` is copied to `備份` after the edit, with all that is in it, and the copy gets the record, that of `旅行/a.png` is not known

#### Scenario: a copy that has a record of its own

- **WHEN** `旅行/a.png` has the tag `分級|限制級`, which only the tag file says, its copy `備份/a.png` has the rating 4, the library is refreshed, `旅行/a.png` is moved to `京都`, `旅行` is removed with its tag file, and `備份` is renamed to `存檔`
- **THEN** at each of the next two refreshes the record of `京都/a.png` is not known, and `存檔/a.png` has the rating 4

#### Scenario: a raw that is no longer beside its JPEG

- **WHEN** a library is refreshed in which `旅行/b.jpg` has the rating 3, which the log has too, and the raw `旅行/b.CR2` beside it has the tag `分級|限制級`, which only the tag file says, the raw is moved to `京都`, or is removed, and the library is refreshed
- **THEN** `旅行/b.jpg` has the rating 3 and no tag of other files, and `京都/b.CR2` has the tag
- **AND** where `旅行/_photocase.json` is removed together with the raw, the record of `旅行/b.jpg` is not known at the next two refreshes, though the log gives it back, and is known again once a person gives the photo the rating 4

#### Scenario: a raw that had no tag but that of its photo

- **WHEN** `旅行/a.jpg`, with the raw `旅行/a.CR2` beside it, has the tag `分級|限制級`, `桌面` has a copy of the raw alone, the library is refreshed, and the raw in `旅行` is deleted
- **THEN** at each of the next two refreshes both items have the tag, and no record is unknown
- **AND** where another program instead takes the tag off the photo's record, and the record of the raw out of the tag file, the record of `旅行/a.jpg` is known, without the tag
- **AND** where the raw is moved to `匯出` instead, and the tag file has its record no longer, as that of another device can be, the record of `匯出/a.CR2` is not known

#### Scenario: a JPEG that is no longer beside its raw

- **WHEN** a library is refreshed in which `旅行/b.jpg` has the tag `分級|限制級`, which only the tag file says, and the raw `旅行/b.CR2` beside it has no record, `旅行/b.jpg` and `旅行/_photocase.json` are removed, and the library is refreshed twice
- **THEN** each time the record of `旅行/b.CR2` is not known
- **AND** it is the same with `旅行/b.mov` in the place of the raw

#### Scenario: a raw that a drive brings before its JPEG

- **WHEN** a library is refreshed in which `旅行/b.jpg` has the tag `分級|限制級`, which the log has too, and the raw `旅行/b.CR2` beside it has no record, another device moves both to `京都`, and the library is refreshed when the drive has taken all of it from `旅行` and has brought `京都/b.CR2`, but neither `京都/b.jpg` nor `京都/_photocase.json`
- **THEN** neither of the two shows while restricted items are hidden (SEARCH-16.2)
- **AND** once the JPEG and the tag file are there, a refresh gives `京都/b.jpg` the tag, and no record is unknown

#### Scenario: a photo that is moved while the folders are listed

- **WHEN** a library restricts `分級|限制級`, `a.png` has this tag, and the photo is moved to `旅行` when a refresh has listed the library's folder and not yet `旅行`
- **THEN** the record of `旅行/a.png` is not known, and the photo does not show while restricted items are hidden (SEARCH-16.2)
- **AND** the next refresh gives it the tag

#### Scenario: another private photo at the old path

- **WHEN** a library is refreshed in which `匯入/a.png` has the tag `分級|限制級`, which only the tag file says, `a.png` is moved to `旅行`, a photo of another size comes to `匯入/a.png`, of which the tag file then has a record with this tag, and the library is refreshed twice
- **THEN** each time the record of `旅行/a.png` is not known, and `匯入/a.png` has the tag
- **AND** once `旅行/_photocase.json` has the record of `旅行/a.png`, no record is unknown

#### Scenario: a raw whose record comes after it

- **WHEN** a library is refreshed in which `旅行/b.jpg` has the rating 3, and the raw `旅行/b.CR2` beside it has the tag `分級|限制級`, which only the tag file says, another device moves the raw to `京都`, the drive brings first that the raw and its record are gone from `旅行`, then the raw, and then `京都/_photocase.json`, and the library is refreshed after each
- **THEN** after the first two the record of `旅行/b.jpg` is not known, and after the second that of `京都/b.CR2` is not either
- **AND** after the third `旅行/b.jpg` has the rating 3 and no tag of other files, and `京都/b.CR2` has the tag
- **AND** where `旅行/b.jpg` has the tag as well, so that the raw has it from there, the record of `旅行/b.jpg` is known each time, that of `京都/b.CR2` is not known after the second, and it has the tag after the third; and it is the same for `旅行/b.HEIC` and the video `旅行/b.MOV`, and where the file is gone a refresh before its record is

#### Scenario: photos that lost nothing

- **WHEN** a library restricts `分級|限制級`, `a.png` has this tag, which the log has too, the raw `風景/d.CR2`, which is beside `風景/d.jpg`, has the rating 2, which only the tag file says, the library is refreshed, and something of the table happens
- **THEN** at each of the next two refreshes there is no item whose record is not known, and those that have no record are `風景/d.jpg` and what the table names

| What happens | Without a record |
|---|---|
| `a.png` is moved to `旅行`, the library is brought up to date, and a photo of another size comes to `a.png` | `a.png` |
| `a.png` is copied to `旅行` | `旅行/a.png` |
| `a.png` is moved to `旅行`, and a copy of it comes to `京都`, so that its record waits for a person where it was (RECORDS-25.4) | `京都/a.png`, `旅行/a.png` |
| `a.png` is moved to `旅行`, the library is brought up to date without a refresh, a copy of the photo then comes there as `b.png`, and the photo is renamed to `c.png`, so that its record waits under a name that no photo list had (RECORDS-25.4) | `旅行/b.png`, `旅行/c.png` |
| `a.png` is moved to `旅行`, and a copy of it comes there as `c.png` | `旅行/c.png` |
| `a.png` is moved to `旅行`, the library is refreshed, and `旅行` is copied to `備份` with its tag file, so that `旅行/a.png` gets a new identifier (RECORDS-41.1) | |
| both tag files are removed | |

#### Scenario: a photo that is cropped and moved together with its video

- **WHEN** a library restricts `分級|限制級`, `匯入/IMG_0001.jpg`, which states that it was taken on 2026-08-14 at 15:30:05, has the tag `地點|京都`, with or without `分級|限制級`, the video `匯入/IMG_0001.MOV` or the raw `匯入/IMG_0001.CR2` is beside it, two devices refresh the library, another program crops the photo, both files are moved to `旅行` in Finder, and the first device refreshes the library
- **THEN** the item `旅行/IMG_0001.jpg` has the photo's tags, and its record is known
- **AND** it is the same when the second device then refreshes the library, and the first one once more

#### Scenario: a folder that lists its photos before its tag file

- **WHEN** a library holds `封面.png` and `旅行/a.png`, whose record only the tag file has, is refreshed, `旅行` lists nothing and the library is refreshed, and `旅行` then lists the photo and not its tag file
- **THEN** a refresh says that the record of `旅行/a.png` is not known

#### Scenario: a tag file that goes while the library is brought up to date

- **WHEN** a library that was never refreshed holds `旅行/a.png`, whose record has the tag `分級|限制級`, which only the tag file says, and `旅行/b.png`, to which the `iPhone`'s log gives the rating 4, and `旅行/_photocase.json` is removed once a refresh has found the items
- **THEN** in the list of that refresh the record of `旅行/a.png` is not known, and `旅行/b.png` has the rating 4

### Requirement: PHOTOLIST-38.2 What a run has left apart is not known

WHILE some of the photos and videos that a run or an undo was to move as one item are at their old places and others at their new ones, as where it was cut off (ORGANIZE-11.1) or could not put one back (ORGANIZE-9.1), and the record of one of them has a restricted tag that it does not have from a photo of another item (RECORDS-56.1), the core SHALL say of each of them that has none itself that the record of its item is not known.

#### Scenario: a run that is cut off between two files of one item

- **WHEN** a library restricts `分級|限制級`, a tag that `匯入/IMG_0001.HEIC` has, with the video `IMG_0001.MOV` beside it (RECORDS-56.1), and that the raw `匯入/IMG_0002.CR2` has, but not `IMG_0002.jpg` beside it, a run that moves all of them to `旅行` is cut off before any one of its changes, and the library is refreshed
- **THEN** none of the four files shows while restricted items are hidden (SEARCH-16.2), and the only one whose record is ever not known is that of the JPEG
- **AND** once the run is undone, a refresh gives both items their tags, and no record is unknown
- **AND** where `匯入/IMG_0001.HEIC` has the tag only from the run itself, neither it nor its video shows once the log has the run, and the only record that is ever not known is that of the video at its old place

#### Scenario: a video beside another photo, which is private

- **WHEN** a run moved `IMG_0001.HEIC` with its video `IMG_0001.MOV` from `匯入` to `旅行`, the video is back in `匯入`, another photo comes there as `IMG_0001.HEIC` and gets the tag `分級|限制級`, and the library is refreshed
- **THEN** the video has the tag from that photo, and the one in `旅行` shows while restricted items are hidden

### Requirement: PHOTOLIST-39.2 The tags of the photos that an item looks like

The core SHALL give with each item, apart from its record and the tags of its other files, each tag that a photo has which the item looks like (Purpose), by the newest that the library holds for that photo when the core makes the list (RECORDS-18.3, RECORDS-39.2, PHOTOLIST-6.4), also where the item has the tag itself, each once, with the path at which that photo is or was last, and where several such photos have the tag, with the first of their paths in order. It SHALL give them in the order of these paths, and a tag that a raw or a video has from its photo (`docs/specs/records/spec.md`, Purpose), or had from it when its record was lost, or has, while it is missing, in a record without any value but restricted tags, only where the item's main file looks like that raw or video.

#### Scenario: a copy, and photos that have only the size or the time

- **WHEN** `a.png` has the tags `分級|限制級` and `地點|京都`, `旅行/b.png` is a copy of it, `旅行/c.png` has its size and a modification time two seconds earlier, and the tag `地點|京都`, `旅行/d.png` has its size and a modification time three seconds later, `旅行/e.png` has its modification time and another size, and the library is refreshed
- **THEN** `旅行/b.png` has no record and looks like `a.png` with both tags, and so does `旅行/c.png`, `a.png` looks like `旅行/c.png` with `地點|京都`, and neither of the other two looks like a photo
- **AND** it is the same in the list that whoever opens the library is given
- **AND** once `分級|限制級` is taken off `a.png`, a refresh says that `旅行/b.png` and `旅行/c.png` look like it with `地點|京都` alone

#### Scenario: a photo that can be two files

- **WHEN** `旅行/a.png`, which has the tag `分級|限制級`, is moved to `龍/b.png` in Finder, a copy of it is at `秘密/c.png`, and the library is refreshed
- **THEN** neither of the two has a record (RECORDS-25.4), and both look like `旅行/a.png` with the tag
- **AND** it is the same, but with `旅行/a.png (2)`, where `京都/a.png`, a larger photo with the rating 3, is moved to `旅行` before the refresh (RECORDS-48.1)

#### Scenario: a photo of which only a log tells

- **WHEN** `旅行/a.png` gets the tag `分級|限制級` in the app, is copied to `b.png` and `c.png`, and is deleted with the tag file of `旅行`, and the library is refreshed
- **THEN** both copies look like `旅行/a.png` with the tag

#### Scenario: a photo of which another program wrote

- **WHEN** another program writes a record of `a.png` with the tag `分級|限制級`, with or without the size of the photo, and without a time, `b.png` is a copy of the photo, and the library is refreshed
- **THEN** `b.png` looks like `a.png` with the tag

#### Scenario: a photo that was edited after it was copied

- **WHEN** `a.png`, which has the tag `分級|限制級`, is copied to `b.png`, the library is refreshed, another program then edits `a.png`, which gives it another size, and the library is refreshed twice
- **THEN** each time `a.png` has the tag, and `b.png` looks like it with the tag

#### Scenario: a tag that comes during a refresh

- **WHEN** `旅行/b.png` is a copy of `a.png`, neither has a record, the library is refreshed, and once the first of the two items is done, the `iPhone`'s log comes, with a change that gave `a.png` the tag `分級|限制級`
- **THEN** in the list of that refresh `旅行/b.png` looks like `a.png` with the tag

#### Scenario: a raw that looks like another one

- **WHEN** the raws `a.CR2` and `b.CR2` have one size and one modification time, `a.CR2` has the tag `分級|限制級`, `b.jpg` is beside `b.CR2`, and the library is refreshed
- **THEN** the item `b.jpg` looks like `a.CR2` with the tag, and has no tag of other files
- **AND** once `b.CR2` has the tag itself, a refresh gives the item this one as a tag of other files, too (PHOTOLIST-34.1), and `a.CR2` looks like `b.CR2` with it

#### Scenario: the raw of a private photo of a burst

- **WHEN** a camera that writes every raw with one size took `旅行/a.jpg` with `旅行/a.CR2` and `b.jpg` with `b.CR2` in one second, `旅行/a.jpg` has the tag `分級|限制級`, `匯出/a.CR2` is a copy of its raw, and the library is refreshed
- **THEN** `匯出/a.CR2` looks like `旅行/a.CR2` with the tag, and `b.jpg` looks like no photo
- **AND** once `旅行/a.jpg` and `旅行/a.CR2` are deleted, and the library is refreshed, `匯出/a.CR2` has the tag itself

#### Scenario: the raw of a private photo whose tag file is gone

- **WHEN** only the tag file of `旅行` says that `旅行/a.jpg` in that library has the tag, it is removed after a refresh, and the library is refreshed twice
- **THEN** `匯出/a.CR2` still looks like `旅行/a.CR2` with the tag, and `b.jpg` looks like no photo

#### Scenario: a raw that leaves its old place last

- **WHEN** `旅行/a.jpg`, with `旅行/a.CR2` beside it, has the tag `分級|限制級`, a drive brings both to `匯出` and takes only `旅行/a.jpg` away, the library is refreshed, and then the drive takes `旅行/a.CR2` away, too
- **THEN** `匯出/a.jpg`, which has the tag itself, looks like no photo, and once a person takes the tag off it, it shows while restricted items are hidden
- **AND** it is the same for `旅行/a.HEIC` and `旅行/a.MOV`

#### Scenario: two devices that move one photo before either has heard of the other

- **WHEN** a library restricts `分級|限制級`, `匯入/a.png` has this tag, the `MacBook` moves the photo to `旅行` in Finder and refreshes the library, the `iPhone`, which has not heard of this, renames it to `匯入/b.png` and refreshes it, the drive then has both files, both logs, and of each tag file the one that the `MacBook` wrote, or the one that the `iPhone` wrote, and each device refreshes the library
- **THEN** neither of the two files shows while restricted items are hidden (SEARCH-16.2), on either device

### Requirement: PHOTOLIST-40.1 What either list knows of a lost record counts

WHERE both the photo list and the one that the last refresh on this device gave (LIBRARY-36.1) keep a lost record (PHOTOLIST-37.3), the core SHALL take it to have had each tag which was restricted that one of the two says it had, and its photo to have been at each place to which one of the two says that it went.

#### Scenario: a private tag that only this device knows of

- **WHEN** a library restricts `分級|限制級`, the record of `旅行/a.png`, which only the tag file says and which states no time, has the tag `地點|京都` when the `iPhone` refreshes the library, another program then adds `分級|限制級` to it, the app on the `MacBook` refreshes the library, `旅行/_photocase.json` is removed, both devices refresh the library, the photo list in the cache is then that of the `iPhone`, the tag file comes back as it was at first, with `地點|京都` alone, and the app opens the library and refreshes it twice
- **THEN** each time the record of `旅行/a.png` is not known, so that the photo is left out while restricted items are hidden (SEARCH-16.2)

#### Scenario: a place that only this device knows of

- **WHEN** a library restricts `分級|限制級`, `旅行/a.png` has this tag, which only the tag file says, both devices have refreshed the library, `旅行/_photocase.json` is removed, both refresh it, the photo is moved to `京都`, the app on the `MacBook` refreshes it, the photo list in the cache is then that of the `iPhone` from before, another program edits `京都/a.png`, which gives it another size, and the app opens the library and refreshes it twice
- **THEN** each time the record of `京都/a.png` is not known

### Requirement: PHOTOLIST-41.1 An item looks like a photo that it could be after an edit

WHEN the core makes the list, it SHALL count a photo that is none of an item's files among those that the item looks like (PHOTOLIST-39.2) in the cases of this table, too:

| | The item's main file | That photo |
|---|---|---|
| 1 | has a filename that the library states for that photo, and both state the same second in which they were taken | is there or missing |
| 2 | has such a filename, and nobody has read it yet | is there or missing, and has a restricted tag |
| 3 | came around the time when that photo went, and both state the same second | is missing |
| 4 | came around the time when that photo went, and has such a filename, and nothing says that the two were taken in different seconds | is missing |

Nothing says so where one of the two states no time, or only a date of TIFF (PHOTOLIST-4.1), which can be that of the last change, or where nobody has read that photo. The main file came around the time when that photo went where it came after it or beside it (Purpose), and at most a day after it went, or where one of the two lists still has that photo and neither has the file, as on a device that was not used for some days. An item in line 3 or 4 SHALL stay in it whenever that photo is missing, also where another program changes its file again.

For this the list SHALL keep:

| Of | It keeps |
|---|---|
| each file | when it came |
| each photo that one of the two lists knows, once it is missing, for as long as the library states it, also while it is back | when it was taken, and whether only a date of TIFF says so; when it came, and when it went; which files of lines 3 and 4 came after it, and which beside it, also those that are not there on this device, as where a drive brings the list first |

#### Scenario: a private photo that is cropped and renamed

- **WHEN** a photo with the tags `分級|限制級` and `地點|京都` is in the library, which is refreshed, another program crops it, it gets another place in Finder, as in a line of this table, and the library is refreshed on the `MacBook`, twice, and on the `iPhone`
- **THEN** each time the item at its new place looks like the photo at its old one with both tags, it is hidden while `分級|限制級` is (SEARCH-16.2), and the record waits where it was
- **AND** it is the same on the `MacBook` where the first of these refreshes finds the photo list of the `iPhone` three days later, which has refreshed the library without a list since the photo was moved, has not heard of the move, has not downloaded the photo since, or has only seen that it was gone
- **AND** it stays so where another program crops the photo at its new place once more, two days later
- **AND** once the old photo is back at its place, the item looks like none, and like that photo again when it goes once more, days later
- **AND** where the photo list of the `iPhone`, which has refreshed the library after the move, comes to the `MacBook` when the old file has gone there, and the photo at its new place only after another refresh, four days later, it looks like the old one from then on
- **AND** it is the same on a `MacBook` that had both files for three days, where the photo list of the `iPhone` says that the old one went on the first of them
- **AND** for the first two lines of the table, it is the same where a refresh finds both files, before the old one goes half a day later

| It was | It is now | It states when it was taken |
|---|---|---|
| `匯入/IMG_0001.jpg` | `旅行/清水寺.jpg` | before and after |
| `匯入/image.png` | `旅行/image.png` | never |
| `匯入/IMG_0001.jpg` | `旅行/IMG_0001.jpg` | not after the edit |
| `匯入/image.png` | `旅行/image.png` | not before the edit |
| `匯入/IMG_0001.jpg` | `旅行/IMG_0001.jpg` | after the edit only by a date of TIFF, that of the edit |
| `匯入/IMG_0001.jpg` | `旅行/IMG_0001.jpg` | before and after, but nobody had read the photo before, since it was not downloaded |

#### Scenario: private photos that are deleted, and others of their second or their name

- **WHEN** `匯入/IMG_0001.jpg` and `匯入/image.png`, whose records have the tag `分級|限制級`, are in the library, `匯入/IMG_0002.jpg`, taken in the same second as the first, and `旅行/image.png` come half a day later, neither `image.png` states when it was taken, the library is refreshed each time, and two days after the first refresh the two with the tag are deleted, `匯入/IMG_0002.jpg` is moved to `京都`, another program changes `旅行/image.png`, `龍/IMG_0001.jpg` comes, taken in another second, and the library is refreshed, and again two days later, when `龍/image.png` has come
- **THEN** none of these looks like a photo
- **AND** it is the same on a device that last refreshed the library when it had only `匯入/IMG_0001.jpg` and `匯入/image.png`
- **AND** `京都/image.png`, which comes on the day of the deletion, looks like `匯入/image.png`
- **AND** where a burst from `匯入/IMG_0001.jpg` to `匯入/IMG_0004.jpg` comes at once, and the first, which has the tag, is deleted the same evening, none of the others looks like it

#### Scenario: downloads that come one after another

- **WHEN** `匯入/image.png`, whose record has the tag `分級|限制級`, is deleted, `下載/image.png` comes on the same day, the library is refreshed, `下載/image.png` is moved to `京都`, another picture comes to its place, neither of the three states when it was taken, and the library is refreshed two days later
- **THEN** `京都/image.png` looks like `匯入/image.png`, and `下載/image.png` like no photo

#### Scenario: a device that finds old files today

- **WHEN** `匯入/image.png` has the tag `分級|限制級`, both it and `旅行/image.png` have been in the library for nine days, neither states when it was taken, and the photo list in the cache is that of the `iPhone`, which is new to the library and found `旅行/image.png` later today than the other one, while that one was still there or once it had gone, as a drive brings files one by one, `匯入/image.png` is deleted, `京都/image.png` comes, and the `MacBook`, which has refreshed the library nine days ago, refreshes it
- **THEN** only `京都/image.png` looks like `匯入/image.png`

#### Scenario: an edited photo beside the one that it was made of

- **WHEN** `匯入/IMG_0001.jpg`, `匯入/image.png`, and `匯入/清水寺.jpg`, which was `匯入/IMG_0009.jpg` before, have the tag `分級|限制級`, are still there, `精選` holds a cropped version of each under the filename that it had first, and `精選/IMG_0002.jpg`, which was taken in the same second as the first, `相機/IMG_0001.jpg` was taken a second later, and the library is refreshed
- **THEN** only `精選/IMG_0001.jpg` and `精選/IMG_0009.jpg` look like a photo, `匯入/IMG_0001.jpg` and `匯入/清水寺.jpg`, with its tags

#### Scenario: a photo that is read in the same refresh

- **WHEN** `匯入/IMG_0001.jpg`, with or without `匯入/IMG_0001.CR2` beside it, has no record, `匯入/IMG_0001.xmp` carries the tags `分級|限制級` and `地點|京都`, `精選/IMG_0001.jpg` is a cropped version of the photo that carries no tag, and the library is refreshed for the first time
- **THEN** `精選/IMG_0001.jpg` looks like `匯入/IMG_0001.jpg` with both tags, no item shows while `分級|限制級` is hidden, and a second refresh gives the same list

#### Scenario: a photo that nobody has read

- **WHEN** `匯入/IMG_0001.jpg` has the tag `分級|限制級`, `匯入/IMG_0002.jpg` has only `地點|京都`, a photo with the name of each, taken a second later, comes to `相機` on the `iPhone`, where neither is downloaded, and the library is refreshed there
- **THEN** `相機/IMG_0001.jpg` looks like `匯入/IMG_0001.jpg` with the tag, and `相機/IMG_0002.jpg` like no photo
- **AND** once the library is refreshed on the `MacBook`, which has the files, neither looks like a photo on either device

### Requirement: PHOTOLIST-42.1 The first refresh gives the photos while it reads them

WHEN asked to refresh a library that has no photo list yet, from no device, and whose settings and logs restrict no tag, the core SHALL read those items first whose main files were changed last, and SHALL give, in this order:

1. once it has found the files (PHOTOLIST-29.2), and before it brings the library up to date, the library with a list of all its items, none of them read, with the records that the tag files have;
2. each of the first 100 items as soon as it is read, all but its record as the list at the end will have it;
3. once the library is up to date (PHOTOLIST-26.2), that library with a list of all its items, those 100 as the list at the end will have them;
4. each other item as soon as it is read, as the list at the end will have it.

Before 3 it SHALL write nothing but what the cache keeps, and it SHALL read no item twice. IF the library has a photo list, or restricts a tag from the beginning, THEN the core SHALL give nothing before the refresh has ended, and IF its rules restrict one only once it is up to date, nothing after 2.

#### Scenario: the first refresh

- **WHEN** a library holds `a.jpg`, which carries tags and has no record, `b.png`, the Live Photo `旅行/c.jpg` with `旅行/c.mov`, and `旅行/d.m4v`, a video that does not play, beside `旅行/d.mp4`, which plays and has the tag `山`, and is refreshed for the first time
- **THEN** the core gives four items with the names of their files, `a.jpg` without a record, before it gives an item that it has read
- **AND** then each of the four once, the same as in the list that the refresh gives at the end but for the record of `a.jpg`, `旅行/d.mp4` with its tag and with `旅行/d.m4v` among them
- **AND** then the library that is up to date, with the four items as in the list at the end, with what `a.jpg` carries

#### Scenario: the newest photos

- **WHEN** a library holds 131 photos, whose files were each changed on another day, the first of them `old.jpg`, which carries tags, and is refreshed for the first time
- **THEN** the core gives them from the last changed one to the first, but for those that it reads at the same time, 100 of them before the library that is up to date, and 31 after it, `old.jpg` with its tags
- **AND** it says of each number of items from 0 to 131 once that so many are done

#### Scenario: a library that restricts a tag

- **WHEN** a library without a photo list restricts the tag `私人` in its settings, or only the log of another device does, and is refreshed
- **THEN** the core gives no item before the refresh has ended

#### Scenario: a tag that is restricted while the first photos are read

- **WHEN** a library with 120 photos restricts nothing, and the log of another device, which restricts `私人`, comes as soon as the core has given the first list
- **THEN** the core gives 100 items, and nothing else before the refresh has ended

#### Scenario: a later refresh

- **WHEN** a library was refreshed, `b.png` was added since, and another device refreshes it
- **THEN** the core gives no item before the refresh has ended

#### Scenario: a first refresh that is cut off

- **WHEN** a first refresh is cancelled after some items were read, and the library is refreshed again
- **THEN** the core gives the items again while it reads them, and makes no thumbnail again that was made before

### Requirement: PHOTOLIST-43.1 An item has the heart of its photo

The core SHALL say of each item, beside what PHOTOLIST-6.4 gives it, whether its photo has a heart (RECORDS-65.1), by the record of its main file alone, SHALL keep this in the photo list without another format for it (PHOTOLIST-14.2), and SHALL take a photo of which the list says nothing for one without a heart.

#### Scenario: a library opened again

- **WHEN** `a.jpg` has a heart, `b.jpg` has none, but the raw `b.CR2` beside it does, the heart of `c.png` was taken away, and the library is refreshed, and then opened again
- **THEN** of the three items only `a.jpg` has a heart, each time

#### Scenario: a list that says nothing of hearts

- **WHEN** a version of the app that does not know of hearts has written the photo list of the same library, and the library is opened, and then refreshed
- **THEN** the core has the list, in which no item has a heart, and after the refresh `a.jpg` has one, and no photo was read again

### Requirement: PHOTOLIST-46.1 The list says which folders are sets

The core SHALL say in the photo list which of the folders that have a photo of their own are sets (RECORDS-69.1), SHALL keep this in the photo list without another format for it (PHOTOLIST-14.2), SHALL take a folder of which a photo list says nothing for one that is none, and SHALL read no photo again where only this has changed.

#### Scenario: a library opened again

- **WHEN** `漫畫/第一話` and `漫畫/第二話` are made sets, the second is ended, and the library is refreshed, and then opened again
- **THEN** the list has only `漫畫/第一話` among its sets, each time
- **AND** once that is ended too, and the library is refreshed, the list has none, and no photo was read again

#### Scenario: a list that says nothing of sets

- **WHEN** a version of the app that does not know of sets has written the photo list of a library with a set, and the library is opened, and then refreshed
- **THEN** the core has the list, first without a set, and then with it, and no photo was read again
