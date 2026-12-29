# Proposal: Replace the prototype

- Date: 2026-12-01
- Status: Accepted

Merging this file accepts it as a whole: everything outside "Open questions" is decided. Order and timing live in `docs/roadmap.md`, not here.

## Summary

One milestone that rebuilds everything the prototype does today, specified and tested, so the owner can stop using the prototype. The prototype is a Python command-line tool that an AI agent drives, plus a SwiftUI app for Mac, iPhone, and iPad. It was built in a few days outside this repository.

What is rebuilt:

- **Libraries.** A folder is a library. The app adds a library, switches between libraries, and removes one from its list without touching any file, and it builds the photo list itself. Settings, the tag list, and templates are JSON files inside the library: the app edits them and an agent reads them directly. The app keeps only its list of libraries and each device's display preferences.
- **Photo list.** A list of every photo and video with its kind, format, dates, size, dimensions, duration, and camera, plus thumbnails. It refreshes by itself: the Mac watches the folder, and iPhone and iPad check when the app opens, comes back to the front, or switches library. A file that was moved in Finder is recognized and keeps its data.
- **Categories and tags.** Categories nest and hold tags; tags hold nothing; only tags go on photos. Two names that differ only in case, character width, or Simplified versus Traditional Chinese count as the same name. A category and a tag in the same place cannot share a name; the same name elsewhere gives a warning and can be merged. Tags can be renamed, moved, merged, and deleted, and every photo that carries them follows.
- **Templates.** Two are built in (everyday photos; illustration and anime collections). A library's categories, tags, and organizing rules can be saved as a template, shared, imported, and applied.
- **Browsing.** The sidebar has All Photos, Unfiled (photos at the top of the library, in no folder), Untagged, All Tags, pinned categories and tags, and folders. Folders nest, with a switch to show the photos of subfolders. The grid has five sizes, changed by pinch, menu, or keyboard, and the pinch behaves like the one in Apple Photos. Thumbnails are square or uncropped. Sorting is by date taken, filename, title, or rating, remembered per library; sorted by date taken, the grid is divided by year, month, or day depending on its size.
- **Viewing.** A photo opens the way it does in Apple Photos: details stay hidden until asked for, and the next and previous photos are one key or swipe away. Animated GIF, WebP, and APNG play, in the grid too. Videos play; WebM plays through the system's web engine. A file the system cannot play says why and offers to open in another app.
- **Filtering.** A row of capsules above the grid: kind and format, rating, tags, and other conditions. Each opens a small panel whose options show how many photos match. Each tag is ignored, required, or excluded, and required tags match all or any.
- **Search.** A space means AND, `OR` or `|` means OR, a leading `-` means NOT, and parentheses nest. AND binds tighter than OR. Terms are plain words, `#` conditions (kind, format, a field being present, text in a field, and comparisons on rating, duration, file size, width, and height), and `@` dates. Conditions are written in English only. The row of capsules shows how the expression was understood, or what is wrong with it.
- **Editing.** Tags, title, description, rating, and source can be changed on any device and take effect at once on every device. A switch hides photos that carry the tags chosen as restricted. A settings screen edits the organizing rules and the instructions for the agent.
- **Organizing with an agent.** A command-line tool replaces the Python one: it lists what needs organizing, gives the agent previews to look at, shows what a plan would change, applies it (tags, title, description, rating, source, and, by the library's rules, a new filename and folder), and undoes any run. Renaming is off unless the library turns it on. The tool also checks which videos the app cannot play and converts them, keeping the original. The steps an agent follows are packaged as an agent skill.

How:

- **Swift only.** A core Swift package without any interface code holds the file formats and the rules. The app and the command-line tool both use it. The minimum is macOS 26 and iOS 26.
- **Tags live beside the photos.** Each folder has one small file with one record per photo in that folder: tags, title, description, rating, and source. Every change is written there first, by any device, for any file format.
- **Records are found by filename.** A record also keeps the file's size, so a photo that was moved or renamed outside the app gets its record back.
- **Records merge one by one.** Each record keeps when it was last changed. When two devices changed the same folder's file, the newer record wins for each photo. Clearing a photo's tags leaves an empty record, so a merge does not bring the old tags back.
- **Each device keeps its own log of changes** inside the library, so no two devices write the same log file. Undo reads these logs.
- **Tags already inside photo files are read once**, as the starting point for photos that have no record yet.
- **Way back.** If merging proves unreliable on cloud drives, the same records move to one file per photo, kept in a subfolder of each folder. That is a conversion of files, not a redesign.

The app is named Picnook, and 相匣 in Chinese (ADR-0031). It was to be named Photocase, which is another app in the App Store.

## Motivation

The owner uses the prototype every day, and it is unstable for reasons of structure, not of polish:

- The same rules exist twice, in Python and in Swift, and the two have drifted apart.
- The photo file was the first place a tag was written. Only the Mac could write it, so changes made on iPhone and iPad waited in a queue that could get stuck. Cloud drives uploaded the whole file again after every change: one tagging run re-uploaded several gigabytes. Thumbnails were made again after every change of tags.
- Nothing was specified or tested.

One core and a storage design that leaves the original files alone remove these causes. New features wait until the rebuild is in daily use.

## Validation question

Does the owner organize and browse their real library with only the rebuilt app and tool, on Mac, iPhone, and iPad, without opening the prototype?

## Principles

- The app and the tool never delete a photo, and in this phase never change the contents of a photo file. Organizing may rename and move files; converting a video writes a new file beside the original.
- The tag files, the tag list, and the settings are the source of truth. The photo list and the thumbnails are caches: deleting them loses nothing.
- Everything in a library is a documented file that a person can read. No database file is a source of truth.
- A rule is implemented once, in the core package. The app and the tool never each implement the same rule.
- Whoever writes one of the library's JSON files keeps the fields it does not recognize.
- An organizing run shows what it would change before it changes anything, and logs what it changed so the run can be undone.
- Refreshing the photo list never downloads a file from a cloud drive only to read it.
- The app follows each platform's conventions, with Apple Photos and Finder as the reference. Every button that is only an icon explains itself on hover.
- Interface text is written so it can be translated, from the first line.
- The app calls no AI service. The agent skill tells the agent never to name a person from their face.

## Not doing

- Writing tags into the photo files: a later phase, as a background step. This phase only reads the tags already there.
- Tags placed on a folder and inherited by its photos: no rule for it yet. The tag file's format leaves room for it.
- One tag file per photo, or one for the whole library, as the source of truth: the first doubles the number of files a cloud drive has to sync, and the second loses every record when a folder is moved.
- The Python tool: replaced, not maintained alongside.
- macOS and iOS before 26: one interface to build and test, not two.
- English interface text and the App Store: the Release phase.
- Features the prototype does not have, such as saved filters.
- Instruction files for agents placed in every library: only if the skill proves not to be enough.
- Adding a work's tag automatically when one of its characters is tagged.
- Windows, Android, and Rust.

## Open questions

- Can an app on iPhone or iPad open a library folder that is in Google Drive? It depends on a test on a real device. If it cannot, libraries on iPhone and iPad are in iCloud Drive or on the device.
- What do iCloud Drive and Google Drive do when two devices change the same tag file before syncing? The answer decides how a merge is detected, whether the logs must also restore a dropped change automatically, and whether to take the way back described above.
- What are the tag file and the library's settings folder called, and are they hidden? It depends on whether hidden files sync on both cloud drives and are visible to the app on iPhone and iPad.
- May the tool use ffmpeg or exiftool when they are installed? Thumbnails and conversion for MKV and WebM, and reading tags stored inside videos, may need them. It depends on what the system's own frameworks cover.
- Does the Mac also copy tags to Finder tags in this phase? That does not rewrite a file's contents, but how the two cloud drives sync it is untested.
- When does a folder's tag file get too big? A folder with thousands of photos rewrites its whole tag file on every change. It is split only if that proves slow in the owner's real library.
- How do the prototype's libraries carry over: are its settings and tag list read as they are, or converted once? It depends on how far the specs move away from the prototype's formats.
- Is the name free to use? The App Store has taken Picnook. Neither it nor 相匣 has been checked against trademarks.
