# ADR-0031: The app is Picnook, and its files keep their name

- Date: 2026-12-30
- Status: Accepted

## Context

The app was to be named Photocase. The App Store refused that name, since another app has it. The owner chose Picnook, made the app's record there, and registered the identifier `io.github.tomchen86.picnook`. In Chinese the app stays 相匣.

`photocase` is in other places too: the folder `_photocase` and the files `_photocase.json` in people's own folders, the command-line tool, its skill, the modules, and this repository.

## Decision

- **What a person sees of the app is the new name:** Picnook, and 相匣 where the system shows Chinese names, in the Finder, on the Home Screen, and in the menu bar. The app has only Chinese texts yet, so in its own menus it is 相匣 for everyone until it has English ones.
- **The app's identifier is `io.github.tomchen86.picnook`,** from before the first version in the App Store, since it cannot change after that.
- **`_photocase` and `_photocase.json` stay.** They are the format of a library, not the name of an app. A library is on several devices and in cloud drives: with a new name, every version would have to read both for good, two devices could keep two records of one photo, and a person's tags would be at stake for a word that they rarely see.
- **The tool, its skill, the modules, and the repository stay for now.** The tool gets its lasting name when it comes with the app.

The other way for the files: new libraries get the new name, and old ones keep theirs. That is two formats for as long as the app lives.

## Consequences

- For the system this is another app. It begins without the list of libraries and the preferences of the version before, `隱藏私密照片` among them: private photos show until a person turns that on again.
- Nothing of a library is lost, since its records are in its own folder. Its photo list is there too, once a refresh has come to its end, and then no photo is read anew. A first read that was cut off begins again.
- A device that has both versions is two devices in the logs of a library, as a Mac with the app and the tool is (ADR-0009), and the two take turns at its files (ADR-0015).
- Only the owner's devices ever had the version before, so the app does not look for what that kept. On a Mac its file `app.json` can be copied over by hand while neither of the two is open. Its folder stays there until a person deletes it, with copies of the libraries' small files (ADR-0017).
- Whoever sees `_photocase.json` beside their photos has to learn which app it belongs to.
