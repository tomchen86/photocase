# ADR-0027: The core does not look into the prototype's folder

- Date: 2026-12-29
- Status: Accepted

## Context

ADR-0007 gave the core no rule for the prototype's files, and had the libraries that the prototype made converted once, by a script outside the core. The owner has since decided to begin anew instead: their library is opened as any folder of photos, and what the prototype kept in its own files is not carried over. What a photo itself carries becomes its first record, as with any photo (RECORDS-28.4), and the prototype wrote tags, titles, and ratings into the photos, `分級|限制級` among them. The prototype's folder `_photo-agent` is still in it, with small copies of all photos. So the app lists each photo twice, reads and downloads the copies too, and writes tag files for them into that folder. A copy of a private photo carries no tag, and shows.

## Decision

- **A folder `_photo-agent` at the top of a library is not photocase's business.** It is neither a folder nor photos of the library, nothing in it is read or written, and no plan can name it. Capital and small letters count as the same, as for `_photocase`.
- **Only at the top.** The prototype made it nowhere else, and a folder of this name deeper down can hold photos.
- **The files that a photo list from before has in it are left out as the list is read.** So the copies go without a word about missing photos, and this is no step that a library has to have been through. Only what looks like a private one of them stays hidden, also before the first refresh.
- **The logs stay as they are.** What a log says of a photo in this folder it says of a file that is not there. If the file is copied or moved out, it is private as before.
- **No library is converted.** What only the prototype's own files have counts for nothing here, such as a change that it had not written into the photo yet, and so does its setting of what is private.

This changes two sentences of ADR-0007: the core has one rule for the prototype's files, this one, and still reads none of them; and there is no script that converts its libraries.

Other ways:

- The owner deletes the folder, or moves it away. The prototype cannot run without it, and it can hold changes that are not in the photos yet.
- The libraries are converted, as ADR-0007 had it. The script was written and reviewed, but the owner does not want its work any more.
- A setting of the library that names folders to leave out. It is a new field and something to explain, for a folder that only these libraries have.
- The name is left out at every depth, as `_photocase` is. It is one line less, and would hide photos of a person without a word.

## Consequences

- A photo that was private in the prototype shows until a person makes its tag private here. That is one step in the settings for all photos that carry the tag. Where only the prototype's files had it, the photo has to get a tag again.
- A person who gives a folder at the top of a library this name on purpose does not see its photos.
- An app from before this decision, on another device, lists the copies again and puts them into the photo list in the cache. A newer one does not show them, and takes them out of the list at its next refresh, so the two can write that list in turn until both are new.
- The tag files that the app has written in this folder stay there, and nobody reads them.
- The rule can go once no library has such a folder any more.
