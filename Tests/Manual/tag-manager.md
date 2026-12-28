# Manual checks: tag manager

Steps for the requirement of `docs/specs/tag-manager/spec.md` that is marked `(manual)`. An agent can do all of them but the last two. `Tests/Manual/browse.md` says what is needed before, how to build and install the app, and how fingers are played and recorded. Keep the recordings and the screenshots outside the repository, and name them in the PR.

Make the library with its tags, in a new folder outside every cloud drive, and one more for each device, since the steps change it:

```
swift Tests/Manual/make-library.swift <folder>/tagged 2000 tags
```

It has five categories and 22 tags, `地點` and `人物` are pinned, and `分級|限制級` is restricted.

## TAGMANAGER-17.2 Arranging with every kind of input

Record each part. After each step the change is in `_photocase/tag-list.json`, or, where the step says so, it is not.

On the iPhone, on the iPad, and on the iPad in a window as narrow as an iPhone:

| Do | See |
|---|---|
| open `所有標籤`, `地點`, and `京都`, and swipe back from the left edge twice | each level slides in and out, as in Settings, and the list is where it was |
| tap the button for adding, beside the heading or in the toolbar, and choose `新增標籤…` | the field has the focus, the keyboard leaves it, the button that saves, and the text about a wrong name in sight, and `地點` is chosen |
| scroll to the end of the list | there is no button for adding |
| swipe a tag to the left | `刪除…` and `重新命名`; the first asks before it deletes, also after a full swipe |
| press a category long | the lines of TAGMANAGER-2.1 |
| on the page of a category, press the button that pins it | it is among the pins, and the button now takes it off |
| choose `外觀` | the colours and icons, the present ones marked, and each with its name in `XCUIApplication.debugDescription` |
| `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`, and do the second step again | every text can be read to its end |

On the Mac, each once with the pointer and once with the keyboard alone (Full Keyboard Access is not needed to reach a list, a field, or a button):

| Do | See |
|---|---|
| open `所有標籤` | the categories at the left as a tree, the tags of the open one at the right in a table with `標籤` and `照片` |
| open a category in another one, with tags and a category in it | under its name one line, such as `地點 · 2 個標籤 · 1 個子分類 · 3 張照片` (TAGMANAGER-18.1), and beside it a button that says only `看照片` |
| give a tag the name of one in another category, and rest the pointer on the mark beside it | the mark is two squares, one on the other, and says where the other one is (TAGMANAGER-19.1). In the elements of the screen it is called `有同名的分類或標籤`. No category at the left has one |
| select a tag and press Return, type a name, and press Esc | the name is a field in its line, with how many photos change beside it, and is as it was afterwards. Nothing was saved |
| the same, and press Return at the end | the tag has the new name and is still selected |
| the same with the name of a neighbour | the question about merging, and with Esc the field again, with the name |
| select a tag and press ⌫ | the question. With Esc nothing has changed |
| double-click a tag | its photos, and ⌘[ goes back |
| drag a tag onto a category at the left, and then onto `不在分類裡` | the target is marked while the tag is over it, and the tag is there |
| select three tags of a category with ⌘, and again with ⇧; choose the only line in the menu on one of them, and press Esc; press ⌫, and Esc; press Return | the line is `刪除 3 個標籤…`, and it and ⌫ ask about all three (TAGMANAGER-20.1). Return begins no field. Nothing has changed, and the three are still selected |
| while the three are selected, open the menu on another tag, and press Esc | the menu of that one tag |
| select the three again, drag a tag that is not one of them onto a category at the left, select the three once more, and drag one of them there | the first goes alone, and the three are still where they were; then all three are there after one drag |
| drag a category onto another one, and onto one that is in it | it is in the first, and the second is not marked and changes nothing |
| drag the second pin in the sidebar above the first | a line shows where it goes, and it is there. Nothing but a pin can be dropped between them |
| press ⌘N and ⇧⌘N at All Photos, and read the menu bar | the form, and both lines with their keys |
| make the window as narrow as it gets | the categories and the tags can still both be reached |
| rename a tag of 100 photos while a refresh runs, and scroll meanwhile | nothing stands still, and the name changes at one moment everywhere |

For a person: drag with a finger on a real iPad, and listen to one page of All Tags and the form for a new tag with VoiceOver on a phone.
