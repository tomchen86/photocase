# ADR-0016: What hides a photo is written first, and what shows it last

- Date: 2026-12-24
- Status: Accepted

## Context

Other programs read a library while the core writes it, and each write can be the last one: the system ends an app in the background, the disk is full, somebody else has the file. The files of a library do not change together, so after each write one file can say what another does not say yet. Where the tag list or a record has a tag and the settings do not restrict it yet, a private photo shows, or the name of a private tag.

LIBRARY-26.1 wrote the restricted tags before the records. Two devices that made changes at random, with a look at the library after each single write, showed what that left:

- An update took in another version of the tag list, with the new name of a private tag, before the settings restricted it.
- A change to a record, an undo, and a saved tag list also write what the logs hold for those records (ADR-0009). So a photo could get a tag that only a log restricts, and show until the next update: after an undo or a rename that was cut off, or when another device's log had just come.
- An update that leaves the tag files as they are (RECORDS-43.1) still took the old name of a tag off the restricted ones.

Two devices also disagree about what is private, and there the logs had two gaps. A device that takes a category off the restricted tags does not know which tags another device put into it meanwhile. And settings can arrive before the log that explains them: an older log then took a tag off that somebody had restricted again.

## Decision

- **At each moment, a tag that is restricted in the end is restricted in the settings before the tag list or a record has it, and leaves the settings only after every record.** So everything is written in this order:

  | What is done | What is written, in this order |
  |---|---|
  | A change to records | the settings, with what only the logs restrict of the tags that these records get; the log; the tag files |
  | A saved tag list | the log; the settings, with the same and the new names; the tag list; the tag files |
  | An undo | the log; the settings, with the same and the tags that it gives back; the tag files |
  | Saved rules, a template | the log; the settings; the tag list |
  | Bringing a library up to date | the settings, with all that becomes restricted; the tag list; the tag files; the settings, without what no longer is; the photo list |

- **A library can be left after any of these writes.** It shows nothing private then, and the next update finishes what the log holds.
- **A change to a photo with a tag that a log restricts, or gave another name, needs the settings.** Only they can say whether they hide it already, and whether that other name is private. It is refused before anything is written where they cannot be read, or where they lack such a tag and cannot be written. Any other change to a record does not read them.
- **Who reads, reads the records first and the restricted tags after them.** The other way round, the records can be newer than what hides them.
- **An update that finds a record changed under it starts over, once** (RECORDS-45.1). Nobody did anything wrong, and the next look finds both changes. A second time it stops and says so, so it ends.
- **Where two devices do not know of each other's changes, the library hides more.** Who takes a category off takes off, of the tags in it that have another restricted name, those that this device knew, and its log names them. The others stay restricted. This narrows ADR-0011's "a name that a person takes off while another name of the tag stays, stays off".
- **The settings say, for each restricted tag, the time of the last change that they know of it** (LIBRARY-38.1), and what was taken off until then stays in them. So a device to which the settings come first does not take a tag off that somebody restricted again, whatever else was changed since, and in whatever order the files come. One time for all tags would not do: the next change of another tag gives the settings a time that a log has. A change that puts one tag in the place of another counts for both, since a name can be restricted only because another name of the tag is. A tag that leaves the settings takes its time along, so the times are never more than the tags. This narrows ADR-0009's "every logged change is applied to the settings, … whatever time the settings state": what a log restricts still is, whatever that time.

## Consequences

- A tag that a person took off can stay restricted a while longer on another device, until the log that says so has come. Where that log never comes, because its device was lost first, the tag stays restricted until a person takes it off once more.
- A tag that has two names can stay restricted although it was taken off, also once all logs have come: where a device that had not heard of that renamed it, merged another tag into it, or restricted its other name in an update, and where each of two devices took off one of the two names, or one the tag and the other the category that held it. A person who sees what stayed takes it off once more. No rule here tells this from a tag that somebody wants to keep private, and the other way round a private photo could show.
- The last change decides, also where it did not know of the one before. An undo or a rename on one device gives a photo the old name of its tag back, and right after that a person on another device, which has not heard of it, takes this name off: the photo shows until a person restricts the name again. The times in the logs do not say who knew of what.
- A person who takes a category off on one device, while another moved a tag into it that was restricted by itself, takes that tag off once more. A tag that was not restricted before goes with the category, also where the person moved it there to hide it.
- A rating can fail because of the settings. That takes a photo with a tag that a log restricts or gave another name, and settings that are damaged, or that lack the tag while somebody else has them.
- The name of a tag that no photo has can show although the tag is private: one that is only added, in a category that only a log restricts, until the next update; and one that only a rename in a log makes private, and that a person renames once more before an update, until a person restricts it. The logs have no line about a tag that no photo has, so nothing says there that the two names are one tag.
- An update writes the settings twice where something becomes restricted and something else no longer is.
- What another device's files show before all of them have come stays as ADR-0011 says: a drive brings them in its own order.
