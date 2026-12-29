# Filter bar

## Purpose

How a person narrows down the photos of a place with the app: the row of capsules above the grid, the panel that each of them opens, and the search field. What a search text and a filter find, and the numbers beside the options, are in `docs/specs/search/spec.md`; this one says what the app makes of them. Places, the shown photos, the grid, All Tags, and hiding are in `docs/specs/browse/spec.md`, whose words hold here too, and texts on the screen stand in code marks.

The conditions are what a person sets in the panels: kinds and formats, a lowest rating, tags that are required or excluded, and untagged only. A tag here can be a category, which stands for every tag inside it. The search text is an expression (SEARCH-1.1). It is plain where it has words only, with or without a `-`, and otherwise it has signs (SEARCH-20.1). The result is those photos of the place that both the search text and the conditions find.

## Requirements

### Requirement: FILTERBAR-1.2 The grid has the result

WHILE a search text is entered or a condition is set, the app SHALL have in the grid of each place only the photos that the search text finds (SEARCH-1.1) and the conditions find (SEARCH-15.1), and nothing of what is inside the place (BROWSE-10.2), SHALL have no photo selected that is not there, SHALL leave the numbers of the sidebar and of All Tags as they are, SHALL keep the search text and the conditions when a person goes to another place, but in a narrow window apply the search text only in `搜尋` (FILTERBAR-26.1), and SHALL write them nowhere, and have none after another library is opened or the app is started again.

#### Scenario: in one place, and in another

- **WHEN** `旅行/a.png` has the title `海邊` and the rating 5, `旅行/京都/b.png` the title `海邊` and the rating 1, `旅行/c.png` the title `山` and the rating 5, and `d.png` the title `海邊` and the rating 5, `旅行` is shown, `海邊` is entered, and then `3 星以上` is chosen
- **THEN** the grid has `a.png` and `b.png`, without the folder `京都` above them, and then only `a.png`
- **AND** All Photos has `旅行/a.png` and `d.png`, and `旅行` again only `a.png`, while the sidebar has the numbers of before
- **AND** once the search text and the condition are gone, `旅行` has its three photos, with `京都` above them

#### Scenario: a selected photo

- **WHEN** `山.png` is selected on a Mac, `海邊` is entered, which does not find it, and Space is pressed in the grid
- **THEN** no photo is selected, and none is opened

#### Scenario: another library, and a restart

- **WHEN** a search text is entered, a tag is required, and another library is opened, or the app is started again
- **THEN** the search field is empty, no condition is set, and the grid has every photo
- **AND** of the files in the app's own folder only those in `library-files` (LIBRARY-36.1), where the core keeps what the libraries hold, have the search text or the name of the tag in them

### Requirement: FILTERBAR-2.1 The capsules say what is set

WHILE the grid of a place is on the screen and the row is not hidden (FILTERBAR-3.2), the app SHALL have above it the capsules `種類`, `星等`, `標籤`, and `其他`, in this order, SHALL mark each in which something is set and have it say that in the place of its name, as below, and WHILE a condition is set, SHALL show beside them the number of photos in the grid and `清除`, which takes every condition off and leaves the search text.

| What is set | The capsule says |
|---|---|
| the kind video | `影片` |
| the kinds animated image and photo, and the formats `png` and `jpg`: the kinds as their panel has them, and then the formats by name | `照片或動圖或JPG或PNG` |
| the rating 3, the rating 5 | `3 星以上`, `5 星` |
| one required tag, `地點\|京都` | `京都` |
| two required tags, in the order they were chosen, all of them or any of them | `京都和夜景`, `京都或夜景` |
| one excluded tag, or two | `不含漫畫`, `不含漫畫、夜景` |
| one required tag and one excluded | `京都，不含漫畫` |
| three tags or more, required or excluded | `3 個標籤` |
| untagged only | `沒有標籤的` |

#### Scenario: each capsule

- **WHEN** nothing is set, and then what a row says
- **THEN** the four capsules have their names and none is marked, and then the one of that row says its text and is marked, and the others are as before

#### Scenario: everything is cleared

- **WHEN** a library has `a.png` with the title `海邊` and the tag `地點|京都`, and `b.png` with the title `海邊`, `海邊` is entered, `京都` is required, and `清除` is pressed
- **THEN** the row had `1 張`, and then has neither a number nor `清除`, no capsule is marked, and the grid has both photos, with `海邊` still in the search field

### Requirement: FILTERBAR-3.2 The row can be hidden

The app SHALL hide the row and show it again by `篩選` (BROWSE-33.3), which stands above the grid and is on while it does not hide the row, and in a narrow window as FILTERBAR-25.1 says, SHALL keep and apply the conditions while the row is hidden, SHALL mark the icon of that button WHILE a condition is set, and then have its help text say what is set, and SHALL put the cursor into the search field by `搜尋`, in a narrow window as FILTERBAR-26.1 says; and WHILE there is no grid on the screen, as in All Tags, SHALL have neither the row, a panel, nor the search field, and let neither command be used; and WHILE a photo is open (VIEWER-1.1), SHALL leave the row as it is with the grid behind the photo, and have neither a panel nor the search field, nor let either command be used.

#### Scenario: a hidden row

- **WHEN** the app is started for the first time, a library is added, the kind video is chosen, and `篩選` is pressed
- **THEN** the row was there, is not there any more, the grid still has only videos, the icon is marked, and the help text of `篩選` has `影片`
- **AND** the row is there again once `篩選` is pressed again

#### Scenario: another place

- **WHEN** a condition is set, All Tags is shown, and then All Photos
- **THEN** in All Tags there is no row and neither command can be used, and in All Photos the row is there with the condition

#### Scenario: an open photo

- **WHEN** a search text is entered, a condition is set, a panel is open, a photo is opened, ⌥⌘F and ⌘F are pressed, and the photo is closed
- **THEN** while it is open there is no panel and neither command can be used, and then the row, the search text, and the grid are as before

### Requirement: FILTERBAR-4.1 A panel has the options of its capsule

WHEN a person presses a capsule, the app SHALL open its panel, with the options below, each with the number of photos of the place that the search text finds and that a filter with this option alone finds (SEARCH-17.1), SHALL set the option that a person presses and take it off when it is pressed again, both at once in the grid, and SHALL leave the panel open until the person closes it or the row is no longer there, also WHEN the result becomes empty or a refresh ends.

| Panel | Options |
|---|---|
| `種類` | under `種類` the kinds `照片`, `動圖`, `影片`, `RAW`, in this order, and under `格式` the formats, such as `JPG`, the most frequent first and equally frequent ones by name; of both only those that have a photo or are chosen; and a text that several of them are `或` |
| `星等` | `1 星以上`, `2 星以上`, `3 星以上`, `4 星以上`, `5 星`, of which one takes the place of another |
| `標籤` | the tags (FILTERBAR-5.1) |
| `其他` | `只看沒有標籤的`, and the switch `隱藏私密照片`, which is that of BROWSE-28.2 |

#### Scenario: the options and their numbers

- **WHEN** `旅行` holds `a.png` with the rating 5, `b.png` with the rating 3 and a tag, the video `c.mov`, and the animated `d.gif`, each but `d.gif` with the title `海邊`, `e.jpg` is in no folder, and `旅行` is shown
- **THEN** the panels have `照片` 2, `動圖` 1, `影片` 1, and `PNG` 2, `GIF` 1, `MOV` 1; `1 星以上` 2, `2 星以上` 2, `3 星以上` 2, `4 星以上` 1, `5 星` 1; and `只看沒有標籤的` 3
- **AND** with `海邊` entered there is neither `動圖` nor `GIF`, unless it was chosen before, and then it has 0
- **AND** with `影片` chosen the numbers are the same as before
- **AND** once `顯示子資料夾中的照片` is off, no photo of a folder inside `旅行` is counted

#### Scenario: a panel stays

- **WHEN** the panel `星等` is open, `5 星` is pressed where no photo has that rating, a photo with the rating 5 is added, and the library is refreshed
- **THEN** the grid is empty and the panel is still open, with `5 星` 0, and then with 1

### Requirement: FILTERBAR-5.1 The tags stand in a tree

WHILE the panel `標籤` is open, the app SHALL list there the categories and tags of All Tags (BROWSE-8.2), in the same tree and order, that have a photo of the place which the search text finds, or that are chosen or have a chosen one inside, SHALL have every category folded and the panel's field `找分類或標籤` empty when the panel opens, SHALL show beside a category how many tags inside it are chosen, and WHILE a text is entered in that field, SHALL list in the place of the tree, by their paths, those of them whose own name has the text (SEARCH-5.1), and say so where there is none.

#### Scenario: chosen tags stay where they are

- **WHEN** the tag list has `角色|原神|胡桃`, `角色|原神|鍾離`, `地點|大阪`, and `漫畫`, two photos in `旅行` have `胡桃`, one of them also `漫畫`, only a photo at the top has `大阪`, none has `鍾離`, `旅行` is shown, `胡桃` is required, and the panel is opened
- **THEN** it has `角色` 2, folded, with a 1 for what is chosen inside, in it `原神` 2 with a 1 as well, in that `胡桃` 2, and then `漫畫` 1, but neither `鍾離`, `地點`, nor `大阪`
- **AND** where `大阪` was excluded in All Photos before, `地點` is there with 0 and a 1 for what is chosen, and `大阪` 0 in it

#### Scenario: a tag is looked for

- **WHEN** `胡` is entered in the panel's field, and then `沒有`
- **THEN** the panel has only `角色 › 原神 › 胡桃` 2, and then a text with `找不到` and `沒有`

### Requirement: FILTERBAR-6.1 A box goes from required to excluded to off

WHEN a person presses the box of a category or a tag, the app SHALL require one that is not chosen, exclude one that is required, and take off one that is excluded, SHALL do the same where any part of a line is pressed that has none inside it, SHALL only unfold or fold a line that has some inside it where its name is pressed, SHALL tell assistive technology the state of a box as `不管`, `要有`, or `不要有`, and the pointer on it what the next press does, and SHALL explain under the list, in these words, the three presses, the name and the box of a category, and the number beside it.

#### Scenario: three presses

- **WHEN** the box of the category `地點` is pressed three times, and then its name twice, and then the name of `京都` in it three times
- **THEN** `地點` is required, excluded, and off, with `要有`, `不要有`, and `不管`, and the grid has the photos with a tag in it, those without one, and all
- **AND** then it is unfolded and folded, with the grid as it was, and `京都` is required, excluded, and off
- **AND** where the panel's field found `地點`, its name requires it, since nothing is inside that line

### Requirement: FILTERBAR-7.1 All of them or any of them

WHILE the panel `標籤` is open, the app SHALL always show the choice between `全部都有`, which is chosen at first, and `有其中一個`, for the required tags (SEARCH-15.1), and SHALL let a person choose only where two or more tags are required.

#### Scenario: two tags

- **WHEN** `a.png` has the tags `京都` and `夜景`, `b.png` only `京都`, and `c.png` only `夜景`, and none, one, and then both tags are required
- **THEN** the choice is there each time, and can be used only the last time
- **AND** the grid then has `a.png`, and all three once `有其中一個` is chosen

### Requirement: FILTERBAR-8.1 A condition on a tag that is gone

IF a required or an excluded category or tag is not in All Tags any more (BROWSE-8.2), as where another device renames or deletes it, or where it is hidden (BROWSE-28.2), THEN the app SHALL take this condition off, also for the time after, and leave the others; but WHILE none of the library's photos may be shown (BROWSE-29.2), SHALL take none off.

#### Scenario: renamed elsewhere

- **WHEN** `地點|京都` and `主題|夜景` are required, another device renames `京都` to `京阪`, and the library is refreshed
- **THEN** only `夜景` is required, and the grid has every photo with it
- **AND** `地點|大阪`, which stays in the tag list, is still required after the last photo with it has lost it

#### Scenario: a tag that is hidden

- **WHEN** the restricted tag `分級|限制級` is required beside the kind photo, and `隱藏私密照片` is turned on, and off again
- **THEN** from the first moment on only the kind photo is set, also in the end

### Requirement: FILTERBAR-9.1 The row, the panels, and the search tell nothing of what is hidden

WHILE restricted photos are hidden, the app SHALL from the first moment on count no hidden photo and name no hidden category or tag (BROWSE-28.2) in the row, any of the panels, a suggestion, the help text of `篩選`, or the text of an empty result, but for what a person typed, SHALL name no tag at all in that help text WHILE none of the library's photos may be shown (BROWSE-29.2), and SHALL treat a search text with the name of a hidden one, also at Return, as one with a name that no tag has.

#### Scenario: the switch is turned on

- **WHEN** `a.png` has the tag `地點|京都`, `b.png` that one and the restricted `分級|限制級`, the panel `標籤` is open, `京都` is required and `限制級` excluded or required, `限` is entered, and `隱藏私密照片` is turned on
- **THEN** at no moment after that is `b.png` in the grid or in a number, or `限制級` in the row, the panel, a suggestion, or that help text
- **AND** a tag that only `b.png` has is neither suggested nor in the panel, and where the tag list lacks it, a condition on it goes as that on `限制級` does
- **AND** where another panel is open, it has at no moment a kind, a format, or a number of `b.png`

#### Scenario: another device restricts a tag

- **WHEN** restricted photos are hidden, the tag `地點|京都` of `a.png` is required, the panel `標籤` is open, another device restricts it, and the library is refreshed
- **THEN** the condition is off, and neither the row nor the panel has `京都`

#### Scenario: nobody knows what is hidden

- **WHEN** `京都` and `限制級` are required, the library cannot be brought up to date, `隱藏私密照片` is turned on, and later the library is refreshed again
- **THEN** there is neither a photo nor the row (BROWSE-29.2), the help text of `篩選` names neither tag, since another device could have restricted `京都`, and once photos are shown again, only `京都` is required

#### Scenario: a name that is typed

- **WHEN** restricted photos are hidden, `分級|限制級` is restricted, no tag has the name `不存在`, and a text of the table is entered with the first name and with the second, and Return is pressed
- **THEN** the app shows the same both times, but for the name that was typed

| Text |
|---|
| `限制級`, `不存在` |
| `-限制級`, `-不存在` |
| `#tag:限制級`, `#tag:不存在` |

### Requirement: FILTERBAR-10.4 Tags and folders are suggested while a person types

WHILE the search text is plain, the app SHALL suggest the tags and the folders of the table, where the last word has a `-` for that word, and otherwise for all words without a `-` together; at most eight, of which, where there are more, five are tags and three folders, or more of the one where there are fewer of the other; those first whose own name is the whole text, the tags among them before the folders, and then the others, a tag and a folder in turn while there are both, each time those with more photos first, and then in the order of All Tags or of the sidebar; a folder with the sign that it has in the sidebar and a tag with another one, and for assistive technology with `資料夾 ` before the path of a folder; and WHEN a person chooses a suggestion, SHALL do what the table says, and take the words that it was suggested for out of the search text, but in a narrow window leave the text as it is for a folder, where it narrows nothing down (FILTERBAR-26.1), and have the result again when the person goes back.

| | Tags | Folders |
|---|---|---|
| Which | those that shown photos of the library have, but none that is chosen so already | those that the sidebar lists (BROWSE-7.4), whether they are folded there or not, but not the one that is shown, and none for a word with a `-` |
| The text is (SEARCH-5.1) | in the name of the tag, or of a category it is in | in the name of the folder itself |
| Each by | its path, with `不含 ` before it for a word with a `-` | its path in the library |
| Once it is chosen | the tag is required, or excluded for a word with a `-` | the folder is shown as one that is pressed above the photos (BROWSE-10.2), so that the person can go back, and the conditions stay |

#### Scenario: what is suggested

- **WHEN** three photos have the tag `作品|原神`, two `角色|原神|胡桃`, one `類型|漫畫`, and one `角色|雷電 將軍`, and each text is entered
- **THEN** the suggestions are those of its row, in this order

| Text | Suggestions |
|---|---|
| `原神` | `作品 › 原神`, `角色 › 原神`, `角色 › 原神 › 胡桃` |
| `胡` | `角色 › 原神 › 胡桃` |
| `雷電 將` | `角色 › 雷電 將軍` |
| `海邊 -漫` | `不含 類型 › 漫畫` |
| `-漫 胡` | `角色 › 原神 › 胡桃` |
| `海邊`, `-`, and an empty text | none |

#### Scenario: folders beside tags

- **WHEN** the library `旅遊` has one photo in `2026/京都`, two in `2025/京都`, two in `京都/夜景`, three in `旅行/京都 夜`, and one in no folder, one of them has the tag `地點|京都`, two have `主題|京都塔`, and each text is entered while All Photos is shown
- **THEN** the suggestions are those of its row, in this order

| Text | Suggestions |
|---|---|
| `京都` | the tag `地點 › 京都`; the folders `2025 › 京都`, `京都`, and `2026 › 京都`; the tag `主題 › 京都塔`; the folder `旅行 › 京都 夜` |
| `京` | the tag `主題 › 京都塔`, the folder `旅行 › 京都 夜`, the tag `地點 › 京都`, and the folders `2025 › 京都`, `京都`, and `2026 › 京都` |
| `京都 夜` | the folder `旅行 › 京都 夜` |
| `-海邊 夜` | the folders `旅行 › 京都 夜` and `京都 › 夜景` |
| `2025`, `２０２５` | the folder `2025` |
| `海邊 -京` | `不含 主題 › 京都塔`, `不含 地點 › 京都` |
| `2025/京都`, `旅遊`, and `(京都)` | none |

- **AND** where a tag and a folder, neither of them in another one, are both named `京都`, both are suggested as `京都`, the folder with the sign of its line in the sidebar and the tag with another, and only the folder is read out as `資料夾 京都`
- **AND** where the one photo in the folder `京都` has the tags `主題|京都` and `地點|京都`, `京都` suggests both tags and then the folder

#### Scenario: more than eight

- **WHEN** as many tags and folders as a row says have `夜` in their names, each with one photo, and `夜` is entered
- **THEN** the first ones of each are suggested, as many as the row says, a tag and a folder in turn, and then those that are left of the one

| Tags | Folders | Suggested tags | Suggested folders |
|---|---|---|---|
| 9 | 4 | 5 | 3 |
| 9 | 1 | 7 | 1 |
| 2 | 9 | 2 | 6 |
| 0 | 9 | 0 | 8 |

- **AND** where nine folders with `夜` in their names have two photos each, and the folder `夜` has one, `夜` is suggested first, and then seven of the others

#### Scenario: a suggestion is chosen

- **WHEN** the one for `海邊 -漫` is chosen, and then the first one for `-夜 雷電 將`
- **THEN** `漫畫` is excluded with `海邊` left in the search field, and then `雷電 將軍` is required with `-夜` left
- **AND** `漫畫` is not suggested for `-漫` any more, but for `漫`

#### Scenario: a folder is chosen

- **WHEN** `旅行/京都` holds `a.png` with the tag `主題|夜景`, `b.png`, and the animated `c.gif`, `旅行` is chosen in the sidebar, the kind photo is chosen, `-夜景 京` is entered, and the folder `旅行 › 京都` is chosen
- **THEN** the app shows `京都` with `旅行` under the title and only `b.png`, `-夜景` is left in the search field, the kind photo is still chosen, and no tag is
- **AND** `京` suggests nothing there, and once the person has gone back, the app shows `旅行`, with nothing to go back to, and `京` suggests the folder again
- **AND** on an iPhone, where `搜尋` is pressed in `旅行` before the text is entered, the app shows `京都` with `a.png` and `b.png`, `-夜景 京` stays, and once the person has gone back, the app shows the result, `b.png`, and suggests the folder again

#### Scenario: a folder with restricted photos

- **WHEN** both photos of `秘密`, two of the three in `海邊`, and none of the two in `海灘` have the restricted tag `分級|限制級`, and `隱藏私密照片` is turned on, once with `秘` in the search field and once with `海`
- **THEN** `秘` suggested `秘密`, and `海` first `海邊` and then `海灘`, and at no moment after that is `秘密` suggested, or `海邊` before `海灘`
- **AND** the app shows the same for `秘密` as for `不存在`, which no folder has as its name, but for the name that was typed
- **AND** no folder is suggested while none of the library's photos may be shown (BROWSE-29.2)

### Requirement: FILTERBAR-11.2 Return makes conditions of excluded words

WHEN Return is pressed in the search field while the search text is plain, the app SHALL, for each word with a `-` that is the name of categories or tags of All Tags (TAGS-5.1) and is in the name of no folder that the sidebar lists (SEARCH-5.1, BROWSE-7.4), exclude all of that name and take the word out of the search text, and SHALL leave the rest of the text as it was typed.

#### Scenario: words that name tags, and others

- **WHEN** All Tags has `類型|漫畫`, `主題|夜景`, `作品|原神`, `角色|原神`, and `角色|雷電 將軍`, and Return is pressed after each text
- **THEN** the search field and the excluded tags are those of its row

| Text | Search field | Excluded |
|---|---|---|
| `海邊 -漫畫` | `海邊` | `漫畫` |
| `-夜景 海邊 －漫画` | `海邊` | `夜景`, `漫畫` |
| `海邊 -不存在 -漫畫 "a b"` | `海邊 -不存在 "a b"` | `漫畫` |
| `-"雷電 將軍"` | empty | `雷電 將軍` |
| `-原神` | empty | both `原神` |
| `-漫`, `漫畫`, and `海邊` | as it was | none |

#### Scenario: a word that names a folder too

- **WHEN** one photo has the tag `類型|漫畫`, one without a tag is in the folder `漫畫 2026`, one is in no folder, and Return is pressed after `-漫画`
- **THEN** the search text and the conditions are as before, and the grid still has only the photo in no folder

### Requirement: FILTERBAR-12.2 A search text with signs is explained

WHILE the search text has signs (SEARCH-20.1), the app SHALL show before the other capsules a marked one that says how the core understood it (SEARCH-14.1), or, where nothing of it applies yet, one that is not marked and says what the core says of its first unfinished part (SEARCH-12.1), SHALL explain in its help text how white space, `OR`, `-`, and brackets are read, by the examples of FILTERBAR-18.1 with what each finds, SHALL show the row for it also where the row is hidden (FILTERBAR-3.2), and SHALL neither suggest tags nor change anything at Return; and IF a part of it is wrong (SEARCH-11.1), THEN that capsule SHALL be marked as a mistake and say what the core says of the first such part.

#### Scenario: what the capsule says

- **WHEN** each text is entered, and Return is pressed
- **THEN** the capsule says what its row says, no tag is suggested, and the search text and the conditions are as before

| Text | The capsule says | It is |
|---|---|---|
| `(原神 OR 崩壞) -漫畫` | `（原神 或 崩壞）且 不含 漫畫` | marked |
| `#video` | `#video` | marked |
| `原神 OR` | `原神` | marked |
| `#` | what is said of `#` | not marked |
| `原神 #rating>=9 @2025/13` | what is said of `#rating>=9` | a mistake |
| `(原神` | what is said of `(` | a mistake |

- **AND** for `原神 -漫` there is no such capsule
- **AND** where the row is hidden, it is there for `#video`, and gone again once the search text is empty

### Requirement: FILTERBAR-13.1 An empty result says what was looked for

WHILE the place has photos and the result has none, the app SHALL say in the grid, in the place of BROWSE-21.1, `沒有符合條件的照片`, with the search text and what the marked capsules say.

#### Scenario: nothing is found

- **WHEN** All Photos has a photo, `海邊` is entered, which finds nothing, and `5 星` is chosen
- **THEN** the text has `沒有符合條件的照片`, `海邊`, and `5 星`
- **AND** Unfiled without any photo still says what BROWSE-21.1 says

### Requirement: FILTERBAR-14.2 The app never waits for a result

WHILE a result is worked out, the app SHALL go on to do what a person asks, SHALL have in the search field what was typed and in the grid no photo that is not of the place that is shown, and SHALL give up the result of an earlier search text or condition for that of a later one, neither finishing it first nor showing it afterwards; WHILE an input method has not finished a word, SHALL have that word in the search field too, but neither look for it, suggest anything for it, nor do anything at Return; and WHEN a refresh ends, SHALL show the result of the same search text and conditions in the new list.

#### Scenario: a text that takes long

- **WHEN** a long text is pasted into the search field that takes a while to look for, and at once `海邊` is entered in its place, and a folder is pressed
- **THEN** the app takes each of the three before the first result is there, and shows in the end the photos of the folder with `海邊`
- **AND** at no moment does it show a photo of another place there, a number of photos that the grid does not have, or the first result after the second, which is there long before the first one could have been

#### Scenario: a word that is not finished

- **WHEN** `-漫畫 ` is entered, an input method adds `ㄌㄟˊ` and then makes `雷` of it, Return is pressed each time, and only then the input method finishes the word
- **THEN** the search field has each of these texts, and the grid, the suggestions, and the conditions are those of `-漫畫 ` until the word is finished

#### Scenario: a refresh while a person types

- **WHEN** `海邊` is entered, the panel `星等` is open, `b.png` with the title `海邊` and `c.png` without one are added, and the library is refreshed
- **THEN** `海邊` is still in the search field, the panel is open, and the grid has `b.png` and not `c.png`

### Requirement: FILTERBAR-15.4 (manual) How the row, the panels, and the search field look

The app SHALL have the row right under the toolbar without a line between them, with one band behind both, through which the photos are seen as BROWSE-46.3 says, SHALL fill a marked capsule with the accent colour, and one with a mistake with red, both with white text, and leave the others grey, SHALL give the icon of `篩選` the accent colour while it is marked (FILTERBAR-3.2), SHALL open a panel under the leading edge of its capsule on a Mac and an iPad, where it stays when the text of the capsule changes, and as a sheet from the bottom on an iPhone and in a window as narrow, SHALL let the capsules scroll sideways where they do not fit, with the number and `清除` still on the screen, SHALL show each state by a sign too, and not by its colour alone, SHALL say in the empty search field of a wide window `搜尋` and no more, and SHALL show the examples of FILTERBAR-18.1 and the suggestions of FILTERBAR-10.4 where the system has its suggestions, but in a narrow window the examples as a list on the page of `搜尋`, each with what it finds below it, and the suggestions in one line above the keyboard, which scrolls sideways, so that the photos stay in sight.

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/filter-bar.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each picture is as its step says

### Requirement: FILTERBAR-16.1 (manual) Typing is the system's

The app SHALL learn from the system whether an input method has finished a word (FILTERBAR-14.2), SHALL leave an unfinished one as it stands, SHALL take the Return that finishes it for nothing else, and WHILE the cursor is in the search field, SHALL leave the arrow keys, Space, and Esc to the field.

#### Scenario: a word in Zhuyin

- **WHEN** `海` is typed with the system's Zhuyin keyboard after `-漫畫 `, and finished with Return, in the simulator and on a Mac (`Tests/Manual/filter-bar.md`)
- **THEN** the grid stays as it was until the word is finished, `-漫畫` is still in the search field then, and a second Return excludes `漫畫`

### Requirement: FILTERBAR-17.1 (manual) A large library is narrowed down quickly

WHILE a library of 30,000 photos is shown, the app SHALL show each typed character at most 0.1 seconds after its key, and the result and the numbers of an open panel at most 0.5 seconds after the last key or press, and SHALL scroll the result as BROWSE-34.3 says.

#### Scenario: 30,000 photos

- **WHEN** a word is typed, an option is pressed in each panel, and the grid is scrolled, in the library of 30,000 photos of `Tests/Manual/filter-bar.md`, on a Mac and in the simulator of an iPhone, and the screen is recorded
- **THEN** the frames keep these times

### Requirement: FILTERBAR-18.1 Examples show what a search text can be

WHILE the cursor is in the search field and nothing is typed, the app SHALL offer the examples below in the place of the suggestions of FILTERBAR-10.4, each with what it finds, the same ones in every library, so that they tell nothing of its tags (FILTERBAR-9.1), and WHEN a person chooses one, SHALL enter its text as if they had typed it, and leave the cursor in the field.

| Example | What it finds |
|---|---|
| `京都 夜景` | `有京都，也有夜景` |
| `京都 OR 大阪` | `有京都，或有大阪` |
| `京都 -人物` | `有京都、沒有人物` |
| `(京都 OR 大阪) -人物` | `有京都或大阪、沒有人物` |

#### Scenario: when they are there

- **WHEN** a library is open, `海` is typed, and taken away again, a photo is opened and closed, and All Tags is shown
- **THEN** the four examples are there at first, once the field is empty again, and once the photo is closed, and not while `海` is there, while the photo is open, or in All Tags
- **AND** they are the same where `地點|京都` is restricted and restricted photos are hidden, and where the library has no photo

#### Scenario: one is chosen

- **WHEN** `a.png` has the tags `地點|京都` and `主題|夜景`, `b.png` `地點|京都` and `人物|家人`, `c.png` `地點|大阪`, and `d.png` `主題|夜景`, and each example is chosen after the field was emptied
- **THEN** the search field has its text, there is no example any more, and the grid has `a`, then `a`, `b`, and `c`, then `a`, and then `a` and `c`

### Requirement: FILTERBAR-19.1 Only photos with a heart

The app SHALL have in the panel `其他`, before the option `只看沒有標籤的` (FILTERBAR-4.1), the option `只看喜好項目`, which finds the photos that have a heart (SEARCH-21.1), with their number as each option has, and WHILE it is set, SHALL have the capsule say `喜好項目`, and before the text for untagged only where both are set.

#### Scenario: set, and taken off

- **WHEN** `a.png` has a heart, `b.png` a heart and a tag, `c.png` neither, and in the panel `其他` `只看喜好項目` is pressed, then `只看沒有標籤的`, and then `只看喜好項目` again
- **THEN** the option has 2, the grid has `a.png` and `b.png`, then `a.png` alone, and then `a.png` and `c.png`
- **AND** the capsule says `喜好項目`, `喜好項目，沒有標籤的`, and `沒有標籤的`, and is marked each time

#### Scenario: a hidden photo with a heart

- **WHEN** only a photo with the restricted tag `分級|限制級` has a heart, and restricted photos are hidden
- **THEN** the option has 0, and the grid is empty once it is pressed

### Requirement: FILTERBAR-25.1 In a narrow window the row is there while it is of use

WHILE the window is narrow, the app SHALL have the row above the grid only WHILE a condition is set, WHILE the search text has signs (FILTERBAR-12.2), and after `篩選` or a press on a capsule until `篩選` is chosen again, `清除` is pressed, or another place is shown, and SHALL have `篩選` on while the row is there, and not let it be used WHILE a condition or the signs keep the row there.

#### Scenario: chosen, used, and cleared

- **WHEN** a library is open on an iPhone, `篩選` is chosen, then `影片` in its panel, then `旅行` is shown, and `清除` is pressed
- **THEN** there is no row at first, and `篩選` is off, then there are the four capsules without a condition, and `篩選` is on, then `種類` says `影片`, also in `旅行`, and `篩選` cannot be used, and after `清除` the row is gone and `篩選` is off
- **AND** where another place is shown while `影片` is chosen, and `影片` is taken off there in its panel, the panel stays, and the row with it until `篩選` is chosen
- **AND** the row is gone too where `篩選` is chosen twice, where `清除` is pressed in the place in which it was chosen, or where `旅行` is shown after it

### Requirement: FILTERBAR-26.1 `搜尋` looks where the person was

WHILE the window is narrow, the app SHALL have the search field in the tab `搜尋` and nowhere else, SHALL look there for photos of the place that the person came from, or of All Photos where they came from the page of `選集` or from All Tags, SHALL say `在「旅行」中搜尋` in the empty field, or `搜尋` for All Photos, and have the path of that place under the title `搜尋`, SHALL have the examples of FILTERBAR-18.1, and no photo, WHILE nothing is typed and no condition is set, and without a text the photos that the conditions find WHILE one is set, SHALL keep the text while the person is in another tab, SHALL show a place that is opened from the result with all of its photos that the conditions find, and WHEN a person chooses the command `搜尋` in any tab, SHALL go to the field with the cursor in it. WHEN the window gets narrow while a text is entered, also at All Tags, the app SHALL be in `搜尋`, with the place of before in its own tab, and WHEN it gets wide in another tab, SHALL have no search text any more.

#### Scenario: in a folder, and in the library

- **WHEN** `旅行/a.png` and `b.png` have the title `海邊`, `旅行/c.png` has the title `山`, the card `旅行` is pressed on an iPhone, then `搜尋`, and `海邊` is typed
- **THEN** the field says `在「旅行」中搜尋`, the page has the four examples and no photo, and then the grid has `旅行/a.png`, with `1 張 · 旅行` under `搜尋`
- **AND** `選集` still has `旅行` with both of its photos, and `圖庫` all three
- **AND** where the person presses `搜尋` in `圖庫`, the field still has `海邊`, and the grid both photos with that title
- **AND** where they show `旅行/a.png` in its folder from there, `旅行` has both of its photos, and they can go back to the result
- **AND** where a kind is chosen and nothing is typed, the page has the photos of that kind and no example, and after `清除` the examples again

#### Scenario: the command

- **WHEN** ⌘F is pressed at the page of `選集`
- **THEN** the app is in `搜尋`, which looks in All Photos, with the cursor in the field

#### Scenario: a window that gets narrow, and wide

- **WHEN** on an iPad `旅行` is shown, `海邊` is typed, and the window gets narrow, and wide again
- **THEN** the grid has `旅行/a.png` all the time, narrow in `搜尋`, with `海邊` in the field
- **AND** where `圖庫` is pressed before the window gets wide, the field is empty, and the grid has all three photos
- **AND** where All Tags is shown with `海邊` in the field of All Photos, and the window gets narrow, `搜尋` has both photos with that title, and `選集` All Tags
