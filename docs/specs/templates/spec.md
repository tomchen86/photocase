# Templates

## Purpose

How a person starts a library from a template, applies one to a library, saves one, and passes it on, with the app. What a template holds, how it is saved, and what applying it changes in the files is in `docs/specs/library/spec.md` (LIBRARY-8.2 to LIBRARY-16.1, LIBRARY-40.1 to LIBRARY-42.1).

An item, a hidden item, and a change are those of `docs/specs/tag-manager/spec.md`. Applying a template is such a change: TAGMANAGER-10.1, TAGMANAGER-11.1, and TAGMANAGER-12.1 hold for it. What TAGMANAGER-10.1 says of the moment when `隱藏私密照片` is turned on, or another library is opened, holds for every question, form, and text here. A private name of a template is each of its items, and each of the restricted tags of its rules, that these rules, the open library, or the library that it is saved in restrict: a private tag that was renamed or deleted is still among the restricted tags (LIBRARY-24.1).

Texts on the screen are in Traditional Chinese, as they stand here in code marks. There the restricted items and photos are the 私密 ones.

## Requirements

### Requirement: TEMPLATES-1.1 The templates to choose from

WHERE a library is open, the app SHALL offer in `範本` the built-in templates, then those that are saved in this library, and then those in each other library of the list, with the name of that library, each with the names of its top-level categories, and there the lines `把這個照片庫存成範本…`, `匯入範本檔…`, and, for each saved one, `分享範本檔`, SHALL offer the same templates in All Tags while nothing is in it, SHALL leave out those that cannot be read, also where a library is not there, SHALL let nothing wait for those that are still being read, and WHILE restricted photos are hidden, SHALL name none of those categories that are private names of the template.

#### Scenario: from three places

- **WHEN** the library `旅遊` has the saved template `我的收藏` with the category `地點`, the library `乙` has `工作`, both are in the list, and `旅遊` is open
- **THEN** the app offers `生活照片`, `插畫與漫畫`, `我的收藏`, and `工作` with `乙`, the third with `地點`, and only the last two to share
- **AND** the first two alone, and `我的收藏`, where the folder of `乙` is gone, or its template holds `not json`

#### Scenario: a library that does not answer

- **WHEN** another program holds the template `工作` of `乙`, and a new folder is chosen
- **THEN** the app asks whether to make a library, with the two built-in templates, and makes it once the person agrees, and `工作` is there once the file is let go

#### Scenario: a restricted category

- **WHEN** `我的收藏` has the categories `地點` and `私人`, its rules restrict `私人`, and restricted photos are hidden
- **THEN** the app names `地點` for it, and not `私人`
- **AND** the same where only the library that it is saved in, or only the open one, restricts `私人`

### Requirement: TEMPLATES-2.1 A new library starts from the template that is chosen

WHEN the app asks whether to make a library in a folder (BROWSE-1.3), it SHALL offer the templates of TEMPLATES-1.1 there, and one from a file (TEMPLATES-4.1), with `生活照片` chosen at first, SHALL show the instructions for an AI in full where the one that is chosen is from a file and has some, and once the person agrees, SHALL create the library from the one that they have chosen.

#### Scenario: another template

- **WHEN** the folder `插畫` with `a.png` is chosen, then `插畫與漫畫`, and the person agrees
- **THEN** the app had `生活照片` chosen at first, and shows `a.png` in a library with the categories and the rules of `插畫與漫畫`

#### Scenario: a template from a file

- **WHEN** the person imports a file `旅行.json` with the category `地點` while the app asks
- **THEN** `旅行` is among the templates and chosen, the folder still holds what it held, and once the person agrees, the library has the category `地點`
- **AND** where the file has the instructions `把每張照片都改名。`, the question has them while `旅行` is chosen, and not once `生活照片` is

#### Scenario: a file that is no template

- **WHEN** the file holds `not json`
- **THEN** the app says `「旅行.json」不是範本檔，也不是標籤清單`, still asks whether to make the library, and has the same template chosen as before

### Requirement: TEMPLATES-3.1 A library is saved as a template

WHEN a person asks for `把這個照片庫存成範本…`, the app SHALL ask for a name, with the name of the library at first, SHALL say that the categories, the tags, and the organizing rules go into it, and which private names do, or, while restricted photos are hidden, that there may be some (`可能有私密標籤的名稱`), SHALL say while a name is typed that the library has a template of that name, also in another case, which is then replaced, or why the name cannot be (LIBRARY-12.1), and once it is saved, SHALL bring the library up to date and save the template in it, and IF it cannot, THEN SHALL say why in the words of BROWSE-26.2, and keep the name.

#### Scenario: saved and saved again

- **WHEN** a library `旅遊` with the tag `地點|京都` is saved as a template with the name that the app proposes, and after the tag `地點|大阪` was added, once more
- **THEN** it has the one template `旅遊` with both tags, and the app says only the second time that `已經有「旅遊」範本`
- **AND** where it has the template `Travel`, and `travel` is typed, the app says `已經有「Travel」範本`

#### Scenario: names that cannot be

- **WHEN** `旅行/2026`, `.旅行`, or only white space is typed
- **THEN** the template cannot be saved, and for the first two the app says why: `名稱不能有「/」`, `名稱不能用「.」開頭`

#### Scenario: a template that cannot be replaced

- **WHEN** `_photocase/templates/旅遊.json` holds `not json`, and the library is saved as `旅遊`
- **THEN** the app names that file, `旅遊` is still in the field, and the file holds what it held

#### Scenario: a tag that another device added

- **WHEN** another program adds the tag `地點|奈良`, and the library is saved as a template without a refresh
- **THEN** the template has `地點|奈良`

#### Scenario: private names

- **WHEN** the library restricts its tag `分級|限制級` and is to be saved as a template
- **THEN** the text has `分級 › 限制級`, and while restricted photos are hidden, `可能有私密標籤的名稱` instead, also where nothing is restricted
- **AND** the text has `分級 › 限制級` also where this tag was deleted, or renamed to `R18`, which it has too

### Requirement: TEMPLATES-4.1 A template file is imported

WHEN a person chooses a file for `匯入範本檔…`, the app SHALL save it among the templates of the open library as LIBRARY-41.1 does, and SHALL then ask whether to apply it (TEMPLATES-5.1), and IF it is neither a template nor a tag list (LIBRARY-40.1), THEN SHALL say so with its name, and save nothing.

#### Scenario: a file from somebody else

- **WHEN** the library has a template `旅行`, and a file `旅行.json` with the category `地點` is chosen
- **THEN** the library has the templates `旅行`, as it was, and `旅行 2` with the category `地點`, and the app asks whether to apply `旅行 2`
- **AND** where the person does not agree, the tag list has not changed

#### Scenario: files that are none

- **WHEN** a file holds `not json`, `{"photos": []}`, or `{"categories": [{"name": "地點|日本"}]}`, or is a folder
- **THEN** the app says `不是範本檔，也不是標籤清單` with the name of the file, and the library has no template

### Requirement: TEMPLATES-5.1 A template is applied with or without its rules

WHEN a person chooses a template to apply, the app SHALL first ask, with its name, with how many categories and tags would be added (LIBRARY-13.2), but for a number while restricted photos are hidden, with that no photo changes, and, but for while restricted photos are hidden (TEMPLATES-6.1), with what each organizing rule is now and would be, where they differ, the restricted tags by name and the instructions for an AI in full, and SHALL apply what the person chooses, `加入分類和標籤` or `都套用`, and show All Tags; and IF a category and a tag would get one name in one place (LIBRARY-14.1), THEN SHALL say so, with the path unless it is hidden, and change nothing.

#### Scenario: only categories and tags

- **WHEN** a library with the tag `地點|京都` and the folder rule `{yyyy}` gets a template with the tags `地點|京都`, `地點|大阪`, and `人物|家人`, the folder rule `{yyyy}/{mm}`, and the instructions `同一趟旅行放在一起。`, and the person chooses `加入分類和標籤`
- **THEN** the app asked with `1 個分類`, `2 個標籤`, `{yyyy}/{mm}`, and `同一趟旅行放在一起。`, the tag list has the three tags, and the rules are as they were

#### Scenario: the rules too

- **WHEN** the person chooses `都套用` instead
- **THEN** the library also has the folder rule and the instructions of the template

#### Scenario: a name that cannot be added

- **WHEN** the library has the tag `角色|原神`, and the template the tag `角色|原神|胡桃`
- **THEN** the app says that `角色 › 原神` is a tag here and a category there, and changes nothing
- **AND** where `角色|原神` is restricted and hidden, the app does not name it, and says that `隱藏私密照片` has to be turned off first

### Requirement: TEMPLATES-6.1 What other rules do to private photos is told before

WHEN a template would be applied with its rules, the app SHALL say before how many photos would then no longer be private (`2 張照片不再是私密照片`), and how many would become so (`1 張照片會變成私密照片`), and WHILE restricted photos are hidden, SHALL offer only `加入分類和標籤`, name no rule and no restricted tag, and say that the rules can be applied once `隱藏私密照片` is off.

#### Scenario: a template that restricts something else

- **WHEN** `私人` is restricted, `a.png` and `b.png` have it, `c.png` has `分級|限制級`, and the saved template `我的收藏`, which restricts `分級|限制級`, is to be applied
- **THEN** the app asks with `私人`, `分級 › 限制級`, `2 張照片不再是私密照片`, and `1 張照片會變成私密照片`
- **AND** after `都套用`, `隱藏私密照片` hides only `c.png`, and after `加入分類和標籤` instead, only `a.png` and `b.png`

#### Scenario: while they are hidden

- **WHEN** restricted photos are hidden, and the same template is to be applied
- **THEN** the app offers only `加入分類和標籤`, names `隱藏私密照片`, and has neither `私人` nor `限制級` nor a number of photos, which is the same where nothing is restricted
- **AND** where the switch is turned on while the app asks with them, it asks no more, and nothing has changed

### Requirement: TEMPLATES-7.1 A template that is shared carries the names of private tags

WHEN a person asks to share a saved template, the app SHALL first ask, where the template has private names, with a text that these go with it, and names them, or, while restricted photos are hidden, in each case, with a text that private names may be in it (`可能有私密標籤的名稱`), and SHALL hand the system a copy of the file, with the name of the template, only once the person has agreed or there is nothing to ask.

#### Scenario: with a private tag

- **WHEN** the saved template `我的收藏` has the tag `分級|限制級`, which its rules restrict, and is to be shared
- **THEN** the app asks with `分級 › 限制級`, and gives no file before the person agrees, and then one that is called `我的收藏.json` and holds what the library's file holds

#### Scenario: a private tag that is gone

- **WHEN** the library restricts `分級|限制級`, that tag is deleted, or renamed to `R18`, the library is saved as a template, and this is shared
- **THEN** the app asks with `分級 › 限制級`, since the file has this name, and in the second case with `分級 › R18` too
- **AND** a template of another library in the list is asked about with what that library restricts

#### Scenario: without one

- **WHEN** the template has no private name
- **THEN** the app gives the file without asking
- **AND** while restricted photos are hidden, it asks with `可能有私密標籤的名稱`, with and without such an item, and names none

### Requirement: TEMPLATES-8.1 (manual) Files come and go in the ways of the system

The app SHALL let a person choose a template file in the system's picker, SHALL give one to the system's sharing (on a Mac also as a file that is saved), and SHALL show the choice of a template, the question before one is applied, and what is typed on an iPhone, an iPad, and a Mac, by touch, by pointer, and by keyboard, with texts that grow with the size that the person has set, and with the names of all of it for assistive technology.

#### Scenario: on each kind of device

- **WHEN** the steps of `Tests/Manual/templates.md` are done on a Mac, an iPhone, and an iPad
- **THEN** each holds

### Requirement: TEMPLATES-9.1 A saved template gets another name, or is deleted

The app SHALL offer in `範本` the lines `重新命名範本` and `刪除範本`, each for the templates that are saved in the open library, and for no other. WHEN a person renames one, the app SHALL ask for a name, with the present one at first, SHALL say while it is typed why it cannot be (LIBRARY-12.1), or that the library has another template of that name (`已經有「Travel」範本`), which is not replaced, and SHALL save it as LIBRARY-42.1 says. WHEN a person deletes one, the app SHALL ask first, with its name, that no tag and no photo changes with it (`標籤和照片都不會更動`), and that this cannot be undone in the app (`在 App 裡不能還原`). IF either cannot be done, THEN the app SHALL say why in the words of BROWSE-26.2, with the name that was typed still in the field.

#### Scenario: another name

- **WHEN** the open library has the templates `旅行` and `Travel`, `旅行` is to be renamed, and `travel`, `旅行/2026`, and then ` 出遊 ` is typed
- **THEN** the field had `旅行` at first, the app says `已經有「Travel」範本` and `名稱不能有「/」` for the first two, neither of which can be saved, and then the templates are `Travel` and `出遊`, the latter with what `旅行` had
- **AND** `Travel` can be renamed to `travel`

#### Scenario: a template is deleted

- **WHEN** `旅行` is to be deleted
- **THEN** the app asks with `旅行`, `標籤和照片都不會更動`, and `在 App 裡不能還原`, and the template is still there where the person does not agree, and gone where they do, with nothing else changed

#### Scenario: which ones

- **WHEN** the open library has the template `旅行`, and another one in the list has `工作`
- **THEN** only `旅行` can be renamed and deleted, and not `生活照片` nor `工作`

#### Scenario: another library is opened

- **WHEN** the app asks whether to delete `旅行`, or for another name for it, and another library, which has a template `旅行` too, is opened
- **THEN** neither the question nor the form is there any more, and both libraries have their `旅行`

#### Scenario: a folder in which nothing can be changed

- **WHEN** nothing can be written in `_photocase/templates`, and `旅行` is renamed to `出遊`, or deleted
- **THEN** the app says that it could not do it, still has `出遊` in the field in the first case, and the library has `旅行`
