# ADR-0003: The user's folder is the library

- Date: 2026-12-01
- Status: Accepted

## Context

The users keep their photos in folders of their own, often in iCloud Drive or Google Drive, and open them with other apps too. An agent has to read and change the same data as the app. A library that lives in an app's database locks the photos to that app and hides the data from the agent.

## Decision

- A folder is a library. The app never copies photos into a place of its own.
- The app and the tool never delete a photo.
- Everything the library needs is kept inside the folder as documented files that a person can read: settings, the tag list, templates, and the tag files (ADR-0004). No database file is a source of truth.
- The photo list and the thumbnails are caches. Deleting them loses nothing: they are built again from the folder.
- Whoever writes one of the library's JSON files keeps the fields it does not recognize.
- Refreshing the photo list never downloads a file from a cloud drive only to read it.
- Outside the library, the app keeps only its list of libraries and each device's display preferences.

## Consequences

- A library moves, syncs, and is backed up like any folder, and it works without the app.
- An agent reads and edits the library's files directly, and an older version of the app does not destroy what a newer one wrote.
- Searching reads a cache that can be out of date. The app has to notice changes and refresh it.
- Two devices can change the same file before a cloud drive syncs it. Every file format has to say what happens then.
- A photo that is only in the cloud shows what the drive tells without downloading it, which can be less than the file holds.
