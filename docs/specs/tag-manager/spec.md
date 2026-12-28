# Tag manager

## Purpose

How a person arranges the categories and tags of a library with the app: what All Tags shows, their names, the category that each is in, their colours and icons, names that are used more than once, and the pins. What a tag list is, and how a change of it ends, is in `docs/specs/tags/spec.md`; what the photos get is in RECORDS-26.1 and RECORDS-27.1, and what stays restricted in LIBRARY-17.3 and LIBRARY-24.1. What a person only looks at is in `docs/specs/browse/spec.md`.

An item is a category or a tag. A place, the shown photos, and what is restricted are those of `docs/specs/browse/spec.md`, and an item is hidden while BROWSE-28.2 lists it nowhere. Every number counts shown photos. A change is what a person does here that writes the tag list.

Texts on the screen are in Traditional Chinese, as they stand here in code marks. There the restricted items and photos are the 私密 ones.

## Requirements

### Requirement: TAGMANAGER-1.1 All Tags is gone through level by level

WHILE All Tags is shown, the app SHALL list the top-level categories under `分類`, the tags in no category under `不在分類裡的標籤`, and, where a name is used more than once, the line `同名的分類和標籤` with the number of such names (TAGMANAGER-14.1), SHALL show for a category that a person opens there its name, the path of the category that it is in, the line `看照片`, which shows its photos, the categories in it under `子分類`, and the tags in it under `標籤`, each line with its number of photos, SHALL show the photos of a tag that they press, SHALL go back by one step when they ask for it, except that on a Mac, where the list of the categories stays beside the open one, the next one takes the place of the last, and WHEN the open category is gone, SHALL show the next one above it that is there, or else All Tags.

#### Scenario: one level after another

- **WHEN** the tag list has the category `地點` with the tag `大阪` and the category `關西` with the tag `京都`, and the tag `待整理`, `a.png` has `地點|關西|京都`, and `地點` and then `關西` are opened in All Tags on an iPhone
- **THEN** All Tags has `地點` 1 under `分類` and `待整理` 0 under `不在分類裡的標籤`, `地點` has `關西` 1 under `子分類` and `大阪` 0 under `標籤`, and `關西` has `地點` as its path, `看照片` 1, and `京都` 1
- **AND** `京都` shows `a.png`, and going back three times shows `關西`, `地點`, and All Tags

#### Scenario: on a Mac

- **WHEN** `地點` and then `關西` are opened in All Tags on a Mac
- **THEN** `關西` is shown, the line of `地點` has the line of `關西` in it, and going back once shows All Tags

#### Scenario: a category that another device renames

- **WHEN** `關西` is open, another program renames it in the tag list, and the library is refreshed
- **THEN** the app shows `地點`, and All Tags where `地點` was renamed instead

#### Scenario: nothing is there

- **WHEN** the tag list is empty and no photo has a tag, and then the category `地點` is added and opened
- **THEN** All Tags says `還沒有標籤`, and `地點` says `這個分類還沒有標籤`

### Requirement: TAGMANAGER-2.1 What can be done with an item

WHEN a person clicks an item in All Tags, among the pins, or above the photos of a category with the right button, or presses it long, or opens the menu on the page of a category, the app SHALL offer the lines below, in this order.

| Line | For |
|---|---|
| `看照片` | every item |
| `新增標籤…`, `新增子分類…` | a category |
| `釘選到側邊欄`, or `從側邊欄移除` where it is pinned | every item |
| `外觀` | a top-level category |
| `重新命名`, `移到…` | every item |
| `合併到「…」` with a path | every other item of the same name and kind that is not hidden, where neither is in the other |
| `刪除…` | every item |

#### Scenario: the menus

- **WHEN** the tag list has the tags `人物|小明`, `朋友|小明`, and `作品|原神`, and the category `角色|原神`, and the menu is opened on `人物`, `人物|小明`, and `角色|原神`
- **THEN** that of `人物` has every line but the one for merging, with `從側邊欄移除`
- **AND** that of `人物|小明` has `看照片`, `釘選到側邊欄`, `重新命名`, `移到…`, `合併到「朋友 › 小明」`, and `刪除…`
- **AND** that of `角色|原神` has no line for merging, since `作品|原神` is a tag, and not `外觀`

### Requirement: TAGMANAGER-3.1 An item is added to the category that a person chooses

WHEN a person asks for `新增標籤…` (⌘N) or `新增分類…` (⇧⌘N), or for one of the two in the menu of a category, the app SHALL ask for a name, and with a list of all categories for the one that it goes into, SHALL have chosen at first the category of the menu, or the one that is open in All Tags or with its photos, and otherwise none, SHALL say what a tag or a category is for, as it does for the two commands, and WHEN it is saved, SHALL add the item there and show it in All Tags.

| What | Its first choice, which is none | What the app says |
|---|---|---|
| a tag | `不放在分類裡` | `標籤會標在照片上。要分得更細，可以先新增子分類，再把標籤放進去。` |
| a category | `最上層` | `分類像資料夾，裡面放標籤，也可以再放子分類。分類本身不會標在照片上。` |

#### Scenario: a tag in a category

- **WHEN** the tag list has the categories `地點` and `地點|關西`, `地點` is open in All Tags, `新增標籤…` is asked for, `關西` is chosen instead, ` 京都 ` is typed, and it is saved
- **THEN** the list had `不放在分類裡`, `地點`, and `地點 › 關西`, with `地點` chosen, the tag list has the tag `地點|關西|京都`, and `關西` is open with `京都` 0 in it

#### Scenario: a category from the photos

- **WHEN** All Photos is shown, and a category `作品` is added with ⇧⌘N
- **THEN** `最上層` was chosen, and All Tags is shown with `作品` in it

#### Scenario: a tag that only photos have

- **WHEN** the tag list lacks `海邊`, which `a.png` has, and a tag `海邊` is added to no category
- **THEN** the tag list has it, and it is listed once, with 1

### Requirement: TAGMANAGER-4.1 A name that cannot be is refused in words

IF a name that a person has typed, or that an item has where it is to go, cannot be there, THEN the app SHALL say why in the words below, as soon as it is typed or chosen, SHALL keep what was typed, and SHALL save nothing.

| What is wrong | What the text says |
|---|---|
| the name is empty or has only white space | nothing, but it cannot be saved |
| the name has a `|` | `名稱不能有「|」` |
| one is added where the tag list has one of this name and kind | `已經有「地點 › 京都」了` |
| one is added, renamed, or moved to where one of this name and kind is hidden | `已經有「分級 › 限制級」了`, that it is private and not listed for now, and `隱藏私密照片` |
| the tag list has one of this name and of the other kind there | `已經有叫「京都」的標籤`, or `的分類`, and `不能在同一層同名` |

#### Scenario: each kind

- **WHEN** the tag list has the tags `地點|京都` and `分級|限制級`, of which the second is restricted, and the names of the table are typed for a tag in `地點`, for a category in `地點`, and, while restricted photos are hidden, for a tag in `分級`
- **THEN** each is refused with its text, the field still has the name, and the tag list has not changed
- **AND** `京都` can be added to `分級`, though the name is used elsewhere (TAGMANAGER-5.1)
- **AND** while restricted photos are hidden, `分級|普遍級` cannot be renamed to `限制級`, nor `作品|限制級` be moved or dragged to `分級`, with the same text and without a question about merging

#### Scenario: renamed or moved onto the other kind

- **WHEN** the tag list has the category `角色|原神` and the tag `作品|原神`, and the tag is to be moved to `角色`, or the category is to be renamed to `胡桃` beside the tag `角色|胡桃`
- **THEN** both are refused with that text, and where the tag is dragged onto `角色`, the app says it beside what is on the screen

### Requirement: TAGMANAGER-5.1 A name that is used already is told before the change

WHEN an item is to be added, or renamed to another name (TAGS-5.1), and other items of All Tags have that name elsewhere, the app SHALL say before it saves where they are, each with its path, its kind, and its number of photos, six at most and then how many more there are, and that the Finder and other apps take them for the same tag, and SHALL save it only where the person agrees (`仍要新增`, `仍要改名`); and WHEN an item is renamed or moved to where one of the same name and kind is that is not hidden (TAGMANAGER-4.1), SHALL ask whether to merge the two (TAGMANAGER-7.1).

#### Scenario: a name that is used elsewhere

- **WHEN** the tag `作品|原神` has one photo, and a category `原神` is added to `角色`, or `角色|崩壞` is renamed to `原神`
- **THEN** the app asks with `作品 › 原神`, `標籤`, and `1 張`, and has changed nothing
- **AND** where the person does not agree, the name is still in the field, and where they do, the tag list has both

#### Scenario: a name that is used often

- **WHEN** eight categories have a tag `其他`, and a tag of this name is added to a ninth
- **THEN** the text names six of them, and has `還有 2 個`

#### Scenario: another way to write the same name

- **WHEN** the tags `类型|cosplay` and `作品|Cosplay` are there, and `类型|cosplay` is renamed to `Cosplay`
- **THEN** the app renames it without a question

#### Scenario: a name that is there already

- **WHEN** `人物|小明`, which two photos have, is renamed to `阿明` beside the tag `人物|阿明`, or moved to `朋友`, which has a tag `小明`
- **THEN** the app asks as for a merge into `人物 › 阿明`, or `朋友 › 小明`, and where the person agrees, only that one is left, and both photos have it

### Requirement: TAGMANAGER-6.1 A renamed or moved item takes its photos along

WHEN a person gives an item another name, or moves it to a category that they choose from a list or, on a Mac, drag it onto, or to the top level, the app SHALL change it in the tag list and on every photo that has it, SHALL let the page or the photos of it that are open stay open, SHALL say in the form for it how many photos that is (`2 張`), SHALL offer for a move, and mark while it is dragged, none of the categories that it is in directly, that it is itself, or that are in it, and SHALL first put the categories and tags that only photos have into the tag list, where this or another change is about them or what they are in, so that they follow it too.

#### Scenario: a category is renamed

- **WHEN** the tag list has the tag `角色|原神|胡桃`, `a.png` has it and `b.png` has `角色|原神|新角色`, which the tag list lacks, `角色|原神` is pinned and its page is open, and it is renamed to `Genshin`
- **THEN** `Genshin` is open, with `胡桃` 1 and `新角色` 1, its pin is `Genshin` 2, both photos have the new paths, and nothing is called `原神` any more

#### Scenario: a tag is moved

- **WHEN** `地點|京都`, of which the photos are shown, is to be moved, and the tag list has the categories `地點`, `地點|關西`, and `作品`
- **THEN** the form says `1 張`, and has the list `不放在分類裡`, `地點 › 關西`, and `作品`, and once `地點 › 關西` is chosen, the same photos are shown, with that path

#### Scenario: a tag is dragged

- **WHEN** `待整理` is dragged onto `地點` on a Mac, then out of all categories, and the category `地點` is dragged onto `地點|關西`, which is in it
- **THEN** the tag is in `地點`, and then in no category, and the last is not marked, changes nothing, and is not told

#### Scenario: a tag that only photos have

- **WHEN** the tag list lacks `海邊`, which `a.png` has, and it is renamed to `沙灘`, or deleted
- **THEN** `a.png` has `沙灘`, which the tag list has too, or no tag
- **AND** `海邊` can be pinned, and where only `b.png` has the tag `角色|原神|新角色`, and `角色|原神` is deleted, `b.png` has no tag

### Requirement: TAGMANAGER-7.1 Deleting and merging ask first

WHEN a person wants to delete an item or to merge one into another, the app SHALL ask before it changes anything, in a text with what the table says, and that this cannot be undone in the app (`在 App 裡不能還原`).

| What | What the question says |
|---|---|
| a tag is deleted | its name, how many photos lose it (`2 張`), or `目前沒有照片用到`, and that no photo is deleted (`照片本身不會被刪除`) |
| a category is deleted | the same, and how many tags (`3 個標籤`) and categories (`1 個子分類`) go with it, at any depth |
| an item is merged | both paths, how many photos change, and that the first one is gone afterwards |

#### Scenario: a tag is deleted

- **WHEN** `a.png` and `b.png` have `地點|京都`, `a.png` also has `作品|原神`, and `地點|京都` is deleted
- **THEN** the app asks with `京都`, `2 張`, `照片本身不會被刪除`, and `在 App 裡不能還原`
- **AND** nothing has changed where the person does not agree, and where they do, the tag is gone, `a.png` has only `作品|原神`, and `b.png` no tag

#### Scenario: a category is deleted

- **WHEN** `地點` has the tags `大阪`, `關西|京都`, and `關西|奈良`, and `地點` is deleted
- **THEN** the app asks with `3 個標籤` and `1 個子分類`, and `目前沒有照片用到` where no photo has any of them

#### Scenario: a tag is merged

- **WHEN** `人物|小明`, which two photos have, is merged into `朋友|小明`, which one of them has too
- **THEN** the app asks with `人物 › 小明`, `朋友 › 小明`, and `2 張`, and where the person agrees, both photos have `朋友|小明`, once

#### Scenario: categories that cannot be merged

- **WHEN** the category `角色|原神` has the tag `胡桃`, `作品|原神` has a category `胡桃`, and one is merged into the other
- **THEN** the app asks nothing, says that both have a `胡桃` and that a tag and a category `不能在同一層同名`, and changes nothing

### Requirement: TAGMANAGER-8.1 What a change does to private photos is told before

WHEN a change would leave photos that are restricted now without a restricted tag, would restrict others, or would make an item restricted or take it out of a restricted category, the app SHALL say so before it saves, with what the table says, and SHALL ask also where it would not ask otherwise, and SHALL save it only where the person agrees.

| The change, where `分級|限制級` and `私人` are restricted | What the question says |
|---|---|
| `分級|限制級`, or `分級` with it, is deleted, and three photos have it, of which one has `私人|日記` too | `2 張照片不再是私密照片`, and they will show |
| `分級|夜景`, which is restricted too, is merged into `地點|夜景`, which four other photos have | `4 張照片會變成私密照片`, and `地點 › 夜景` with them |
| `人物|家人`, which two photos have, is moved into `私人` | `2 張照片會變成私密照片` |
| `私人|日記` is moved out of `私人` | that it stays private (`仍然是私密的`), and that this is taken off in the settings (`設定`) |
| `分級|限制級` was deleted, and a tag is added there with this name, or `分級|普遍級` renamed to it | `分級 › 限制級` is a private name (`是私密的名稱`) |

#### Scenario: each change

- **WHEN** restricted photos are shown, and each change of the table is asked for
- **THEN** the app asks with the text of its row, and has changed nothing
- **AND** where the person agrees to the first one and then turns `隱藏私密照片` on, the two photos are shown, and the third is not

#### Scenario: a private tag that stays so

- **WHEN** `分級|限制級` is renamed to `R18`
- **THEN** the app renames it without a question, and its photos are hidden once `隱藏私密照片` is on

### Requirement: TAGMANAGER-9.1 Nothing hidden is named, counted, or changed unseen

WHILE restricted photos are hidden, the app SHALL name a hidden item in no list, question, or text of this spec, but for one whose name and place are those that the person gave, SHALL say in each question and each form before it renames, moves, merges, or deletes, whether or not there are any, that photos that are not shown change too (`沒有顯示的照片也會一起改`), and IF something in a category is hidden and that category is renamed, moved, or deleted, or is one of two that are merged, THEN SHALL change nothing and say that `隱藏私密照片` has to be turned off first, without saying what is in it.

#### Scenario: a category with something hidden in it

- **WHEN** restricted photos are hidden, `分級|限制級` is restricted, and `分級` is renamed, moved, merged into another one of its name, or that one into it, or deleted
- **THEN** the app asks nothing, changes nothing, and says that something in `分級` is not shown now and that `隱藏私密照片` has to be turned off, without `限制級` and without a number
- **AND** the same where only a hidden photo has a tag in `分級` that the tag list lacks
- **AND** a tag can still be added to `分級`, and it can be pinned

#### Scenario: hidden namesakes

- **WHEN** restricted photos are hidden, `私人` is restricted and has a tag `小明`, and so has `朋友`, and a tag `小明` is added to `人物`
- **THEN** the app names only `朋友 › 小明`, the list of names that are used more than once lacks `私人 › 小明`, nothing can be merged into it, and no list of categories has `私人`

#### Scenario: photos that are not shown

- **WHEN** restricted photos are hidden, `a.png` has `地點|京都`, and `b.png` has it and a restricted tag, and `地點|京都` is deleted
- **THEN** the question has `1 張` and `沒有顯示的照片也會一起改`, which it also has where no hidden photo has the tag, and neither photo has it afterwards
- **AND** the form for another name or another place of `地點|京都` says both too

#### Scenario: a name that turns out to be private

- **WHEN** restricted photos are hidden, `分級|限制級` is restricted but was deleted, and a tag `限制級` is added to `分級`
- **THEN** the app asks, since `分級 › 限制級` is a private name and will not be listed, and where the person agrees, the tag list has it, and no list of the app

### Requirement: TAGMANAGER-10.1 Only what a person was told is done

WHEN a person saves or agrees to a change, the app SHALL first bring the library up to date, and SHALL ask again, with what is so by then, where its question would now say something else or there was none; IF the library cannot be brought up to date, or an item that the change is about is gone, THEN SHALL say so, SHALL keep what was typed, and SHALL change nothing; and WHEN another library is opened, `隱藏私密照片` is turned on, or an item that is named there is hidden otherwise, SHALL drop each question, form, and text of this spec but that of a change that failed (TAGMANAGER-12.1), and, where the library is still brought up to date then, SHALL make the change that the person agreed to only where nothing is left to ask or to say.

#### Scenario: a photo that gets the tag meanwhile

- **WHEN** the app asks whether to delete `地點|京都`, with `1 張`, another program gives `b.png` the tag, and the person agrees
- **THEN** the app asks again with `2 張`, has changed nothing, and deletes it once they agree to that

#### Scenario: an item that another device deletes

- **WHEN** `親人` is typed as the new name of `人物|家人`, another program deletes that tag from the tag list and the photos, and the person saves
- **THEN** the app says that `家人` is not in the tag list any more (`已經不在標籤清單裡`), still has `親人` in the field, and has not changed the tag list
- **AND** where it is the category chosen for a new tag that is gone, the app says the same of it, and saves the tag once another one is chosen
- **AND** where the app asks whether to delete an item that is gone by then, it says so and asks nothing more

#### Scenario: a refresh while a name is typed

- **WHEN** a name is typed for a new tag in `地點`, another program adds the category `作品`, and a refresh ends
- **THEN** the name and `地點` are still there, and `作品` can be chosen

#### Scenario: a file that is not downloaded

- **WHEN** a log, or another version of the tag file of `旅行`, arrives that is not downloaded and cannot be fetched, and a tag is added
- **THEN** the app says that this file is not downloaded, with `連上網路`, the name is still in the field, and the tag list has not changed
- **AND** once it can be fetched, the tag can be saved

#### Scenario: hidden, or another library

- **WHEN** the app asks whether to delete `分級|限制級`, which is restricted, or `分級`, or whether to add `人物|小明`, since there is `私人|小明`, or a name is typed for one of them, or for a new tag in `私人` or in `人物`, and `隱藏私密照片` is turned on, or another library is opened
- **THEN** neither the question nor the form is there any more, and nothing has changed
- **AND** the same where the person has agreed, the library is still being brought up to date, and the app would ask again
- **AND** a text that names `限制級`, such as that it is not in the tag list any more, is gone too

### Requirement: TAGMANAGER-11.1 A change is saved while a person goes on

WHILE a change is saved, the app SHALL go on to do what a person asks for in other places, SHALL offer no other change, SHALL let nothing be typed into the form that is saved, SHALL show, once it has taken more than half a second, `正在更改標籤`, with the numbers of photos that are done and that there are (RECORDS-47.1) while `隱藏私密照片` is off, and WHEN it is saved, SHALL show it in every list, number, and place at one moment, without waiting for a refresh, and SHALL take nothing from a refresh that began before, but refresh once more. A change of a photo (EDITING-1.1) that is not saved by then, or that comes from a line which was still on the screen, the app SHALL show and save as if it had been saved before the change of the tags, and where the field for a tag has an old name that no other tag has, SHALL put the new one there, or nothing where the tag was deleted.

#### Scenario: a change that takes long

- **WHEN** another program holds the settings while `地點|京都`, which `a.png` and `b.png` have, is renamed to `Kyoto`, and half a second goes by
- **THEN** the app shows `正在更改標籤`, still has `京都` 2, shows All Photos when it is asked to, and offers only `看照片` in the menu of an item, and neither ⌘N nor ⇧⌘N
- **AND** once the file is let go, `Kyoto` 2 is there and `京都` is not, no list ever had both or `Kyoto` with another number, and nothing says any more that something is saved

#### Scenario: a refresh that began before

- **WHEN** a refresh is held by the drive after it has read the photos, `地點|京都` is renamed to `Kyoto`, and the refresh ends
- **THEN** `Kyoto` has its photos before the refresh ends, and at no moment after that is there `京都`

#### Scenario: a photo that waits for its tag

- **WHEN** `b.jpg` is not downloaded and has no record, the person gives it the tag `地點|京都` (EDITING-10.1), this is renamed to `Kyoto`, moved, merged into `城市|京都`, or deleted, or its category is renamed, and the photo arrives
- **THEN** its details have what became of the tag, or no tag, before it arrives, and so has its record afterwards, and `地點|京都` is nowhere
- **AND** where the tag was moved into `私人`, which is restricted, the photo is hidden once `隱藏私密照片` is on, also before it arrives

#### Scenario: a photo that is changed meanwhile

- **WHEN** `地點|京都` is renamed to `Kyoto`, and while that is saved the person takes `京都` off `a.png`, picks it for `c.png`, and types `京都` in the field for a tag of `d.png`
- **THEN** once it is saved, `a.png` has no tag, `c.png` has `地點|Kyoto`, the field has `Kyoto`, and Return gives `d.png` that tag
- **AND** where the tag was deleted instead, neither photo has a tag, the field is empty, and a press on `京都` in a tree that is still open gives no photo a tag

#### Scenario: how far it is

- **WHEN** a tag of two photos in two folders is deleted, and another program reads the tag file of the second one for a while
- **THEN** the text has `1／2`, and no number where restricted photos are hidden

### Requirement: TAGMANAGER-12.1 What was not changed is told

IF a change that was begun cannot be saved, THEN the app SHALL try it by itself once more after a second, twice at most, where another program held a file, and otherwise say that it is not finished (`標籤還沒有改好`), with the name of the library and the reason in the words of BROWSE-26.2, which name a file only as far as BROWSE-28.2 lets them at each moment, also where another library is open by then, SHALL refresh the library, and, once that has ended, offer to try again while this library is open, until the change is saved, also by a refresh (TAGMANAGER-13.1), or the person begins another one; IF a tag file cannot be read (RECORDS-5.1), THEN SHALL say after the change that the photos of that file did not get it, with the name of the file as far as BROWSE-28.2 lets it; and SHALL tell of a change that failed after a change of a photo that is not saved (EDITING-11.1) and before a refresh that failed, SHALL save both with one try, and SHALL take away each other text of this spec once the person goes to another place, turns `隱藏私密照片` on or off, or begins another change.

#### Scenario: a file that cannot be written

- **WHEN** the tag file of `旅行` cannot be replaced, `地點|京都`, which `a.png` and `旅行/b.png` have, is renamed to `Kyoto`, and the refresh after it has ended
- **THEN** the app says `標籤還沒有改好` with `旅遊`, the name of the library, and offers to try again
- **AND** once the file can be written and the person tries again, or the library is refreshed, both photos have `地點|Kyoto`, and the text is gone
- **AND** where the folder is `秘密`, and its only photo has a restricted tag too, the text names `秘密/_photocase.json`, and not any more once restricted photos are hidden

#### Scenario: a photo's change fails too

- **WHEN** the same change has failed, and the person gives `旅行/b.png` 4 stars
- **THEN** the app says `還沒有存好` with `b.png`, and once the file can be written and the person tries again, the photo has `地點|Kyoto` and 4 stars, and neither text is there

#### Scenario: another library is open

- **WHEN** the same change fails after the library `乙` was opened
- **THEN** the app shows the photos of `乙`, and says `標籤還沒有改好` with the name of the other library

#### Scenario: a tag file that cannot be read

- **WHEN** `旅行/_photocase.json` holds `not json`, `旅行/b.png` is there, `a.png` has `地點|京都`, and this is renamed to `Kyoto`
- **THEN** `a.png` has `地點|Kyoto`, the file still holds `not json`, and the app names `旅行/_photocase.json` and says that the photos there were not changed (`沒有改到`)
- **AND** it does not name the file where the library restricts a tag and restricted photos are hidden

#### Scenario: a text that has been read

- **WHEN** the app says that a tag cannot be dragged to where a category has its name, and the person goes to All Photos
- **THEN** the text is gone

#### Scenario: another program has the file for a moment

- **WHEN** a change ends once with `CocoaError.fileLocking`
- **THEN** it is saved a second later, and the app has said nothing

### Requirement: TAGMANAGER-13.1 A change that was cut off, or that another device undid

WHEN a library is refreshed after a change that was cut off, the app SHALL give the photos what they were to get, with nobody asking for it, and, where the tag list still has the old name, SHALL let the person make the same change again, which ends as if it had not been cut off; WHEN a refresh brings back an item that the person renamed, moved, merged, or deleted since the library was opened, SHALL say that it is there again (`又出現了`), with its path, and nothing of one that is hidden; and WHILE the library lacks its settings or its tag list (BROWSE-38.2), SHALL hide after each change what its logs restrict.

#### Scenario: the app quits in the middle

- **WHEN** `人物|家人`, which `a.png` and `旅行/b.png` have, is renamed to `親人` while the tag file of `旅行` cannot be replaced, and the app is started again once it can be
- **THEN** both photos have `人物|親人`, and `家人` is nowhere

#### Scenario: the app quits before the tag list is written

- **WHEN** the same happens while the tag list cannot be replaced
- **THEN** both photos have `人物|親人`, `家人` 0 is still in All Tags, and once `家人` is renamed to `親人` again, and the person agrees to merge the two, only `親人` 2 is there

#### Scenario: another device's tag list

- **WHEN** `人物|家人` is renamed to `親人`, and the drive brings a tag list that still has `人物|家人` beside `人物|親人`
- **THEN** the app lists both, and says that `人物 › 家人` is there again
- **AND** it says nothing where the person added a tag `家人` to `人物` again, or where `人物|家人` is restricted and restricted photos are hidden

#### Scenario: a library that has no settings, or lost its tag list

- **WHEN** a library is opened without `_photocase/settings.json` or `_photocase/tag-list.json` (BROWSE-38.2), a log of it restricts the tag of `b.png`, restricted photos are hidden, and the category `地點` is added, or `人物|家人` renamed or deleted
- **THEN** `b.png` is shown at no moment, the tag list has the change, and the library opens the next time without a question about the tag list

### Requirement: TAGMANAGER-14.1 Names that are used more than once are listed

WHEN a person opens `同名的分類和標籤` in All Tags, the app SHALL list each name that several of its items have (TAGS-5.1), in the order of All Tags, with the path, the kind, and the number of photos of each of them, SHALL say that such items can be merged where they are the same thing (`合併成一個`), and left where they are not, and SHALL offer on each what TAGMANAGER-2.1 says, with the items that it can be merged into.

#### Scenario: two groups

- **WHEN** the tag list has the tags `人物|小明`, `朋友|小明`, `作品|原神`, and `類型|cosplay`, the category `角色|原神`, and `a.png` has a tag `Cosplay` in no category, which the tag list lacks
- **THEN** All Tags has `同名的分類和標籤` 3, and the groups are `人物 › 小明` with `朋友 › 小明`, then `作品 › 原神` with `角色 › 原神`, of which one is `標籤` and the other `分類`, and then `類型 › cosplay` with `Cosplay`
- **AND** once `人物|小明` is merged into `朋友|小明`, that group is gone, and the list of the others is still shown

#### Scenario: none

- **WHEN** no name is used more than once any more
- **THEN** All Tags does not have the line, and the list, where it is open, says `沒有同名的分類或標籤`

### Requirement: TAGMANAGER-15.1 An item is pinned, and pins are put in order

WHEN a person pins an item, the app SHALL put it after the other pins, WHEN they take one off, SHALL take away only the pin, and WHEN they drag one before another on a Mac, or to the end, SHALL put it there; and the pins that are hidden meanwhile SHALL stay pinned, each after the pin that it came after.

#### Scenario: pinning

- **WHEN** no pins were ever set, the top-level categories are `地點` and `作品`, and `作品|原神` is pinned, and then `地點` is taken off
- **THEN** the pins are `地點`, `作品`, `原神`, and then `作品`, `原神`, and no item has changed
- **AND** once the last pin is taken off, the sidebar has no section `釘選`, also when the library is opened again

#### Scenario: another order

- **WHEN** the pins are `地點`, `分級|限制級`, `作品`, and `人物`, `分級|限制級` is restricted, restricted photos are hidden, and `人物` is dragged before `地點`, and then `地點` to the end
- **THEN** the sidebar has `人物`, `地點`, `作品`, and then `人物`, `作品`, `地點`
- **AND** with restricted photos shown, `人物`, `作品`, `地點`, and `限制級`

### Requirement: TAGMANAGER-16.1 A top-level category has a colour and an icon to choose

WHEN a person opens `外觀` on a top-level category, the app SHALL offer the colours and the icons below, with the ones that it has marked, and SHALL give it the one that they choose, and that colour to everything in it, and leave the other as it was.

| | |
|---|---|
| colours | `藍`, `紫`, `粉紅`, `紅`, `橘`, `黃`, `綠`, `薄荷`, `藍綠`, `青`, `靛`, `棕`, `灰`, which are `blue`, `purple`, `pink`, `red`, `orange`, `yellow`, `green`, `mint`, `teal`, `cyan`, `indigo`, `brown`, and `gray` in the tag list |
| icons | `tag.fill`, `square.stack.fill`, `books.vertical.fill`, `theatermasks.fill`, `paintbrush.pointed.fill`, `person.fill`, `person.2.fill`, `tshirt.fill`, `sparkles`, `exclamationmark.shield.fill`, `mappin.and.ellipse`, `mountain.2.fill`, `figure.walk`, `leaf.fill`, `star.fill`, `heart.fill`, `camera.fill`, `film.fill`, `gamecontroller.fill`, `music.note`, `pawprint.fill`, `fork.knife`, `car.fill`, `house.fill`, `calendar` |

#### Scenario: a colour

- **WHEN** `地點` has the icon `leaf.fill` and no colour, its tag `京都` is pinned, and `紅` is chosen for `地點`
- **THEN** the tag list has the colour `red` and the icon `leaf.fill`, both are marked in the menu, and the lines of `地點` and `京都` have the colour
- **AND** the category `地點|關西` has no such menu

### Requirement: TAGMANAGER-17.2 (manual) Arranging with every kind of input

The app SHALL show and take what this spec says in the ways of the table, SHALL let the person do each of it by touch, by pointer, and by keyboard alone, SHALL let every text grow with the size that they have set, SHALL name each line, button, colour, and icon for assistive technology, and SHALL keep a name that is typed above the keyboard of the screen.

| Where | How |
|---|---|
| iPhone, iPad, and a narrow window | All Tags is a list of which each level slides in, as in the system's settings; a swipe on a line offers to delete and to rename it, and pressing it long its menu |
| Mac | the categories as a tree at the left, and at the right the tags of the open one as a table with the columns `標籤` and `照片`; Return, or `重新命名`, makes the name a field in its line, with what the form for it says beside it, where Return saves it and Esc leaves it as it was; ⌫ deletes; a double click shows the photos; an item is dragged onto a category, or onto `不在分類裡`, and a pin between two others; ⌘ and ⇧ select several tags of the table, which ⌫, the menu on one of them, and dragging one of them are then about (TAGMANAGER-20.1), while Return, and a double click that leaves several selected, do nothing |
| all | one button with `新增標籤…` and `新增分類…` beside the heading or in the toolbar, both also in the menu bar, and none at the end of a list; the page of a category has a button for its menu and one that pins it or takes it off |

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/tag-manager.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each holds

### Requirement: TAGMANAGER-18.1 A Mac shows the numbers of the open category

WHILE a category is open in All Tags on a Mac, the app SHALL show under its name, in place of its path alone and of the number at `看照片`, one line with the path of the category that it is in, where it is in one, the number of the tags directly in it (`2 個標籤`), that of the categories directly in it (`1 個子分類`), where there are any, and that of its photos (`3 張照片`), with ` · ` between them, none of which counts what is hidden.

#### Scenario: a category in another one, and an empty one

- **WHEN** the tag list has the tags `地點|關西|京都`, `地點|關西|大阪`, and `地點|關西|奈良|公園`, and the category `作品`, a photo has the first two of these tags, one has the second, and one the third, and `地點 › 關西`, `地點`, and `作品` are opened
- **THEN** the lines are `地點 · 2 個標籤 · 1 個子分類 · 3 張照片`, `0 個標籤 · 1 個子分類 · 3 張照片`, and `0 個標籤 · 0 張照片`

#### Scenario: something hidden in it

- **WHEN** restricted photos are hidden, `分級` has the tags `普遍級` and `限制級` and the category `私人`, the last two are restricted, `a.png` has `分級|普遍級`, and `b.png` has `分級|限制級`
- **THEN** the line of `分級` is `1 個標籤 · 1 張照片`

### Requirement: TAGMANAGER-19.1 A Mac marks the tags whose name is used elsewhere

WHILE the tags of a category, or those in no category, are listed on a Mac, the app SHALL mark each one whose name another item has too (TAGS-5.1), and SHALL say at the mark, under the resting pointer, where, with the paths of the first three in the order of All Tags, as in `其他地方也有「小明」：朋友 › 小明`, and to assistive technology `有同名的分類或標籤`, none of which names or counts what is hidden.

#### Scenario: tags with and without namesakes

- **WHEN** the tag list has the tags `人物|小明`, `人物|小華`, `朋友|小明`, and `Cosplay`, and the category `類型|cosplay`
- **THEN** of the tags of `人物` only `小明` is marked, with `其他地方也有「小明」：朋友 › 小明`, and so is `Cosplay`, with `其他地方也有「Cosplay」：類型 › cosplay`

#### Scenario: more than three, and a hidden one

- **WHEN** `小明` is in `人物`, `朋友`, `同學`, `家人`, and `鄰居`, `人物|小華` has the name of `私人|小華` in the restricted category `私人`, and `人物|小美` that of `家教|小美`, which only a restricted photo has
- **THEN** the mark at `人物 › 小明` names those in `朋友`, `同學`, and `家人`, joined by `、`
- **AND** `人物 › 小華` and `人物 › 小美` are marked while restricted photos are shown, and not once they are hidden

### Requirement: TAGMANAGER-20.1 Several tags are deleted or moved at once

WHILE several tags are selected on a Mac, the app SHALL offer in the menu on them only to delete them, with their number (`刪除 3 個標籤…`). WHEN a person deletes them, or drags them onto a category or out of all of them, the app SHALL do that to all of them, in the order in which the table has them, in one change, which has one line in the log and is shown at one moment, and SHALL move only those that are not in that category directly. It SHALL ask once before it where TAGMANAGER-5.1, TAGMANAGER-7.1, or TAGMANAGER-8.1 lets it ask about one of them, or about all of them together, and say what these and TAGMANAGER-9.1 say, as the table has it. IF one of them cannot be there (TAGMANAGER-4.1), or is gone (TAGMANAGER-10.1), THEN the app SHALL say why, and change none of them.

| What the question has | Of which |
|---|---|
| names, six at most and then how many more there are | the tags that are deleted, or that become private or stay so, and of those that are merged with a tag that is there, both paths |
| numbers, in each of which a photo counts once | the photos that have a tag which is deleted or merged, those that have no restricted tag any more after the whole change, and those that have one only then |

#### Scenario: three tags are deleted

- **WHEN** `a.png` has `地點|京都` and `地點|大阪`, `b.png` has `地點|大阪` and `作品|原神`, `地點|奈良` has no photo, and the three tags of `地點` are selected and deleted
- **THEN** the menu had only `刪除 3 個標籤…`, and the app asks once, with `刪除 3 個標籤`, `京都`, `大阪`, and `奈良` in this order, whichever was selected first, `2 張`, `照片本身不會被刪除`, and `在 App 裡不能還原`, and has changed nothing
- **AND** where the person agrees, `地點` has no tag at the moment at which the first one is gone, `a.png` has no tag, `b.png` has `作品|原神`, and the log has one line more

#### Scenario: private tags among them

- **WHEN** `分級|限制級` and `分級|R15` are restricted, `a.png` has both, `b.png` has `分級|R15`, `c.png` has `分級|限制級` and the restricted tag `私人|日記`, and the two tags of `分級` are deleted
- **THEN** the app asks with `3 張`, which lose a tag, and `2 張照片不再是私密照片`, though without either tag alone `a.png` would still be private
- **AND** where `隱藏私密照片` is turned on instead of an answer, the question is gone, and nothing has changed

#### Scenario: several tags are dragged

- **WHEN** `人物|小明`, `人物|小華`, and `人物|小美` are dragged onto `朋友`, which has no tag
- **THEN** the app moves them without a question, and the photos of each have its new path, also where the tag list lacks one that a photo has
- **AND** where `小明` and `待整理`, which are in no category, and nothing else are dragged out of all categories, that is not marked and changes nothing

#### Scenario: dragged into a private category

- **WHEN** `d.png` has `人物|小明` and `人物|小華`, `e.png` has `人物|小華`, and both tags are dragged onto `私人`, which is restricted
- **THEN** the app asks with `2 張照片會變成私密照片`, and has changed nothing
- **AND** where the person agrees, and drags both out of `私人` again, it asks with `仍然是私密的` and `設定`

#### Scenario: one that is there already

- **WHEN** `人物|小明`, which two photos have, and `人物|小華` are dragged onto `朋友`, which has a tag `小明`
- **THEN** the app asks with `人物 › 小明`, `朋友 › 小明`, `2 張`, and `在 App 裡不能還原`, without `人物 › 小華`, and where the person agrees, `朋友` has `小明` and `小華` once each, and `人物` has neither
- **AND** where eight tags are dragged onto a category that has the same eight, the question has the paths of six of them, and `還有 2 個`
- **AND** where `朋友` has a category `小明` instead, the app says `不能在同一層同名`, and neither tag is moved

#### Scenario: while private photos are hidden

- **WHEN** restricted photos are hidden, and two tags that two shown photos and a hidden one have are deleted
- **THEN** the question has `2 張` and `沒有顯示的照片也會一起改`

#### Scenario: one that is gone meanwhile

- **WHEN** the app asks whether to delete `地點|京都` and `地點|大阪`, another program deletes `地點|大阪`, and the person agrees
- **THEN** the app says that `大阪` is not in the tag list any more (`已經不在標籤清單裡`), and `京都` is still there

### Requirement: TAGMANAGER-21.1 A name from a file stays in one line

WHERE the name of an item has line breaks, other control characters, or characters that turn the direction of the text beside them (U+202A to U+202E, and U+2066 to U+2069), as a file that another program wrote can have, the app SHALL show a space in the place of each run of them, and none at the beginning and the end, in every list, menu, form, question, and text of this spec, SHALL have the name as it is shown in the field for another name, so that saving it there takes them out, and SHALL otherwise leave it as it is in the library's files. What real names have, such as the marks of Arabic and Hebrew (U+061C, U+200E, U+200F) and the characters that join letters or emoji, SHALL be shown as it is.

#### Scenario: a name with a line break

- **WHEN** the tag list has the category `地點` with a tag that is called `京`, a line break, U+202E, and `都`, which `a.png` has, and `地點` is open
- **THEN** the table has the tag as `京 都`, and so have the question before it is deleted, the form for another place, and the mark at another tag of that name, none of which has U+202E or a line break in the name
- **AND** the tag list and `a.png` have the name as it was
- **AND** once the person chooses `重新命名`, the field has `京 都`, and Return gives the tag and the photo this name

#### Scenario: a name in Hebrew, in Persian, and an emoji

- **WHEN** a tag is called `א`, U+200F, and `-ב`, or `می`, U+200C, and `خواهم`, or two emoji that U+200D joins, and the person chooses `重新命名` and then Return
- **THEN** the table and the field have the name as it is, and the tag list is as it was
