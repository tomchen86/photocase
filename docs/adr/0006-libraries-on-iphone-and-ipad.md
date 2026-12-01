# ADR-0006: On iPhone and iPad, a library is a folder the system's folder picker can open

- Date: 2026-12-01
- Status: Accepted

## Context

The user's folder is the library (ADR-0003), and the owner keeps photos in Google Drive. On iPhone and iPad, an app reaches a folder outside its own storage only when the system's folder picker gives it that folder.

A test on an iPhone with iOS 27.2 showed that the picker offers iCloud Drive and On My iPhone and greys out Google Drive entirely. Apple's engineers say a cloud service's app has to adopt Apple's newer file provider extension before its folders can be picked ([Apple Developer Forums](https://developer.apple.com/forums/thread/764710)). Nothing says Google plans to. On the Mac, Google Drive for desktop keeps an ordinary folder, so the Mac is not affected.

Four ways to use a Google Drive library on iPhone and iPad were compared:

- Libraries only where the picker can open them: nothing to build, and a library in Google Drive is not on the phone.
- A Mac shares its Google Drive folder over File Sharing: the picker can open a network share, so there is almost nothing to build. The Mac has to be on and reachable, and nothing works offline.
- The app signs in to Google Drive and uses Google's API: no Mac is needed. The core needs a second way to reach a library, one that knows files by Google's IDs instead of paths. Google's API has no way to refuse a write when the file changed in the meantime. Reading files that another program put in Drive needs a permission that Google reviews before an app is released to the public.
- A Mac copies the library into iCloud Drive: it needs iCloud space as large as the library, and adds a second sync that can go wrong.

The research behind this comparison is recorded in [issue 6](https://github.com/tomchen86/photocase/issues/6#issuecomment-7301306492).

## Decision

- On iPhone and iPad, a library is a folder the system's folder picker gives the app: in iCloud Drive, on the device, on a network share, or in any other place the picker can open.
- The app and the tool reach a library only through the file system. They sign in to no cloud service and call no cloud service's API.
- A library in Google Drive is used on the Mac. An iPhone or iPad reaches it only through a Mac that shares the folder.
- The app using Google Drive's API is named in the roadmap as a later phase and is not decided. Deciding it supersedes this ADR.

## Consequences

- Nothing is built for Google Drive, and the core keeps one way to reach files.
- Away from a Mac that shares the folder, a library in Google Drive cannot be opened on iPhone or iPad. Photos wanted there take space in iCloud Drive or on the device.
- Through a Mac's shared folder, the Mac has to be on and reachable: on the same network, or through a VPN. Photos that were not loaded before cannot be viewed offline.
- iOS has known problems with network shares: saved access to a folder can stop working after the share disconnects, and a first listing can come back empty. The app has to ask for the folder again when saved access stops working, and must not treat an empty listing as an empty library.
- If Google's app starts to support picking folders, a library in Google Drive works on iPhone and iPad with no change to the app.
- The library's file formats would stay the same if the app later used Google Drive's API, so waiting does not make that harder.
