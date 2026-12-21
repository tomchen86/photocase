# ADR-0007: A library's own files are in a visible `_photocase` folder

- Date: 2026-12-21
- Status: Accepted

## Context

Everything a library needs is kept inside its folder as files a person can read (ADR-0003). Two things were left open: what the folder for the settings, the tag list, and the templates is called and whether it is hidden; and what happens to the libraries the prototype made.

Tests on real devices ([issue 6](https://github.com/tomchen86/photocase/issues/6)) showed that on iCloud Drive a file and a folder whose names start with a dot sync in both directions, and the app on iPhone sees them. On Google Drive only one direction was tested. The prototype's folder, `_photo-agent`, does not start with a dot and has synced on both drives.

The prototype keeps its settings and its tag list in formats of its own. Reading them in the core would mean a second set of rules, kept and tested for as long as the core lives, for libraries that only the owner has.

## Decision

- A library's own files are in a folder named `_photocase` at the library's root. The name does not start with a dot, and the folder is not hidden. It holds the settings, the tag list, and the templates.
- The core reads and writes only its own formats. It has no rule, fallback, or test for the prototype's files. The libraries the prototype made are converted once, by a script outside the core.

## Consequences

- Nothing waits for the rest of the Google Drive test, and the owner and an agent can find the folder in Finder and in the Files app.
- The folder shows among the user's own folders. A user can rename or delete it by mistake, which loses the settings, the tag list, and the templates, but no photo.
- The photo list has to leave `_photocase` out: it is not a folder of photos.
- A library the prototype made opens as a folder with no settings and no tag list until it is converted.
