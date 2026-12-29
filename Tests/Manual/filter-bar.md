# Manual checks: filter bar

Steps for the requirements of `docs/specs/filter-bar/spec.md` that are marked `(manual)`. An agent can do all of them. The rights, the builds, the devices, the way to copy a library, and the UI test in a project outside the repository are those of `Tests/Manual/browse.md`, "Before"; keep the recordings and the screenshots outside the repository, and name them in the PR.

## Before

Make the libraries, in a new folder outside every cloud drive, and give their photos tags. Never use a person's own library.

```
swift Tests/Manual/make-library.swift <folder>/small 2000
swift Tests/Manual/tag-library.swift <folder>/small
swift Tests/Manual/make-library.swift <folder>/large 30000
swift Tests/Manual/tag-library.swift <folder>/large
```

In `small`, 1000 photos have the tag `京都`, 666 `夜景`, 40 `漫畫`, and 20 the restricted `限制級`; 500 have the title `海邊` with a number; 333 have the rating 5; and six are animated.

## FILTERBAR-15.4 How the row, the panels, and the search field look

With `small`, at All Photos, on the Mac, the iPhone, and the iPad, once in the light and once in the dark appearance (`xcrun simctl ui <udid> appearance dark`). A screenshot of each:

| On | Do | See |
|---|---|---|
| all, on the iPhone after `篩選` | nothing | the four capsules right under the toolbar, grey, each with a symbol before its text and a sign after it that something opens, with no line between them and the toolbar; and in the search field, on the iPhone that of the tab `搜尋`, `搜尋` and no more |
| Mac, iPad | scroll down by half a thumbnail | the photos go under one frosted band behind the row and the toolbar, as BROWSE-46.3 says, and every capsule can be read |
| Mac, iPad | put the cursor in the empty search field, type `海`, delete it, and press the second example | the four examples are where the system has its suggestions, each with what it finds, are gone while `海` is there, and come back; then the field has `京都 OR 大阪`, with the cursor after it, and the grid what that finds |
| iPhone, and an iPad window as narrow as it can be | press `搜尋`, type `海`, delete it, and press the second example | the page has the title `搜尋` and the four examples, each with what it finds below it; with `海` the photos take their place, with the suggestions in one line above the keyboard, which scrolls sideways; then the examples again, and then the field has `京都 OR 大阪`, the grid what that finds, and the row its explanation |
| iPhone | in `選集`, open a folder, press `搜尋`, and enter `海邊` | the empty field says `在「…」中搜尋` with the name of the folder, and under the title `搜尋` stand the number of photos and that name |
| all | in a copy in which one folder with photos was renamed to `京都`, enter `0`, then `京都`, look each time at what is suggested, press the folder `京都`, and then go back | with `0`, which many tags and folders have in their names, the second one is a folder; with `京都` the tag and the folder have different signs (FILTERBAR-10.4); each time the first tag and the first folder can be seen without scrolling, also in the line above the keyboard of an iPhone; then the photos of the folder are there, `京都` is gone from the field, and no keyboard lies over them; and then the place of before, with an empty field, but on the iPhone the result of before, with `京都` still in the field |
| all | choose `動圖` and `3 星以上` | both capsules have the accent colour and white text, the others are grey, `0 張` and `清除` stand beside them, and the icon of `篩選`, on the iPhone that of `排序與篩選`, has the accent colour, on the others also once it is pressed and the row is gone |
| all | enter `#video`, then `#`, and then `#rating>=9` | the first capsule has the accent colour, then it is grey, and then red; the first and the last have white text, and each of the three another symbol |
| Mac, iPad | press `標籤`, press the box of `京都`, and then that of `夜景` | the panel is under the capsule, its leading edge in line with that of the capsule, and stays there while the text of the capsule grows |
| iPhone, and an iPad window as narrow as it can be | press `標籤` | a sheet comes from the bottom, and the list scrolls in it |
| all | enter `海邊`, open a photo, and close it | above the open photo there is neither a capsule nor the search field, and the row comes back with the grid, without moving it |
| iPhone | choose `照片`, `動圖`, `3 星以上`, and three tags | the capsules scroll sideways, and the number and `清除` are on the screen all the time |
| all | press the box of `京都` once more, and look at the list in greyscale (`sips -m "/System/Library/ColorSync/Profiles/Generic Gray Profile.icc" <file> --out <file>`) | off, required, and excluded can still be told apart; in colour, a required box has the accent colour with a white ✓, and an excluded one is red with a white ✕ |
| all | read the elements of the screen with a UI test (`XCUIApplication.debugDescription`) | each box has its tag and `不管`, `要有`, or `不要有`, each option its name, its number, and whether it is chosen, and the button `篩選` what is set; and with the cursor in the empty search field each example is one element, with both its text and what it finds, since a `-` may not be read aloud |
| iPhone, iPad | `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large` | every text of the row and of the panels grows, and none is cut off without a way to read it |

## FILTERBAR-16.1 Typing is the system's

With `small`, on an iPhone with the system's Zhuyin keyboard. A new simulator on a Mac in Traditional Chinese has it; elsewhere a UI test adds it in Settings, General, Keyboard, Keyboards.

A UI test types: `typeText` for what is finished, and taps on the keys of the keyboard for the rest. Record.

1. Choose `照片` in the panel `種類`, so that the row says how many photos there are, and enter `-漫畫 `: `1,960 張`.
2. Tap ㄏ, ㄞ, and ˇ, a second apart. The grid, its number of photos, and what is offered beside the field do not change, while the unfinished word is underlined in the field.
3. Choose `海` and tap Return until the word is finished. The row says `480 張`, and the field still has `-漫畫 海`.
4. Tap Return once more. The field has only `海`, the capsule of the tags says `不含漫畫`, and the row still `480 張`.

On the Mac, with `small` and the Zhuyin input method that the system has (`注音`): do 1 to 4 with the keys c, 9, and 3. What is not finished yet stays underlined in the field, and nothing of it is lost or written twice. Only where the Mac has this input method already: adding one changes the settings of its owner, and then the PR names this step under "Not verified".

Then, with the cursor in the search field, and `海邊` in it: ← and → move the cursor and not the selection in the grid, Space writes a space, and Esc does what it does in the system's own search fields. ⌘F puts the cursor back, and ⌥⌘F hides and shows the row, both also from the grid.

## FILTERBAR-17.1 A large library is narrowed down quickly

With `large`, on the Mac and on the iPhone, in the Release configuration, after the first refresh has ended, with the panel closed unless a step opens it. Record.

1. Enter `夜景 角色 京都`, a character each 0.1 seconds, and delete it as fast. Each character is in the field at most 0.1 seconds after its key, and the grid has the result at most 0.5 seconds after the last one.
2. Open each panel, and press an option in it: `照片`, `3 星以上`, the box of `角色`, and `只看沒有標籤的`. The option is marked at most 0.1 seconds after the press, and the result and the numbers are there at most 0.5 seconds after it.
3. With `海邊` in the field, scroll the grid for 10 seconds, with one flick after another. No frame stays for longer than 0.1 seconds.
4. Do 1 again while a refresh runs (⌘R, or pull the grid down).
