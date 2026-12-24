# ADR-0015: The programs of one device take turns at a file, and none waits for ever

- Date: 2026-12-24
- Status: Accepted

## Context

The app, its refresh in the background, the tool, and an agent can have one library open on one device at the same moment. Each change reads a file, changes it, and replaces it. Where two do so at once, the change of the first is lost. Between two devices the logs repair that for records and restricted tags (ADR-0009). Between two programs of one device it also took what no log holds: a category, a tag, another rule.

Taking turns brings a danger of its own. Two programs that each hold one file and wait for the other's never go on. Neither do three: a save holds the settings; somebody moves the library's folder, and waits for the save; another program wants to read a log, and waits for the move; and the save wants the same log.

This decision was made with the code, and nothing said so but its comments. The app and the tool build on it.

## Decision

- **Who changes the settings, the tag list, or a template holds that file from reading it to replacing it**, and makes its change in the file as it is then (LIBRARY-27.2). A tag file and a log are held for as long as one write takes, and a tag file is read once more under that claim (RECORDS-37.1).
- **The turn is the system's coordinated write** (`NSFileCoordinator`), which Finder, the cloud drives, and other apps take part in. A lock file of our own would be one more file that a drive brings to other devices, and that stays behind after a crash.
- **There is one order: the tag list, then the settings, and inside them the log and the tag files.** Who follows it never waits for somebody who waits for them. A new kind of change follows it too.
- **All that is read and written while a file is held belongs to the same claim.** Otherwise it would wait for whoever waits to move the folder.
- **While a file is held, nothing is waited for longer than half a minute.** The change then fails with the system's error for a file that somebody else has (`CocoaError.fileLocking`), and also where the system suspended the app meanwhile. While nothing is held there is no limit, since nobody waits for us.
- **A file that somebody else has is not a damaged one.** That error goes through as it is, so that nobody takes the file for one that cannot be read, or for an empty one.
- **Bringing a library up to date holds each file by itself.** A person's change can come in between. ADR-0016 says what that leaves, and RECORDS-45.1 what happens to a record.
- **Every saved tag list needs the settings**, which say whether a new name is private.
- **A photo or an `.xmp` file is never coordinated**, since that can make a drive fetch it.

## Consequences

- A change can fail though nothing is wrong. The app tries again, or says so. What the log holds already, the next update finishes.
- The drive has half a minute to fetch a small file that a change needs. The limit is one number in the core, and no file changes with it.
- A program that does not take part, such as a text editor or a script, can still replace a file at any moment. A record is then left as that program wrote it (RECORDS-37.1); another file is not looked at again.
- It works on one device. What two devices do to one file at the same time stays with ADR-0009.
