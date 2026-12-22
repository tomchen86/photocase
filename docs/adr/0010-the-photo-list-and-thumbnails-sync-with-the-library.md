# ADR-0010: The photo list and the thumbnails are kept in the library and sync with it

- Date: 2026-12-22
- Status: Accepted

## Context

The photo list and the thumbnails are caches (ADR-0003). The app and the tool both need them, and building them reads every photo once. Left open were where they are kept, how the core knows that a file did not change, and what happens when two devices write them.

Two places were compared:

- On each device, outside the library: nothing to sync and nothing for two devices to disagree about. Each device reads every photo itself, so an iPhone shows nothing of a photo that is not downloaded, and the tool and the app need a place they can both reach.
- In the library: one device does the work and the others use it. The cache uses cloud space, and a change of the list is uploaded.

## Decision

- **The cache is the folder `_photocase/cache`.** It holds the list, `photo-list-<format>.json`, the thumbnails, in `thumbnails`, and nothing that is not a cache. Deleting the folder is always safe.
- **A file is the same file while its size and its modification time are the same, the time in whole seconds.** Cloud drives and volumes keep different fractions of a second. Compared exactly, two devices would each find every file changed and write the list in turn.
- **The list is never merged.** It is built from the folder, so of two versions the file stays and the others are removed. A list that is damaged counts as no list.
- **The number of the list's format is in its file name.** A core reads and writes only the list of its own format, so an app that is not updated yet keeps working with its own list, and two versions of the app never build each other's list again. The other way, one file that an older app may not write, would close the library on that device for the sake of a cache.
- **All formats share the thumbnails.** A thumbnail states by itself, for example in its name, which file it was made from, with its size and modification time. So a core sees that a thumbnail belongs to an older state of its file, also when a drive brings the list first or two refreshes run at once, and can tell which thumbnails no list needs. It also shows and keeps the thumbnail of a photo in the cloud while there is no list, as when a drive brings the thumbnails first. How a thumbnail states this is the same for every format of the list.
- **A cache file in the cloud is there.** A list that is not downloaded is fetched, like the settings, and where that fails, so does the refresh. Taken as missing, it would be replaced on every device by a list in which each photo in the cloud is pending.
- **The list is written only when it changed.** It holds nothing that differs from one refresh to the next, such as the time it was made.
- **What a system can open and play is not taken from the cache.** Whether a video plays depends on the chip, and which formats are supported on the version of the system, so the core answers both for the device that asks, and with them whether it can make a thumbnail of a video. The cache holds what the answer needs, such as the codec, and never the answer: one device could make a thumbnail that another could not.
- **The device that reads the files of an item chooses its main file**, and the list keeps the choice until one of the files changes. Chosen by each device for itself, one item would have two records and two thumbnails, and the devices would write the list in turn.

## Consequences

- A device shows the thumbnail and the data of a photo that it has not downloaded, once another device has read the photo.
- The main file of an item can be a video that this device does not play, though it plays another of the item's files.
- Every change of a photo or of a record uploads the whole list again.
- A device without a connection cannot refresh a library whose list it has not downloaded.
- While a drive is still syncing, two devices can see different files and write the list in turn. This ends when both see the same files.
- A file that was replaced within the same second by one of the same size is taken for the old one, until its modification time changes or the cache is deleted.
- Where a file states its time only in UTC, or states none, the list has the local time of the device that read it first. Another device that builds the list again in another time zone can give another time.
- A change of what the list holds changes its format, and each library is read once more for the new list. The list of the old format stays, a few megabytes at most, and while it is there, so do the thumbnails that it could need. Deleting the cache folder removes both.
