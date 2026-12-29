# ADR-0030: What is said of a folder is in its tag file, and in the logs

- Date: 2026-12-29
- Status: Accepted

## Context

A person can say that the photos of a folder are one set, such as a comic or a scanned book. Until now a library knows only photos: a record is about a photo (ADR-0004), and so is each entry of a log (ADR-0009). Nothing has a place for what is said of a folder.

A folder has no identity. Finder renames it, moves it, or copies it, and tells nobody. The tool moves its photos one by one and removes what it has emptied (ORGANIZE-10.1). Two devices can say different things of one folder. An older version of the app writes the same tag file, and a drive can put one version of that file in the place of another.

## Decision

- **The mark is a field at the top of the folder's tag file,** `pictureSet`: whether the folder is a set, when that was said, and under which path. So it goes wherever the folder goes, and an app from before this decision keeps it, as every field that it does not recognize (ADR-0020).
- **Each change of it is in the device's log too,** in a field `pictureSets` of a line whose `records` is empty. It can be undone like any other change, and it comes back where a drive, or an older app that joins two versions of the tag file, has dropped it. An older app takes the line for a change of no photo.
- **The mark with the latest time counts,** as for a record. That a folder is no set any more is stated as well, with its time, and never by leaving the field out.
- **The log knows only a path, so the path is in the mark.** A folder that is renamed takes its mark along, and another folder can come to the old path. The log's mark is then not about that one: the renamed folder states the same time and the same old path. Where the mark of the renamed folder has changed since, the log says which one it replaced, and that tells the same.
- **A run takes a mark along only where nothing has to be guessed:** where it leaves a set without a photo, and the folder that gets them had none, and gets photos of such sets alone. Its line states both marks, so the undo gives them back.

What becomes of it, case by case:

| What happens | What is a set then |
|---|---|
| Finder renames the set, moves it, or puts it into another folder | the folder, wherever it is |
| Finder copies it | both, each with a mark of its own from then on |
| another folder comes to its old path | the renamed one alone |
| Finder moves some of its photos to a new folder | the old one alone; a person says it of the new one |
| Finder moves all its photos into another folder | that folder is what it was |
| the tool moves all of it to one new folder or to several, or several sets into one new folder | the new ones |
| one device says that it is a set, another one that it is none | what was said last |
| one device renames it, the other one ends the set under the old name | none, once the tag file has come; where the drive drops that file, still a set, until it is said again |
| one device moves all of it with the tool, the other one makes it a set at its old place | none at the new place, until it is said again |
| an older app changes a record in the folder, or joins two versions of its tag file | what was said last, by the log |
| an older version of the tool moves all of it | none; the emptied folder stays, with its tag file |

Other ways:

- **In the settings, by path.** One file more to write for each folder, and a folder that is renamed in Finder is none any more.
- **A field in the record of each photo.** It needs no new place. But a page that is added later does not have it, one that is moved out takes it along, and 200 records change for one press.
- **A small file of its own in each set.** An older app would take it for nothing, and nothing would have to be joined. But it is one more kind of file that the drive has to fetch, that a run has to move, and that a person sees beside the pages.
- **The tag file without the log.** It is a third of the rules. But there is no undo, and where two devices change a folder before they have synced, Google Drive keeps the file of one of them, and the mark of the other is gone.
- **An identifier for each folder.** It would tell a renamed folder from a new one without the path. But a copy has the same one, so the rule for that is no shorter.

## Consequences

- A tag file can be there without a record, and a folder in which no photo has one gets a tag file with its mark.
- The next thing that is said of a folder, such as which photo is its cover, can be a field beside this one, with the same rules.
- A folder that is deleted with its tag file, and that comes back, or is made again later under the same path, is a set again, by the log. A person ends it with one press.
- Where the library's logs are gone, the marks in the tag files are all there is. Nothing is lost with them but the undo.
