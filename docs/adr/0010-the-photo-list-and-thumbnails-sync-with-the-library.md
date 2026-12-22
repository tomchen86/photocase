# ADR-0010: The photo list and the thumbnails are kept in the library and sync with it

- Date: 2026-12-22
- Status: Accepted

## Context

The photo list and the thumbnails are caches (ADR-0003). The app and the tool both need them, and building them reads every photo once. Left open were where they are kept, how the core knows that a file did not change, and what happens when two devices write them.

Two places were compared:

- On each device, outside the library: nothing to sync and nothing for two devices to disagree about. Each device reads every photo itself, so an iPhone shows nothing of a photo that is not downloaded, and the tool and the app need a place they can both reach.
- In the library: one device does the work and the others use it. The cache uses cloud space, and a change of the list is uploaded.

## Decision

- **The cache is the folder `_photocase/cache`.** It holds the list, `photo-list.json`, the thumbnails, in `thumbnails`, and nothing that is not a cache. Deleting the folder is always safe.
- **A file is the same file while its size and its modification time are the same, the time in whole seconds.** Cloud drives and volumes keep different fractions of a second. Compared exactly, two devices would each find every file changed and write the list in turn.
- **The list is never merged.** It is built from the folder, so of two versions the file stays and the others are removed. A list that is damaged, or states another format than the core writes, counts as no list.
- **The list is written only when it changed.** It holds nothing that differs from one refresh to the next, such as the time it was made.
- **What depends on the device is not taken from the cache.** Whether a video plays depends on the chip, so the core answers it for the device that asks.

## Consequences

- A device shows the thumbnail and the data of a photo that it has not downloaded, once another device has read the photo.
- Every change of a photo or of a record uploads the whole list again.
- While a drive is still syncing, two devices can see different files and write the list in turn. This ends when both see the same files.
- A file that was replaced within the same second by one of the same size is taken for the old one, until its modification time changes or the cache is deleted.
- Where a file states its time only in UTC, or states none, the list has the local time of the device that read it first. Another device that builds the list again in another time zone can give another time.
- A change of what the list holds changes its format, and each library is read once more.
