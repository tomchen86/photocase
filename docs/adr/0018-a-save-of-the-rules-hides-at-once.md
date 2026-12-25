# ADR-0018: A save of the rules hides at once what the next update would

- Date: 2026-12-25
- Status: Accepted

## Context

A person makes a tag private so that its photos are gone from the screen now. ADR-0011 hides every name of the tag, and ADR-0016 writes what hides a photo first. Both work out what is private only while a library is brought up to date. A save of the rules wrote no more than what the person changed, and that left photos on the screen until the next update:

- A photo can still have an older name of the tag, as after an undo that gave it back. The person picks the name that the tag list has, and the photos with the older one stay.
- A person takes a category off that holds a tag which is private by itself. Where only a log, or another version of the settings, says so, and no update has read it yet, the photos of that tag show, although they were hidden before the save.

A library that is watched starts no update for what the app itself writes, so this can last until something else happens in the library.

A refresh had the same gap at its other end. It brings the library up to date, reads the photos, which can take a minute, and then takes the restricted tags as they are by that time. Where a log came meanwhile that gives a photo another private tag and makes the first one public, the list still had the photo with the first tag, and the photo showed until the next refresh.

## Decision

- **A save of the rules comes out as if the library were brought up to date right before it and right after it, as far as that hides something.** Before, since the line that it writes to the log has to say which other names of a tag stay private: a name that a person takes off would otherwise come back through one that only a log tells. After, since what the person has just made private has other names too.
- **It takes nothing off.** Only an update does that, after it has changed every record (ADR-0016). So a tag that a log made public meanwhile stays private until then.
- **The line in the log says what the person did, and no more.** Every device works out the rest for itself, as before.
- **A saved tag list and an undo stay as they are.** They already restrict what the photos get that they change (ADR-0016), so no photo shows because of them.
- **A refresh takes no tag off for a log that came after its update.** An update has done so all along with a log that comes while it runs.

This narrows ADR-0011, by which the other names of a tag are restricted once the library is brought up to date. It also narrows "who reads, reads the records first and the restricted tags after them" of ADR-0016: of what came in between, a refresh takes over what hides something, and leaves the rest to the next one. The order in which a save writes its files stays as it is there.

The other way was that the app brings the library up to date after each save of the rules. That reads every folder of the library, the photos show until it ends, and each app and tool has to think of it.

## Consequences

- Who makes a tag private that had another name finds both among the private tags at once, and not only after the next update. Who wants only the new name private takes the older one off once more.
- Who takes a tag off, in a moment in which a log has come and no update has read it, finds a name left that they had never seen there. They take it off as well. The other way round, a private photo could show.
- A tag that another device makes public while a refresh runs shows with the next one.
- A log that has come, and that no update has read, can also give a photo a private tag. A save of the rules changes no records, so that photo waits for the update.
- The name of a private tag that no photo has can still show in the tag list, where a log has come that no update has read and a person renames the tag or merges another into it. No photo has it.
