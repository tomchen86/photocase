# Manual checks: selection

Steps for the requirements of `docs/specs/selection/spec.md` that are marked `(manual)`. An agent can do all of them but the last section, which a person does on a Mac in five minutes. What `Tests/Manual/browse.md` says under "Before" holds here too: the rights, the builds, the simulators, the throwaway project that plays the fingers, how a screen is recorded, and which recordings count. Use its library `large` with 30,000 photos, sorted by filename, at the third size, after the first refresh has ended. Points are those of the screen.

## SELECTION-11.1 What the pointer and the fingers do

On the iPhone and on the iPad. Record, and choose `選取`:

| Do | See |
|---|---|
| Put a finger on the second photo of a row, move it by 150 points to the side, then down by two rows, and back to the first photo, slowly; lift it | from about 10 points on, all photos from the first one to the finger are marked, in the order of the grid, and fewer on the way back; the grid does not move; in every frame the last marked photo is the one under the finger, or was at most 0.1 seconds before |
| Put a finger on a photo that is marked, and move it to the side over three others | the four are not marked any more |
| Put a finger on a photo, and move it up by 300 points | the grid scrolls, and nothing is marked by it, also when the finger then moves to the side |
| Move a finger to the side, then to 20 points above the lower edge of the grid, rest there for 3 seconds, move it to the middle, rest for a second, and do the same at the upper edge | the grid scrolls by itself while the finger is at the edge, faster at 5 points than at 40, stands still when it is in the middle, and every photo between the first one and the finger is marked, also those that passed; at the end of the grid it stops |
| Pinch from the third size to the first and back | the size changes as without `選取`, and the marks and the number stay |
| Go into a folder first, choose `選取`, mark two photos, and swipe from the left edge of the screen | the place before, without a mark, and with the button `選取` |
| Mark three photos, press one of them for 0.7 seconds, and lift the finger; press it again for 0.7 seconds, and move on by 100 points | the menu of BROWSE-20.7 for several photos; then the three hang on the finger |
| On the iPad, press ⌘A, ⇧⌘A, and ⌘A on the keyboard | all marks, and the number of 30,000, are there at most 0.1 seconds after the key |

While all 30,000 are marked, scroll for 10 seconds, and move a finger to the side over ten photos: no frame stays for longer than 0.1 seconds while something moves. Then press one of them for 0.7 seconds, which also begins a drag of all: the menu is there at most a second later, and the app goes on.

## SELECTION-12.3 Selecting for everybody

With `small`. A screenshot of each:

| On | Do | See |
|---|---|---|
| iPhone, iPad, Mac | select two photos, and take the colour out of the screenshot (`sips -M` with a grey profile, or any other way) | on a Mac a frame around each of the two and no tick; on the others the frame and a tick, which a white, a black, and a many-coloured photo do not hide |
| iPhone, iPad, Mac | read the elements of the screen | the two are selected (`isSelected` in the UI test), the others are not, and each selected and unselected photo has an action that takes it out or selects it, or is pressed for that |
| iPhone, iPad | choose `選取` | above the grid a cross in the place of `選取`, which a UI test reads as `完成`, and beside it `更多`, with `拷貝` and `設為私密` once a photo is selected; below it `分享…` at the left and the number in the middle; `更多` and `分享…` grey while nothing is selected, no button of a place under them, and the search field and the row of capsules at hand as before |
| iPhone, iPad | `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large` | the number and the texts grow, and none is cut off |
| iPad | hold ⌘ on the keyboard | the names and keys of SELECTION-7.1 |
| iPad, Mac | select two photos, type `海邊` in the search field, press ⌘A, ⌘C, and then Delete; do the same in the title of an open photo, and in the form for a new tag | the word is marked, copied, and gone, and no other photo is selected or copied |
| iPad | put the app beside Files, select three photos, one of them a video, and drag one of them into a folder of Files; then one into a new message of Mail | three files with their names and sizes, and the library has them still; one attachment |
| iPhone, iPad | share three photos to Files (`儲存到檔案`), copy three, and paste them in Files | three files each time, the same bytes as in the library (`shasum`) |
| iPhone, iPad | with `large`, copy 300, go to Files at once, and paste them there; do it three times, then with 1,000, and once more after waiting until `正在拷貝` is gone | as many files as were copied, or, back in the app, `沒能拷貝` with the number that is missing |
| iPhone, iPad | with `large`, share 1,000 to Files | 1,000 files, and the sharing is open after at most 5 seconds |
| iPad | with `large`, mark all in a folder with more than 1,000 photos, and drag them into a folder of Files | a file for each photo |

## On a Mac, by a person

With `small`, whose folder is open in the Finder too, and an empty folder beside it on the same disk:

1. Press between two photos, and draw a frame over six of them and back over four: four are marked. Hold the pointer at the lower edge of the grid: it scrolls, and what passes is marked. Let go, and press one of them without a key: that one alone is marked.
2. Mark three with ⌘, and drag one of them into the empty folder; then drag them there again with ⌘ held, which moves files between folders of the Finder. Three files arrive the first time. The second time the Finder copies too, or refuses. The library has all three each time.
3. Drag the three into a new message in Mail, and one into the address bar of a browser: three attachments, and the photo, whose address there is not in the folder of the library. Drag one onto the icon of Preview in the Dock, draw a line on it there, and save: the file in the library is as it was. Drag another one there, and only look at it.
   Quit Preview and the app, and start the app: it says `改過的檔案還留著` with the name of the first photo alone (SELECTION-14.1). Press `在 Finder 中顯示`: the Finder has that file marked, with the line on it, and the text is gone, also after one more start. Do it again with three photos in one drag, and draw on each: the Finder shows all three. Note how many windows it opens.
4. Turn VoiceOver on (⌘F5), go to a photo, and open its actions (⌃⌥⌘Space): it can be selected beside the others, and VoiceOver says of it that it is selected.
