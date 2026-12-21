# ADR-0009: The changes of two devices meet record by record, and the logs repair what a drive drops

- Date: 2026-12-21
- Status: Accepted

## Context

Two devices can change the same file of a library before a cloud drive has synced it (ADR-0003). Tests on real devices ([issue 6](https://github.com/tomchen86/photocase/issues/6)) showed what the two drives then do:

- iCloud Drive makes one write the file and keeps the other as an unresolved conflict version. Only an app that asks for it sees that version, and for a minute or two each device can see its own write as the file.
- Google Drive replaces the whole file with the upload that arrives last. The other version is gone before any app can read it, so every record the other device changed in that folder is lost from the tag file.

ADR-0004 decided that each record keeps when it last changed, that the newer record wins, and that each device appends its changes to a log of its own. Left open were: what "newer" means when clocks disagree, how the logs repair a tag file, what happens to the library's own files in `_photocase`, which have no time for each item, and how the core is tested without a cloud drive.

## Decision

- **One time for each record, which only moves forward.** A change gives a record the time of the change, or one millisecond after the time the record had where that is not earlier. So a change always wins over what it replaced, also when the device's clock is behind the one that wrote the record.
- **A record is replaced only by one that changed later.** At the same time, the record in the tag file stays. This holds for another version of a tag file and for a change in a log.
- **The log is written before the tag file.** A device appends each change, with the values from before and after and the time each record got, to its own log, and only then replaces tag files. Whenever a log holds a change that is later than the record in the tag file, the core applies it. This one rule repairs a tag file that Google Drive replaced, finishes a change that was interrupted, and needs no way to tell the two apart.
- **A device's log is one folder, `_photocase/logs/<device>`, with one file for each day.** A file of a past day never changes again, so a drive uploads only the small file of the day.
- **A logged change names its photo by folder, filename, and file size.** It is applied only to a file that is there under that name and with that size, so the log of a photo that was moved or replaced does not write a record for another file.
- **Bringing a library up to date makes up no time.** Merging versions, applying logs, letting a record follow its file, and reading a first record all keep the times they find; a first record read from a photo file has no time, so any real change is later. Two devices that bring the same files up to date write the same bytes, and none of it is logged.
- **Records are never removed.** A cleared record stays, empty, with its time, and undoing a photo's first change leaves an empty record. Otherwise an older version or log would bring the old values back.
- **Undo is a change like any other.** It gives each record that still has the undone change's time the values from before, with a new time, and is logged by the device that undoes, also when another device logged the change. A change is marked as undone nowhere: a second undo finds that the records changed again.
- **The library's own files have no times, so they merge by adding.** Of two versions of the tag list, the file the drive made current stays, and each category and tag that only the other version has is added to it, the way a template is applied. Of two versions of the settings, the file stays, and the restricted tags that only the other version has are added. Of two versions of a template, the file stays. In every case the core then removes the other version, so nothing is left for the drive to decide later.
- **The core asks the cloud drive through one small interface**: whether a file is downloaded, which other versions of a file exist, and to remove them. The system's answers are the default; the tests give their own.

## Consequences

- No change a device made to a record is lost while that device's log is in the library, on either drive.
- When two devices change the same record before they sync, the earlier change is dropped from the tag file, as ADR-0004 says. It stays in the log and can be read there.
- A device whose clock is far ahead wins until the other devices' records pass its time; each later change still wins over it by one millisecond.
- Adding never loses a category or a tag, and never shows a restricted photo again. The cost: a category or tag that one device renamed, moved, merged, or deleted, or a restricted tag it removed, comes back when the other device changed the same file before syncing. The user removes it again. On Google Drive there is no other version to add from, so the upload that arrives last replaces the tag list and the settings.
- Every other rule of the settings, the pins, the colours, and the icons follow the file the drive made current.
- The logs grow by one small file for each device and day, and are never pruned.
- Records of files that are gone stay in their tag files.
- What only a real cloud drive can show, that iCloud Drive's conflict versions are found and removed and that nothing is downloaded, is checked by hand before a release.
