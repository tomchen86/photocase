# Manual checks: editing

Steps for the requirement of `docs/specs/editing/spec.md` that is marked `(manual)`. An agent can do all of them but what the last section says. What `Tests/Manual/browse.md` says under "Before" holds here too. Use the library that `Tests/Manual/make-viewer-library.sh` makes, on each device, sorted by filename, with the tags `地點|京都` and `地點|大阪` added to its tag list. After each step read the record in the tag file of the photo's folder: the file is what counts, not the screen.

## EDITING-14.1 Editing with every kind of input

| On | Do | See |
|---|---|---|
| iPhone, iPad | open `10.png` and its details; tap the fourth star; type `大` in the field for a tag, and tap `大阪`; tap the title, type `清水寺`, and press Return | the record has 4 stars, the tag, and the title |
| iPhone, iPad | tap each field, the source last | while the keyboard is there, the field and the line in which the person types are above it, and so are the tags that are offered |
| iPhone | write 30 lines into the description | the last one stays above the keyboard; the details can be scrolled to every other row |
| iPad with a keyboard, Mac | without a touch or the pointer: open `11.png` with ⌘↓, its details with ⌘I, go through them with Tab, write a title, add a tag with ↓ and Return, press Esc, then ⌥3, then → | each field shows that the keyboard is in it; the record has the title, the tag, and 3 stars; `12.png` is open |
| Mac | type `é` and `標籤` with the input methods of these languages, with ⌥ and with Return to accept what they offer | the text is as typed; the Return that accepts neither leaves the field nor adds a tag |
| iPhone, iPad | with the input method for Zhuyin, type a tag and accept it with Return | the same |
| all | with the input method for Zhuyin, type a title, stop for four seconds in the middle of a word, before a character is chosen, and go on | what was typed of the word is still there and goes on, and the record never had its signs (ㄑㄧㄥ) |
| Mac | type a title, and press the button beside the photo that goes to the next one | the next photo is open, and the record has the title |
| all | open `從標籤清單選擇`, press `地點`, `京都`, `京都` | the category only opens; the tag is there, and gone again |
| iPhone | open `從標籤清單選擇` for `10.png`, delete that file with the shell, go to the home screen, and come back | the tree is closed, `11.png` is open, and it has no tag |
| iPhone, iPad | `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`, and open the details | every field and every text can be read to its end, if need be by scrolling, and changed |
| Mac | without the pointer: select `10.png` and `11.png` in the grid, open the menu `照片` of the menu bar with ⌃F2, and choose `設為私密`; look at the menu again; then the same with `12.png` open | both records have the tag `私密`, and the line is `取消私密` now; the record of `12.png` has it too |
| Mac | with `隱藏私密照片` off, in a library in which nothing is private: click `10.png` with the right button and choose `設為私密`, the last line; then press the button beside the text | the whole text can be read without a click, it covers no photo that can be clicked, and it has no warning sign, since nothing is wrong; the button is `隱藏私密照片`, and with it the photo goes and the text is another one, without that sign too |
| iPhone, iPad | the same with a long press, in the grid and on the open photo | the same; the line is not red, since nothing is deleted |
| all | read the elements of the screen with a UI test | the rating is one element with a value, such as `4 顆星`, that can be raised and lowered (`adjust`); each field has its name; the button that takes a tag off names the tag |

**Leaving the app.** On the iPhone, type a title, and press the home button within a second. Wait five seconds without opening the app again: the record has the title. The log of the simulator (`xcrun simctl spawn <udid> log stream`) shows that the app asked for the time before it was suspended.

**A large library.** With `large` of `Tests/Manual/make-library.swift`, on the Mac and on the iPhone, with the details open: record, and give ten photos a rating with ⌥3 and →, one every second (on the iPhone tap a star and swipe). Press ⌘R, or pull the grid down, before the first. In the frames each star is there at most 0.1 seconds after the press, the next photo follows as quickly as without a rating, and after the refresh all ten records have their rating.

## EDITING-20.1 The heart for everybody

Use the same library. `10.png` is a photo, `11.png` one whose lower left corner is white (`sips -c 200 200 --padColor FFFFFF` makes one of any photo), and one of the videos is in the same grid. Take a screenshot of each.

| On | Do | See |
|---|---|---|
| Mac | click `10.png` once, and press `.`; then the same with `11.png` and with the video | at the lower left of each thumbnail a small white heart, on the white corner too, which does not touch the mark of the video; the sidebar has `喜好項目` 3 right after `全部照片` |
| Mac | open `10.png`, look at the bar, and press the heart there, twice | the button is right after `分享…`; the heart is filled, then an outline, then filled again, each time at once |
| Mac | open the menu `照片` with ⌃F2 | the line is `從喜好項目中移除` with the key `.`, and `加入喜好項目` for a photo without a heart |
| Mac | click into the search field, type `a.b`, and press Return; then the same in the field for the title of an open photo | the text has its `.`, and no photo has got or lost a heart |
| Mac, where the system's French keyboard is there already: its `.` is ⇧ with the key that has `,` on a US keyboard | in the same two fields, type `a.b`; then hold ⇧ and this key for two seconds on a selected photo without a heart | the text has its `.`, and no photo has got or lost a heart; then the heart comes once, and stays |
| Mac, and an iPad with a keyboard, where the system's Zhuyin input method (`注音`) is there already | in the same two fields, type `狗` with the keys e, `.`, and 3, and accept it with Return | the text has the word, and no photo has got or lost a heart |
| Mac, and an iPad with a keyboard | select a photo without a heart, hold `.` for two seconds, and press it once more | the heart comes as the key goes down and stays; the second press takes it away; the log of the day has two new lines |
| iPhone, iPad | press `10.png` for 0.7 seconds; then choose `選取`, tap two photos, and press one of them for 0.7 seconds | the menu has `從喜好項目中移除` right after `分享…`, and then `加入喜好項目` for the two |
| iPhone, iPad | open `11.png`, and tap the heart below it, left of `資訊` | it is filled at once, and the photo stays open |
| iPad with a keyboard | hold ⌘, and look at the list; then press `.` on a selected photo | the list has the command; the photo has a heart |
| iPhone, iPad, Mac | make the thumbnails as small as they go, and select the photos with a heart | each heart is still there, on an iPhone and an iPad beside the tick |
| all | read the elements of the screen with a UI test | the thumbnail of `10.png` says that it is one of the `喜好項目`; the button of the open photo has the name of the command, and says whether it is on |

**A large library.** With `large` of `Tests/Manual/make-library.swift`, on the Mac and on the iPhone: record, and give ten photos of the grid a heart, one every second (on the Mac with → and `.`, on the iPhone open the first, tap the heart, and swipe). Then select 1,000 photos, and choose `加入喜好項目`. In the frames each heart, and the number beside `喜好項目`, is there at most 0.1 seconds after the press (EDITING-14.1), and the next photo follows as quickly as without a heart. After a refresh every record has its heart. Once `喜好項目` is shown and one heart is taken away there, its photo is gone as quickly.

## What a person does

With VoiceOver on a phone, once: change the rating by swiping up and down, add a tag, and write a title. The simulator has no VoiceOver.
