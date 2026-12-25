# ADR-0017: A device remembers the library's small files, and fetches what it needs of the others but photos

- Date: 2026-12-24
- Status: Accepted
- Since then: only the app names its folder, not the tool; and the Purpose of `docs/specs/photo-list/spec.md` says until when a device goes by the list of its own last refresh.

## Context

A cloud drive throws files out of a device that needs the space, and fetches them again when somebody reads them. Bringing a library up to date reads the settings, the tag list, every tag file, and every log of every device since the library began. Without a network, one of these that is not downloaded stopped the update (LIBRARY-31.1): an old log, or the tag file of a folder that nobody has opened for a year. An app that hides private photos shows nothing before the library is up to date, so a phone in a plane showed nothing at all, although it had read each of these files before and none had changed.

A photo can carry its tags in an `.xmp` file beside it. Where that file was not downloaded, nobody read it, so the photo stayed without a record, and hidden wherever private photos are hidden, until a person opened the file by hand in Finder or in Files. ADR-0003 says that refreshing the photo list never downloads a file only to read it. That was meant for photos, which are large; an `.xmp` file is as small as a tag file, and those are fetched.

Three places were compared for what a device has read already:

- **What was applied, as a list of files with their sizes and times.** It is small, and enough for a log. It is not enough for a tag file, whose records the core needs each time.
- **The photo list,** which is in the library and has the records. It can be thrown out as well, another device writes it, and it has neither the logs nor the settings.
- **A copy of each small file in the folder where the app keeps its own data,** beside `device-id` (ADR-0009). The drive never throws it out, and only this device writes it.

## Decision

- **A device keeps a copy of what the library's own small files held when it last read or wrote them**: the settings, the tag list, the photo list, the tag files, and the logs. The copies are in the install's own folder, in `library-files`, outside the library and every drive, and in no backup. The app and the tool say which folder that is when they open a library. Templates are not among them, since an update goes on without them.
- **The copy counts only while the file is not downloaded and has the size and the time of the copy.** A file that is downloaded is read each time, so nothing changes on a device that has all of its files. It rests on the drive: a file that is not downloaded has to have the size and the time of the newest version of which this device has heard. Where it still had those of an older one, the core would go by that one, as by a file that has not come yet (ADR-0011).
- **Nothing is written from a copy.** Before the core changes a file, it has the drive fetch it and reads it again. A change that a person makes is refused where that fails, before anything is written. An update then leaves all tag files as they are, shows what it would have written, and writes it the next time (RECORDS-43.2). A refresh does the same with the photo list (PHOTOLIST-32.2): a photo that somebody deletes or adds without a network must not keep the app from showing the others.
- **Nobody asks for a file in order to write it without a change to write.** A drive fetches a file before it lets anybody write it.
- **A copy that is missing, or of another size or time, as one that was cut off, is no copy.** The drive is asked for the file, as it was before this decision.
- **The copies go with what they are copies of**: that of a file once an update does not find the file any more, and all of a library's when the app is asked to forget the library (LIBRARY-37.1), as when a person removes it from the app.
- **Beside these, a device keeps the photo list that its own last refresh gave**, and goes by it for one thing: which records it knew (PHOTOLIST-37.2). Another device writes the list while a photo is not there, or a drive has the list away for a moment, and where the photo's tag file is away too, a private photo then showed. A photo that the library's list names is what that list says, and whoever deletes the folder of the cache has all of it forgotten. Only where that refresh could not replace the library's list is its own the later one: the device then goes by it in everything, until the cache holds another list.
- **An `.xmp` file is fetched like a tag file, and a photo or a video never.** This narrows ADR-0003's "never downloads a file from a cloud drive only to read it" to photos and videos. An `.xmp` file that the drive cannot fetch holds nothing up.

## Consequences

- A phone without a network opens a library that it had open before, hides what is private, and shows the rest. ADR-0010's "A device without a connection cannot refresh a library whose list it has not downloaded" holds only for a list that this device does not know.
- A small file that another device changed, and that this device has not read since, still stops everything without a network: a log, the settings, the tag list, a tag file, or the photo list. Each can hold what hides a photo.
- A copy can be wrong where another program changes a file within two seconds and leaves its size as it was. It is used only while the file is not downloaded. A log grows with each line, so its copy is never wrong, and what the logs hold corrects the records and the restricted tags. What only that other program knows shows once the file is downloaded.
- ADR-0003's "outside the library, the app keeps only its list of libraries and each device's display preferences" gets a third thing. Deleting it loses nothing. It holds the names of private tags and of photos, as the library's folder does.
- The copies take as much space as the library's own files, some tens of megabytes for tens of thousands of photos and as many logged changes.
- A device that is the first to see thousands of photos with `.xmp` files has the drive fetch each of these files once, before it shows the first photo. Another device that has read them already saves it that, since the photos then have records.
