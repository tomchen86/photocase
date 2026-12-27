# ADR-0022: A raw or a video is private with its photo

- Date: 2026-12-27
- Status: Accepted

## Context

A photo and its raw, or a Live Photo and its video, are one item in the photo list. A person tags the item, and the tag goes into the record of the main file, the JPEG or the HEIC. The raw and the video have records of their own, but mostly none is there. That does no harm while the files are together, since an item is hidden for the tag of any of its files.

One step in Finder parts them: somebody copies or moves the raw alone, or deletes the JPEG to keep only the raw. The raw is then an item of its own, without a tag, and a private photo shows. ADR-0019 took that as it was.

What closes this has to hold for photos that are private already, beside an app that does not have it, and without a new field in the library's files. And while the files are together, nothing may change for the person: one photo, one number, one entry in the log.

## Decision

- **The raws and the videos of a photo have its restricted tags in their own records.** Each device writes them there, together with a change of the photo, and whenever it brings the library up to date. So it also holds for a photo that became private before, or through another app, and for a raw that a drive brings later. When the files part, the record goes along with its file, as every record does, and a copy is hidden for looking like a private file (ADR-0019).
- **Nothing of it is logged.** It follows from the record of the photo, which every device has. A line in the log says what the person did, and every device works out the rest for itself (ADR-0018).
- **They lose the tag with the photo, but none of their own.** The logs tell the two apart: a tag that the photo had when the record of the raw last changed is the photo's. For this, the record of the raw takes on the time of the photo's record.
- **The record of a raw goes where its photo goes.** When both have been moved, the photo is looked for first, and then the raw beside it. A raw beside a copy of that photo is not the missing one, nor is one that would have a new name beside another photo. Without this, a person who keeps a copy of both files would be asked twice which one was moved, and a copy that is not private would get the tag of a raw that somebody deletes. So would the next photo of a burst, since many cameras write every raw with one size. For the same reason, a raw that is private through its photo hides only what looks like it by its main file. A raw without a private tag, or with one of its own, is looked for as before.

This narrows ADR-0019, by which a raw or the video of a Live Photo shows once it is parted from the photo beside it.

Other ways:

- Log an entry for each file when a person gives an item a private tag. A copy of the raw would then stay hidden as long as a log has the tag, like a copy of the photo. But an update logs nothing, so photos that are private already would need the way above all the same, and each such change would count two photos.
- Write the tag only once the files part, which the list of the last refresh tells. That is hardly any record more. But the list is a cache: it can be deleted, an older app can refresh first, a drive can bring the files one after the other, and then the raw shows for good. Taking the tag off again needs the same rule as here.
- Hide a raw that has the name and the time of a private photo, and write nothing. Names come again in every folder, and a JPEG that was edited, or exported from the raw, has another time.
- State in a new field which tags are the photo's. That would tell them apart without the logs, but an app of today would not know it.

## Consequences

- Each raw and each video of a private photo has one more record. Those of public photos have none.
- Once it is parted, a raw is a private photo like any other. When somebody then takes the tag off the photo that it was beside, the raw keeps it until somebody takes it off the raw itself.
- Only the record of the photo tells the raw of a copy from one that is missing. Where the photo was moved some time before its raw, or after its raw was deleted, the raw of a copy can get the tag, and hides that copy.
- Where somebody gives a private raw the name of another photo, beside that one, nothing says any more that it is the private one. The core then does not know the record of that photo, and it is hidden until a person changes it.
- Where one device changes the raw itself and another one its photo, before either has heard of the other, the later record of the raw wins. No log says what else it had, so a tag that only the other device gave the raw is lost.
- Where another program gave the raw a tag that the photo has as well, taking it off the photo can take it off the raw: nothing tells the two apart then.
- A raw that was parted before any app with this rule had seen the two together shows, as it does today.
- No log tells of the raw. So a copy of it shows once the folder of the photo is deleted as a whole, with its tag file, after a refresh had seen the copy.
- A parted private raw hides the public photos of its burst, where the camera writes every raw with one size. ADR-0019 says that of every private raw.
