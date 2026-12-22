# ADR-0012: A run logs its moves first, and a record goes where the log says its photo went

- Date: 2026-12-23
- Status: Accepted

## Context

A run of the command-line tool gives many photos a new folder, a new name, and new values at once (ADR-0005). For one photo that is several steps: each of its files moves, its record is written to the tag file of the new folder, and is taken out of that of the old one (ADR-0004). Nothing makes these steps one:

- A crash, a full disk, or a Mac that is switched off can stop a run between any two of them.
- A cloud drive brings them to another device one by one and in any order, and Google Drive can drop a tag file altogether (ADR-0009).
- The app can have the library open and bring it up to date in the middle of a run.

A record finds its file by name. Until now a record followed a file that got a new name or a new folder outside the app, never both, and the core told the file by its size (RECORDS-23.1, RECORDS-24.1). A run gives both at once, to hundreds of photos, some of which have the same size: many cameras write every raw file with the same number of bytes, and start their numbers again on an empty card.

It was decided for the tool that a run which was cut off can be undone, also from another Mac, so what the run is about to do is written inside the library.

## Decision

- **One run is one line in the device's own log, on the disk before anything else changes.** The line is that of any change (ADR-0009), with the values from before and after, and also states every move: the old and the new folder and filename of each file, its size and modification time, and its whole record. So a run has one identifier, stands in the history beside the changes of the app, and is undone in the same way. Two other forms were weighed. A line for each item would tell exactly how far a run came, at the price of one write to the disk for each photo and of an undo that has to gather lines. A second line at the end of the run would tell a finished run from one that was cut off, but not say anything about the run that matters most, the one that did not get that far.
- **Item by item: the files first, then the record in the new folder, then the old one out.** A move is a rename that fails where the name exists. A photo is never copied and never deleted. In the other order, a crash would leave a record in the new folder without its file, which a photo of the same size could take. This way each moment that a crash can leave has one repair: the record goes to where the photo is.
- **An item goes or stays as a whole.** Where one of its files cannot be moved or its record cannot be written, the files that were moved go back.
- **The log says where a photo went, and that comes before any guess by size.** Whenever the core applies the logs, a photo that is where a logged move took it gets the newest of the records that are its own: in the old folder, in the new one, or in the log. A move tells its photo by the size and the modification time in whole seconds, as the photo list does (ADR-0010). The moves are read backwards, beginning with the files that are there now, because that is what is certain. Read forwards, a card that is imported a second time could not be told from a photo that came back, and the photo would lose its record to its copy. An undo comes after what it undoes, whatever the clocks say. The same rule repairs a run that was cut off, a drive that brings the files before the tag files or after them, and a tag file that a drive dropped. It needs no way to tell these apart. Bringing a library up to date never moves a file: only a run and its undo do.
- **What is held for a place counts for the photo that was there.** A folder for imports is used again and again, by photos with the same names. So the values that a run logs for a photo count only once that photo is there, and each entry of the log, of any change, now also states when the photo's file was last modified (RECORDS-15.2). By the size alone, nobody could tell a change to the new photo from one that an offline iPhone made to the first photo before it heard of the run. Another form was weighed, in which an entry names the last run that took another photo from its place. A device that has the new photo but not yet the log of that run cannot name it, and its change would go to the wrong photo. A record in a tag file states less than an entry of the log: its size, its time, and its values. So it is taken from a file only for a photo that is at another place. Where the core does not know better, the file that is there keeps it.
- **The first name is kept in the record, as `originalFilename`.** The filename rule needs the name from before the first run that renamed a photo, or each run would make the name longer. The log has it too, but a photo that is moved in Finder afterwards takes its record along, and not the log. It is the only new field of a tag file.
- **An undo is a run backwards.** It moves what is still where the run put it, is logged first in the same way, can be cut off and asked for again, and can itself be undone.

## Consequences

- At its worst moment, a run that is cut off leaves one item with some of its files in the new folder and the others, with the record, in the old one. No file is lost, since each is in exactly one of the two places that the log names. The next bringing up to date gives each file its record, and the undo of the run makes the item whole again.
- An undo needs nothing but the library, so any device can undo any run.
- The log grows by a few hundred bytes for each file that is moved, so by about half a megabyte for a run of a thousand photos, and by some forty bytes for each entry of any change. That is uploaded once. A day's log is one file, so later changes of the same day upload it again.
- `originalFilename` costs some forty bytes in the record of each renamed photo, and a record for a photo that had none. Whoever writes tag files by hand and drops the field loses the name only until the logs are applied again.
- Where the app and a run change one photo at the same time, the later change wins, as ADR-0009 has it for two devices. A run leaves a photo that it finds changed.
- A device can show a photo in its new folder before the drive has brought the log or the tag file. A change made there in that moment starts from no values, and as the newer one it wins.
- Two files with one name, size, and modification time are the same to the core, and only the moves tell them apart. A copy that comes to the old folder of a photo, as from a card that is imported twice, is a photo of its own and begins without values. At some moments, as when it comes in the middle of an undo, it gets the values of the first as well. The first one keeps its own, with one exception: where the clock of a device is so far behind that a change to the copy seems to come before the run that took the first one away, that change goes to the first.
- A file whose modification time another program changes is no longer the one that a move names. It keeps the record that it has, but the logs give it nothing more from the places it came from, and an undo of the run leaves it.
- An entry from before this decision states no modification time. There the order of the logs says whose a change is.
- A version of the app from before this decision reads the new lines as changes to values, and does not follow the moves.
