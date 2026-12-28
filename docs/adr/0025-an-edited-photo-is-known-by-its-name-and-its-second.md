# ADR-0025: An edited photo is known by its name and the second in which it was taken

- Date: 2026-12-28
- Status: Accepted

## Context

A person crops a photo in Preview while no photocase runs, and drags it to another folder or gives it another name. Its size and its time are other ones then, and its place too, so the core did not know it again (ADR-0012). The record stayed behind without a word: the tags and the rating were gone, and a private photo showed on every device, for good (ADR-0019 names this as a gap).

What such a photo still has is the time that the camera wrote into it. But many pictures have none, as downloads and drawings, and these have names like `image.png`, which come again and again. A burst has several photos in one second. And the record of a deleted photo stays for good, so more and more records wait for a file that never comes.

## Decision

- **The record follows by itself where the filename and the second in which the photo was taken are both the same,** both files state this second themselves, and nothing else could be it, neither another file nor another missing photo. A file that was there beside the photo does not count: somebody can keep edited copies under the names of their photos, and a drive can take a photo away before it brings it to its new place. It is the last of the steps by which the core finds out which file a photo is, so it never takes a file that anything else is known of. It holds for each photo, private or not: nobody would ever be told that the tags of a public one are gone.
- **Where a file only could be the photo, nobody gets the record, and the file counts as private as long as the photo does,** as a copy does (ADR-0019). That is so for the same second under another name, and for the same name where one of the two states no time, but only for a file that was changed around the time at which the photo went: from a day before the last refresh that had it to a day after the first that had not. A person ends it, by saying that the photo is not private, or that it is the missing one, which gives it the values of the record that waits.
- **The photo list remembers when a missing photo was taken,** and between which refreshes it went. No tag file and no log gets a new field. For this the list says when the refresh began that first gave it, which changes only with something else in it, so no device writes it for that alone (ADR-0010). The format of the list stays the same: an app without this rule leaves the new fields alone or drops them, and then the device that has the rule goes by its own last list.

Other ways:

- Only the second rule, for all photos. Then every photo that is cropped and moved needs a person, and with a public one the app would have to ask about something that nobody sees.
- Only the first rule. Then a private photo shows that is cropped and renamed, or that states no time, as many of this library's do not.
- Give the record by the name alone. The next `image.png` would get the tags of one that was deleted years ago.
- Without the days. After a thousand deletions, each new `image.png` would count as private.
- Compare what the pictures show. That would tell a crop from another picture without a time. But the files have to be there, which on an iPhone they mostly are not, and the photo that is gone is nowhere: only its thumbnail could be compared. It can be added later, to hide less.

## Consequences

- An edited copy that somebody keeps in another folder under the private photo's name is hidden like it. A person says once that it is not private if it is to show. A file of that name which nobody has read yet, as on a device that has not downloaded it, is hidden until one has.
- Frames of a burst, or downloads of one name, that are changed on the day on which a private one of them is deleted are hidden, until a person says of each that it is not private.
- Not known again, as before, so that a private one shows: a picture that states no time and was both edited and renamed; one whose time the other program wrote anew; one that was edited and renamed, and whose file kept its old modification time; and one whose old place another photo has taken before the next refresh, which then gets the record, as after an edit in its place. To hide each new picture without a time as long as a private one is missing would hide a day's downloads whenever one of them is deleted.
- A list from before this rule does not say when it was first given, until the first refresh with the rule writes it. In that one refresh no record follows by itself, and more is hidden, since the photo's own modification time counts instead.
- Deleting the cache makes the app forget what the list remembers, as it does with lost records (PHOTOLIST-37.3), and a list of another format would have to take it over. A photo that only could be the missing one shows then.
- Where somebody kept the photo unchanged in another folder, that one is the photo (ADR-0012), and the edited one has no record. A public one has lost its tags. A private one is hidden by its name and its second, but shows where it states no time, since the photo is not missing.
- On another device, an edited photo with a new name, or without a time, shows from when it comes until its old file has gone there, or the tag file or the list has come. What that device changes on the photo at its old place before it has heard of the move can stay behind with the old record.
- A public photo that only could be the missing one stays without its tags, and nothing says so.
