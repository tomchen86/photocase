# ADR-0027: The core does not look into the prototype's folder

- Date: 2026-12-29
- Status: Accepted

## Context

ADR-0007 gave the core no rule for the prototype's files: a library that the prototype made is converted once, by a script outside the core. The script leaves the folder `_photo-agent` where it is, since the prototype still runs beside the new app. In it are small copies of all photos. So the app lists each photo twice, reads and downloads the copies too, and writes tag files for them into that folder. A copy of a private photo carries no tag, and shows.

## Decision

- **A folder `_photo-agent` at the top of a library is not photocase's business.** It is neither a folder nor photos of the library, nothing in it is read or written, and no plan can name it. Capital and small letters count as the same, as for `_photocase`.
- **Only at the top.** The prototype made it nowhere else, and a folder of this name deeper down can hold photos.
- **The files that a photo list from before has in it are left out as the list is read.** So the copies go without a word about missing photos, and this is no step that a library has to have been through. Only what looks like a private one of them stays hidden, also before the first refresh.
- **The logs stay as they are.** What a log says of a photo in this folder it says of a file that is not there. If the file is copied or moved out, it is private as before.

This narrows ADR-0007, by which the core has no rule for the prototype's files: it has this one, and still reads none of them.

Other ways:

- The owner deletes the folder. That ends the prototype, which is still in use.
- A setting of the library that names folders to leave out. It is a new field and something to explain, for a folder that only these libraries have.
- The name is left out at every depth, as `_photocase` is. It is one line less, and would hide photos of a person without a word.

## Consequences

- A person who gives a folder at the top of a library this name on purpose does not see its photos.
- An app from before this decision, on another device, lists the copies again and puts them into the photo list in the cache. A newer one does not show them, and takes them out of the list at its next refresh, so the two can write that list in turn until both are new.
- The tag files that the app has written in this folder stay there, and nobody reads them.
- The rule can go once no library has such a folder any more.
