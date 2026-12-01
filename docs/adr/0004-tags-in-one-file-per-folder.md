# ADR-0004: Tags are kept in one file per folder, beside the photos

- Date: 2026-12-01
- Status: Accepted

## Context

The prototype wrote tags into the photo files first. Only the Mac could write them, so changes made on iPhone and iPad waited in a queue that could get stuck. Cloud drives uploaded the whole file again after every change: one tagging run re-uploaded several gigabytes. Thumbnails were made again after every change of tags. Some formats cannot hold tags at all.

Three places were compared for the source of truth:

- One file per photo: the simplest to merge, but it doubles the number of files a cloud drive has to sync.
- One file for the whole library: every device rewrites the same file, and moving a folder out of the library loses its records.
- One file per folder: few files, and the records travel with the folder.

## Decision

- Each folder has one tag file with one record per photo in that folder: tags as full paths, title, description, rating, and source. It is the source of truth.
- The app and the tool never change the contents of a photo file.
- A record is found by filename. It also keeps the file's size, so a photo that was moved or renamed outside the app gets its record back.
- Each record keeps when it last changed. Two versions of a tag file merge photo by photo, and the newer record wins. Clearing a photo's record leaves an empty record, so a merge does not bring the old values back.
- Each device appends its changes, with the values from before, to its own log inside the library. No two devices write the same log. Undo reads these logs.
- Tags already inside a photo file, or in an `.xmp` file beside it, are read once as the first record of a photo that has none.

## Consequences

- Any device can change tags on any file format, and a change costs a small upload.
- Other apps do not see the tags. Copying them into the photo files is a later, optional step.
- A photo copied out of its folder leaves its tags behind.
- A folder with thousands of photos rewrites its whole tag file on every change.
- If two devices change the same record before syncing, the older change is dropped from the tag file. It stays in that device's log.
- If merging proves unreliable on cloud drives, the same records move to one file per photo, kept in a subfolder of each folder. That is a conversion of files, not a redesign.
