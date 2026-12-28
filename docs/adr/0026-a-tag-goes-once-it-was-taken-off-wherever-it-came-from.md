# ADR-0026: A tag goes once it was taken off wherever the photo had it from

- Date: 2026-12-28
- Status: Accepted

## Context

A tag stays until a change takes it off (ADR-0012). Otherwise a private photo would show as soon as a device that has not heard of its tag gives it a rating. But the newest change still counts with all tags that it states, also with those that it only found. So a tag that somebody takes off on the Mac, or gives another name in the tag list, comes back with the next rating on an iPhone that has not heard of it, in whatever order the files arrive, and All Tags lists the old name again. ADR-0012 and ADR-0020 took this for a tag too many. For the title and the like ADR-0023 has ended it: the logs say which change gave a value, and which only found it.

"The last change of a tag wins" would end it for tags too, and would show private photos. A photo has a private tag from the Mac and, before the two have synced, also from the iPhone. The Mac takes off what it knows of. The tag of the iPhone has to stay.

## Decision

- **A tag goes once it was taken off wherever the photo had it from.** Each change that gave it is such a place, and so is each record that has it from another program or from the photo. One place from which nobody has taken it off is enough for the tag to stay.
- **A change takes a tag off only from where its device had it.** The logs lead back from the `before` of the change to that place, as for a title (ADR-0023).
- **Only a tag that the newest change found can go.** What the record has beside this change stays. A tag file can come before the log that says who gave the photo the tag, and until then nothing else tells that the photo is private. Such a tag can also be there by RECORDS-39.2 or RECORDS-55.1. An app from before this decision would put it in again each time, and the two apps would write in turn.
- **A new name in the tag list is no case of its own.** The log states it as one tag taken off and another one given. So the rule holds alike where a tag is renamed, moved, merged, or deleted, and `tagChanges` gets no new use.

Which tags a photo keeps from a device that the newest change had not heard of (RECORDS-39.2), what an undo leaves (RECORDS-55.1), and that an old name stays private (ADR-0011) are as they were. There is no new field, and nothing of this is logged.

This narrows ADR-0012 and ADR-0020, by which such a tag comes back, and ADR-0023, by which tags keep their own rules: where a tag is from is now found as for the other values.

Other ways:

- The last change of a tag wins. It is half as long, and shows the photo above.
- Follow the lines further where a device has put a tag into a record. It ends most of the second consequence below. But it can show a private photo until the log comes, can write in turn with an older app, and is twice as long.
- Put the new name in the place of the old one wherever a log says that it took it (`tagChanges`). It ends only the half about the tag list, and a photo that somebody gives the old name on purpose loses it.
- A time for each tag in the record. It is a new field, an older version of the app leaves the times as they are when it changes a tag, and the logs say it already.

## Consequences

- What came back before this decision goes at the first update, as far as the logs tell.
- A tag that a device itself puts into a record (RECORDS-39.2) counts as from there, so two cases are as before. Where the tag file of the device that took a tag off comes before its log, and somebody changes the photo on the other device in between, that device puts the tag in again, and it stays until somebody takes it off once more. And where a device takes off a tag that it had from a log which came after a change of its own, the tag comes back with the next change of the device that gave it, if this one has not heard of that.
- A tag that was taken off and given back can be missing on a device that has changed the photo and has heard only of the first, until the rest comes.
- Where a change was undone, the photos that another device has changed since lose the tags of that change too, also private ones. Before, only the others did.
- A tag that one device takes off, and to which another one gives a new name before it hears of that, is there with its new name.
- Where two devices have each given a photo the same tag, and one takes it off without having heard of the other, the tag stays only if a later change states it. If taking it off is the newest change, it goes, as before. The logs could tell, but it is a rule more.
- An app from before this decision leaves the record without the tag as it is, since it puts in no tag that the newest change states.
