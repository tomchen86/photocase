# ADR-0020: A later version can add fields, and an undo gives back what came late

- Date: 2026-12-27
- Status: Accepted

## Context

A library lives longer than any version of the core, and devices with different versions share it. Until now every library was a trial, so a field could change its meaning. From the first library that a person keeps, that ends: its logs cannot be written again. Three things could still be lost for good:

- **A field that a later version adds.** Every version keeps the fields it does not recognize (ADR-0003). But of two records of a photo the newer one wins as a whole (ADR-0009). An older version that changes a photo, before the record with the new field has reached it, writes a record without the field, and that one wins.
- **A value that comes after an undo.** An undo gives a photo the values from before the undone change, with a new time (ADR-0009). A title that another device gave before that change, and that arrives only after the undo, is older than the undo, and is dropped. A run of the tool changes thousands of photos at once, so an undone run can do this to many of them.
- **What a photo carries itself, once its first change is undone.** The photo keeps an empty record, so that nothing old comes back. But then nobody reads its `.xmp` file any more, and nothing tells this record from one that a person has emptied.

The log has the values from before each change, but not how old they were. So no later version could repair the second case either.

## Decision

- **Of a field that the core does not recognize, the newest value that anything states stays.** Bringing a library up to date adds each such field that the photo's record lacks, from the other records of the photo and from the logs. It changes none that the record states, since only a version that knows the field can tell which value is right. Of the settings and the tag list, it adds those that only another version of the file has.
- **A log line says how old the values from before were:** `changed` in `before`. Where the photo had no time, it is absent.
- **A photo without a record says so:** `"noRecord": true`, in the `before` of its first change, and after an undo in the `after` and in the record. The record stays, with its time, so nothing old comes back. But the photo counts as one without a record where that matters: its own values are read, and until they are, nobody takes it for a public one. A record that a person has emptied does not say it.
- **An undo gives what it would have given, had the device known all that came later.** That is worked out each time the library is brought up to date, from the logs, and writes no line of its own. Tags are merged change by change already. Of them, an undo takes off none that the photo also has from elsewhere: two devices make a photo private, one of them undoes that, and the photo stays private.
- **What is undone does not come back with a change that had only found it.** A run gives thousands of photos a wrong title, and somebody rates some of them on the phone. On the Mac, which has not heard of that, they undo the run. The phone's lines state the title before and after, so the phone did not give it, and only the ratings count when they come. The same goes for the answer that a copy of a private photo is not private. And what the run had taken away is back on these photos, too.
- **A field is added like this, from now on:**
  - It is a new field: of the record and of the `before` and the `after` of an entry in the log for a value of a photo, of the line for anything else, of a category or of the file in the tag list and the settings. A field that exists never gets another kind of value, and a tag stays a plain text.
  - An entry still states all other values, also where only the new one has changed. This version takes one that is missing for an empty one.
  - Such a change gives the record a new time, like any other. Of a change that is undone, this version leaves out all that has its time, and that would be the values from before it, too.
  - Each log line has `records`, if need be an empty list. This version takes a line without it for a damaged one, and leaves it out.
  - Whoever knows the field reads a log entry without it as "not said", not as "empty", and takes a value away by an empty one, not by leaving it out: what is left out comes back from the logs.
  - Whoever knows the field goes by the last change in the logs that states it, and not by the record alone. An older version carries the value that it found on into newer records.
  - Whoever gives a photo without a record nothing but the new field states `noRecord` as well. Otherwise an older version takes the photo for one that a person has emptied, and never reads what it carries.

This narrows ADR-0009 in four sentences: that an undone first change leaves an empty record like any other; that an undo is a change like any other; that at the same time the record in the tag file stays; and that the earlier of two changes is dropped, which is no longer so where the later one is an undo.

Other ways:

- Give each value a time of its own, so that a title from the phone and a rating from the Mac both stay. It would end the commonest loss that is left (ADR-0004 decided against it), and an undo would need no rule. But it is a new way to merge, for every rule about records. With the old times in the log, a later version can do it for all changes that are logged from now on, without a new field.
- Number the versions of the format, and let an older core refuse to write a newer library. It is simple, but a phone that has not been updated could then change nothing.
- Copy unknown fields into the log lines of this version. Then a line would claim that a value was given at a time at which nobody gave it.
- Remove the record when a first change is undone. ADR-0009 says why not: an older version of the tag file, or a log, would bring the undone values back.

## Consequences

- A phone that is updated a year after the Mac loses nothing that the Mac's version has added. It shows nothing of it either.
- Two things that the logs and the records do not say yet can be added in this way: what a person changed in the tag list, as a field of a log line whose `records` is empty, and the other identifiers of a photo that turned out to be one (ADR-0012), as a field of the record. This version leaves both as they are, and a later one takes a line or a record without them for one that says nothing of it.
- Which value of an unknown field is in a record can be an old one. The logs have the right one.
- A field that somebody takes out of a record by hand comes back where a log or another record states it.
- After an undo a photo can get a title or a rating that nobody saw on that device before, or keep a tag that the undo was to take off. It is what it would have had.
- An undo of an undo finds a photo that got such a value changed since, and leaves it (RECORDS-20).
- A title on the phone and a rating on the Mac, both before a sync, still lose the earlier one of the two. It stays in the log.
- What is undone also stays where another device, which had not heard of the undo, has changed the photo after it: that change is the newer one, and states it. For a private tag that is the safe side. The log tells it apart, so a later version that merges value by value can leave it out.
- A line written before this decision says nothing about the old time. Such lines are only in trial libraries. They read as if the photo had had no time, so that anything that has one counts as later.
