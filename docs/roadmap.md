# Roadmap

What we are building toward, and in what order. One line per phase: why it sits where it does, plus links to its proposal and, once it starts, its milestone. Details live in `docs/proposals/`; progress and dates live in GitHub milestones. This file changes only when the direction changes.

## Goal

photocase is for people who keep photos and saved illustrations in folders of their own and want to find them again. One folder is one photo library: the app never imports or locks the photos, tags are kept in small open files beside the photos and can also be written into the photos themselves so they go with them to any other app, and categories and search find what you are looking for. New photos can be organized by the user's own AI agent through a command-line tool; the app has no AI of its own. A collector of illustrations, for example, sorts them by work, character, and artist, and finds any one of them in moments.

## Now

- **Replace the prototype**: the prototype has the features the owner uses every day but is unstable, so a specified and tested rebuild comes before anything new. Proposal: [2026-12-01-replace-the-prototype](proposals/2026-12-01-replace-the-prototype.md) · Milestone: [Replace the prototype](https://github.com/tomchen86/photocase/milestone/1)

## Next

Nothing yet.

## Later

- **Release**: on the App Store for Mac, iPhone, and iPad, in Traditional Chinese and English. It waits until the rebuilt app holds up in daily use.
- **Tags written into the photo files**: an optional background step that copies tags into the photos, so other apps see them. It waits until the writer has proven safe on the owner's own libraries.
- **New features**: saved filters, filter counts that follow the other conditions, filters for what is missing, and more of Apple Photos' interactions. They wait for the rebuild.
- **Google Drive libraries on iPhone and iPad**: undecided. The folder picker on iPhone and iPad cannot open a folder in Google Drive, so the app would sign in to Google Drive and read and write the library through Google's API. It waits for the rebuild, and the owner decides then whether to build it.
- **Windows and Android**: undecided. Starting them is when the core's language is decided again: Swift or Rust.

## Not doing

- **Importing photos into a library of the app's own**: the user's folder is the library, and the photos never leave it.
- **Tags kept only in the app's own database**: tags are kept in open files inside the user's folder and can be written into the photos, so they stay with the photos whichever app opens them next.
- **AI built into the app**: users bring their own agent, so the app never calls or pays for an AI service.
- **A reader for manga or photo books**: a set is a stack in the grid, and its pages are opened one by one, as photos are.
- **An inbox folder**: new photos go at the top of the library, and Unfiled and Untagged are lists of what is actually there.
- **Tags that contain other tags**: categories nest and hold tags, and tags hold nothing.
- **Telling who a person is from their face**: names come only from the user.
