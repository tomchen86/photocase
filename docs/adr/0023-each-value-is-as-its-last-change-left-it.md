# ADR-0023: Each value of a photo is as its last change left it

- Date: 2026-12-28
- Status: Accepted

## Context

A person gives a photo a title on the iPhone and a rating on the Mac, before the two have synced. The newer record won as a whole (ADR-0004, ADR-0009), so the title was gone from the photo, though not from the log. One ordinary step on each device was enough. Tags are merged change by change, and a title that came after an undo already came back (ADR-0020), so the same question had three answers.

Each line of a log states all values of a photo from before and after the change, and, since ADR-0020, how old the ones from before were. So it says which values it changed, and which it only found. No new field is needed.

## Decision

- **Title, description, rating, and source are each what the last change of this one left.** Two devices that change the same value: the later one wins, as before. To empty a value is a change of it. A change that is undone is none.
- **What a change only found is as old as where it comes from.** The logs lead back, line by line, to the change that gave it. Without this, a title that the iPad took away would come back from the Mac's next change, which still states it.
- **What no line gave counts at the time of the record that has it.** Another program wrote it, or the photo carries it. An empty value counts so only in the newest record: that another one lacks a title says nothing.
- **A record that no line gave its time stays as it is, as a whole.** Somebody wrote it by hand, or its log has not come yet.
- **The photo keeps the time of its newest record.** No device makes up a time, so all come to the same file, in whatever order the logs and the tag files arrive, and none of it is logged.
- **"This photo is not restricted" is not merged.** It stays only where the newest that counts states it too, a change that is undone and its undo left out. What hides a photo is no weaker than it was.
- **An undo takes back what its change changed, and no more.** A title that came from another device in between stays. A photo is left out of an undo only if a value that the change gave it has changed since.

This narrows ADR-0004 and ADR-0009: the newer record gives the photo its time and wins as a whole only where no log knows of it; the earlier of two changes is dropped only where both changed the same value; and an undo gives back the values that its change changed, not all of them. What ADR-0012 says of these four values, that the newer record still wins as a whole, holds no longer, and a device that has not heard of an answer takes it back (ADR-0019), but no longer a title. It narrows ADR-0020 likewise: its rule for what an undo gives back is a part of this one, and a title on the phone and a rating on the Mac both stay.

Tags keep their own rules (ADR-0009, ADR-0020). A photo has many, a later change that states a tag again passes it on, and for a private tag that is the safe side.

Other ways:

- The last change of a value wins, and where none is known, the newest record. It is half as long. But a title that the iPad took away comes back as long as only its tag file has come and not its log, and one that another program emptied comes back with the next change in the app.
- A time for each value in the record. It is the simplest to merge. But it is a new field for each value, an older version of the app would leave the times as they are when it changes a value, and the logs say it already.
- A new time for a record that is put together, so that an older version takes it over. Then each device makes up a time of its own, and they write against each other.
- Merge the answer as well. Then a photo that the newest change shows as private could show.

## Consequences

- What was dropped before this decision comes back, as far as the logs have it: at the first update a photo can show a title that nobody has seen for weeks. Nobody took it away, so this is right. A title that somebody has given or taken away since stays as it is.
- A person who clears a photo on one device clears what that device knew. A description that another one had given before, and that comes later, stays.
- An undo leaves fewer photos than before, and a photo can keep a title that the undone change had only found.
- A version of the app from before this decision shows only the newest change, until a newer one has written the tag file: it leaves a record of the same time as it is, and shows what the newer one has put together there. Only where an undo gave the record its time does it work out the values itself, and it can come to others. Then the two write that record in turn, each at most twice while it has the library open, and again when somebody opens it anew, until the photo changes again or the older version is gone. Nothing is lost by it.
- What another program or a person writes into a tag file by hand, with the time left as it was, counts as written at that time. But once two devices have changed the photo without having heard of each other, a record in which somebody empties a value, or puts an older one back, looks like that of a device that has not heard of the other yet, and the logs win. With a new time, what they write stays, unless a device that has not seen it changes the photo later.
- Lines from before ADR-0020 say nothing about the old time. What they only found, and no line before them states, counts as something the photo had from the start. Such lines are only in trial libraries.
