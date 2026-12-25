# ADR-0014: A file that is not there is not an empty one

- Date: 2026-12-24
- Status: Accepted

## Context

Any folder opens as a library (ADR-0003), so the core reads a missing file as an empty one: no settings as the default rules, no tag list as no tags, no tag file as no records, a folder without files as a folder whose photos were deleted. For a folder that never was a library that is right.

It is wrong for a library whose files are not there for a while. A drive is not running, a share dropped, somebody moved the folder, a new device has the photos and not yet the rest, and the first listing of a network share on an iPhone can come back empty (ADR-0006). Read as an empty library, the app would then show every private photo, make a second `_photocase` in the old place, and remove every thumbnail, on all devices, since the cache syncs (ADR-0010). The app keeps a library open and refreshes it by itself, so this needs nobody to do anything wrong.

The system does not say which of the two it is. A folder that lists nothing gives no error.

## Decision

- **Where the core cannot tell a file that is gone from one that says nothing, it keeps what it had, writes nothing, and says so.**
- **What tells the two apart is what the core knew before**: that the open library had settings or a tag list, that the last photo list had photos, that this list or a refresh had a record. Without that, a missing file is an empty one, as for any new folder.
- **The settings and the tag list count one by one.** The settings alone can hold the only word on what is private.
- **A person who did delete something has a way out that needs no command**: open the folder again, put a photo into it, or delete the cache.
- **A record is not known, instead of missing, where a file that could hold it is there and cannot be read**, an `.xmp` file beside a photo included, **and where the core knew it and does not find it for the photo any more.** A photo whose record is not known stays hidden while private photos are hidden.
- **A photo that is itself not downloaded, and has no record, is not one of these.** Hidden, no new photo would show on a phone.

## Consequences

- A person who deletes the settings or every photo of a library that is open sees an error until they do one of the above.
- A folder that lists some of its files and not the others looks like one from which the others were deleted. The core takes it so: the record of a photo that is not there stays where it was, and what the cache loses is made again. But where the library has a copy of the photo without a record, this copy gets that of the photo (ADR-0012), which then shows without one when the folder lists it again.
- A tag file that is gone is made again from what the photos carry, and from the logs, for each photo that the core finds by what they state (ADR-0012). Any other record that the last photo list had is lost, and so is one in whose place the photo gives a first record without the restricted tag. The list goes on to say that it is not known, on every device, until the file is back, since a private photo that shows has been seen, and a hidden one comes back. A person who deleted the tag file gives the photo a tag, or deletes the cache.
- Which photo has lost its record is told by the size and the time that its file had, as a record finds its photo (ADR-0012), and not by the identifier alone. Where a folder is copied with its tag file, the copy can have the photo's identifier, and the photo itself would show once its own tag file is gone. The price: where a photo is moved, brought up to date, and then changed by another program, all between two refreshes, a new photo at its old path stays hidden until a person gives it a value.
- A file that is no photo by its name is not taken for a photo that is one, nor for a copy of it, in the photo list or where a record looks for its photo, and it gets no first record. exiftool leaves such a file of each photo it edits, and it fits the record better than the photo does: each edit would take the photo's tags off, and a private photo would show. With a record of its own it would take the photo's place once exiftool puts it back. It says one thing all the same: beside a photo that was moved and then edited, it tells the photo list which photo that was, whose record is then lost and not missing. That narrows ADR-0012, by which a copy gets the record where a photo is copied and changed between two updates. The price: when a photo gets a name that is not that of a photo, its record stays where it was.
- A photo that a drive brings to its new folder before the log and the tag file, and whose record is no longer in the old one, does not show as a new photo does, where the photo list had its record. That narrows a consequence of ADR-0012. It stays hidden until one of them comes.
- The photo list keeps what a lost record held. Its format does not change, an exception to ADR-0010, by which a change of what the list holds changes its format: a core that does not know the new part skips it, and forgets such a record as it did before, and no library has to be read once more. No app that would forget has been released.
- A library that is opened before any of its own files has arrived looks like a folder that never was one. Only a person can tell, so the app asks before it makes a library there.
