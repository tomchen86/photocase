# Architecture

The system as it is now, on one page. Reasons live in `docs/adr/`.

```mermaid
flowchart LR
  user([User]) --> app[App]
  agent([User's agent]) --> tool[Command-line tool]
  app --> model[App model]
  model --> core[Core package]
  tool --> core
  core --> library[(Library folder)]
```

| Part | Responsibility | Where |
|---|---|---|
| Core package | The library's file formats and every rule about them | `Sources/` |
| App model | What the app shows and decides, without its views | `Sources/` |
| App | The views for browsing, viewing, filtering, searching, and editing on Mac, iPhone, and iPad | `App/` |
| Command-line tool | What an agent needs to organize photos: list, preview, plan, apply, undo | `Sources/` |
| Library folder | The user's photos, and beside them the settings, the tag list, and the tag files, with the photo list and the thumbnails as caches | outside the repository |

The core, the app model, and the tool are one Swift package; their tests, the acceptance tests among them, are in `Tests/`. The app is an Xcode project that uses the package.

Name top-level directories only. File paths go stale.

## Principles

Cross-cutting rules every part follows. At most ten, each linking the ADR that explains it.

- The app and the tool never delete a photo (ADR-0003), and never change the contents of a photo file (ADR-0004).
- The tag files, the tag list, and the settings are the source of truth. The photo list and the thumbnails are caches (ADR-0003, ADR-0010).
- Everything in a library is a documented file that a person can read. No database file is a source of truth (ADR-0003).
- A rule is implemented once, in the core package (ADR-0002). What the app decides beyond that is in the app model, never in a view (ADR-0013).
- Whoever writes one of the library's JSON files keeps the fields it does not recognize (ADR-0003), and a later version adds a field only in a way that lets an older one keep it (ADR-0020).
- An organizing run shows what it would change before it changes anything, and logs what it changed so the run can be undone (ADR-0005).
- Nothing downloads a photo or a video from a cloud drive only to read it. The library's own small files, and the `.xmp` files beside photos, are fetched (ADR-0017).
- The app follows each platform's conventions, with Apple Photos and Finder as the reference. Every button that is only an icon explains itself (ADR-0002).
- Interface text is written so it can be translated, from the first line (ADR-0002).
- The app calls no AI service (ADR-0005).
