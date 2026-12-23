# ADR-0011: Every name of a restricted tag is restricted, until a person takes one off

- Date: 2026-12-22
- Status: Accepted

## Context

A restricted tag hides photos. ADR-0009 made the restricted tags follow the logs: a tag that the logs name is restricted or not as the last change that names it left it. A rename has two names, and its restriction moved from the old one to the new one, on the ground that no photo has the old one any more ([issue 22](https://github.com/tomchen86/photocase/issues/22)). That ground does not hold:

- A tag file that cannot be read, a file that is not downloaded, or a log that arrives late can still hold the old name, and an undo gives it back to photos on purpose.
- The restriction itself can arrive after the rename, from another device, and then names only the old name, or only the category that the tag has left.

A photo that is hidden by mistake is easy to notice and to undo. One that is shown by mistake is not.

Copies raise a second question. ADR-0009 gives a file that got its old name back the newest record that it could take. A copy that was changed after the photo and then deleted leaves such a record too, and the photo then lost its own newer tags, a restricted one among them.

## Decision

- **Nothing but a person takes a name off the restricted tags.** After a rename, a move, a merge, or a deletion, the old path stays restricted beside the new one. A tag that leaves a restricted category gets a restriction of its own.
- **A line of the log says which tag took the place of which** (`tagChanges`), for the tags that records had. This narrows ADR-0009's "Nothing else in `_photocase` is logged."
- **The names that the logs connect are restricted together**, in both directions, however many changes lie between them, and whichever arrives first, the change of the name or the restriction. It is worked out from the restricted tags as the logs leave them, not replayed change by change, so a restriction that ended does not come back. This narrows ADR-0009's "a tag that the logs name is restricted or not as the last change that names it left it": that still decides what a person restricted, and the other names follow it.
- **A name that a person takes off while another name of the tag stays, stays off**, until a later change puts it in the other's place again. For that the log states which other name stayed. Times alone cannot tell it from the case where both names were taken off and one of them was then restricted again, which must hide the photos of both. The time of such a change is therefore also later than every change of a name that the logs hold.
- **A record that waits for a file is not the photo's where the logs show that it is a copy's**: where the changes that lead to it go back to one that started from nothing, or from what the photo started from, and none of them is to the photo. This narrows ADR-0009's "Whenever a log holds a change that is later than the record in the tag file, the core applies it", to which a newer record that the file could take is otherwise an exception.

## Consequences

- Where a record had the tag when it was renamed, and no person took one of its names off, no photo shows with a name of a restricted tag once all files of two devices have arrived, in whatever order, and the library is brought up to date. Before that one can show: a tag file with the new name may arrive before the settings and the log that restrict it. A tag that no record had then is in no `tagChanges`: an undo or a late change that gives it back does not restrict it.
- The restricted tags grow by a name for each change of a restricted tag, and only a person makes them shorter. A new tag that gets an old name is hidden until then.
- Showing a tag takes one more step: after it is moved out of a restricted category, a person also takes it off the restricted tags.
- A tag that is merged into a restricted one, or moved into a restricted category, is restricted under its old name too, also on photos that get that name later.
- In rare cases a photo still ends with another record than its newest, though the logs hold the newest change. The log with the copy's change, or the one with the photo's own change, arrives only after the library was brought up to date, and the photo has taken the copy's record. Two devices changed one photo before they synced, under two of its names, and it keeps the older change. A photo that was renamed several times had the same values under two of its names, and its newest record passes for a copy's. Or a photo takes the place and the name of a deleted copy, and gets the copy's record, from the tag file or from a log.
