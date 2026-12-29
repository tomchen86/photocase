# photocase

The code of **Picnook** (相匣 in Chinese), an app for the Mac, iPhone, and iPad, and of the command-line tool `photocase`.

One folder is one photo library: photos stay in your own folder, tags are kept in small open files beside them, and categories and search find them. Photos are never imported or locked into the app, so the photos and their tags stay yours, in your own folder, whichever app you use next.

## Develop

Needs Xcode 27 or later.

```bash
bash scripts/check.sh            # lint, format check, typecheck, tests, requirement trace
swift run photocase              # the command-line tool
open App/Photocase.xcodeproj     # the app, for Mac, iPhone, and iPad
```

## Where things are

| What | Where |
|---|---|
| What the system does | `docs/specs/` |
| How the parts fit together | `docs/architecture.md` |
| Why it is built this way | `docs/adr/` |
| Where it is going | `docs/roadmap.md` |
| Plan for each phase | `docs/proposals/` |
| Plans, progress, discussion | GitHub Issues and the Project board |
| Rules for AI agents | `AGENTS.md` |
| Step-by-step procedures for AI agents | `skills/` |
