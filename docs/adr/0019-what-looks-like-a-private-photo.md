# ADR-0019: What looks like a private photo is private until a person says otherwise

- Date: 2026-12-26
- Status: Accepted

## Context

To the core, two files of one size that were last modified within two seconds are alike (ADR-0012): a copy and what it was made of, or two raw files of one burst. Where it cannot tell which of them a photo is, its record waits for a person, or goes to one of them. In each of these cases a private photo showed, and mostly for good:

- Somebody copies a private photo in Finder. The copy has no record, and shows.
- The photo is then renamed, too. Both files could be it, so its record waits, and both show.
- Two devices move or rename one private photo before either has heard of the other, and a drive keeps both files. There is one record for the two, and one of them shows.

Each case could get a rule of its own for who gets the record. But whichever file gets it, the other one is the same picture, or could be it.

## Decision

- **A photo that has the size and the time of a private photo is hidden like that one, whoever has the record.** What the library states for the private one counts like its file, also in a record that waits, and where only a log has it, since that photo can be missing, or edited since. Nothing is written for this. It is worked out with the photo list, which says of each item which photos it looks like and what tags these have, so it ends by itself when the private tag is taken off. `docs/specs/search/spec.md` stays the only place that says what is hidden.
- **Only a person ends it otherwise, by saying of a photo that it is not private.** That is a value of the photo like its title: in its record, in the log, on every device, and undone in the same way. It says yes or no about this photo, and nothing about which photo it looks like. A private tag of its own still hides it.
- **Where a file could be either of two photos, one of which a person has said this, it is the other one.** The record of a copy that somebody deletes waits for as long as another file is like it. Without this rule the private photo would become the copy as soon as it is renamed, and show.
- **The answer does not go along where the file could be a new copy of the private photo.** The rest of the record does, as with every photo that was moved or renamed in Finder. So a photo of which a person has said this is hidden again once it gets another filename there. Only the same filename says that it is still the same photo. That also holds for an answer that comes from another device when the photo has another file here: it is about the filename under which it was given.
- **The app says why.** Only the details of such a photo do, and only while private photos are not hidden: which photo it looks like, with which tag, and a button to say that this one is not private.

This narrows ADR-0012, by which a private photo shows where the core takes the wrong one of two such files for it: the tag still goes to the wrong one, and both are hidden.

Other ways:

- Give each copy the private tag. No new field, and nothing to work out. But then a tag that nobody gave is in the records and the logs for good, on every frame of a burst too, and it stays when it is taken off the photo that had it.
- Compare what is in the files. That would tell a copy from another frame of a burst, and hide only the copy. But the files have to be there, and on an iPhone most are not downloaded. It would not help where a record waits, either: there the file is the photo itself. It can be added later, to hide less.
- Go by the size alone. Many cameras write every raw file with one size, so one private photo would hide all of them.
- State in the new field which photo this one is not. A photo that looks like two private ones would then be asked about twice, and hidden again when a copy that it looks like becomes private. But a photo can have two identifiers (ADR-0012), and one that nobody can find any more would hide it again without a reason that anybody could see.

## Consequences

- Who keeps a private photo and a copy of it finds both hidden, and has to say once if the copy is meant to show.
- Public photos are hidden, too: of raw files of one size, every frame that was taken within two seconds of a private one. A person sees them again with the switch off, and says it of each. JPEG and HEIC files practically never have one size.
- Who has said it of a copy, and gives the photo that it was made of a private tag only later, finds the copy still shown.
- A deleted private photo still hides what looks like it for as long as a log has its tag.
- A device that has not heard of the answer and changes the photo later takes it back without knowing, as with a title. The photo is then hidden again, and a person says it again.
- What a copy has no more in common with the photo does not hide it: a copy that is exported or saved anew, or edited, has another size or another time. Nor is a private photo known again that was edited and moved before any device looked, as ADR-0012 says.
- A raw file, or the video of a Live Photo, is private through the tag of the photo beside it. Parted from it, as when that one is deleted, it shows.
