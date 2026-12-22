# Photo list

## Purpose

One list of the photos and videos in a library, with what is known about each and a thumbnail: what the list holds, how it stays current without reading files again, and how the Mac notices changes. Why the list and the thumbnails are in the library is in ADR-0010.

A refresh is one step that the app and the tool ask for. The files it looks at are the ones that can have a record (`docs/specs/records/spec.md`, Purpose) and the `.xmp` files beside them. So the library's own files, whatever is hidden behind a name that starts with `.`, and symbolic links are never in the list.

A photo or a video is such a file whose name ends in one of these, in any case:

- a photo: `jpg`, `jpeg`, `heic`, `heif`, `hif`, `png`, `apng`, `tif`, `tiff`, `gif`, `webp`, `avif`, `jxl`, `bmp`, `psd`;
- a raw photo: `dng`, `cr2`, `cr3`, `nef`, `arw`, `raf`, `orf`, `rw2`;
- a video: `mov`, `mp4`, `m4v`, `3gp`, `3g2`, `avi`, `mkv`, `webm`, `mpg`, `mpeg`, `wmv`, `flv`, `mts`, `m2ts`.

An item is one entry of the list: a main file, which is a photo or a video, and the files that belong to it. What the list says about an item is about its main file.

The cache is the folder `_photocase/cache`. A file is unchanged when it has the size and the modification time, in whole seconds, that it had at the last refresh.

Watching is asked for by the app. Opening a library does not start it.

## Requirements

### Requirement: PHOTOLIST-1.1 A refresh lists every photo and video

WHEN asked to refresh a library, the core SHALL list every photo and video under the library's folder, at any depth, and nothing else.

#### Scenario: photos, videos, and other files

- **WHEN** a library holds `封面.png`, `旅行/IMG_0001.JPG`, `旅行/京都/影片.mp4`, `旅行/筆記.txt`, `旅行/孤兒.xmp`, `旅行/.隱藏.jpg`, and `.快取/a.jpg`, has settings, a tag list, and a tag file in `旅行`, and is refreshed
- **THEN** the items are `封面.png`, `旅行/IMG_0001.JPG`, and `旅行/京都/影片.mp4`

#### Scenario: the thumbnails are not photos

- **WHEN** a library that holds `封面.png` is refreshed twice
- **THEN** the one item is `封面.png`

#### Scenario: symbolic links

- **WHEN** a library holds `旅行/IMG_0001.jpg`, the symbolic link `捷徑.jpg` to that file, and the symbolic link `捷徑` to the folder `旅行`, and is refreshed
- **THEN** the one item is `旅行/IMG_0001.jpg`

#### Scenario: a library without photos

- **WHEN** a library held `封面.png` at the last refresh, the file is removed, and the library is refreshed
- **THEN** the list has no item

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

The core SHALL record for each item that it can read the width and the height in pixels after the rotation that the file states, for a video its duration in seconds, and, where the file names it, the camera as its maker and model, and as the model alone where the model starts with the maker's name.

#### Scenario: a photo that is shown turned

- **WHEN** a JPEG stores 800 x 600 pixels and states the orientation 6, and another stores 800 x 600 pixels and states none
- **THEN** the first is 600 wide and 800 high, and the second is 800 wide and 600 high

#### Scenario: a video that is shown turned

- **WHEN** a video of 1.5 seconds stores 64 x 48 pixels and states a rotation by 90 degrees
- **THEN** the item is 48 wide and 64 high, and its duration is 1.5 seconds

#### Scenario: cameras

- **WHEN** a photo names the maker `Apple` and the model `iPhone 15 Pro`, another the maker `Canon` and the model `Canon EOS R5`, a video the maker `Apple` and the model `iPhone 15 Pro`, and a third photo names none
- **THEN** their cameras are `Apple iPhone 15 Pro`, `Canon EOS R5`, `Apple iPhone 15 Pro`, and none

### Requirement: PHOTOLIST-4.1 When a photo was taken, and what says so

The core SHALL record for each item that is not pending the date and the time it was taken as a clock at that place showed them, without a time zone and to the second, with what says so: the photo, where its file states the original date of EXIF, or else the date of TIFF, or for a video the date it was created, and otherwise the file, whose modification time it takes in the time zone of the device.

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
- **THEN** it was taken at that moment's date and time in the time zone of the device, and the photo says so

#### Scenario: a file that states no date

- **WHEN** a PNG, an MP4, and an MKV that state no date, and a JPEG that states the original date `0000:00:00 00:00:00`, were last modified at 2026-03-05 20:15:30 UTC
- **THEN** each was taken at that moment's date and time in the time zone of the device, and the file says so

### Requirement: PHOTOLIST-5.1 Where a photo was taken

WHERE an item's file states coordinates, the core SHALL record the latitude and the longitude in degrees, negative in the south and in the west.

#### Scenario: a photo in the south, a photo in the west, and a video

- **WHEN** a photo states 33.9 S and 151.2 E, another 40.7 N and 74.0 W, a video 35.6586 N and 139.7454 E, and a third photo states none
- **THEN** the coordinates are -33.9 and 151.2, 40.7 and -74.0, 35.6586 and 139.7454, and none

### Requirement: PHOTOLIST-6.1 An item has what its record holds

The core SHALL give each item the tags, title, description, rating, and source of its main file's record, SHALL say so where the file has no record, and SHALL say that the record is not known where the folder's tag file cannot be read.

#### Scenario: a record, and none

- **WHEN** the record of `旅行/IMG_0001.jpg` has the tag `地點|京都`, the title `清水寺`, the description `清晨`, the rating 4, and the source `https://example.com/1`, and `旅行/IMG_0002.jpg` has no record and carries nothing
- **THEN** the first item has these values, and the second has no record

#### Scenario: a tag file that cannot be read

- **WHEN** `旅行/_photocase.json` holds `{"records": [`, `旅行` holds `IMG_0001.jpg`, and the library is refreshed
- **THEN** the list has the item `旅行/IMG_0001.jpg`, and its record is not known

### Requirement: PHOTOLIST-7.1 Files whose names differ only in the extension are one item

The core SHALL make one item of the files in a folder whose names are the same up to the last `.`, where one of them is a photo or a video, whatever the others are, and SHALL name every one of them in the item.

#### Scenario: files that belong together

- **WHEN** `旅行` holds `IMG_0001.HEIC`, `IMG_0001.MOV`, and `IMG_0001.AAE`, holds `IMG_0002.CR2`, `IMG_0002.jpg`, and `IMG_0002.xmp`, and holds `影片.mkv`, `影片.mp4`, and `影片.srt`
- **THEN** the items are `IMG_0001.HEIC`, `IMG_0002.jpg`, and `影片.mp4`, and each names its three files

#### Scenario: names that differ in more than the extension

- **WHEN** a library holds `IMG_0001.jpg`, `旅行/IMG_0001.mov`, `img_0001.mov`, and `IMG_0001.edit.mov`
- **THEN** they are four items

#### Scenario: the tag file belongs to no photo

- **WHEN** `旅行` holds `_photocase.jpg` and the tag file `_photocase.json`
- **THEN** the item `旅行/_photocase.jpg` names only `_photocase.jpg`

#### Scenario: a file that comes later

- **WHEN** a library that holds `IMG_0001.jpg` is refreshed, `IMG_0001.mov` is put beside it, and the library is refreshed again
- **THEN** the one item is `IMG_0001.jpg`, and it names both files

### Requirement: PHOTOLIST-8.1 Which file of an item is the main file

The core SHALL take as an item's main file a photo that is not raw, or else a raw, or else a video, of several raws the first in the order of the code points of their names, and of several videos one that the system plays before one that is not known yet, that before one the system does not play, and otherwise the first in the same order.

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

### Requirement: PHOTOLIST-9.1 Two photos that are not raw are two items

IF files whose names differ only in the extension hold more than one photo that is not raw, THEN the core SHALL make an item of each of these photos and SHALL give the other files to the first of them, a HEIC, HEIF, or JPEG file before any other, and otherwise in the order of the code points of their names.

#### Scenario: a JPEG and a PNG

- **WHEN** a library holds `a.jpg`, `a.apng`, `a.mov`, and `a.CR2`
- **THEN** the items are `a.jpg`, which names `a.jpg`, `a.mov`, and `a.CR2`, and `a.apng`, which names only `a.apng`

#### Scenario: a HEIC and its JPEG copy

- **WHEN** a library holds `IMG_0001.HEIC`, `IMG_0001.JPG`, and `IMG_0001.MOV`
- **THEN** the items are `IMG_0001.HEIC`, which names itself and `IMG_0001.MOV`, and `IMG_0001.JPG`, which names only itself

### Requirement: PHOTOLIST-10.1 A file that cannot be opened is listed, and the list says why

IF the core cannot open an item's file, THEN the core SHALL list the item with everything that needs no opening, SHALL leave out the width, the height, the duration, and the thumbnail, and SHALL say whether the system has no support for the format or the file is damaged.

#### Scenario: videos the system has no support for

- **WHEN** a library holds an MKV file and a WebM file, and the MKV has a record with the rating 4
- **THEN** both are items with their folder, filename, kind, format, size, and date, the MKV has the rating 4, and neither has a width, a height, a duration, or a thumbnail
- **AND** the list says for both that the system does not support the format

#### Scenario: damaged files

- **WHEN** a library holds a JPEG and an MP4 whose bytes are neither
- **THEN** both are items without a width, a height, a duration, or a thumbnail, and the list says for both that the file is damaged

### Requirement: PHOTOLIST-11.1 Whether the system plays a video

The core SHALL report for each video whether the system plays it, and where it does not, that the system has no support for the format, that it cannot decode the codec, with the name the file gives the codec, or that the file is damaged.

#### Scenario: videos that play

- **WHEN** a library holds a MOV and an MP4 in H.264 with 8 bits
- **THEN** the core reports that the system plays both

#### Scenario: a codec the system cannot decode

- **WHEN** a library holds MP4 files in VP9, in HEVC with the tag `hev1`, and in H.264 with 10 bits
- **THEN** the core reports that the system cannot decode `vp09`, `hev1`, and `avc1`
- **AND** the VP9 file still has the width 64, the height 48, and the duration 1.5 seconds

#### Scenario: a format the system does not support, and a damaged file

- **WHEN** a library holds an MKV file, a WebM file, and an MP4 whose bytes are not a video
- **THEN** the core reports that the system does not support the format of the first two, and that the third is damaged

#### Scenario: a photo

- **WHEN** a library holds a JPEG
- **THEN** the core reports nothing about playing it

### Requirement: PHOTOLIST-12.1 (manual) The device that asks decides whether a video plays

WHILE two devices use one library, the core SHALL report on each whether that device's system plays a video, whichever device read the file.

#### Scenario: AV1 on a Mac and an iPhone

- **WHEN** a Mac whose chip decodes AV1 refreshes a library in iCloud Drive that holds a video in AV1, and an iPhone whose chip does not decode it opens the library
- **THEN** the core reports on the Mac that the video plays, and on the iPhone that the system cannot decode `av01`

### Requirement: PHOTOLIST-13.1 One thumbnail for each item

The core SHALL make for each item whose file it can decode one thumbnail, a JPEG file that shows the photo, or a frame of the video, upright and whole, at most 400 pixels on the longer side and never larger than the photo, and SHALL keep no other thumbnail.

#### Scenario: sizes

- **WHEN** a library holds photos of 800 x 600, 600 x 1200, and 80 x 60 pixels
- **THEN** their thumbnails are JPEG files of 400 x 300, 200 x 400, and 80 x 60 pixels

#### Scenario: a photo that is shown turned

- **WHEN** a JPEG stores 800 x 600 pixels, blue with a red quarter at the top left, and states the orientation 6
- **THEN** its thumbnail stores 300 x 400 pixels, with the red quarter at the top right, and states no other orientation

#### Scenario: a video that is shown turned

- **WHEN** a video stores 64 x 48 pixels and states a rotation by 90 degrees
- **THEN** its thumbnail is 48 x 64 pixels

#### Scenario: an item of several files

- **WHEN** a library holds `a.jpg` in red with `a.mov`, and `b.png` in blue, and is refreshed
- **THEN** the cache holds two thumbnails, one red and one blue

#### Scenario: a photo that is gone

- **WHEN** a library holds `a.png` and `b.png` and is refreshed, `a.png` is removed, and the library is refreshed again
- **THEN** the cache holds one thumbnail, and it is that of `b.png`

### Requirement: PHOTOLIST-14.1 The list and the thumbnails are kept in the library

The core SHALL keep the photo list in `_photocase/cache/photo-list.json`, a JSON file that states the number of its format as `format`, and the thumbnails in `_photocase/cache/thumbnails`, SHALL keep nothing else in `_photocase/cache`, and SHALL give the list of the last refresh from there to whoever opens the library, without reading a photo.

#### Scenario: a library opened again

- **WHEN** a library is refreshed, and the folder is opened again as another device, or without a device
- **THEN** the photo list is the one the refresh gave, each item has its thumbnail, and no photo was read
- **AND** the only files in `_photocase/cache` are `photo-list.json` and the files in `thumbnails`

#### Scenario: a library that was never refreshed

- **WHEN** a folder is opened that has no cache
- **THEN** the core has no photo list for it, and writes nothing

### Requirement: PHOTOLIST-15.1 A cache that is deleted or cannot be used is built again

WHEN a library is refreshed and a file of the cache is missing, or the photo list is damaged or states a format that the core does not know, the core SHALL build what is missing again from the library's files, SHALL take nothing from a list it cannot use, and SHALL report no file as unreadable for it.

#### Scenario: the whole cache is deleted

- **WHEN** a library with photos, videos, records, settings, and a tag list is refreshed, `_photocase/cache` is deleted, and the library is refreshed again
- **THEN** the list is the same as before, each item has the thumbnail it had, and no file outside `_photocase/cache` changed

#### Scenario: only the thumbnails are deleted

- **WHEN** `_photocase/cache/thumbnails` is deleted and the library is refreshed
- **THEN** each item has its thumbnail again

#### Scenario: a list that cannot be used

- **WHEN** `_photocase/cache/photo-list.json` holds `{"items": [`, holds `[]`, or states the `format` 9999, a photo was since replaced by one of other pixels with the same size in bytes and the same modification time, and the library is opened
- **THEN** the core has no photo list for it
- **AND** after a refresh the list has the width and the height of the new photo, and no file is reported as unreadable

#### Scenario: a photo replaced while the list was gone

- **WHEN** a library that holds `a.png` in red is refreshed, `photo-list.json` is deleted, `a.png` is replaced by a photo in blue, and the library is refreshed
- **THEN** the thumbnail of `a.png` is blue

### Requirement: PHOTOLIST-16.1 Other versions of a cache file are removed

WHEN a library is refreshed and the cloud drive keeps other versions of a file of the cache, the core SHALL take nothing from them and SHALL remove them.

#### Scenario: two devices refreshed the library

- **WHEN** a library that holds `a.png` is refreshed, the cloud drive keeps another version of the photo list that lists `b.png`, and another version of the thumbnail of `a.png`, and the library is refreshed again
- **THEN** the one item is `a.png`, with the thumbnail it had, and the cloud drive keeps no other version of either file

#### Scenario: a version that cannot be read

- **WHEN** the cloud drive keeps another version of the photo list that holds `{"items": [`, and the library is refreshed
- **THEN** the cloud drive keeps no other version of the list, and no file is reported as unreadable

### Requirement: PHOTOLIST-17.1 A file that did not change is not read again

WHEN a library is refreshed and a file that the core has read is unchanged (Purpose), the core SHALL reuse what it read from the file and the item's thumbnail, and SHALL NOT read the file again, except to make a thumbnail that is missing (PHOTOLIST-15.1) or to give a photo that has no record the first record that its file carries (RECORDS-28.1).

#### Scenario: nothing changed

- **WHEN** a library holds a JPEG that carries tags, a JPEG that carries nothing, a PNG, a GIF, a MOV, an MKV, a damaged JPEG, a raw beside its JPEG, and a video that does not play beside one that plays, is refreshed, and is then opened again and refreshed
- **THEN** the second refresh reads none of these files, and gives the same list

#### Scenario: the same size and modification time

- **WHEN** `a.jpg`, in red, is refreshed, is replaced by a file in blue with the same size and a modification time in the same second, and the library is refreshed
- **THEN** the thumbnail of `a.jpg` is still red

#### Scenario: a tag file that is gone

- **WHEN** a photo took its first record from its file at the last refresh, the folder's tag file is deleted, and the library is refreshed
- **THEN** the item has the values that the file carries

#### Scenario: a first record that could not be read before

- **WHEN** `旅行/IMG_0001.jpg` carries tags, `旅行/_photocase.json` holds `{"records": [` at the first refresh and `{"records": []}` at the second
- **THEN** after the second refresh the item has the values that the file carries

### Requirement: PHOTOLIST-18.1 A file that changed is read again

WHEN a library is refreshed and a file at the path of an item has another size or another modification time than at the last refresh, and is not a file that was moved there (PHOTOLIST-19.1), the core SHALL read it again and SHALL make its thumbnail again.

#### Scenario: another modification time

- **WHEN** `a.jpg`, 80 x 60 pixels in red, is refreshed, is replaced by a photo of 60 x 80 pixels in blue with the same size in bytes and a modification time one second later, or one second earlier, and the library is refreshed
- **THEN** the item is 60 wide and 80 high, and its thumbnail is blue

#### Scenario: another size

- **WHEN** `a.jpg` is replaced by a photo in blue with another size in bytes and the same modification time, and the library is refreshed
- **THEN** its thumbnail is blue

### Requirement: PHOTOLIST-19.1 A file that appears at another path is not read again

WHEN a library is refreshed and a file is at a path where the last refresh found no file with its size and modification time, and found one with the same name, size, and modification time at another path, the core SHALL reuse what it read from that file and its thumbnail, and SHALL NOT read the file.

#### Scenario: a photo that was moved

- **WHEN** `a.png` and the video `b.mov` are refreshed, both are moved to `旅行`, and the library is refreshed
- **THEN** the items are `旅行/a.png` and `旅行/b.mov`, with the data and the thumbnails they had, and neither file was read

#### Scenario: a photo that was copied

- **WHEN** `a.png` is refreshed, is copied to `旅行/a.png` with its modification time, the library is refreshed, `a.png` is removed, and the library is refreshed again
- **THEN** after the first of these refreshes both items have the thumbnail, and after the second `旅行/a.png` still has it

#### Scenario: a photo that was moved and is not downloaded

- **WHEN** `a.png` is refreshed, is moved to `旅行`, is not downloaded there, and the library is refreshed
- **THEN** the item `旅行/a.png` has the data and the thumbnail it had, and is not pending

#### Scenario: a moved photo in the place of another

- **WHEN** `a.png` in red and `旅行/a.png` in blue have other modification times and are refreshed, `旅行/a.png` is removed, `a.png` is moved into its place, and the library is refreshed
- **THEN** the one item is `旅行/a.png`, and its thumbnail is red

### Requirement: PHOTOLIST-20.1 Files that cannot be told apart are read

IF a file could be one of several that the last refresh found at other paths with the same name, size, and modification time (PHOTOLIST-19.1), and what was read from them or their thumbnails are not the same, THEN the core SHALL reuse nothing of them.

#### Scenario: two photos with the same name, size, and time

- **WHEN** `甲/001.jpg` in red and `乙/001.jpg` in blue have the same size and modification time and are refreshed, either of them is moved to `丙`, and the library is refreshed
- **THEN** `丙/001.jpg` has the thumbnail of the photo that was moved, and the other photo keeps its own

### Requirement: PHOTOLIST-21.1 A change of a record keeps the thumbnail

WHEN a library is refreshed and only the record of an item changed, the core SHALL give the item the record's new values, SHALL leave the thumbnail's file as it is, and SHALL NOT read the photo.

#### Scenario: a photo gets tags

- **WHEN** a library is refreshed, `旅行/IMG_0001.jpg` gets the tag `地點|京都` and the rating 5, and the library is refreshed
- **THEN** the item has the tag and the rating, its thumbnail is the same file as before, and the photo was not read

### Requirement: PHOTOLIST-22.1 A file that is not downloaded is pending

IF an item's file is in a cloud drive and not downloaded, and the last refresh has nothing of it that can be reused (PHOTOLIST-17.1, PHOTOLIST-19.1), THEN the core SHALL list the item with its folder, filename, kind, format, size, and record, SHALL mark the rest as pending, with a kind that is a photo where only the file could tell that it is animated, and SHALL NOT read or download the file.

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

#### Scenario: the other files of an item

- **WHEN** `IMG_0001.HEIC` is downloaded and `IMG_0001.MOV` is not, and the library is refreshed
- **THEN** the item is not pending, and `IMG_0001.MOV` was not read

### Requirement: PHOTOLIST-23.1 (manual) A refresh downloads nothing

WHILE a library in iCloud Drive or in Google Drive holds photos and videos that are not downloaded, the core SHALL NOT download any of them when the library is refreshed.

#### Scenario: a library whose photos are in the cloud

- **WHEN** a library in iCloud Drive, and one in Google Drive, holds photos and videos that are not downloaded, and each library is refreshed on a Mac
- **THEN** every such file is still not downloaded, and its item is pending

### Requirement: PHOTOLIST-24.1 A pending file is read once it is downloaded

WHEN a library is refreshed and the file of a pending item has been downloaded, the core SHALL read it and SHALL record what was pending.

#### Scenario: a photo that was downloaded

- **WHEN** a library is refreshed while `a.jpg`, 800 x 600 pixels, taken at 2026-08-14 23:30:05, and `b.mov` are not downloaded, both are then downloaded with the same size and modification time, and the library is refreshed
- **THEN** neither item is pending, `a.jpg` has its date, width, height, and thumbnail, and `b.mov` has its duration and plays

### Requirement: PHOTOLIST-25.1 A list that did not change is not written

WHEN a library is refreshed and nothing changed since the last refresh, the core SHALL NOT write the photo list or a thumbnail.

#### Scenario: nothing changed

- **WHEN** a library with photos, a video, a file that is not downloaded, and a damaged file is refreshed, and is opened as another device and refreshed again
- **THEN** no file of the cache was written or replaced, and none was added

### Requirement: PHOTOLIST-26.1 A refresh brings the library up to date first

WHEN asked to refresh a library, the core SHALL bring it up to date (`docs/specs/records/spec.md`, Purpose) before it builds the list, and SHALL report what that step reports.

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

The core SHALL report as unfiled the items whose files are in the library's folder itself, and as untagged the items that have no record or whose record has no tags, and SHALL NOT report as untagged an item whose record is not known.

#### Scenario: unfiled

- **WHEN** a library holds `a.png`, `旅行/b.png`, and `旅行/京都/c.png`
- **THEN** the unfiled item is `a.png`

#### Scenario: untagged

- **WHEN** `旅行/a.png` has the tag `地點|京都`, `旅行/b.png` has a record with only the title `夜景`, `旅行/c.png` has a record that was cleared, `d.png` has no record, and `壞/e.png` is in a folder whose tag file cannot be read
- **THEN** the untagged items are `旅行/b.png`, `旅行/c.png`, and `d.png`

### Requirement: PHOTOLIST-28.1 The folders as a tree, with counts

The core SHALL report the folders that hold an item at any depth as a tree under the library's folder, each with the number of items in the folder alone and with the folders inside it.

#### Scenario: nested folders

- **WHEN** a library holds `a.png`, `旅行/b.png`, `旅行/c.jpg` with `旅行/c.mov`, `旅行/2026/京都/d.png`, `旅行記/e.png`, the empty folder `空的`, and `文件/說明.txt`
- **THEN** the library's folder has 1 item alone and 5 in all, and holds the folders `旅行` and `旅行記`
- **AND** `旅行` has 2 alone and 3 in all, `旅行/2026` has 0 and 1, `旅行/2026/京都` has 1 and 1, and `旅行記` has 1 and 1

### Requirement: PHOTOLIST-29.1 A refresh says how far it is

WHILE a refresh runs, the core SHALL report how many items there are and how many are done, once the items are found and after each item.

#### Scenario: three items

- **WHEN** a library with three items is refreshed, and is refreshed again without a change
- **THEN** the core reports each time 0, 1, 2, and 3 items done, in this order, each of 3

### Requirement: PHOTOLIST-30.1 A watched library is refreshed when its files change

WHILE a library is watched on a Mac, the core SHALL refresh it once at the start, and SHALL start to refresh it again within 5 seconds of the last change that another program, or a cloud drive, made to its photos, folders, settings, tag list, tag files, or logs, also of a change made during a refresh and after a refresh that failed, which it reports.

#### Scenario: files are added, removed, moved, renamed, and changed

- **WHEN** a library is watched, and another program adds a photo, removes one, moves one to another folder, replaces one, or renames a folder
- **THEN** the core refreshes the library, and the list has the change

#### Scenario: another device or the tool changes the library's files

- **WHEN** a library is watched, and another program writes a rating to `旅行/_photocase.json`, a folder rule to `_photocase/settings.json`, a tag to `_photocase/tag-list.json`, or a change of a record to another device's log
- **THEN** the core refreshes the library, and gives it with the new record, rule, or tag

#### Scenario: a change during a refresh

- **WHEN** a library is watched, and another program adds `晚到.png` while a refresh is at its last item
- **THEN** the core refreshes the library again, and the list has `晚到.png`

#### Scenario: a refresh that fails

- **WHEN** a library is watched, another program writes `{"folderRule": ` to `_photocase/settings.json`, and later the whole settings with the folder rule `{yyyy}`
- **THEN** the core reports `_photocase/settings.json` as unreadable, and then gives the library with the folder rule `{yyyy}`

### Requirement: PHOTOLIST-31.1 Changes that come together cause one refresh

WHILE a library is watched, the core SHALL refresh it once for changes that follow each other by less than one second, after the last of them, and SHALL NOT refresh it for what the core itself writes through this program.

#### Scenario: twelve photos are copied one after another

- **WHEN** a library is watched, and another program copies twelve photos into it, one every 0.2 seconds
- **THEN** the core refreshes the library once, and the list has all twelve

#### Scenario: the core's own writes

- **WHEN** a library is watched whose first refresh writes the cache and a first record, and the program that watches it then gives a photo a tag through the core
- **THEN** neither causes a refresh
