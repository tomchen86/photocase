# Library

## Purpose

A folder opened as a photo library: where its own files are, its organizing rules, and its templates. The rules for categories and tags are in `docs/specs/tags/spec.md`.

Bringing a library up to date is one step that the app and the tool ask for (`docs/specs/records/spec.md`). The other versions of a file are the ones a cloud drive keeps beside it when two devices changed it before they synced. A device, and its log, are described in `docs/specs/records/spec.md`.

A category or a tag is restricted when it is one of the restricted tags or inside one of them, in any of three places: the library that is open, its settings as they are at that moment, and the logs, where the last of the changes that name a tag decides (LIBRARY-23.3).

Where changes in the logs put one tag in the place of another (`tagChanges`, RECORDS-36.1), directly or one after another, the two are names of one tag. Such a change has the time of its line (`time`), and a change to the restricted tags the time that it gave them (`changed`).

## Requirements

### Requirement: LIBRARY-1.1 Any folder opens as a library

WHEN the core opens a folder, the core SHALL treat it as a library, with the default organizing rules where it has no settings and an empty tag list where it has no tag list, and SHALL write nothing until something is changed.

#### Scenario: a folder of photos that was never a library

- **WHEN** the core opens a folder that holds only `IMG_0001.jpg` and `旅行/IMG_0002.jpg`
- **THEN** the library has the default organizing rules, no categories, no tags, and no templates
- **AND** the folder still holds exactly those two files and the folder `旅行`, and no `_photocase`

#### Scenario: the first change writes the first file

- **WHEN** the folder rule of a library whose folder holds only `IMG_0001.jpg` is changed to `{yyyy}`
- **THEN** the folder holds `_photocase/settings.json` beside the photo
- **AND** it holds no `_photocase/tag-list.json` and no `_photocase/templates`

#### Scenario: settings without a tag list

- **WHEN** the core opens a folder whose only library file is `_photocase/settings.json`
- **THEN** the library has the rules from that file and an empty tag list
- **AND** the folder holds no `_photocase/tag-list.json` and no `_photocase/templates`

### Requirement: LIBRARY-35.1 A library whose own files are gone is not begun anew

IF the folder of a library is not there, or settings or a tag list that an open library had, when it was opened or since, are no longer there, THEN the core SHALL refuse to open a folder that is not there, SHALL refuse everything that could write in the open library, such as bringing it up to date, refreshing it, saving its rules, its tag list, or a template, applying a template, changing records, and undoing a change, SHALL name what is missing, SHALL write nothing once it finds this, also where it finds it only while it works, and so make neither the folder, nor `_photocase`, nor one of the two files in the place of what is gone, and SHALL leave the library with the rules and the tag list that it had by then.

#### Scenario: the library's own folder is moved away

- **WHEN** a library is open that has a restricted tag, a tag list, a template, a change in its log, a photo list, and photos, `_photocase` is moved out of its folder, and the core is asked for any one of these: to bring the library up to date, to refresh it, to save another folder rule, a tag list with one more tag, or a template, to apply a template, to give a photo a rating, or to undo the change
- **THEN** the core refuses and names `_photocase/settings.json` or `_photocase/tag-list.json`, the folder holds what it held, without a `_photocase`, and the library has the restricted tag and the tag list as before
- **AND** once `_photocase` is back, the same library does what it is asked for

#### Scenario: one of the two files is gone

- **WHEN** a library is open that has settings and a tag list, only the settings, or only the tag list, are removed, and the core is asked for any one of these
- **THEN** the core refuses and names that file, no file has changed, and the library has the rules and the tag list as before

#### Scenario: the library's folder is moved away

- **WHEN** the folder of an open library is moved to another place, and the core is asked for any one of these, or to open the folder at its old place
- **THEN** the core refuses and names the folder, there is nothing at the old place, and no file at the new one has changed
- **AND** it is the same for a library that has neither settings nor a tag list

#### Scenario: moved away during a refresh

- **WHEN** a library with settings, a tag list, and 12 photos, one of which carries tags, is refreshed for the first time, and `_photocase`, or the whole folder, is moved away once the refresh has found the 12 items, once the first of them is done, or once the last one is
- **THEN** the refresh fails and names what is missing, and there is no `_photocase` in the folder, or no folder at the old place
- **AND** where it goes once the items are found, no photo has a record

#### Scenario: moved away during a change

- **WHEN** `a.png` is given the rating 5, and `_photocase` is moved away once the core has read the record and before it writes
- **THEN** the core refuses and names what is missing, there is no `_photocase` in the folder, and the record is as it was

#### Scenario: photos are organized by a plan

- **WHEN** a library is open, a run has moved a photo of `京都`, `_photocase`, one of the two files, or the library's folder is then moved away, and the library is asked for a listing, for a dry run or a run of another plan for that photo, or for the undo of the run (`docs/specs/organize/spec.md`)
- **THEN** each time the core refuses and names what is missing, no file or folder has changed, and there is none in the place of what is gone

#### Scenario: moved away in the middle of a run, or of an undo

- **WHEN** a run moves three photos, each to a folder of its own that is new, and gives each the rating 5, and `_photocase`, or the library's folder, is moved away just before the second of the three is moved, or just before the second is moved back when the run is undone
- **THEN** the run, or the undo, fails and names what is missing, the third photo is still where it was, and there is no `_photocase` in the folder, or no folder at the old place
- **AND** once it is back, and the library is brought up to date, each photo has its record where it is, and once the run is undone, or the undo is asked for again, every photo and every record is as before the run (ORGANIZE-11.1)
- **AND** where the library's folder is moved away just before the only photo of a run is moved, or moved back, the run, or the undo, fails just the same, and reports no photo as left (ORGANIZE-9.1, ORGANIZE-13.3)

#### Scenario: moved away while the library is watched

- **WHEN** a library is watched that has a restricted tag, another program moves `_photocase` away, and later back
- **THEN** the core reports what is missing, makes no `_photocase`, and then gives the library with the restricted tag

#### Scenario: a person deletes the library's own folder

- **WHEN** `_photocase` of an open library is deleted, the folder rule is changed to `{yyyy}` through that library, the folder is then opened again, and the same is done
- **THEN** the core refuses the first change, and after the second the folder holds `_photocase` with nothing but the settings, whose folder rule is `{yyyy}`

#### Scenario: settings that came after the library was opened

- **WHEN** a folder without `_photocase` is opened, a folder rule is saved, or the settings of another device arrive and the library is brought up to date, `_photocase` is then moved away, and another folder rule is saved
- **THEN** the core refuses the last one, and makes no `_photocase`

### Requirement: LIBRARY-2.1 A library keeps its own files in `_photocase`

The core SHALL keep a library's settings in `_photocase/settings.json`, its tag list in `_photocase/tag-list.json`, and each of its templates in `_photocase/templates/<the template's name>.json`, as JSON files in a folder of the library's folder that is not hidden.

#### Scenario: files written by hand

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}"}` and `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "tags": ["家人"]}], "tags": ["待整理"]}`
- **THEN** the library's folder rule is `{yyyy}`
- **AND** its tag list has the category `人物` and the tags `人物|家人` and `待整理`

#### Scenario: changes are written to the same files

- **WHEN** a library that has no files of its own gets the folder rule `{yyyy}` and the tag `人物|家人`
- **THEN** `_photocase/settings.json` and `_photocase/tag-list.json` each hold one JSON object
- **AND** opening the folder again gives the folder rule `{yyyy}` and the tag `人物|家人`
- **AND** the folder `_photocase` is not hidden

#### Scenario: a template written by hand

- **WHEN** `_photocase/templates/旅行.json` holds `{"tagList": {"categories": [{"name": "地點", "tags": ["京都"]}]}, "rules": {"folderRule": "{yyyy}/{event}"}}`
- **THEN** the library's templates are `旅行`
- **AND** that template has the tag `地點|京都` and the folder rule `{yyyy}/{event}`

#### Scenario: other files among the templates

- **WHEN** `_photocase/templates` holds `旅行.json`, `.DS_Store`, and `說明.txt`
- **THEN** the library's templates are `旅行`

#### Scenario: a file whose name no template can have

- **WHEN** `_photocase/templates` holds `旅行.json` and `   .json` (three spaces before the dot), a name that LIBRARY-12.1 refuses
- **THEN** the library's templates are `旅行`

### Requirement: LIBRARY-3.2 Fields the core does not recognize are kept

WHEN the core rewrites the settings, the tag list, or a template, the core SHALL keep every field it does not recognize at the top of that file and in each category of the tag list, also when the category is renamed or moved, and WHEN a library is brought up to date and the cloud drive keeps other versions of the settings or the tag list, the core SHALL add to that file, and to each category that the tag list has already, each such field that it lacks and that one of these versions has, of several versions the first in the order in which the drive lists them.

#### Scenario: the settings

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}", "x-agent": {"lastRun": "2026-12-01", "count": 3}}` and the folder rule is changed to `{yyyy}/{mm}`
- **THEN** the file's `folderRule` is `{yyyy}/{mm}`
- **AND** its `x-agent` is still `{"lastRun": "2026-12-01", "count": 3}`

#### Scenario: the tag list, at the top and inside a category

- **WHEN** `_photocase/tag-list.json` holds `{"x-note": "手動整理過", "categories": [{"name": "人物", "x-sort": "manual", "tags": ["家人"]}]}` and the tag `朋友` is added to `人物`
- **THEN** the file's `x-note` is still `手動整理過`
- **AND** the category `人物` in the file still has `x-sort` with the value `manual`, and holds the tags `家人` and `朋友`

#### Scenario: a category that is renamed and moved

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "x-sort": "manual", "tags": ["家人"]}, {"name": "主題"}]}`, and the category `人物` is renamed to `People` and then moved into `主題`
- **THEN** the category `People` inside `主題` in the file has `x-sort` with the value `manual`, and holds the tag `家人`

#### Scenario: a template saved again under its name

- **WHEN** `_photocase/templates/旅行.json` holds `{"x-author": "小明", "tagList": {"x-old": 1}, "rules": {"x-old": 1}}` and the library is saved as the template `旅行`
- **THEN** the file's `x-author` is still `小明`
- **AND** the template `旅行` has the library's tags
- **AND** the file's `tagList` and `rules` are the library's, without `x-old`

#### Scenario: a field that only other versions of the settings have

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}", "x-agent": 1}`, the cloud drive keeps another version that holds `{"folderRule": "{yyyy}/{mm}", "x-agent": 2, "x-faces": "on"}` and a second one that holds `{"x-faces": "off", "x-map": true}`, and the library is brought up to date
- **THEN** the file's `x-agent` is 1, its `x-faces` is `on`, its `x-map` is `true`, and the folder rule is `{yyyy}`
- **AND** the cloud drive keeps no other version of the settings

#### Scenario: a field that only another version of the tag list has

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "x-sort": "manual", "categories": [{"name": "家人", "tags": ["外婆"]}]}]}`, the cloud drive keeps another version that holds `{"x-note": "另一台", "categories": [{"name": "人物", "x-sort": "name", "x-people": {"外婆": 3}, "categories": [{"name": "家人", "x-color": "red", "tags": ["外婆"]}]}]}`, and the library is brought up to date
- **THEN** the file's `x-note` is `另一台`, the category `人物` has `x-sort` with the value `manual` and `x-people` with the value `{"外婆": 3}`, and the category `家人` in it has `x-color` with the value `red`
- **AND** the cloud drive keeps no other version of the tag list

### Requirement: LIBRARY-4.1 A file that cannot be read is reported and left alone

IF the settings, the tag list, or a template is not valid JSON, or holds a value of another kind than the core expects there, `null` included, THEN the core SHALL report which file and SHALL leave it unchanged.

#### Scenario: a file cut off in the middle

- **WHEN** `_photocase/settings.json`, or `_photocase/tag-list.json`, holds `{"folderRule": ` and the core opens the folder
- **THEN** the core reports that file and opens no library
- **AND** the file still holds `{"folderRule": `, and nothing else is written

#### Scenario: a value of the wrong kind

- **WHEN** `_photocase/settings.json` holds `{"renaming": "yes"}`, `["folderRule", "{yyyy}"]`, `{"restrictedTags": "分級|限制級"}`, or `{"folderRule": null}`, and the core opens the folder
- **THEN** the core reports that file and opens no library
- **AND** the file is unchanged, and nothing else is written

#### Scenario: a value of the wrong kind in the tag list

- **WHEN** `_photocase/tag-list.json` holds `{"categories": "人物"}`, `{"categories": [{"name": "人物", "tags": [1, 2]}]}`, `{"categories": [{"name": "人物", "categories": "家人"}]}`, `{"categories": [{"name": "人物", "color": 3}]}`, `{"categories": [{"name": "人物", "icon": ["person"]}]}`, or `{"pinned": "人物"}`, and the core opens the folder
- **THEN** the core reports that file and opens no library
- **AND** the file is unchanged, and nothing else is written

#### Scenario: one template among others

- **WHEN** `_photocase/templates/壞掉的.json` holds `not json` and `_photocase/templates/旅行.json` is a template
- **THEN** reading the template `壞掉的` reports `_photocase/templates/壞掉的.json` and leaves it unchanged
- **AND** the library opens, and the template `旅行` can be read

#### Scenario: a value of the wrong kind in a template

- **WHEN** `_photocase/templates/旅行.json` holds `{"tagList": "人物", "rules": {}}` or `{"tagList": {}, "rules": {"renaming": 1}}`
- **THEN** reading the template `旅行` reports `_photocase/templates/旅行.json` and leaves it unchanged

#### Scenario: saving over a template that cannot be read

- **WHEN** `_photocase/templates/壞掉的.json` holds `not json` and the library is saved as the template `壞掉的`
- **THEN** the core reports `_photocase/templates/壞掉的.json` and leaves it unchanged

#### Scenario: a tag list that can no longer be read once the library is open

- **WHEN** a library with the tag `人物|家人`, which a record has, is open, `_photocase/tag-list.json` then holds `{"categories": [`, and through that library the tag is renamed to `親人` and the tag list saved, or a template is applied
- **THEN** the core reports `_photocase/tag-list.json`, which still holds `{"categories": [`
- **AND** no record, no log, and no other file has changed

#### Scenario: settings that can no longer be read once the library is open

- **WHEN** a library with the tag `人物|家人`, which a record has, is open, `_photocase/settings.json` then holds `not json`, and through that library the tag is renamed to `親人` and the tag list saved, or an earlier rename of that kind is undone, or a template with the tag `地點|京都` is applied, replacing the rules
- **THEN** the core reports `_photocase/settings.json`, since the settings may restrict that tag
- **AND** the tag list and the record are as they were, and no file has changed

### Requirement: LIBRARY-5.1 The settings hold the organizing rules

The core SHALL keep these organizing rules in a library's settings: the folder rule, the folder rule for screenshots and documents, whether renaming is on, the filename rule, the instructions for the agent, and the tags that count as restricted.

#### Scenario: all six rules are changed

- **WHEN** a library's rules are changed to the folder rule `{yyyy}/{mm}`, the folder rule for screenshots and documents `截圖/{yyyy}`, renaming on, the filename rule `{date} {original}`, the instructions `同一趟旅行放在一起。`, and the restricted tags `分級|限制級` and `人物|家人`
- **THEN** opening the folder again gives exactly these six rules
- **AND** the `restrictedTags` of `_photocase/settings.json` are the two texts `分級|限制級` and `人物|家人`

#### Scenario: settings written by hand

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}", "screenshotsFolderRule": "截圖", "renaming": true, "filenameRule": "{original}", "agentInstructions": "不要動舊照片。", "restrictedTags": ["分級|限制級"]}`
- **THEN** the library's rules are the folder rule `{yyyy}`, the folder rule for screenshots and documents `截圖`, renaming on, the filename rule `{original}`, the instructions `不要動舊照片。`, and the restricted tag `分級|限制級`

### Requirement: LIBRARY-6.1 A rule the settings do not state has its default

WHERE a library's settings do not state an organizing rule, the core SHALL use that rule's default.

#### Scenario: no settings

- **WHEN** the core opens a folder that has no settings
- **THEN** the folder rule is `{yyyy}/{yyyy}-{mm} {event}`
- **AND** the folder rule for screenshots and documents is `截圖與文件/{yyyy}`
- **AND** the filename rule is `{date} {keywords} {original}`
- **AND** the instructions for the agent are `時間和地點相近的照片放在同一個事件；跨月的旅行或活動整組放在開始的那個月；看不出事件就省略 {event}。`
- **AND** no tag counts as restricted

#### Scenario: settings that state one rule

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}"}`
- **THEN** the folder rule is `{yyyy}`, and every other rule has its default

### Requirement: LIBRARY-7.1 Renaming is off unless the library turns it on

WHERE a library's settings do not say whether renaming is on, the core SHALL treat it as off.

#### Scenario: no settings

- **WHEN** the core opens a folder that has no settings
- **THEN** renaming is off

#### Scenario: settings that do not mention renaming

- **WHEN** `_photocase/settings.json` holds `{"filenameRule": "{date} {original}"}`
- **THEN** renaming is off

#### Scenario: the library turns it on

- **WHEN** `_photocase/settings.json` holds `{"renaming": true}`
- **THEN** renaming is on

#### Scenario: the library says it is off

- **WHEN** `_photocase/settings.json` holds `{"renaming": false, "folderRule": "{yyyy}"}`
- **THEN** renaming is off, and the folder rule is `{yyyy}`

### Requirement: LIBRARY-8.2 Two templates are built in

The core SHALL offer two built-in templates, in this order: `生活照片` for everyday photos, and `插畫與漫畫` for illustrations and comics, neither of which restricts a tag.

#### Scenario: everyday photos

- **WHEN** the built-in template `生活照片` is read
- **THEN** its top-level categories are, in this order, `地點` (colour `red`, icon `mappin.and.ellipse`), `人物` (`orange`, `person.2.fill`), `主題` (`purple`, `sparkles`), `場景` (`green`, `mountain.2.fill`), `活動` (`blue`, `figure.walk`), and `類型` (`teal`, `square.stack.fill`)
- **AND** `地點` holds nothing
- **AND** `人物` holds the tags `家人`, `朋友`, `同事`
- **AND** `主題` holds the tags `交通工具`, `建築` and the categories `動物` (tags `貓`, `狗`, `鳥`), `食物` (`甜點`, `飲料`, `料理`), `自然` (`花`, `植物`, `天空`)
- **AND** `場景` holds the categories `戶外` (`海邊`, `山`, `街景`, `公園`), `室內` (`餐廳`, `咖啡廳`, `家`), `時段` (`日出`, `日落`, `夜景`)
- **AND** `活動` holds the tags `旅行`, `聚餐`, `生日`, `婚禮`, `畢業`, `演唱會`, `展覽` and the category `運動` (`登山`, `跑步`)
- **AND** `類型` holds the tags `截圖`, `螢幕錄影`, `白板`, `筆記` and the category `文件` (`收據`, `發票`, `票券`)
- **AND** its organizing rules are the defaults, with renaming off and no restricted tag

#### Scenario: illustrations and comics

- **WHEN** the built-in template `插畫與漫畫` is read
- **THEN** its top-level categories are, in this order, `類型` (colour `blue`, icon `square.stack.fill`), `作品` (`purple`, `books.vertical.fill`), `角色` (`pink`, `theatermasks.fill`), `作者` (`orange`, `paintbrush.pointed.fill`), `人物` (`mint`, `person.fill`), and `主題` (`indigo`, `sparkles`)
- **AND** `類型` holds the tags `插畫`, `漫畫`, `影片`, `動圖`, `設定集`
- **AND** `作品`, `角色`, `作者`, and `人物` hold nothing
- **AND** `主題` holds the categories `節日` (`聖誕`, `萬聖節`, `新年`), `季節` (`春`, `夏`, `秋`, `冬`), `場景` (`海邊`, `教室`, `城市`, `夜景`)
- **AND** its organizing rules are the defaults, with renaming off and no restricted tag

### Requirement: LIBRARY-9.2 A library is created from a template

WHEN a library is created from a template, the core SHALL write into it the template's categories and tags, the colour and the icon of each of its top-level categories, and each of its organizing rules, and nothing else of the template.

#### Scenario: a new library for illustrations

- **WHEN** a library is created from `插畫與漫畫` in a folder that holds only `封面.png`
- **THEN** the folder holds `_photocase/settings.json`, `_photocase/tag-list.json`, and `封面.png`
- **AND** opening the folder gives that template's categories, with their colours and icons, its tags, and its rules

#### Scenario: a template with rules of its own

- **WHEN** a library is created from a template with the tag `人物|家人`, the folder rule `{yyyy}/{mm}`, the folder rule for screenshots and documents `截圖/{yyyy}`, renaming on, the filename rule `{date} {original}`, the instructions `同一趟旅行放在一起。`, and the restricted tag `人物|家人`
- **THEN** opening the folder gives exactly these six rules

#### Scenario: a template written by hand

- **WHEN** `_photocase/templates/旅行.json` holds `{"x-author": "小明", "tagList": {"x-old": 1, "categories": [{"name": "地點", "color": "red", "x-sort": "manual", "categories": [{"name": "日本", "color": "blue", "icon": "flag", "x-sort": "name", "tags": ["京都"]}]}]}, "rules": {"x-old": 1, "folderRule": "{yyyy}"}}`, and a library is created from it in another folder
- **THEN** that library has the category `地點` with the colour `red`, the tag `地點|日本|京都`, and the folder rule `{yyyy}`
- **AND** neither its tag list nor its settings hold `x-author`, `x-old`, or `x-sort` anywhere, and the category `日本` in its tag list has neither a `color` nor an `icon`
- **AND** the template's file is unchanged

#### Scenario: a template made from a library's tag list

- **WHEN** a library is created from a template whose tag list is that of a library with `"x-note": "手動整理過"` at the top of its tag list, `"x-sort": "manual"` in the category `人物`, and the tag `人物|家人`
- **THEN** the new library has the tag `人物|家人`, and its tag list holds neither `x-note` nor `x-sort`

### Requirement: LIBRARY-10.1 Creating from a template never replaces a library's files

IF a folder already has settings or a tag list, THEN the core SHALL refuse to create a library from a template there and SHALL leave the folder unchanged.

#### Scenario: the folder has a tag list

- **WHEN** `_photocase/tag-list.json` holds `{"tags": ["待整理"]}` and a library is created there from a template
- **THEN** the core refuses
- **AND** the tag list file is unchanged, and no settings are written

#### Scenario: the folder has settings

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}"}` and a library is created there from a template
- **THEN** the core refuses
- **AND** the settings are unchanged, and no tag list is written

### Requirement: LIBRARY-11.1 A library is saved as a template

WHEN a library is saved as a template, the core SHALL write its categories, with their colours and icons, its tags, and each of its organizing rules, and nothing else of the library, to the one file that has the template's name among the library's templates.

#### Scenario: saved under a new name

- **WHEN** a library with the category `人物` (colour `orange`, icon `person.2.fill`), the tags `人物|家人` and `待整理`, and the folder rule `{yyyy}` is saved as the template `我的收藏`
- **THEN** the folder holds `_photocase/templates/我的收藏.json`
- **AND** the library's templates are `我的收藏`
- **AND** that template has the category `人物` with its colour and icon, the tags `人物|家人` and `待整理`, and the folder rule `{yyyy}`

#### Scenario: all six rules

- **WHEN** a library with the folder rule `{yyyy}/{mm}`, the folder rule for screenshots and documents `截圖/{yyyy}`, renaming on, the filename rule `{date} {original}`, the instructions `同一趟旅行放在一起。`, and the restricted tag `人物|家人` is saved as a template
- **THEN** that template has exactly these six rules

#### Scenario: fields the core does not recognize stay in the library

- **WHEN** a library whose settings hold `"x-agent": 1`, and whose tag list holds `"x-note": "手動整理過"` at the top and `"x-sort": "manual"` in the category `人物`, is saved as the template `我的收藏`
- **THEN** `_photocase/templates/我的收藏.json` has no `x-agent`, `x-note`, or `x-sort` anywhere

#### Scenario: saved again under the same name

- **WHEN** the tag `人物|朋友` is added and the library is saved as `我的收藏` again
- **THEN** the library's templates are still only `我的收藏`
- **AND** that template has the tags `人物|家人`, `人物|朋友`, and `待整理`

#### Scenario: pins are not part of a template

- **WHEN** a library whose only pin is `人物|家人` is saved as a template, and a library is created from that template
- **THEN** the new library reports its top-level category `人物` as pinned, and not `人物|家人`

### Requirement: LIBRARY-12.1 A template's name can be a file's name

IF the name given for a template is empty, is only white space, starts with `.`, or contains `/`, THEN the core SHALL refuse to save the template and SHALL write nothing.

#### Scenario: names that are refused

- **WHEN** a library is saved as a template with an empty name, or with the name `   ` (three spaces), `.旅行`, or `旅行/2026`
- **THEN** the core refuses, and the folder holds no `_photocase`

### Requirement: LIBRARY-13.2 A template is applied to a library

WHEN a template is applied to a library, the core SHALL add each category and tag of the template that the library lacks, after what its parent already holds and in the template's order, SHALL give each top-level category it adds the template's colour and icon, SHALL replace the organizing rules only when asked to, SHALL bring nothing else of the template into the library, and SHALL write what it changed to the library's files.

#### Scenario: the library has some of the template's names

- **WHEN** a library with the top-level category `我的最愛`, the category `類型` (no colour, no icon) holding the tags `漫画` and `照片`, the tag `主題|場景|森林`, and the folder rule `{yyyy}` gets `插畫與漫畫` applied without replacing the rules
- **THEN** `類型` holds `漫画`, `照片`, `插畫`, `影片`, `動圖`, and `設定集`, in this order, and no `漫畫`
- **AND** its top-level categories are, in this order, its own `我的最愛`, `類型`, and `主題`, then the template's `作品`, `角色`, `作者`, and `人物`
- **AND** the tag list has one category `主題|場景`, which holds `森林`, `海邊`, `教室`, `城市`, and `夜景`
- **AND** `類型` still has no colour and no icon, and `作品` has the colour `purple` and the icon `books.vertical.fill`
- **AND** the folder rule is still `{yyyy}`
- **AND** opening the folder again gives the same tag list and rules

#### Scenario: tags outside every category

- **WHEN** a library with the tags `待整理` and `人物|朋友` gets a template applied that has the tags `待整理`, `精選`, and `人物|家人`
- **THEN** the library's tags are `待整理`, `人物|朋友`, `精選`, and `人物|家人`

#### Scenario: asked to replace the rules

- **WHEN** a template with the folder rule `{yyyy}/{mm}`, the folder rule for screenshots and documents `截圖/{yyyy}`, renaming on, the filename rule `{date} {original}`, the instructions `同一趟旅行放在一起。`, and the restricted tag `人物|家人` is applied to a library with the folder rule `{yyyy}`, replacing the rules
- **THEN** the library has exactly the template's six rules, also after the folder is opened again

#### Scenario: names that are also used elsewhere

- **WHEN** a template with the tag `作品|原神` and the category `角色|原神` is applied to a library
- **THEN** both are added, and the core reports no name used elsewhere and nothing to merge

#### Scenario: a template written by hand

- **WHEN** a library without a category has a template whose file holds `{"x-author": "小明", "tagList": {"x-old": 1, "categories": [{"name": "地點", "color": "red", "x-sort": "manual", "categories": [{"name": "日本", "color": "blue", "icon": "flag", "x-sort": "name", "tags": ["京都"]}]}]}, "rules": {"x-old": 1, "folderRule": "{yyyy}"}}`, and it is applied, replacing the rules
- **THEN** the library has the category `地點` with the colour `red`, the tag `地點|日本|京都`, and the folder rule `{yyyy}`
- **AND** neither its tag list nor its settings hold `x-author`, `x-old`, or `x-sort` anywhere, and the category `日本` in its tag list has neither a `color` nor an `icon`

#### Scenario: a category added inside one that the library has

- **WHEN** a library has the category `地點`, and gets a template applied whose tag list is that of another library, where `地點` holds the category `日本` with the `color` `blue` and `"x-sort": "name"`
- **THEN** `地點` holds the category `日本`, which has neither a `color` nor an `x-sort` in the library's tag list

### Requirement: LIBRARY-14.1 A template that cannot be applied changes nothing

IF applying a template would give a category and a tag with the same parent the same name, THEN the core SHALL refuse to apply it, SHALL say which name in the library it collides with, and SHALL leave the library's categories, tags, and organizing rules unchanged.

#### Scenario: the library's tag meets the template's category

- **WHEN** a library whose only tag is `角色|原神`, and which has no settings, gets a template applied that has the tags `作品|原神` and `角色|原神|胡桃` and the folder rule `{yyyy}/{mm}`, replacing the rules
- **THEN** the core refuses and names the tag `角色|原神`
- **AND** the tag list still has only the category `角色` and the tag `角色|原神`, and no `作品`
- **AND** the library's rules are still the defaults
- **AND** `_photocase/tag-list.json` is unchanged, and no settings are written

#### Scenario: the library's category meets the template's tag

- **WHEN** a library whose only tag is `角色|原神|胡桃` gets a template applied that has the tags `作品|原神` and `角色|原神`
- **THEN** the core refuses and names the category `角色|原神`
- **AND** the tag list still has only the categories `角色` and `角色|原神` and the tag `角色|原神|胡桃`

#### Scenario: a tag that another library added meanwhile

- **WHEN** two libraries are opened on one folder with the category `角色`, the first adds the tag `角色|原神`, and a template with the tag `地點|京都` and the category `角色|原神` is applied to the second, replacing the rules
- **THEN** the core refuses the template and names the tag `角色|原神`, and no file has changed since the first library saved

### Requirement: LIBRARY-15.1 A tag list that breaks the rules for names is reported and left alone

IF the tag list, or the tag list in a template, holds at any depth a category without a name, a name that is empty, contains `|`, or has white space around it, or two categories or tags with the same parent and the same name, THEN the core SHALL report which file and SHALL leave it unchanged.

#### Scenario: names the tag list would refuse

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"tags": ["家人"]}]}`, `{"tags": [""]}`, `{"tags": ["A|B"]}`, or `{"categories": [{"name": " 人物"}]}`, and the core opens the folder
- **THEN** the core reports `_photocase/tag-list.json` and opens no library
- **AND** the file is unchanged, and nothing else is written

#### Scenario: such a name inside a category

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "tags": [" 家人"]}]}`, `{"categories": [{"name": "人物", "tags": [""]}]}`, `{"categories": [{"name": "人物", "categories": [{"name": "A|B"}]}]}`, or `{"categories": [{"name": "人物", "categories": [{"tags": ["家人"]}]}]}`, and the core opens the folder
- **THEN** the core reports `_photocase/tag-list.json` and opens no library
- **AND** the file is unchanged, and nothing else is written

#### Scenario: the same name twice under one parent

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "類型", "tags": ["Cosplay", "cosplay"]}]}`, `{"categories": [{"name": "人物"}, {"name": "人物"}]}`, or `{"categories": [{"name": "待整理"}], "tags": ["待整理"]}`, and the core opens the folder
- **THEN** the core reports `_photocase/tag-list.json` and opens no library
- **AND** the file is unchanged, and nothing else is written

#### Scenario: the same name written another way, or deeper

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "外觀", "tags": ["頭髮", "头发"]}]}`, `{"tags": ["ＡＢＣ", "abc"]}`, or `{"categories": [{"name": "角色", "categories": [{"name": "原神"}, {"name": "原神"}]}]}`, and the core opens the folder
- **THEN** the core reports `_photocase/tag-list.json` and opens no library
- **AND** the file is unchanged, and nothing else is written

#### Scenario: in a template

- **WHEN** `_photocase/templates/旅行.json` holds `{"tagList": {"tags": ["京都", "京都"]}, "rules": {}}`
- **THEN** reading the template `旅行` reports `_photocase/templates/旅行.json` and leaves it unchanged

### Requirement: LIBRARY-16.1 A template the library does not have is reported

IF a template is read by a name that no template of the library has, THEN the core SHALL report that the library has no template of that name.

#### Scenario: a name with no file

- **WHEN** the template `旅行` is read in a library whose only template is `我的收藏`
- **THEN** the core reports that the library has no template `旅行`, and writes nothing

### Requirement: LIBRARY-17.3 Restricted tags follow what they name

WHEN a tag list is saved in which a category or a tag was renamed, moved, or merged into another, by itself or with a category it was in, and no earlier save, through any library value, saved that change, whether or not a restricted tag named it then, the core SHALL restrict its path in the saved tag list where a path that it had before such a change is one of the restricted tags in any of the three places (Purpose), or was inside one of them and the new path is inside none, SHALL put the paths that it adds to the restricted tags of the settings last, SHALL keep, of all the restricted tags with the same names (TAGS-5.1), only the first, SHALL leave every other restricted tag of the settings as it is written, and SHALL write the settings only when the save restricts a path.

#### Scenario: a restricted tag is renamed

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, the tag `分級|限制級` is renamed to `R18`, and the tag list is saved
- **THEN** the restricted tags are `分級|限制級`, `人物|家人`, `分級|R18`, in this order, also after the folder is opened again
- **AND** the `restrictedTags` of `_photocase/settings.json` are these three texts
- **AND** every other rule, and every field of the settings the core does not recognize, is as it was

#### Scenario: a restricted category is renamed

- **WHEN** the restricted tags are `角色|原神`, `角色|原神|胡桃`, `人物|家人`, the category `角色|原神` is renamed to `Genshin`, and the tag list is saved
- **THEN** the restricted tags are `角色|原神`, `角色|原神|胡桃`, `人物|家人`, in this order, and, after them, `角色|Genshin` and `角色|Genshin|胡桃`

#### Scenario: a restricted tag is moved

- **WHEN** the restricted tags are `人物|家人` and `分級|限制級`, the tag `人物|家人` is moved into `私人`, and the tag list is saved
- **THEN** the restricted tags are `人物|家人`, `分級|限制級`, `私人|家人`, in this order

#### Scenario: a restricted tag inside a moved category

- **WHEN** the restricted tags are `分級|成人|限制級` and `人物|家人`, the category `分級` is moved into `其他`, and the tag list is saved
- **THEN** the restricted tags are `分級|成人|限制級`, `人物|家人`, `其他|分級|成人|限制級`, in this order

#### Scenario: a tag that leaves a restricted category

- **WHEN** the restricted tags are `私人` and `分級|限制級`, the tag `私人|小明` is moved into `人物`, or merged into the tag `朋友|阿明`, and the tag list is saved
- **THEN** the restricted tags are `私人`, `分級|限制級`, and `人物|小明`, or `朋友|阿明`, in this order

#### Scenario: a category that leaves a restricted category

- **WHEN** the restricted tag is `私人`, the category `私人|家` with the tags `爸爸` and `媽媽` is moved into `人物`, and the tag list is saved
- **THEN** the restricted tags are `私人` and `人物|家`

#### Scenario: a tag that stays inside a restricted category

- **WHEN** the restricted tags are `私人` and `秘密`, the tag `私人|小明` is renamed to `阿明`, or moved into the category `私人|朋友`, or into the category `秘密`, and the tag list is saved
- **THEN** `_photocase/settings.json` is unchanged

#### Scenario: a restricted tag is merged into another restricted tag

- **WHEN** the restricted tags are `分級|R18`, `人物|家人`, `分級|限制級`, the tag `分級|R18` is merged into `分級|限制級`, and the tag list is saved
- **THEN** the restricted tags are still these three, in this order

#### Scenario: a category with restricted tags inside it is merged into another

- **WHEN** `角色|Genshin` holds the tags `雷电将军` and `鍾離`, `角色|原神` holds the tag `雷電將軍`, the restricted tags are `角色|Genshin|鍾離`, `角色|Genshin`, `角色|原神|雷電將軍`, `角色|Genshin|雷电将军`, `角色|原神`, `角色|Genshin` is merged into `角色|原神`, and the tag list is saved
- **THEN** the restricted tags are these five and, after them, `角色|原神|鍾離`

#### Scenario: two changes before one save

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, the tag `分級|限制級` is renamed to `R18`, the category `分級` is then moved into `其他`, and the tag list is saved once
- **THEN** the restricted tags are `分級|限制級`, `人物|家人`, `其他|分級|R18`, in this order

#### Scenario: a second change after the first was saved

- **WHEN** the restricted tag is `分級|限制級`, the tag is renamed to `R18` and the tag list is saved, the category `分級` is then renamed to `Rating`, and the tag list is saved
- **THEN** the restricted tags are `分級|限制級`, `分級|R18`, `Rating|R18`, in this order

#### Scenario: a restricted name that the tag list does not have

- **WHEN** a record has the restricted tag `分級|限制級`, which the tag list does not have, a tag `限制級` is added to `分級` and then renamed to `R18`, or the tag `分級|輔導級` is renamed to `限制級` and the category `分級` then moved into `其他`, and the tag list is saved once
- **THEN** the record has the tag `分級|R18`, or `其他|分級|限制級`, and that tag is restricted, as is `分級|限制級`

#### Scenario: a tag gets back a name that another device took off the restricted tags

- **WHEN** the `MacBook` renames the restricted tag `分級|限制級`, which a record has, to `R18` at 09:00 and back to `限制級` at 10:00, and saves the tag list each time, the `iPhone`'s log then arrives with a change of 09:30 that took `分級|限制級` off the restricted tags, and the library is brought up to date
- **THEN** the record has the tag `分級|限制級`, and the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: a restricted tag written another way

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制级"]}`, the tag list has the tag `分級|限制級`, the category `分級` is renamed to `Rating`, and the tag list is saved
- **THEN** the restricted tags are `分級|限制级` and `Rating|限制級`

#### Scenario: a change is applied once

- **WHEN** the restricted tag is `分級|限制級`, the tag is renamed to `R18` and the tag list is saved, a tag `限制級` is then added to `分級` and the tag list is saved, the restricted tags are set to `分級|限制級` alone, a tag `朋友` is then added to `人物`, and the tag list is saved
- **THEN** the restricted tag is `分級|限制級` alone, also after the folder is opened again
- **AND** this holds whether each change is made to the tag list that was saved before or to the one the library has after the save

#### Scenario: a change saved through a library opened after it

- **WHEN** the restricted tag is `分級|限制級`, the tag is renamed to `R18` in the tag list a library has, the folder is opened again as a second library, and the second library saves that tag list
- **THEN** the restricted tags are `分級|限制級` and `分級|R18`, also after the folder is opened again

#### Scenario: a change one library saved is not applied again by another

- **WHEN** the restricted tag is `分級|限制級`, the tag is renamed to `R18` and a library saves the tag list, a tag `限制級` is then added to `分級` and the library saves the tag list, the restricted tags are set to `分級|限制級` alone, the folder is opened again as a second library, a tag `朋友` is then added to `人物` in the same tag list, and the second library saves it
- **THEN** the restricted tag is `分級|限制級` alone, also after the folder is opened again

#### Scenario: the restricted tags beside one that follows

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制级", "舊的|標籤", "人物|家人"]}`, the tag list has the tags `分級|限制級` and `人物|家人`, the tag `人物|家人` is renamed to `親人`, and the tag list is saved
- **THEN** the `restrictedTags` of `_photocase/settings.json` are the four texts `分級|限制级`, `舊的|標籤`, `人物|家人`, `人物|親人`

#### Scenario: a change that names no restricted tag

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制级", "舊的|標籤"],   "folderRule": "{yyyy}"}`, the tag list has the tags `分級|限制級` and `人物|家人`, the tag `人物|家人` is renamed to `親人`, and the tag list is saved
- **THEN** `_photocase/settings.json` is unchanged, and the restricted tags are `分級|限制级` and `舊的|標籤`

#### Scenario: a library without settings

- **WHEN** a library without settings has the tag `人物|家人`, the tag is renamed to `親人`, and the tag list is saved
- **THEN** the core writes no settings

#### Scenario: a restriction that this library lacks

- **WHEN** the `MacBook` opens a library with the tag `人物|家人` and no restricted tag, the `iPhone` then restricts `人物|家人` at 09:00, and the `MacBook`, through the library it opened, renames the tag to `親人` and saves the tag list at 10:00
- **THEN** the restricted tags are `人物|家人` and `人物|親人`, in that library and in the folder when it is opened again
- **AND** they still are once the library is brought up to date

#### Scenario: what is inside a category that another device restricted

- **WHEN** a library is open, another device then restricts `角色|原神`, `人物|家人`, and `角色|原神|胡桃`, and through the library that was open the category `角色|原神` is renamed to `Genshin` and the tag list saved
- **THEN** the restricted tags are `角色|原神`, `人物|家人`, `角色|原神|胡桃`, in this order, and, after them, `角色|Genshin` and `角色|Genshin|胡桃`

#### Scenario: a tag that another device restricted is moved or merged

- **WHEN** a library is open, another device then restricts `人物|家人` and `地點|京都`, and through the library that was open `人物|家人` is moved into `私人`, or merged into `朋友|阿明`, and the tag list saved
- **THEN** the restricted tags are `人物|家人`, `地點|京都`, and, after them, `私人|家人`, or `朋友|阿明`, also once the library is brought up to date

#### Scenario: a restriction that only the settings hold

- **WHEN** a library with the tag `人物|家人` and no restricted tag is open, `_photocase/settings.json` is then given the restricted tag `人物|家人` by hand, and through that library the tag is renamed to `親人` and the tag list saved
- **THEN** the restricted tags are `人物|家人` and `人物|親人`

#### Scenario: a restriction that only a log holds

- **WHEN** the settings hold the restricted tag `私人`, the `iPhone`'s log holds a change of 09:00 that restricted `人物|家人`, which the settings lost, and the `MacBook` renames `人物|家人` to `親人` and saves the tag list at 10:00
- **THEN** the restricted tags are `私人`, `人物|家人`, `人物|親人`, in this order, also once the library is brought up to date

#### Scenario: a tag that leaves a category that is restricted elsewhere

- **WHEN** the settings hold the restricted tag `分級|限制級`, the category `私人` is restricted only by a change in the `iPhone`'s log, or only in a library that is open, and through the library that is open the tag `私人|小明` is moved into `人物` and the tag list saved
- **THEN** the restricted tags are `分級|限制級` and `人物|小明`, in this order, in that library and in the folder when it is opened again

#### Scenario: a restriction that a log took back

- **WHEN** the settings hold the restricted tag `私人`, a log holds a change of 08:00 that restricted `人物|家人` and one of 09:00 that stopped restricting it, and `人物|家人` is renamed to `親人` and the tag list saved
- **THEN** `_photocase/settings.json` is unchanged, and the restricted tag is `私人`

#### Scenario: a restriction that only this library has

- **WHEN** a library with the restricted tag `人物|家人` is open, its settings are then replaced by ones whose only restricted tag is `私人`, and through that library `人物|家人` is renamed to `親人` and the tag list saved
- **THEN** the restricted tags are `私人`, `人物|家人`, `人物|親人`, in this order

#### Scenario: two copies of one tag list

- **WHEN** the restricted tag is `分級|限制級`, that tag is renamed to `R18` in one copy of a library's tag list, `人物|家人` is renamed to `親人` in another copy of it, and the second copy is saved, and then the first
- **THEN** the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: a tag that is restricted under a name that another tag gave up

- **WHEN** no tag is restricted, the tag `分級|限制級` is renamed to `R18` and the tag list is saved, a tag `限制級` is then added to `分級` and the tag list is saved, the restricted tag is set to `分級|限制級`, a tag `朋友` is then added to `人物` in the tag list that was saved, and the tag list is saved
- **THEN** the restricted tag is `分級|限制級`

#### Scenario: restricted tags that already named one tag

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制级", "人物|家人", "分級|限制級"]}`, the tag list has the tags `分級|限制級` and `人物|家人`, the tag `人物|家人` is renamed to `親人`, and the tag list is saved
- **THEN** the `restrictedTags` of `_photocase/settings.json` are the three texts `分級|限制级`, `人物|家人`, `人物|親人`

### Requirement: LIBRARY-18.1 Two versions of the tag list become one

WHEN a library is brought up to date and the cloud drive keeps other versions of the tag list, the core SHALL add to the tag list each category and tag of each other version that it lacks, as it adds those of a template (LIBRARY-13.2) but with every field that a category has in that version, SHALL take nothing from a version that cannot be added (LIBRARY-14.1), SHALL keep that version and say which name in the tag list it collides with, without reporting the tag list as a file that cannot be read, SHALL write the tag list only where something was added, and SHALL then remove the versions it added.

#### Scenario: each device added a tag

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "tags": ["家人", "朋友"]}]}`, the cloud drive keeps another version that holds `{"categories": [{"name": "人物", "tags": ["家人", "同事"]}, {"name": "地點", "color": "red", "icon": "mappin.and.ellipse", "tags": ["京都"]}]}`, and the library is brought up to date
- **THEN** `人物` holds the tags `家人`, `朋友`, `同事`, in this order, and the top-level categories are `人物`, `地點`
- **AND** `地點` has the colour `red` and the icon `mappin.and.ellipse`, and holds the tag `京都`
- **AND** the library that was brought up to date has this tag list, and so has the folder when it is opened again
- **AND** the cloud drive keeps no other version of the tag list, and at the moment the other version was removed, the file already held the tags `同事` and `京都`

#### Scenario: what the tag list has stays as it is

- **WHEN** `_photocase/tag-list.json` holds `{"x-note": "手動整理過", "categories": [{"name": "人物", "color": "orange", "x-sort": "manual", "tags": ["家人"]}, {"name": "地點"}], "pinned": ["人物|家人"]}`, and the other version holds `{"x-note": "另一台", "categories": [{"name": "地點", "color": "red"}, {"name": "人物", "color": "blue", "tags": ["朋友"]}], "pinned": ["地點"]}`
- **THEN** the top-level categories are `人物`, `地點`, in this order, and `人物` holds the tags `家人`, `朋友`
- **AND** `人物` has the colour `orange` and `x-sort` with the value `manual`, `地點` has no colour, the pin is `人物|家人`, and the file's `x-note` is `手動整理過`

#### Scenario: fields the core does not recognize in a category that is added

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物"}]}`, and the other version holds `{"categories": [{"name": "人物"}, {"name": "地點", "x-sort": "manual", "tags": ["京都"]}]}`
- **THEN** the category `地點` in the file has `x-sort` with the value `manual`, and holds the tag `京都`

#### Scenario: one device renamed a tag

- **WHEN** the tag list holds the tag `人物|親人`, which one device renamed from `家人`, and the other version holds the tags `人物|家人` and `人物|朋友`
- **THEN** `人物` holds the tags `親人`, `家人`, `朋友`, in this order

#### Scenario: a version that cannot be added

- **WHEN** the tag list holds only the tag `角色|原神`, and the other version holds the tags `作品|原神` and `角色|原神|胡桃`
- **THEN** the core names the tag `角色|原神` as what a version collides with, and reports no file as one that cannot be read
- **AND** `_photocase/tag-list.json` is unchanged, and the cloud drive still keeps that version

#### Scenario: one version cannot be added, and another can

- **WHEN** the tag list holds only the tag `角色|原神`, the first other version holds the tag `角色|原神|胡桃`, and the second holds the tags `角色|原神` and `角色|鍾離`
- **THEN** the tag list has the tags `角色|原神` and `角色|鍾離`, and the core names the tag `角色|原神` as what a version collides with
- **AND** the cloud drive still keeps the first version, and no longer the second

#### Scenario: two other versions

- **WHEN** the tag list holds the tag `人物|家人`, one other version holds the tags `人物|家人` and `人物|朋友`, and a second holds the tags `人物|家人` and `地點|京都`
- **THEN** the tag list has the tags `人物|家人`, `人物|朋友`, `地點|京都`, and the cloud drive keeps neither version

#### Scenario: the other version has nothing more

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "tags": ["家人", "朋友"]}],   "pinned": []}`, and the other version holds `{"categories": [{"name": "人物", "tags": ["朋友"]}]}`
- **THEN** `_photocase/tag-list.json` is unchanged, and the cloud drive keeps no other version of it

### Requirement: LIBRARY-19.3 Two versions of the settings become one

WHEN a library is brought up to date and the cloud drive keeps other versions of the settings, the core SHALL keep every rule as the settings have it, SHALL add, after the restricted tags of the settings and in each version's order, each restricted tag of an other version whose path has the same names (TAGS-5.1) as none of them, SHALL state the latest `restrictedTagsChanged` and, for each restricted tag, the latest time (LIBRARY-38.1) that the settings and these versions state, SHALL write the settings only where a restricted tag was added, one of these times is later than the one they stated, or a field was added that the core does not recognize (LIBRARY-3.2), and SHALL then remove the other versions.

#### Scenario: each device changed the settings

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}", "restrictedTags": ["分級|限制級"], "x-agent": 1}`, the cloud drive keeps another version that holds `{"folderRule": "{yyyy}/{mm}", "renaming": true, "restrictedTags": ["人物|家人", "分級|限制级", "私人"], "x-agent": 2}`, and the library is brought up to date
- **THEN** the folder rule is `{yyyy}`, renaming is off, and the restricted tags are `分級|限制級`, `人物|家人`, `私人`, in this order
- **AND** the library that was brought up to date has these rules, and so has the folder when it is opened again
- **AND** the file's `x-agent` is 1
- **AND** the cloud drive keeps no other version of the settings, and at the moment the other version was removed, the file already held the restricted tag `人物|家人`

#### Scenario: the other version restricts nothing more

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制級"],   "folderRule": "{yyyy}"}`, and the other version holds `{"folderRule": "{yyyy}/{mm}", "restrictedTags": ["分級|限制級"]}`
- **THEN** `_photocase/settings.json` is unchanged, and the cloud drive keeps no other version of it

#### Scenario: a tag that the other version restricted again

- **WHEN** the `iPhone`'s log holds a change that restricted `私人` at 09:00 and one that stopped restricting it at 10:00, `_photocase/settings.json` holds the restricted tag `人物|家人`, or that and `私人`, with the `restrictedTagsChanged` 10:00, the cloud drive keeps another version that holds both with the `restrictedTagsChanged` 11:00 and this time for `私人` (LIBRARY-38.1), because the `MacBook` restricted it again at 11:00 and its log has not come, and the library is brought up to date
- **THEN** the restricted tags are `人物|家人` and `私人`, and the `restrictedTagsChanged` of the settings is `2026-12-20T11:00:00.000Z` (LIBRARY-23.3)
- **AND** the cloud drive keeps no other version of the settings, and bringing the library up to date a second time changes no file
- **AND** where the `iPhone` has also restricted `工作` at 11:20, in its log and in `_photocase/settings.json`, `工作` is a restricted tag as well, and the `restrictedTagsChanged` is `2026-12-20T11:20:00.000Z`

#### Scenario: a tag that the other version writes another way

- **WHEN** `_photocase/settings.json` holds the restricted tag `分級|限制级` with the time 09:00 (LIBRARY-38.1), the other version `分級|限制級` with the time 11:00, the `iPhone`'s log holds a change that stopped restricting `分級|限制級` at 10:00, and the library is brought up to date
- **THEN** the restricted tag is `分級|限制级` alone, and the settings state 11:00 for it

### Requirement: LIBRARY-20.1 Of two versions of a template, the file stays

WHEN a library is brought up to date and the cloud drive keeps other versions of a template, the core SHALL leave the template as it is and SHALL remove the other versions.

#### Scenario: a template saved on two devices

- **WHEN** `_photocase/templates/旅行.json` holds a template with the tag `地點|京都`, the cloud drive keeps another version with the tag `地點|奈良`, and the library is brought up to date
- **THEN** `_photocase/templates/旅行.json` is unchanged, and the template `旅行` has the tag `地點|京都` and no `地點|奈良`
- **AND** the cloud drive keeps no other version of it

### Requirement: LIBRARY-21.1 A version that cannot be read is kept and reported

IF an other version of the settings, the tag list, a template, or a tag file is not valid JSON, or holds what the core would report in that file, THEN the core SHALL report the file it is a version of, SHALL take nothing from that version, and SHALL NOT remove it.

#### Scenario: a version of the tag list

- **WHEN** `_photocase/tag-list.json` holds the tag `人物|家人`, the cloud drive keeps one other version that holds `{"categories": [`, or `{"categories": 5}`, and a second that holds the tags `人物|家人` and `人物|朋友`, and the library is brought up to date
- **THEN** the core reports `_photocase/tag-list.json`
- **AND** the tag list has the tags `人物|家人` and `人物|朋友`
- **AND** the cloud drive still keeps the first version, and no longer the second

#### Scenario: a version of the settings, and of a template

- **WHEN** the cloud drive keeps another version of `_photocase/settings.json` that holds `{"renaming": "yes"}`, and another version of `_photocase/templates/旅行.json` that holds `{"tagList": 5, "rules": {}}`
- **THEN** the core reports both files, leaves both unchanged, and the cloud drive still keeps both versions

#### Scenario: a version of a tag file

- **WHEN** `旅行/_photocase.json` holds a record for `IMG_0001.jpg` with the rating 5, and the cloud drive keeps another version that holds `{"records": [{"filename": "IMG_0001.jpg", "rating": 6}]}`
- **THEN** the core reports `旅行/_photocase.json`, the record still has the rating 5, and the cloud drive still keeps that version

### Requirement: LIBRARY-22.3 A device's change to the restricted tags goes to its log first

WHEN a device changes the restricted tags, by saving the rules, by saving a tag list (LIBRARY-17.3, LIBRARY-24.1), or by an undo (LIBRARY-25.1), the core SHALL give them the time of the change, or, where that is not later than each of the times that the settings file states at that moment (LIBRARY-38.1), the times (`changed`) of the changes to the restricted tags that the logs hold, and the `time` of each of their lines with `tagChanges` (RECORDS-36.1), the time one millisecond after the latest of these, SHALL append to the device's log, in the line of that change (RECORDS-15.3) and before it writes the settings, a `restrictedTags` with that time as `changed`, the tags that the change restricts as `added`, also one that the settings hold already, and the tags that it stops restricting as `removed`, which for a save of the rules are those in which they differ from the rules that library had, SHALL also state as `removed`, where a save of the rules stops restricting a category, each tag inside it that is then no longer restricted and of which another name (Purpose) still is, though the settings hold that tag until an update (LIBRARY-39.1), SHALL also state as `added`, where a save of the rules stops restricting a tag, each tag that is, or holds, another name of that tag and that the saved rules, the settings, or the logs still restrict, SHALL add that one to the settings where they lack it, and SHALL write that time to the settings as `restrictedTagsChanged`.

#### Scenario: one tag is restricted, and another no longer is

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, the settings state no time for them, and the device `MacBook` sets them to `分級|限制級` and `私人` at 2026-12-20 09:00:00.000 UTC
- **THEN** the device's log holds one line, with the `device` `MacBook`, the `time` `2026-12-20T09:00:00.000Z`, no entry in `records`, and a `restrictedTags` with the `changed` `2026-12-20T09:00:00.000Z`, the `added` `私人`, and the `removed` `人物|家人`
- **AND** the `restrictedTagsChanged` of `_photocase/settings.json` is `2026-12-20T09:00:00.000Z`, and every other rule and field of the settings is as it was
- **AND** the core lists that change with what it did to the restricted tags

#### Scenario: a clock that is behind

- **WHEN** the settings state the `restrictedTagsChanged` `2026-12-20T09:05:00.000Z`, and a device changes the restricted tags at 09:00:00.000 by its own clock, and again at 09:30:00.000
- **THEN** the `changed` of the two lines are `2026-12-20T09:05:00.001Z` and `2026-12-20T09:30:00.000Z`, and the settings state the second

#### Scenario: a logged change later than the settings

- **WHEN** the settings hold the restricted tag `人物|家人` with the `restrictedTagsChanged` 08:00, the `iPhone`'s log holds a change that restricted `私人` at 08:50 and one that stopped restricting it at 09:00, and the `MacBook` restricts `私人` at 08:30 by its own clock
- **THEN** the `MacBook`'s line has the `changed` `2026-12-20T09:00:00.001Z`
- **AND** once the library is brought up to date, the restricted tags are `人物|家人` and `私人`

#### Scenario: a clock that is behind a rename

- **WHEN** the settings hold the restricted tags `分級|限制級` and `分級|R18` and state no time, the `iPhone`'s log holds a save of the tag list of 09:00 that renamed `分級|限制級` to `R18` in a record and changed no restricted tag, and the `MacBook` sets the restricted tags to `分級|R18` alone at 08:30 by its own clock
- **THEN** the `MacBook`'s line has the `changed` `2026-12-20T09:00:00.001Z`
- **AND** once the library is brought up to date, the restricted tag is still `分級|R18` alone

#### Scenario: a clock that is behind a rename whose log has not come

- **WHEN** the same settings also state 09:00 for each of the two tags (LIBRARY-38.1), because they are the `iPhone`'s, whose log has not come, and the `MacBook` stops restricting both at 08:30 by its own clock
- **THEN** the `MacBook`'s line has the `changed` `2026-12-20T09:00:00.001Z`
- **AND** once that line comes to the `iPhone`, whose settings still have both tags, and its library is brought up to date, no tag is restricted

#### Scenario: one of two names of a tag is taken off

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, a record has the tag `分級|限制級`, the tag is renamed to `R18` and the tag list saved, and the restricted tags are then set to `人物|家人` and `分級|R18`
- **THEN** the log's last line has a `restrictedTags` with the `added` `分級|R18` and the `removed` `分級|限制級`

#### Scenario: another name that the library which saves does not know

- **WHEN** the `MacBook` opens a library that restricts `分級|限制級`, a tag that a record has, the `iPhone` renames that tag to `R18` at 09:00, the `iPhone`'s log comes, which restricts `分級|R18`, or a log that holds the rename alone comes together with settings that hold both names, and the `MacBook`, whose open library does not know the new name, sets the restricted tags to none at 10:00
- **THEN** the `MacBook`'s line in the log has a `restrictedTags` with the `added` `分級|R18` and the `removed` `分級|限制級`, and `分級|R18` is the only restricted tag of the settings
- **AND** it still is once the library is brought up to date

#### Scenario: a name inside a restricted category stays

- **WHEN** the restricted tags are `分級|限制級` and `私人`, a record has the tag `分級|限制級`, the tag is moved into `私人` and the tag list saved, and the restricted tag is then set to `私人` alone
- **THEN** the log's last line has a `restrictedTags` with the `added` `私人` and the `removed` `分級|限制級` and `私人|限制級`

#### Scenario: a category is taken off that a restricted tag was moved into

- **WHEN** the restricted tags are `分級` and `私人`, a record has the tag `分級|甲`, the tag is moved into `私人` and the tag list saved, and the restricted tag is then set to `分級` alone
- **THEN** the log's last line has a `restrictedTags` with the `added` `分級` and the `removed` `私人` and `私人|甲`

#### Scenario: another rule changes

- **WHEN** a device saves rules with another folder rule and the same restricted tags
- **THEN** the log has no new line, and the `restrictedTagsChanged` of the settings is as it was

#### Scenario: a restricted tag follows the tag list

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, a record has the tag `分級|限制級`, the tag is renamed to `R18`, and a device saves the tag list at 09:00
- **THEN** the log has one new line, with one entry in `records` and a `restrictedTags` with the `added` `分級|R18` and nothing in `removed`
- **AND** the settings state the `restrictedTagsChanged` `2026-12-20T09:00:00.000Z`

#### Scenario: a restricted tag is merged into one that the settings hold already

- **WHEN** the restricted tags are `分級|R18` and `分級|限制級`, `分級|R18` is merged into `分級|限制級`, and a device saves the tag list at 09:00
- **THEN** the log's new line has a `restrictedTags` with the `added` `分級|限制級`, and nothing in `removed`
- **AND** the settings state the `restrictedTagsChanged` `2026-12-20T09:00:00.000Z`, and hold the same two restricted tags

#### Scenario: a restricted tag that this library lacks follows the tag list

- **WHEN** the `MacBook` opens a library without a restricted tag, the `iPhone` then restricts `人物|家人` at 09:00, and the `MacBook` renames that tag to `親人` and saves the tag list at 08:30 by its own clock
- **THEN** the `MacBook`'s line in the log has a `restrictedTags` with the `changed` `2026-12-20T09:00:00.001Z`, the `added` `人物|親人`, and nothing in `removed`

#### Scenario: a restricted tag that only this library has follows the tag list

- **WHEN** the `MacBook` opens a library with the restricted tag `人物|家人`, which no log holds, the settings are then replaced by ones without a restricted tag, and through that library the tag is renamed to `親人` and the tag list saved
- **THEN** the `MacBook`'s line in the log has a `restrictedTags` with the `added` `人物|家人` and `人物|親人`, and nothing in `removed`

#### Scenario: rules saved from an older copy

- **WHEN** the settings hold the restricted tag `人物|家人`, the `MacBook` opens the library, the `iPhone` then restricts `私人` at 09:00, and the `MacBook` sets the restricted tags of the library it opened to `人物|家人` and `工作` at 08:30 by its own clock
- **THEN** the `MacBook`'s line in the log has the `changed` `2026-12-20T09:00:00.001Z`, the `added` `工作`, and nothing in `removed`

#### Scenario: an undo by a clock that is behind

- **WHEN** a save of the tag list at 09:00 renamed the restricted tag `分級|限制級`, which a record has, to `R18`, the restricted tags are set to `分級|R18` alone at 09:30, and the device undoes the rename at 08:45 by its own clock
- **THEN** the line of the undo has a `restrictedTags` with the `changed` `2026-12-20T09:30:00.001Z`
- **AND** once the library is brought up to date, the restricted tags are `分級|R18` and `分級|限制級`

#### Scenario: an undo restricts a tag

- **WHEN** a save of the tag list at 09:00 renamed `分級|限制級`, which a record has and which is not restricted, to `R18`, `分級|R18` is restricted at 09:30, and the device undoes the rename at 10:00
- **THEN** the line of the undo has one entry in `records` and a `restrictedTags` with the `changed` `2026-12-20T10:00:00.000Z`, the `added` `分級|限制級`, and nothing in `removed`
- **AND** the settings state the `restrictedTagsChanged` `2026-12-20T10:00:00.000Z`

#### Scenario: the settings cannot be written

- **WHEN** nothing can be written in `_photocase` but the device's log, and the device restricts the tag `私人`
- **THEN** the core reports that the change failed, the device's log holds the change, and the settings are unchanged
- **AND** once the settings can be written again and the library is brought up to date, `私人` is a restricted tag

#### Scenario: the log cannot be written

- **WHEN** the restricted tag is `人物|家人`, nothing can be written in the device's log, the tag is renamed to `親人`, and the tag list is saved
- **THEN** the core reports that the save failed, and `_photocase/settings.json` is unchanged

#### Scenario: a library opened without a device

- **WHEN** the settings state the `restrictedTagsChanged` `2026-12-20T09:00:00.000Z`, and a library opened without naming a device restricts the tag `私人` at 10:00
- **THEN** `私人` is a restricted tag, no log has a new line, and the `restrictedTagsChanged` is as it was

### Requirement: LIBRARY-23.3 Every change to the restricted tags in a log is applied to the settings

WHEN a library is brought up to date, the core SHALL take the changes to the restricted tags that the devices' logs hold, whatever time the settings state, in the order of the times they gave (`changed`), those of the same time in the order of the code points of the devices' identifiers and then of the lines of the log, and, taking two paths with the same names (TAGS-5.1) as one tag, SHALL remove each restricted tag that the last of the changes that name it stopped restricting, except where the settings state the time of that change or a later one for this tag (LIBRARY-38.1), since what restricted it again has then not come, SHALL add, after the restricted tags of the settings and in the order of those changes, each tag that the last of the changes that name it made restricted and that the settings lack, SHALL leave every other restricted tag where it is, SHALL then restrict the other names of the restricted tags (LIBRARY-32.1), SHALL state the latest of those times as `restrictedTagsChanged` where it is later than the one the settings state, and those of LIBRARY-38.1, SHALL write the settings only where the restricted tags or one of these times changed, and SHALL log nothing.

#### Scenario: another device's upload replaced the settings

- **WHEN** the `iPhone` restricted the tags `分級|限制級` and `人物|家人` at 09:00, which its log holds, the cloud drive then replaced the settings with a version whose restricted tag is `人物|家人` and whose `restrictedTagsChanged` is 08:00, and the library is brought up to date
- **THEN** the restricted tags are `人物|家人` and `分級|限制級`, in the library that was brought up to date and in the folder when it is opened again
- **AND** the `restrictedTagsChanged` of the settings is `2026-12-20T09:00:00.000Z`, and every other rule and field of the settings is as it was
- **AND** no log has a new line, and bringing the library up to date a second time changes no file

#### Scenario: the settings that replaced the file are the later ones

- **WHEN** the `iPhone` restricted `私人` at 09:00 and the `MacBook` restricted `工作` at 10:00, which their logs hold, the settings are the `MacBook`'s, with the restricted tags `人物|家人` and `工作` and the `restrictedTagsChanged` 10:00, and the library is brought up to date
- **THEN** the restricted tags are `人物|家人`, `工作`, `私人`, in this order, and the `restrictedTagsChanged` is still `2026-12-20T10:00:00.000Z`
- **AND** bringing the library up to date a second time changes no file

#### Scenario: the settings are later than every logged change

- **WHEN** the settings hold `人物|家人` with the `restrictedTagsChanged` 11:00, because the `MacBook`'s settings arrived before its log, and the `iPhone`'s log holds a change that restricted `私人` at 09:00
- **THEN** the restricted tags are `人物|家人` and `私人`, and the `restrictedTagsChanged` is still `2026-12-20T11:00:00.000Z`

#### Scenario: a tag was taken off, and a later change has not come

- **WHEN** the settings hold `人物|家人` and `私人` with the `restrictedTagsChanged` 11:00 and this time for `私人` (LIBRARY-38.1), because the `MacBook` restricted it again at 11:00 and its settings arrived before its log, the `iPhone`'s log holds a change that restricted `私人` at 09:00 and one that stopped restricting it at 10:00, and the library is brought up to date, or refreshed
- **THEN** the restricted tags are still `人物|家人` and `私人`, and the settings are unchanged
- **AND** once the `MacBook`'s log has come and the library is brought up to date, they still are
- **AND** where the settings hold `工作` as well, and state 11:00 for it and 09:00 for `私人`, because the `MacBook` restricted `工作` before it heard of the change of 10:00, the restricted tags are `人物|家人` and `工作`, before that log has come and after it

#### Scenario: settings that state no time for a tag

- **WHEN** the settings hold the restricted tag `私人` with the `restrictedTagsChanged` 09:00 and state no time for it (LIBRARY-38.1), the `iPhone`'s log holds the change of 09:00 that restricted it, and the library is brought up to date
- **THEN** the settings state 09:00 for `私人`, and everything else in them is as it was
- **AND** bringing the library up to date a second time changes no file

#### Scenario: several changes

- **WHEN** the settings hold the restricted tags `人物|家人` and `分級|限制級` with the `restrictedTagsChanged` 08:00, and the logs hold changes that restricted `舊的` at 07:00, restricted `工作` and stopped restricting `分級|限制级` at 09:00, restricted `私人` and stopped restricting `工作` at 10:00, restricted `工作` at 11:00, and restricted `晚的` at 12:00
- **THEN** the restricted tags are `人物|家人`, `舊的`, `私人`, `工作`, `晚的`, in this order, and the `restrictedTagsChanged` is `2026-12-20T12:00:00.000Z`
- **AND** bringing the library up to date a second time changes no file

#### Scenario: two devices at the same time

- **WHEN** the settings hold the restricted tag `人物|家人` with the `restrictedTagsChanged` 08:00, the log of the `iPhone`, whose identifier comes first, holds a change of 09:00:00.000 that restricted `工作` and `相簿`, and the `MacBook`'s log holds one of 09:00:00.000 that restricted `私人` and stopped restricting `工作`
- **THEN** the restricted tags are `人物|家人`, `相簿`, `私人`, in this order

#### Scenario: a clock that is behind

- **WHEN** the settings hold the restricted tag `人物|家人` with the `restrictedTagsChanged` 09:02, the `iPhone`'s log holds a line with the `time` 09:00 whose `restrictedTags` has the `changed` 09:05:00.001, restricted `私人`, and stopped restricting `工作`, and the `MacBook`'s log holds a line with the `time` 09:03 whose `restrictedTags` has the `changed` 09:03, restricted `工作`, and stopped restricting `私人`
- **THEN** the restricted tags are `人物|家人` and `私人`, and the `restrictedTagsChanged` is `2026-12-20T09:05:00.001Z`

#### Scenario: a library without settings

- **WHEN** a library has no settings, and a log holds a change of 09:00 that restricted `私人`
- **THEN** the core writes settings with the restricted tag `私人` and the `restrictedTagsChanged` `2026-12-20T09:00:00.000Z`

### Requirement: LIBRARY-24.1 The old path of a restricted tag stays restricted

WHEN a tag list is saved in which a category or a tag was renamed, moved, merged into another, or deleted, by itself or with a category it was in, no earlier save, through any library value, saved that change, and a path that it had before such a change is one of the restricted tags in any of the three places (Purpose), the core SHALL keep that path restricted until a person takes it off the restricted tags, also where another category or tag has it in the saved tag list, and SHALL add it to the restricted tags of the settings where they lack it.

#### Scenario: a restricted category is deleted

- **WHEN** the restricted tags are `分級|限制級`, `人物|家人`, `分級`, the category `分級` is deleted, and the tag list is saved
- **THEN** the restricted tags are still these three, and `_photocase/settings.json` is unchanged

#### Scenario: deleted, then added again

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, the tag `分級|限制級` is deleted, a tag `限制級` is added to `分級`, and the tag list is saved once
- **THEN** the tag list has the tag `分級|限制級`, and the restricted tags are still `分級|限制級` and `人物|家人`

#### Scenario: a name that is given away in the same save

- **WHEN** the restricted tag is `人物|家人`, one record has that tag and another has `人物|朋友`, `人物|家人` is renamed to `親人` and `人物|朋友` then to `家人`, and the tag list is saved once
- **THEN** the first record has the tag `人物|親人` and the second `人物|家人`, and the restricted tags are `人物|家人` and `人物|親人`
- **AND** once the library is brought up to date, `人物|朋友`, whose place the restricted `人物|家人` took, is restricted too (LIBRARY-32.1)

#### Scenario: a tag file that cannot be read

- **WHEN** the restricted tag is `分級|限制級`, `旅行/_photocase.json` holds `not json`, the tag is renamed to `R18`, and the tag list is saved
- **THEN** the restricted tags are `分級|限制級` and `分級|R18`
- **AND** they still are once `旅行/_photocase.json` holds a record with the tag `分級|限制級` again and the library is brought up to date, which leaves that tag in the record

#### Scenario: another device's change that arrives after the rename

- **WHEN** the restricted tag `分級|限制級` is renamed to `R18` and the tag list is saved at 09:00, the `iPhone`'s log then arrives with a change of 08:50 that gave `旅行/IMG_0001.jpg` the tag `分級|限制級`, and the library is brought up to date
- **THEN** the photo's record has the tag `分級|限制級`, and the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: until a person takes it off

- **WHEN** the restricted tag `分級|限制級` is renamed to `R18` and the tag list is saved, a tag `限制級` is then added to `分級` and the tag list is saved, and the library is brought up to date
- **THEN** the restricted tags are `分級|限制級` and `分級|R18`
- **AND** once the restricted tags are set to `分級|R18` alone, `分級|限制級` is not restricted, also after a tag `朋友` is added to `人物`, the tag list is saved, and the library is brought up to date

#### Scenario: taken off on another device

- **WHEN** the `MacBook` renames the restricted tag `分級|限制級` to `R18` and saves the tag list, the `iPhone` then sets the restricted tags to `分級|R18` alone, and the `MacBook`, through the library that it still has open, renames `分級|R18` to `成人` and saves the tag list
- **THEN** the restricted tags are `分級|R18` and `分級|成人`, also once the library is brought up to date

#### Scenario: a restriction that only a log holds

- **WHEN** the restricted tags of the settings are `朋友|阿明` and `私人`, the `iPhone`'s log holds a change that restricted `人物|家人`, which the settings lost, and the tag `人物|家人` is merged into `朋友|阿明`, or deleted, and the tag list is saved
- **THEN** the restricted tags are `朋友|阿明`, `私人`, `人物|家人`, in this order, also once the library is brought up to date

#### Scenario: a restriction that only this library has

- **WHEN** a library with the restricted tag `人物|家人` is open, its settings are then replaced by ones whose only restricted tag is `私人`, and through that library `人物|家人` is deleted and the tag list saved
- **THEN** the restricted tags are `私人` and `人物|家人`, in this order

### Requirement: LIBRARY-25.1 An undo restricts the tag that it gives back

WHEN a record that an undo changed then has a tag in whose place the undone change, or a later one, had put one that is restricted (Purpose), directly or one after another (`tagChanges`, RECORDS-36.1), the core SHALL restrict that tag, also where a category that it is in is restricted, and SHALL leave every other restricted tag as it is.

#### Scenario: the new name was restricted after the rename

- **WHEN** a record has the tag `分級|限制級`, no tag is restricted, a save of the tag list renames the tag to `R18` at 09:00, `分級|R18` is restricted at 09:30, and the change of 09:00 is undone at 10:00
- **THEN** the record has the tag `分級|限制級` again, and the restricted tags are `分級|R18` and `分級|限制級`, in the library that undid the change and in the folder when it is opened again
- **AND** the tag list still has the tag `分級|R18` and no `分級|限制級`

#### Scenario: the old name was taken off the restricted tags after the rename

- **WHEN** a save of the tag list renamed the restricted tag `分級|限制級`, which a record has, to `R18`, the restricted tags are then set to `分級|R18` alone, and the rename is undone
- **THEN** the record has the tag `分級|限制級` again, and the restricted tags are `分級|R18` and `分級|限制級`

#### Scenario: the old name is still restricted

- **WHEN** a record has the tag `分級|限制級`, a save of the tag list renames that tag, which is restricted, to `R18`, or its category, which is restricted, to `Rating`, and that change is undone
- **THEN** the record has the tag `分級|限制級` again, and the restricted tags are `分級|限制級` and `分級|R18`, or `分級`, `Rating`, and `分級|限制級`

#### Scenario: another device took the old name off the restricted tags

- **WHEN** the `MacBook` renames the restricted tag `分級|限制級`, which a record has, to `R18` and saves the tag list at 09:00, and undoes that at 10:00, the `iPhone`'s log then arrives with a change of 09:30 that took `分級|限制級`, or both names, off the restricted tags, and the library is brought up to date
- **THEN** the record has the tag `分級|限制級`, and the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: a move into a restricted category, or a merge into a restricted tag

- **WHEN** a record has the tag `人物|小明`, the tag is moved into the restricted category `私人`, or merged into the restricted tag `朋友|阿明`, the tag list is saved, and that change is undone
- **THEN** the record has the tag `人物|小明` again, and `人物|小明` is restricted as well

#### Scenario: a category whose new name was restricted after the rename

- **WHEN** a record has the tag `角色|原神|胡桃`, no tag is restricted, a save of the tag list renames the category `角色|原神` to `Genshin`, `角色|Genshin` is then restricted, and the rename is undone
- **THEN** the record has the tag `角色|原神|胡桃` again, and the restricted tags are `角色|Genshin` and `角色|原神|胡桃`

#### Scenario: tags that are written another way

- **WHEN** a record has the tag `分級|限制级`, the tag list has the tag `分級|限制級`, no tag is restricted, a save of the tag list renames that tag to `R18`, `分級|r18` is then restricted, and the rename is undone
- **THEN** the record has the tag `分級|限制级` again, and the restricted tags are `分級|r18` and one with the names of `分級|限制級` (TAGS-5.1)

#### Scenario: two renames in one save

- **WHEN** a record has the tags `分級|限制級` and `人物|家人`, no tag is restricted, one save of the tag list renames them to `分級|R18` and `人物|親人`, `分級|R18` is then restricted, and that save is undone
- **THEN** the record has the tags `分級|限制級` and `人物|家人` again, and the restricted tags are `分級|R18` and `分級|限制級`

#### Scenario: a restriction that the library which undoes the change lacks

- **WHEN** the restricted tag is `人物|家人`, a save of the tag list renamed `分級|限制級`, which a record has, to `R18`, the `MacBook` opens the library, the `iPhone` then also restricts `分級|R18`, which its log holds and the settings hold or have lost, and the `MacBook` undoes the rename
- **THEN** `分級|限制級` is restricted, in that library and in the folder when it is opened again
- **AND** once the library is brought up to date, the restricted tags are `人物|家人`, `分級|R18`, and `分級|限制級`, in any order

#### Scenario: a restriction that only the library which undoes the change has

- **WHEN** a save of the tag list renamed `分級|限制級`, which a record has, to `R18`, a library is opened whose settings restrict `分級|R18`, which no log holds, the settings are then replaced by ones whose only restricted tag is `私人`, and through that library the rename is undone
- **THEN** `分級|限制級` is restricted, in that library and in the folder when it is opened again

#### Scenario: a restriction that only the settings hold

- **WHEN** a library is open in which a save of the tag list renamed `人物|家人`, which a record has, to `親人`, `_photocase/settings.json` is then given the restricted tag `人物|親人` by hand, and through that library the rename is undone
- **THEN** the restricted tags are `人物|親人` and `人物|家人`

#### Scenario: an undo is undone

- **WHEN** a save of the tag list renamed the restricted tag `分級|限制級`, which a record has, to `R18`, that change is undone, `分級|R18` is then no longer restricted, and the undo is undone
- **THEN** the record has the tag `分級|R18` again, and the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: a photo with both tags of a merge

- **WHEN** a record has the tags `分級|限制級` and `分級|成人`, no tag is restricted, a save of the tag list merges `分級|限制級` into `分級|成人`, that is undone, `分級|限制級` is then restricted, and the undo is undone
- **THEN** the record has the tag `分級|成人` alone, and the restricted tags are `分級|限制級` and `分級|成人`

#### Scenario: a tag that was removed before the rename

- **WHEN** two records have the tag `分級|限制級`, a person removes it from the first at 08:40, a save of the tag list renames it to `R18` at 09:00, `分級|R18` is restricted at 09:20, the restricted tags, which then have its older names too (LIBRARY-39.1), are set to `分級|R18` alone at 09:30, and the change of 08:40 is undone at 10:00
- **THEN** the first record has the tag `分級|限制級` again, and the restricted tags are `分級|R18` and `分級|限制級`
- **AND** the same holds where the tag was renamed to `成人` at 09:00 and that to `R18` at 09:10, and where the `iPhone` renamed it and changed the restricted tags

#### Scenario: a tag that a person replaced

- **WHEN** a person replaces the tag `地點|京都` of a photo by the restricted tag `分級|限制級`, and that change is undone
- **THEN** the record has the tag `地點|京都` again, the restricted tag is `分級|限制級` alone, and `_photocase/settings.json` is unchanged

#### Scenario: the new name is not restricted

- **WHEN** a save of the tag list renamed the restricted tag `分級|限制級`, which a record has, to `R18`, both names are then taken off the restricted tags, and the rename is undone
- **THEN** the record has the tag `分級|限制級` again, and no tag is restricted

#### Scenario: no record is given a tag back

- **WHEN** no tag is restricted, a save of the tag list renames `分級|限制級`, which a record has, to `R18`, `分級|R18` is then restricted, its older name, which that restricts too (LIBRARY-39.1), is taken off again, the record loses the tag, and the rename is undone
- **THEN** the core leaves the record and reports it (RECORDS-21.3), and the restricted tag is `分級|R18` alone
- **AND** where the same save also renamed `人物|家人`, which another record has, to `親人`, which is then restricted too, and both older names are taken off again, that record has the tag `人物|家人` again, and the restricted tags are `分級|R18`, `人物|親人`, and `人物|家人`, in any order

### Requirement: LIBRARY-26.2 A tag is restricted before a record or the tag list has it

WHEN bringing a library up to date, a change to records, an undo, or a saved tag list in which a category or a tag was renamed, moved, merged into another, or deleted replaces the tag list or a tag file, the core SHALL first write to the settings each tag that it restricts itself (LIBRARY-17.3, LIBRARY-19.3, LIBRARY-23.3, LIBRARY-24.1, LIBRARY-25.1, LIBRARY-32.1), and each restricted tag that the logs hold (LIBRARY-23.3, LIBRARY-32.1) and the settings lack, where it is, or holds, a tag of a record that the core writes or a path that a category or a tag gets, with the times that LIBRARY-23.3 gives them, and SHALL take out of the settings a tag that a log says is no longer restricted (LIBRARY-23.3) only when it brings the library up to date, after it replaced every tag file that it changes, and not where it leaves one as it is (RECORDS-43.2).

#### Scenario: an update that is cut off at any of its files

- **WHEN** a record in `旅行` and one in `京都` have the restricted tag `分級|限制級`, the `iPhone`'s log holds a save of 10:00 that renamed the tag to `R18` in both, the cloud drive keeps another version of the tag list, which has `分級|R18`, the settings lack the restriction of `分級|R18`, which the `iPhone`'s log holds, or another version of the settings, or only the rename says so (LIBRARY-32.1), and `_photocase/settings.json`, `_photocase/tag-list.json`, `旅行/_photocase.json`, or `京都/_photocase.json` cannot be replaced while the library is brought up to date
- **THEN** the core reports that this failed, and `分級|R18` is a restricted tag of the settings, or is neither in the tag list nor in a record
- **AND** once that file can be replaced and the library is brought up to date, both records and the tag list have the tag `分級|R18`, and the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: another program that reads the library during an update

- **WHEN** the library of the scenario above is brought up to date, and nothing fails
- **THEN** each time that the core has taken in the other versions of a file and lets the cloud drive remove them, `分級|R18` is a restricted tag of the settings, or is neither in the tag list nor in a record

#### Scenario: a rating after a change that was cut off

- **WHEN** a save of the tag list at 09:00 renamed `分級|限制級`, which a record has and which is not restricted, to `R18`, `分級|R18` is restricted at 09:30, its older name, which that restricts too (LIBRARY-39.1), is taken off again at 09:40, the rename is undone at 10:00 while `_photocase/settings.json` cannot be replaced, which the core reports, and the photo gets the rating 4 at 10:10
- **THEN** where the settings still cannot be replaced, the core reports that this failed, and the record and the logs are as they were
- **AND** where they can be, the record has the tag `分級|限制級` and the rating, the restricted tags are `分級|R18` and `分級|限制級`, and the settings state the `changed` of the undo's line for `分級|限制級` (LIBRARY-38.1), so that a device to which they come before that line leaves the tag restricted (LIBRARY-23.3)
- **AND** the same holds the other way round, where the restricted tag `分級|限制級` is renamed to `R18` while the settings cannot be replaced: with the rating, the record gets the tag `分級|R18`, which is restricted then

#### Scenario: an undo that is made again after it was cut off

- **WHEN** the undo of the scenario above is cut off in the same way, and the rename is undone once more at 10:10, when the settings can be replaced
- **THEN** the record has the tag `分級|限制級`, and the restricted tags are `分級|R18` and `分級|限制級`

#### Scenario: a tag that moves to a place that only a log restricts

- **WHEN** the settings hold the restricted category `人物`, or no restricted tag, the `iPhone`'s log holds a change that restricted the category `私人`, which the settings lack, a record or only the tag list has the tag `人物|小明`, the tag is moved into `私人`, and the tag list is saved
- **THEN** the tag list and that record have the tag `私人|小明`, and `私人` is a restricted tag of the settings, after those that they held

#### Scenario: a rating after another device renamed a private tag

- **WHEN** a record has the tags `私人|日記`, which the settings restrict, and `地點|京都`, the `iPhone`'s log holds a save that renamed `私人|日記` to `地點|日記` in that record and changed no restricted tag, because its library did not have the restriction, and before the library is brought up to date the photo gets the rating 4, or `地點|京都` is renamed to `Kyoto` and the tag list saved
- **THEN** the record has the tag `地點|日記`, and the restricted tags of the settings are `私人|日記` and `地點|日記`

#### Scenario: a rename after another device renamed a private tag

- **WHEN** the `iPhone`'s log holds the rename of the scenario above, its tag list, which has `地點|日記`, has come too, and before the library is brought up to date `地點|日記` is renamed to `手記` and the tag list saved
- **THEN** the record has the tag `地點|手記`, and `地點|手記` is a restricted tag of the settings
- **AND** once the library is brought up to date, the restricted tags are `私人|日記`, `地點|日記`, and `地點|手記`

#### Scenario: a rating while the settings cannot be read

- **WHEN** a library is open, the `iPhone`'s log then holds a change that gave `旅行/IMG_0001.jpg` the tag `分級|R18` and one that restricted it, `_photocase/settings.json` holds `not json`, and that photo gets the rating 4, and then `京都/IMG_0002.jpg`, whose tag `地點|京都` no log names, the rating 5
- **THEN** for the first the core reports `_photocase/settings.json` as a file that cannot be read, since the settings may lack the restriction, and no file has changed
- **AND** the second photo's record has the rating 5

#### Scenario: a tag file that cannot be replaced

- **WHEN** a record in `旅行` has the restricted tag `分級|限制級`, nothing can be written in the folder `旅行`, the tag is renamed to `R18`, and the tag list is saved
- **THEN** the core reports that the save failed, the record still has the tag `分級|限制級`, and the restricted tags are `分級|限制級` and `分級|R18`, in that library and in the folder when it is opened again
- **AND** once `旅行` can be written again and the library is brought up to date, the record has the tag `分級|R18`, and the restricted tags are the same

#### Scenario: another device's rename, and a tag file that cannot be replaced

- **WHEN** a record in `旅行` has the restricted tag `分級|限制級`, the `iPhone`'s log holds a save of 10:00 that renamed the tag to `R18` in that record and restricted `分級|R18`, which the settings lack, nothing can be written in the folder `旅行`, and the `MacBook` brings the library up to date
- **THEN** the core reports that this failed, and the settings hold the restricted tags `分級|限制級` and `分級|R18`
- **AND** once `旅行` can be written again and the library is brought up to date, the record has the tag `分級|R18`
- **AND** both hold as well where the `iPhone`'s save changed no restricted tag, because its library did not have the restriction (LIBRARY-32.1)

#### Scenario: another version of a tag file, and settings that cannot be written

- **WHEN** a record in `旅行` has the restricted tag `分級|限制級`, the cloud drive keeps another version of `旅行/_photocase.json` in which that record changed later and has the tag `分級|R18`, the `iPhone`'s log holds the change that restricted `分級|R18`, which the settings lack, nothing can be written in `_photocase` but the logs, and the library is brought up to date
- **THEN** the core reports that this failed, the record still has the tag `分級|限制級`, and the cloud drive still keeps that version
- **AND** once the settings can be written again and the library is brought up to date, the record has the tag `分級|R18`, and the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: a tag that another device took off the restricted tags, and a tag file that cannot be replaced

- **WHEN** a record in `旅行` has the restricted tag `朋友|阿明`, the `iPhone`'s log holds a change of 10:00 that put the restricted tag `私人` in its place and one of 10:05 that took `朋友|阿明` off the restricted tags and left `私人` restricted, nothing can be written in the folder `旅行`, and the `MacBook` brings the library up to date
- **THEN** the core reports that this failed, the record still has the tag `朋友|阿明`, and the settings still hold the restricted tags `朋友|阿明` and `私人`
- **AND** once `旅行` can be written again and the library is brought up to date, the record has the tag `私人`, and the restricted tag is `私人`

#### Scenario: a tag that was taken off, and records that the core does not write

- **WHEN** the app of the `MacBook` has the library open, the `iPhone`'s log holds a change of 10:00 that put the restricted tag `私人` in the place of the restricted tag `朋友|阿明` in a record, the cloud drive brings the tag file as it was before each time that the library was brought up to date, until the core leaves the tag file as it is (RECORDS-43.2), and the `iPhone`'s log then says that `朋友|阿明` was taken off at 10:05 and `私人` stays
- **THEN** once the library is brought up to date again, the tag file still has the tag `朋友|阿明`, and the settings still hold the restricted tags `朋友|阿明` and `私人`
- **AND** once the library is opened again and brought up to date, the record has the tag `私人`, and the restricted tag is `私人`

#### Scenario: an undo, and settings that cannot be written

- **WHEN** a save of the tag list renamed `分級|限制級`, which a record has and which is not restricted, to `R18`, `分級|R18` is then restricted, nothing can then be written in `_photocase` but the device's log, and the rename is undone
- **THEN** the core reports that the undo failed, and the record still has the tag `分級|R18`
- **AND** once the settings can be written again and the library is brought up to date, the record has the tag `分級|限制級`, and the restricted tags are `分級|R18` and `分級|限制級`

### Requirement: LIBRARY-27.2 A save changes the file as it is at that moment

WHEN the rules, the tag list, or a template is saved, a template is applied, or a change is undone, the core SHALL read each file that it writes as it is at that moment, SHALL make in it only the change that is saved or undone, which for the rules is what differs from those the library had and for a tag list what was done to it since it was read or last saved, beside what it has to restrict as well (LIBRARY-22.3, LIBRARY-26.2, LIBRARY-39.1), SHALL put a restricted tag that it adds after those the settings hold, SHALL replace the file in one step, so that a reader never sees part of a file, and SHALL then have, in the library that saved, what that file holds.

#### Scenario: rules saved through two libraries

- **WHEN** two libraries are opened on one folder, the first changes the folder rule to `{yyyy}` and restricts the tag `私人`, and the second changes the filename rule to `{original}`
- **THEN** the folder rule is `{yyyy}`, the filename rule is `{original}`, and the restricted tag is `私人`, in the second library and in the folder when it is opened again

#### Scenario: restricted tags changed from an older copy

- **WHEN** the restricted tags are `人物|家人` and `分級|限制級`, two libraries are opened on the folder, the first restricts `私人`, and the second sets the restricted tags to `分級|限制級` and `工作`
- **THEN** the restricted tags are `分級|限制級`, `私人`, `工作`, in this order, in the second library and in the folder when it is opened again, also once the library is brought up to date

#### Scenario: the same tag restricted through two libraries

- **WHEN** the restricted tag is `人物|家人`, two libraries are opened on the folder, and each of them restricts `私人`
- **THEN** the restricted tags are `人物|家人` and `私人`, each once

#### Scenario: another name of one tag taken off through each of two libraries

- **WHEN** a record has the restricted tag `分級|限制級`, which is renamed to `R18`, so that both names are restricted, two libraries are opened on the folder, the second sets the restricted tag to `分級|限制級` alone, and then the first to `分級|R18` alone
- **THEN** the restricted tag is `分級|R18` alone, in the first library and in the folder when it is opened again, also once the library is brought up to date

#### Scenario: a tag list changed through two libraries

- **WHEN** the tag list has the tag `人物|家人`, two libraries are opened on the folder, the first adds the tag `人物|朋友` and pins `人物|家人`, and the second adds the category `地點` with the tag `京都` and gives `人物` the colour `orange`
- **THEN** the tag list has the tags `人物|家人`, `人物|朋友`, and `地點|京都`, the pin `人物|家人`, and `人物` with the colour `orange`, in the second library and in the folder when it is opened again

#### Scenario: two copies of one tag list

- **WHEN** the tag list has the tags `分級|限制級` and `人物|家人`, `分級|限制級` is renamed to `R18` in one copy of it, `人物|家人` is renamed to `親人` in another, and a library saves the second copy, and then the first
- **THEN** the tag list has the tags `分級|R18` and `人物|親人`, and no other

#### Scenario: a tag list to which nothing was done

- **WHEN** two libraries are opened on one folder, the first adds the tag `人物|朋友`, and the second saves the tag list that it has, to which nothing was done
- **THEN** no file has changed since the first library saved

#### Scenario: a tag that another program added to a category that is renamed

- **WHEN** a library with the tag `人物|家人` is open, another library adds the tag `人物|朋友`, a record gets that tag, and through the first library the category `人物` is renamed to `People` and the tag list saved
- **THEN** the tag list has the tags `People|家人` and `People|朋友`, and the record has the tag `People|朋友`

#### Scenario: a field that another program wrote

- **WHEN** a library is open, another program then adds `"x-note": "手動整理過"` at the top of `_photocase/tag-list.json` and `"x-sort": "manual"` to the category `人物`, and the tag `人物|朋友` is added through that library
- **THEN** the file still has both fields, and holds the tag `人物|朋友`

#### Scenario: a rename or an undo beside a rule that changed

- **WHEN** a library is open, another library then changes the folder rule to `{yyyy}/{mm}`, and through the first a restricted tag is renamed and the tag list saved, or an earlier rename is undone, whose new name was restricted
- **THEN** the folder rule is `{yyyy}/{mm}`, and both names are restricted

#### Scenario: an undo beside a tag that was restricted by hand

- **WHEN** a library is open in which `分級|限制級`, which a record has, was renamed to `R18` and `分級|R18` then restricted, `_photocase/settings.json` is given the restricted tag `私人` by hand after `分級|R18`, and the rename is undone
- **THEN** the restricted tags are `分級|R18`, `私人`, `分級|限制級`, in this order

#### Scenario: a template applied by a library that was opened before

- **WHEN** two libraries are opened on one folder, the first adds the tag `人物|朋友` and restricts `私人`, and the second applies a template with the tag `地點|京都`, the folder rule `{yyyy}/{mm}`, and the restricted tag `人物|家人`, replacing the rules
- **THEN** the tag list has the tags `人物|朋友` and `地點|京都`, the folder rule is `{yyyy}/{mm}`, and the restricted tags are `私人` and `人物|家人`

#### Scenario: a reader that opened the file before the save

- **WHEN** a reader opens `_photocase/settings.json`, `_photocase/tag-list.json`, or `_photocase/templates/旅行.json`, and the rules, the tag list, or the template `旅行` is then saved
- **THEN** the reader reads the whole file as it was before the save, and a reader that opens it afterwards reads the whole new file

#### Scenario: a template that another program changed

- **WHEN** a library is open, another program then adds `"x-author": "小明"` to `_photocase/templates/旅行.json`, and the library is saved as the template `旅行`
- **THEN** the file's `x-author` is still `小明`, and the template has the library's tags

### Requirement: LIBRARY-28.1 A change that no longer fits the tag list is refused as a whole

IF a saved tag list holds a change that the tag list file as it is at that moment does not allow, because a category or a tag that the change names is gone, a name that it gives is taken, or a category that it deletes holds a category or a tag, at any depth, that it did not hold where the change was made, THEN the core SHALL refuse the save as a whole, SHALL say which path is not there, or which category or tag has the name or was not known, SHALL write nothing, and SHALL then have, in that library, the tag list and the rules that its files hold.

#### Scenario: the tag is gone

- **WHEN** the restricted tag is `人物|家人`, a record has the tags `人物|家人` and `人物|同事`, two libraries are opened on the folder, the first deletes the tag `人物|家人` and restricts `私人`, and the second renames `人物|家人` to `親人` and saves the tag list
- **THEN** the core refuses the save and says that `人物|家人` is not there
- **AND** no file has changed since the first library saved, and the second library then has the tag `人物|同事` alone and the restricted tags `人物|家人` and `私人`
- **AND** it refuses in the same way when the second instead deletes that tag, moves it, merges it into another or another into it, or pins it, or adds a tag to a category that the first deleted, or gives that category a colour

#### Scenario: the name is taken

- **WHEN** two libraries are opened on a folder whose tag list has the tag `人物|家人`, the first adds the tag `人物|朋友`, and the second adds a tag of that name to `人物`, or adds a category of that name to it, or renames `人物|家人` to `朋友`, and saves the tag list
- **THEN** the core refuses the save and names the tag `人物|朋友`
- **AND** `_photocase/tag-list.json` has not changed since the first library saved, and the second library then has the tags `人物|家人` and `人物|朋友`

#### Scenario: a deleted category holds a tag that this library did not know

- **WHEN** two libraries are opened on a folder whose tag list has the tags `人物|家人` and `人物|同事|小華`, the first adds a tag, which a record then gets, and the second deletes the category `人物` and saves the tag list
- **THEN** the core refuses the save and names what the second did not know: the tag `人物|朋友`, the tag `人物|同事|小明`, or, when the tag came with a new category, the category `人物|同學`
- **AND** no file has changed since the record got the tag, and the second library then has the tag list that the file holds
- **AND** once that library deletes the category `人物` again and saves the tag list, the tag list is empty, and the record has no tags

#### Scenario: a deleted category that lost a tag

- **WHEN** two libraries are opened on a folder whose tag list has the tags `人物|家人` and `人物|朋友`, the first deletes the tag `人物|朋友`, and the second deletes the category `人物` and saves the tag list
- **THEN** the tag list is empty

#### Scenario: one change of two fits

- **WHEN** two libraries are opened on a folder whose tag list has the tags `人物|家人` and `人物|同事`, the first deletes `人物|同事`, and the second adds the category `地點`, deletes `人物|家人`, renames `人物|同事` to `同仁`, and saves the tag list once
- **THEN** the core refuses the save and says that `人物|同事` is not there
- **AND** the tag list still has the tag `人物|家人` and no category `地點`

#### Scenario: the change is made again

- **WHEN** a save was refused because another library had added the tag `人物|朋友`, and the tag `人物|同事` is then added to the tag list that the library has, and saved
- **THEN** the tag list has the tags `人物|家人`, `人物|朋友`, and `人物|同事`

### Requirement: LIBRARY-30.1 A templates' folder that cannot be read is reported

IF a library's folder `_photocase/templates` is there and cannot be read, THEN the core SHALL report it when the templates are listed, and, when the library is brought up to date, SHALL report it among the files that cannot be read and go on.

#### Scenario: the templates are listed

- **WHEN** `_photocase/templates` holds `旅行.json` and may not be read, and the library's templates are listed
- **THEN** the core reports `_photocase/templates`, and not that the library has no templates

#### Scenario: the library is brought up to date

- **WHEN** `_photocase/templates` may not be read, a log holds a change that restricted `私人`, which the settings lack, and the library is brought up to date
- **THEN** the core reports `_photocase/templates`, and `私人` is a restricted tag

#### Scenario: a library without templates

- **WHEN** a library has no folder `_photocase/templates`
- **THEN** the library has no templates, and nothing is reported

### Requirement: LIBRARY-31.2 A library file that the drive cannot fetch is reported as not downloaded

IF the settings, the tag list, a template, a tag file, or a log is not downloaded, the core has to read it (LIBRARY-36.1), and reading it fails, THEN the core SHALL report that file as not downloaded, with the error that the system gave, and not as a file that cannot be read, and SHALL refuse what it was asked to do and write nothing, except that bringing a library up to date SHALL go on without such a template, SHALL report it among the files that cannot be read, and SHALL keep its other versions, and SHALL do as RECORDS-43.2 says without a tag file that it would only have changed.

#### Scenario: a folder is opened

- **WHEN** `_photocase/settings.json`, or `_photocase/tag-list.json`, is not downloaded, reading it fails, and the core opens the folder
- **THEN** the core reports that file as not downloaded, with the system's error, and opens no library

#### Scenario: a template is read or saved

- **WHEN** `_photocase/templates/旅行.json` is not downloaded, reading it fails, and the template `旅行` is read, or the library is saved as the template `旅行`
- **THEN** the core reports that file as not downloaded, with the system's error, and the file is unchanged

#### Scenario: a record is read, or the changes in the logs are listed

- **WHEN** `旅行/_photocase.json`, or the `iPhone`'s log, is not downloaded, reading it fails, and the record of `旅行/IMG_0001.jpg` is read, or the changes that the logs hold are listed
- **THEN** the core reports that file as not downloaded, with the system's error

#### Scenario: a tag is renamed

- **WHEN** `旅行/_photocase.json`, or the `iPhone`'s log, is not downloaded, reading it fails, a record in `京都` has the tag `人物|家人`, the tag is renamed to `親人`, and the tag list is saved
- **THEN** the core reports that file as not downloaded, with the system's error, and no file has changed

#### Scenario: the library is brought up to date

- **WHEN** `旅行/_photocase.json`, or the `iPhone`'s log, is not downloaded, reading it fails, the cloud drive keeps another version of the tag list with a tag that the tag list lacks, and the library is brought up to date
- **THEN** the core reports that file as not downloaded, with the system's error, no file has changed, and the cloud drive still keeps that version

#### Scenario: a change to a record without one of the logs

- **WHEN** the `iPhone`'s log is not downloaded, reading it fails, and `旅行/IMG_0001.jpg` gets the rating 4
- **THEN** the core reports that file as not downloaded, with the system's error, and no file has changed

#### Scenario: photos are organized by a plan

- **WHEN** a library is open, a run has moved a photo of `京都`, one of `_photocase/settings.json`, `_photocase/tag-list.json`, `旅行/_photocase.json`, and the `iPhone`'s log is then not downloaded, reading it fails, and the library is asked for a listing, for a dry run or a run of another plan for that photo, or for the undo of the run (`docs/specs/organize/spec.md`)
- **THEN** each time the core reports that file as not downloaded, with the system's error, and no file or folder has changed

#### Scenario: a run where the core knows what the files hold

- **WHEN** the core knows what the library's own files hold (LIBRARY-36.1), a run has moved a photo from `京都` to `大阪`, and `京都/_photocase.json`, `大阪/_photocase.json`, and the log of this device are then not downloaded and cannot be fetched
- **THEN** a listing of the photo, and a dry run of a plan that moves it back to `京都`, give what they gave before
- **AND** the core refuses to run this plan, and to undo the run, where any one of the three cannot be fetched, reports that file as not downloaded, with the system's error, and no file or folder has changed

#### Scenario: a change where the core knows what the tag file holds

- **WHEN** the core knows what `旅行/_photocase.json` holds (LIBRARY-36.1), the file is not downloaded, reading it fails, and `旅行/IMG_0001.jpg` gets the rating 4, the change that gave this photo a tag is undone, or that tag is renamed and the tag list is saved
- **THEN** the core reports that file as not downloaded, with the system's error, and no file has changed

#### Scenario: the settings or the tag list are not downloaded once the library is open

- **WHEN** a library is open, `_photocase/settings.json`, or `_photocase/tag-list.json`, is then not downloaded, reading it fails, the cloud drive keeps another version of the tag list with a tag that the tag list lacks, a log holds a change that gave a photo a rating that its tag file lacks, and the library is brought up to date
- **THEN** the core reports that file as not downloaded, with the system's error, no file has changed, and the cloud drive still keeps that version

#### Scenario: a template that is not downloaded holds nothing up

- **WHEN** `_photocase/templates/旅行.json` is not downloaded, reading it fails, the cloud drive keeps another version of it, a log holds a change that restricted `私人`, which the settings lack, and the library is brought up to date
- **THEN** `私人` is a restricted tag, and the core reports `_photocase/templates/旅行.json` among the files that cannot be read
- **AND** the template's file is unchanged, and the cloud drive still keeps that version

#### Scenario: a file that is downloaded

- **WHEN** `旅行/_photocase.json` is downloaded, may not be read, and the record of `旅行/IMG_0001.jpg` is read
- **THEN** the core reports it as a file that cannot be read

#### Scenario: a file that the drive fetches

- **WHEN** no file of the library is downloaded, and the cloud drive fetches each one that is read
- **THEN** the folder opens, its template, records, and logged changes are read, and it is brought up to date, and nothing is reported

### Requirement: LIBRARY-36.1 A device knows what a file holds that has not changed since

WHERE the core opens a library with the folder of an install (RECORDS-17.1), the core SHALL keep in the folder `library-files` there, excluded from backups, what the settings, the tag list, the photo list, each tag file, and each log held when it last read or wrote them, and the photo list that its last refresh gave that found an item (PHOTOLIST-32.3, PHOTOLIST-37.3), SHALL go on without what it cannot keep there, and SHALL take such a file to hold the same, without having the drive fetch it, while the file is not downloaded and has the size and the modification time (`docs/specs/records/spec.md`, Purpose) that it had then, except that it SHALL read any of these but the photo list itself before it changes it.

#### Scenario: a phone without a network

- **WHEN** an app has refreshed a library with the restricted tag `私人`, in which `旅行/IMG_0001.jpg` has the tag `私人|日記` and the rating 4, and has then given `京都/IMG_0002.jpg` the tag `私人|日記`, neither the settings, the tag list, the photo list, a tag file, nor a log is downloaded any more, the drive can fetch none of them and gives them the same modification times or ones that are two seconds later, and the app opens the library again and brings it up to date or refreshes it
- **THEN** the library has its restricted tag, its tag list, its photo list, its records, and its logged changes, nothing is reported, and no file has changed

#### Scenario: a file that the core does not know

- **WHEN** the settings, a tag file, or a log of the `iPhone` is not downloaded, the drive cannot fetch it, and the library is opened and brought up to date in one of these cases
- **THEN** the core reports that file as not downloaded (LIBRARY-31.2), and no file has changed
- **AND** once the drive has fetched it, the library is brought up to date, and is so again when the drive can no longer fetch it

| Case |
|---|
| the app has never opened the library |
| the file has become longer since |
| its modification time is a minute later |
| the library was copied to another folder |
| only another install has opened the library |
| what the core kept is gone |
| what the core kept is cut in half |

#### Scenario: a file that is downloaded

- **WHEN** an app has brought a library up to date, another program writes `私人|週記` in the place of `私人|日記` into a tag file, which has the same size and modification time after that and is downloaded, and the app opens the library again
- **THEN** the record has the tag `私人|週記`

#### Scenario: a device that is full

- **WHEN** nothing can be written in the install's folder, and an app opens a library and refreshes it
- **THEN** it has the list and the records of that library, and nothing is reported

#### Scenario: a file that has to change

- **WHEN** another program writes `地點|大阪` in the place of `地點|京都` into the record of `旅行/IMG_0003.jpg` in the same way, the tag file is not downloaded, the drive can fetch it, and `旅行/IMG_0001.jpg` gets the rating 4
- **THEN** `旅行/IMG_0001.jpg` has the rating 4, and `旅行/IMG_0003.jpg` the tag `地點|大阪`

#### Scenario: a file that does not have to change

- **WHEN** a library is opened and brought up to date, and there is nothing to change
- **THEN** the core asks for neither the settings, the tag list, nor a tag file in order to write it, since a drive then fetches it first
- **AND** once another tag is restricted, it has asked for the settings, and for neither of the others

#### Scenario: where it is kept

- **WHEN** an app opens a library and brings it up to date, and there is nothing to change
- **THEN** the library's folder holds what it held, and the core put one thing into the install's folder, `library-files`, which is marked as excluded from backups

### Requirement: LIBRARY-37.1 A device forgets what is gone

WHEN a library is brought up to date, the core SHALL delete what the install's folder holds (LIBRARY-36.1) of a file that is no longer in the library, and the list of its last refresh once the folder `_photocase/cache` is gone, and WHEN it is asked to forget the library of a folder there, it SHALL delete all that it keeps of that library, also where the folder is gone, and SHALL leave the library itself and what it keeps of others as they are.

#### Scenario: a folder that a person deletes

- **WHEN** an app has brought a library up to date in which another program gave `京都/IMG_0002.jpg` the title `清水寺`, the folder `京都` is deleted, and the app brings the library up to date
- **THEN** no file in the install's folder holds `清水寺`
- **AND** the app can still open the library and bring it up to date where the drive can fetch none of its files

#### Scenario: a cache that a person deletes

- **WHEN** an app has refreshed a library in which `大阪/IMG_0004.jpg` has no record, the folder `_photocase/cache` is deleted, and the app brings the library up to date
- **THEN** no file in the install's folder names `IMG_0004.jpg`

#### Scenario: a library that an app forgets

- **WHEN** an app has opened two libraries and refreshed both, and is asked to forget the first, whose folder is where it was, or was moved away since
- **THEN** the first library's folder holds what it held, and once it is at its place, none of its files is known any more: where the drive cannot fetch its settings, the core reports them as not downloaded (LIBRARY-31.2)
- **AND** the app can still open the second where the drive can fetch none of its files
- **AND** once it is asked to forget both, the install's folder holds no file but those that it held at first
- **AND** it is the same where it is asked to forget a library while it still brings that library up to date for the first time, also once that has ended

### Requirement: LIBRARY-32.1 Every name of a restricted tag is restricted

WHEN a library is brought up to date, the core SHALL, once the changes in the logs are applied to the restricted tags (LIBRARY-23.3), go from each tag that is then one of the restricted tags of the settings, or inside one of them, to each tag that a change in a log put in its place or whose place that change gave it (`tagChanges`, RECORDS-36.1), SHALL add that tag after them where it is neither, unless a person took it off (LIBRARY-33.2), and SHALL go on in the same way from each tag that it adds.

#### Scenario: the restriction arrives after the rename

- **WHEN** the `MacBook` renames the tag `人物|家人`, which a record has, to `親人` at 09:00, or moves it into `朋友`, or merges it into `朋友|阿明`, or renames its category to `People`, and saves the tag list, the `iPhone`'s log then arrives with a change of 08:50 that restricted `人物|家人`, and the library is brought up to date
- **THEN** the restricted tags are `人物|家人` and the tag that the record has
- **AND** bringing the library up to date a second time changes no file

#### Scenario: the restriction of a category arrives after a tag left it

- **WHEN** the `MacBook` moves the tag `人物|家人`, which a record has, into `朋友` at 09:00 and saves the tag list, the `iPhone`'s log then arrives with a change of 08:50 that restricted `人物`, and the library is brought up to date
- **THEN** the restricted tags are `人物` and `朋友|家人`

#### Scenario: the rename was undone before the restriction arrives

- **WHEN** the `MacBook` renames `分級|限制級`, which a record has, to `R18` at 09:00 and undoes that at 10:00, the `iPhone`'s log then arrives with a change of 09:30 that restricted `分級|R18`, and the library is brought up to date
- **THEN** the record has the tag `分級|限制級`, and the restricted tags are `分級|R18` and `分級|限制級`

#### Scenario: a tag that was restricted only after its rename

- **WHEN** a record has the tag `分級|限制級`, the tag is renamed to `R18` at 09:00, that to `成人` at 09:10, and that to `大人` at 09:20, the tag list is saved each time, `分級|大人` is restricted at 09:30, and the library is brought up to date
- **THEN** the restricted tags are `分級|大人`, `分級|成人`, `分級|R18`, and `分級|限制級`, in any order
- **AND** they still are when the `iPhone`'s log then arrives with a change of 08:50 that gave another photo the tag `分級|限制級`, which that photo then has

#### Scenario: a tag that moved to a restricted place

- **WHEN** a record has the tag `人物|小明`, which is not restricted, the tag is moved into the restricted category `私人`, or merged into the restricted tag `朋友|阿明`, the tag list is saved, and the library is brought up to date
- **THEN** `人物|小明` is restricted as well

#### Scenario: a restriction that only the settings hold

- **WHEN** the settings hold the restricted tag `分級|限制級`, as those of a library made from a template do, and no log holds it, the `iPhone`'s log holds a save of the tag list of 09:00 that renamed it to `R18` in a record and changed no restricted tag, and the library is brought up to date
- **THEN** the record has the tag `分級|R18`, and the restricted tags are `分級|限制級` and `分級|R18`
- **AND** `分級|R18` is restricted as well where the settings write the tag `分級|限制级` (TAGS-5.1)

#### Scenario: a restriction that ended

- **WHEN** the settings hold the restricted tag `分級|限制級`, the `iPhone`'s log holds a save of the tag list of 09:00 that renamed it to `R18` in a record and changed no restricted tag, and a change of 10:00 that took `分級|限制級` off the restricted tags, and the library is brought up to date
- **THEN** no tag is restricted

### Requirement: LIBRARY-33.2 A name that a person takes off stays off

WHEN one of two tags, of which a change in a log put one in the place of the other, is taken off the restricted tags by a later change that states it in its `removed`, itself and not only a category that holds it, and the other, or a category that holds the other, in its `added` (LIBRARY-22.3), the core SHALL NOT restrict it because the other is restricted (LIBRARY-32.1), until a later change puts it in the place of the other or takes the other off too.

#### Scenario: the old name is taken off

- **WHEN** the restricted tag `分級|限制級`, which a record has, is renamed to `R18`, the tag list is saved, the restricted tags are set to `分級|R18` alone, and the library is brought up to date
- **THEN** the restricted tag is `分級|R18` alone, also once the `iPhone` brings the library up to date
- **AND** the same holds where the `iPhone`, which does not know the new name yet, takes `分級|限制級` off as well after that, and the library is brought up to date once its log has arrived
- **AND** once that tag is renamed to `成人`, the tag list is saved, and the library is brought up to date, the restricted tags are `分級|R18` and `分級|成人`

#### Scenario: the new name is taken off

- **WHEN** the restricted tag `分級|限制級`, which a record has, is renamed to `R18`, or the restricted category `分級` to `Rating`, the tag list is saved, the restricted tags are set to `分級|限制級`, or `分級`, alone, and the library is brought up to date
- **THEN** the restricted tags are still that one alone, and the tag that the record has is not restricted

#### Scenario: a category is taken off on a device that does not know every tag in it

- **WHEN** the restricted tags are `分級` and `私人`, one record has the tag `分級|甲` and another `分級|乙`, the `MacBook` moves `分級|甲` into `私人` at 09:00, the `iPhone` moves `分級|乙` into `私人` at 09:10, the `MacBook`, which has not heard of that, sets the restricted tag to `分級` alone at 09:20, and each device brings the library up to date once both logs are there
- **THEN** the records have the tags `私人|甲` and `私人|乙`, and the restricted tags are `分級` and `私人|乙`
- **AND** once the restricted tag is set to `分級` alone again and the library is brought up to date, it is `分級` alone

#### Scenario: two old names are taken off one after the other

- **WHEN** the restricted tags `分級|限制級` and `分級|輔導級`, which records have, are merged into `分級|成人`, the tag list is saved, `分級|限制級` is taken off the restricted tags, and then `分級|輔導級`, and the library is brought up to date
- **THEN** the restricted tag is `分級|成人` alone

#### Scenario: a new tag has the old name

- **WHEN** `分級|限制級`, which a record has, is renamed to `R18` and the tag list is saved, a tag `限制級` is then added to `分級` and the tag list is saved, `分級|R18` is restricted, and the library is brought up to date
- **THEN** both tags are restricted
- **AND** once the restricted tags are set to `分級|R18` alone and the library is brought up to date, the restricted tag is `分級|R18` alone

#### Scenario: the undo of a merge

- **WHEN** the restricted tag `分級|限制級`, which a record has, is merged into `分級|成人`, which another record has, the tag list is saved, the restricted tags are set to `分級|限制級` alone, the merge is undone, and the library is brought up to date
- **THEN** the restricted tag is `分級|限制級` alone, and the other record still has the tag `分級|成人`, which is not restricted

#### Scenario: a photo gets the name back

- **WHEN** the restricted tag `分級|限制級`, which a record has, is renamed to `R18` and the tag list is saved at 09:00, the restricted tags are set to `分級|R18` alone at 09:30, the `iPhone`'s log then arrives with an undo of that rename of 10:00 that changed no restricted tag, and the library is brought up to date
- **THEN** the record has the tag `分級|限制級`, and the restricted tags are `分級|R18` and `分級|限制級`

#### Scenario: both names are taken off, and one is restricted again

- **WHEN** the restricted tag `分級|限制級`, which a record has, is renamed to `R18` and the tag list is saved, `分級|限制級` is taken off the restricted tags, and then `分級|R18`, `分級|R18` is restricted again, and the library is brought up to date
- **THEN** the restricted tags are `分級|R18` and `分級|限制級`

#### Scenario: another device restricts the old name after both were taken off

- **WHEN** the `MacBook` renames the restricted tag `分級|限制級`, which a record has, to `R18` at 09:00, and takes both names off the restricted tags at 09:30, the `iPhone`'s log then arrives with a change of 09:40 that restricted `分級|限制級`, and the library is brought up to date
- **THEN** the restricted tags are `分級|限制級` and `分級|R18`

#### Scenario: a tag that was taken off before it was merged

- **WHEN** records have the tags `分級|限制級` and `分級|成人`, the restricted tag is `分級|限制級`, the restricted tags are set to `分級|成人` alone, `分級|限制級` is then merged into `分級|成人`, the tag list is saved, and the library is brought up to date
- **THEN** the restricted tags are `分級|成人` and `分級|限制級`

### Requirement: LIBRARY-34.1 The core says which restricted names are one tag

WHEN it is asked for a library's restricted tags as the tags that they name, the core SHALL give each restricted name once, and of two that are one name (TAGS-5.1) the first, in the order of the restricted tags, as an entry where the tag list has it, where it leads to no other restricted tag, or where another name leads to it, and otherwise as an old name of the entry that it leads to, which is the name reached by following, from each name that the tag list lacks, the latest change in the logs that put another in its place, each made no earlier than the one before and no name twice, SHALL say of each entry whether the tag list has it, and SHALL write nothing.

#### Scenario: a tag that was renamed twice

- **WHEN** the restricted tag `分級|限制級`, which a record has, is renamed to `R18` at 09:00 and to `成人` at 09:10, the tag list is saved each time, and the library is brought up to date
- **THEN** there is one entry, `分級|成人`, which the tag list has, with the old names `分級|限制級` and `分級|R18` in the order in which the restricted tags have them
- **AND** no file of the library has changed

#### Scenario: a merge

- **WHEN** the restricted tags `分級|限制級` and `分級|輔導級`, which records have, are merged into `分級|成人`, and the tag list is saved
- **THEN** there is one entry, `分級|成人`, with the two others as its old names

#### Scenario: a tag that is deleted

- **WHEN** the restricted tag `分級|限制級`, which a record has, is deleted, or is first renamed to `R18` and then deleted, and the tag list is saved each time
- **THEN** there is one entry, `分級|限制級` without an old name, or `分級|R18` with the old name `分級|限制級`, and it says that the tag list lacks it

#### Scenario: a new tag has the old name

- **WHEN** the restricted tag `分級|限制級`, which a record has, is renamed to `R18`, the tag list is saved, a tag `限制級` is added to `分級`, and the tag list is saved
- **THEN** there are two entries, `分級|限制級` and `分級|R18`, both without an old name

#### Scenario: an old name that was used again and deleted

- **WHEN** the restricted tags `分級|限制級` and `分級|輔導級`, which a record has, are renamed, the first to `R18` at 09:00 and the second to `限制級` at 10:00, `分級|限制級` is then deleted, and the tag list is saved each time
- **THEN** there are two entries, `分級|R18` without an old name, and `分級|限制級`, which the tag list lacks, with the old name `分級|輔導級`

#### Scenario: the new name is not restricted

- **WHEN** the restricted tag `分級|限制級`, which a record has, is renamed to `R18`, the tag list is saved, and the restricted tags are set to `分級|限制級` alone
- **THEN** there is one entry, `分級|限制級`, which the tag list lacks

#### Scenario: a category

- **WHEN** the restricted category `分級`, in which a record has the tag `分級|限制級`, is renamed to `Rating`, and the tag list is saved
- **THEN** there are two entries, `分級`, which the tag list lacks, and `Rating`

#### Scenario: one name written twice

- **WHEN** the settings hold the restricted tags `人物|家人`, `人物|家人`, and `分級|限制級`, and the tag list has only `人物|家人`
- **THEN** there are two entries, `人物|家人`, and `分級|限制級`, which the tag list lacks

### Requirement: LIBRARY-38.1 The settings state the last known change of each restricted tag

WHEN the core writes the restricted tags to the settings (LIBRARY-19.3, LIBRARY-22.3, LIBRARY-23.3, LIBRARY-26.2), it SHALL also state there, as `restrictedTagsSince`, for each of them that is restricted once the logs are applied (LIBRARY-23.3, LIBRARY-32.1), the time of the last change in the logs that names it, in its `restrictedTags` (`changed`) or in its `tagChanges` (`time`, RECORDS-36.1), or the one that the settings stated for it already where that is later, SHALL leave the time of one that stays in the settings only until the records have changed (LIBRARY-26.2) as it is, and SHALL state none for any other tag, taking two paths with the same names (TAGS-5.1) as one tag, so that a device to which the settings come before a log takes nothing off for a change that they took into account (LIBRARY-23.3).

#### Scenario: settings that come before the log

- **WHEN** the `iPhone` stopped restricting `私人` at 10:00, the `MacBook`, which has heard of that, restricted it again at 11:00, the `iPhone`, which has not heard of that, restricts `工作` at 11:20, its log comes to the `MacBook`, which is brought up to date, the settings of the `MacBook` come to the `iPhone`, whose library is brought up to date twice, and the `MacBook`'s log does not come
- **THEN** the restricted tags of the `iPhone`'s library are `私人` and `工作`, and its settings state 11:00 for `私人` and 11:20 for `工作`
- **AND** they are the same where instead an `iPad`, which has the settings of the `MacBook` and no log, restricts `工作` at 11:20, and its log and its settings come to the `iPhone`
- **AND** where the `iPhone` then stops restricting `私人` at 12:00, before or after the `MacBook`'s log has come, its restricted tag is `工作` alone, also once the library is brought up to date, and its settings state no time for `私人`

#### Scenario: a tag that only another name keeps restricted

- **WHEN** a record has the tag `人物|家人`, the `iPhone` restricted `朋友|阿明` at 09:00, stopped restricting it at 10:00, and restricted `人物|家人` at 10:30, the `MacBook`, which has heard of the first two changes alone, merged `人物|家人` into `朋友|阿明` at 11:00 and saved the tag list, the change of 10:30 then came to it and it was brought up to date, its files come to the `iPhone` without its log, and the library is brought up to date twice
- **THEN** the record has the tag `朋友|阿明`, and the restricted tags of the `iPhone`'s library are `人物|家人` and `朋友|阿明` (LIBRARY-32.1)
- **AND** they are the same where the first two changes are those of an `iPad`, whose log has come to the `iPhone` and not to the `MacBook`, and where the second is of 11:30 and came to the `MacBook` only after the merge
- **AND** where the `iPhone` then stops restricting both at 12:00, before or after the `MacBook`'s log has come, no tag is restricted, also once the library is brought up to date

#### Scenario: a name that a restricted tag had

- **WHEN** a record has the restricted tag `分級|限制級`, the `iPhone` stops restricting it at 10:00, the `MacBook`, which has not heard of that, renames it to `R18` at 11:00, its settings come to the `iPhone` without its log and its tag file, and the library is brought up to date twice
- **THEN** the record has the tag `分級|限制級`, and the restricted tags of the `iPhone`'s library are `分級|限制級` and `分級|R18`

#### Scenario: a name that a restricted tag gets back

- **WHEN** a record has the restricted tag `分級|限制級`, the `iPhone` restricted `分級|R18` at 09:30 and stopped restricting it at 10:00, the `MacBook`, which has heard of that, renames `分級|限制級` to `R18` at 11:00, its settings and its tag file come to the `iPhone` without its log, and the library is brought up to date twice
- **THEN** the restricted tags of the `iPhone`'s library are `分級|限制級` and `分級|R18`
- **AND** they are the same where the `MacBook` made that rename at 09:00, the `iPhone` took `分級|限制級` off instead and left `分級|R18` restricted, and the `MacBook` undoes the rename at 11:00

### Requirement: LIBRARY-39.1 A save of the rules restricts at once what an update would

WHEN a device changes the restricted tags by saving the rules (LIBRARY-22.3), or by applying a template with its rules (LIBRARY-13.2), the core SHALL first add to those of the settings each tag that bringing the library up to date at that moment would add (LIBRARY-19.3, LIBRARY-23.3, LIBRARY-32.1), with its time (LIBRARY-38.1), SHALL then make the change as if the settings had held these tags, SHALL then add in the same way each tag that an update right after the change would add, SHALL write all of this in one step, and SHALL leave restricted, until an update takes it off (LIBRARY-26.2), each tag of the settings that a log says is no longer restricted, unless this change takes it off too, and each tag that this change states as `removed` only because it is inside a category that is taken off (LIBRARY-22.3).

#### Scenario: photos that have an older name of the tag

- **WHEN** a record has the tag `分級|限制級`, no tag is restricted, the `MacBook` renames the tag to `R18` at 09:00 and saves the tag list, undoes that at 09:10, and restricts `分級|R18` at 09:30
- **THEN** the record has the tag `分級|限制級`, and the restricted tags are `分級|R18` and `分級|限制級`, in the library that saved them and in the folder when it is opened again
- **AND** the line of the change of 09:30 in the device's log states `分級|R18` alone as `added`, and bringing the library up to date then changes no file
- **AND** it is the same where a template that restricts `分級|R18` is applied instead, replacing the rules

#### Scenario: a restriction that only a log holds

- **WHEN** the `iPhone`'s log, which has come since the `MacBook` last brought the library up to date, holds a change of 09:00 that restricted `私人`, the settings have no restricted tag, and the `MacBook` restricts `工作` at 10:00
- **THEN** the restricted tags are `私人` and `工作`, in the library that saved them and in the folder when it is opened again
- **AND** the line of the change of 10:00 states `工作` alone as `added`

#### Scenario: a category is taken off, and a tag in it is private by itself

- **WHEN** the restricted tag of the settings is `分級`, the `iPhone`'s log, which has come since the `MacBook` last brought the library up to date, holds a change of 09:00 that restricted `分級|限制級`, or, instead of that log, the cloud drive keeps another version of the settings that restricts this tag, and the `MacBook` takes `分級` off the restricted tags at 10:00
- **THEN** the restricted tag is `分級|限制級`, in the library that saved them and in the folder when it is opened again, also once the library is brought up to date

#### Scenario: a category is taken off, and a log moved a tag out of it

- **WHEN** a record has the tag `分級|限制級`, the restricted tag of the settings is `分級`, the `iPhone`'s log, which has come since the `MacBook` last brought the library up to date, holds a save of the tag list of 09:00 that moved `分級|限制級` into `朋友`, in that record too, and restricted `朋友|限制級`, and the `MacBook` takes `分級` off the restricted tags at 10:00
- **THEN** the record has the tag `分級|限制級`, and the restricted tags are `朋友|限制級` and `分級|限制級`, in the library that saved them and in the folder when it is opened again
- **AND** once the library is brought up to date, the record has the tag `朋友|限制級`, which is the only restricted tag

#### Scenario: a name is taken off, and its next name is known from a log alone

- **WHEN** the restricted tags of the settings are `分級|限制級` and `分級|大人`, which no log says, the `iPhone`'s log, which has come since the `MacBook` last brought the library up to date, holds a save of the tag list of 09:00 that renamed `分級|限制級`, which a record had, to `成人`, and one of 09:10 that renamed that to `大人`, neither of which changed a restricted tag, and the `MacBook` sets the restricted tags to `分級|大人` alone at 10:00
- **THEN** the restricted tags are `分級|大人` and `分級|成人`, and not `分級|限制級`, in the library that saved them and in the folder when it is opened again, also once the library is brought up to date

#### Scenario: a tag that a log took off, and that a record still has

- **WHEN** a record has the restricted tag `朋友|阿明`, the `iPhone`'s log, which has come since the `MacBook` last brought the library up to date, holds a change of 09:00 that restricted `私人` and gave the record this tag in the place of the other, and one of 09:10 that took `朋友|阿明` off the restricted tags, and the `MacBook` restricts `工作` at 10:00
- **THEN** the restricted tags are `朋友|阿明`, `私人`, and `工作`, in the library that saved them and in the folder when it is opened again
- **AND** once the library is brought up to date, the record has the tag `私人`, and the restricted tags are `私人` and `工作`

### Requirement: LIBRARY-40.1 A file from elsewhere is read as a template

WHEN a file that is in no library is read as a template, the core SHALL give a template with the name of the file without its `.json`, and with the categories, the tags, and the organizing rules that the file states, SHALL take a file with `categories` or `tags` at its top, as a tag list has them, for a template with the default rules, and SHALL change nothing; and IF the file is neither, the core could not read it as a template of a library (LIBRARY-4.1), or more than 200 of its arrays and objects are in each other, THEN SHALL refuse it and name it.

#### Scenario: a template of another library

- **WHEN** `我的收藏.json` was saved as a template with the category `人物` (colour `orange`), the tag `人物|家人`, the folder rule `{yyyy}`, and the restricted tag `人物|家人`, is copied to another folder, and is read there
- **THEN** the template is called `我的收藏` and has all of it

#### Scenario: a tag list

- **WHEN** `標籤.json` holds `{"categories": [{"name": "地點", "tags": ["京都"]}], "pinned": ["地點|京都"]}`
- **THEN** the template is called `標籤`, and has the tag `地點|京都` and the default rules

#### Scenario: files that are refused

- **WHEN** the file holds `not json`, `[]`, `{}`, `{"photos": []}`, `{"tagList": []}`, `{"tagList": {"tags": ["地點|京都"]}}`, `{"tagList": {"tags": ["京都"], "categories": [{"name": "京都"}]}}`, or `{"rules": {"renaming": "yes"}}`, or 240 categories in each other, or is a folder, or is not there
- **THEN** the core refuses it and names `旅行.json`

### Requirement: LIBRARY-41.1 A template is added to a library's templates

WHEN a template is added to those of a library, the core SHALL write what LIBRARY-11.1 says of it, and nothing else, to a file of its own there, SHALL call it by its name, or, where the library has a template of this name, also in another case, by the name with the lowest number from 2 on that is free, SHALL say by which, and SHALL change no other file; and IF the name cannot be that of a template (LIBRARY-12.1), THEN SHALL refuse and write nothing.

#### Scenario: a name that is free, and one that is not

- **WHEN** a library without templates gets the template `旅行` with the category `地點` added, and then two more of that name with the tags `海邊` and `山`
- **THEN** the core says `旅行`, `旅行 2`, and `旅行 3`, and these are the library's templates, each with what it had
- **AND** neither the tag list nor the settings have changed
- **AND** where the library has the template `Travel`, one that is called `travel` becomes `travel 2`, and `Travel` is as it was

#### Scenario: a name that cannot be

- **WHEN** a template that is called `.旅行` or `旅行/2026` is added
- **THEN** the core refuses, and the folder holds what it held

### Requirement: LIBRARY-42.1 A saved template gets another name, or is deleted

WHEN a saved template is renamed, the core SHALL give its file the new name and leave what that holds as it is, WHEN one is deleted, SHALL delete its file, SHALL change no other file in either case, and IF the library has no template of that name, the new name cannot be that of a template (LIBRARY-12.1), or another template of the library has it, also in another case, THEN SHALL refuse and change nothing.

#### Scenario: renamed and deleted

- **WHEN** a library has the templates `旅行`, whose file also holds `"x-note": "手動整理過"`, and `Travel`, `旅行` is renamed to `出遊`, `Travel` to `travel`, and `travel` is deleted
- **THEN** after each the library's templates are `Travel` and `出遊`, then `travel` and `出遊`, and then only `出遊`, whose file holds byte for byte what that of `旅行` held
- **AND** no file outside `_photocase/templates` has changed

#### Scenario: what is refused

- **WHEN** `旅行` is renamed to `.旅行`, `旅行/2026`, a name of white space, or `travel`, or `工作`, which the library does not have, is renamed or deleted
- **THEN** the core refuses, and the folder holds what it held

### Requirement: LIBRARY-43.1 The folder of the prototype is left alone

WHERE the folder of a library holds a folder `_photo-agent`, in any mix of capital and small letters, in which the prototype of the app kept its lists and small copies of the photos, the core SHALL treat it as the table says, and a folder of this name inside another one like any other.

| What | The core |
|---|---|
| the folder and all that is in it | takes it for neither a folder nor photos of the library, and reads and writes nothing in it |
| a change in it, while the library is watched | does not refresh the library for it |
| a plan that names it, or a folder in it, as the `folder` of an item, also where there is none yet | refuses the plan, as it does with `_photocase` (ORGANIZE-2.1) |
| a photo in it that the photo list has from before | takes it for neither an item nor a missing photo |
| a photo in it that a log names | takes it for one whose file is not there (`docs/specs/records/spec.md`, Purpose) |
| a photo elsewhere that looks like a private one of these two | goes on hiding it, also from the opening of the library on (`docs/specs/photo-list/spec.md`, PHOTOLIST-39.2) |

#### Scenario: small copies beside the photos

- **WHEN** a library holds `封面.jpg`, `_photo-agent/index.json`, `_photo-agent/thumbs/1.jpg`, and `旅行/_photo-agent/海邊.jpg`, each of the photos carries tags, and the library is refreshed
- **THEN** the items are `封面.jpg` and `旅行/_photo-agent/海邊.jpg`, both with their first record, and in the `_photo-agent` at the top no photo was read and there is no new file
- **AND** it is the same where that one is called `_Photo-Agent`
- **AND** where a tag file in there gives `thumbs/1.png` 4 stars, and `旅行/1.png` is a copy of that one, the copy has no record

#### Scenario: a library whose photo list has them already

- **WHEN** the photo list that another version of the app has left in the cache has `封面.png`, `_photo-agent/thumbs/1.png`, and `_photo-agent/thumbs/2.png`, the library is opened, and then refreshed
- **THEN** both times the list has only `封面.png`, the refresh reports nothing, and the cache then holds one thumbnail, and nowhere in the photo list the name `_photo-agent`
- **AND** where that list has only the two copies, and there is no other photo, the refresh gives a list without items, and does not fail for want of photos (PHOTOLIST-36.1)

#### Scenario: a copy that is private

- **WHEN** a log gave `_photo-agent/thumbs/1.png` the tag `分級|限制級`, which is restricted, another program copies that file, with its modification time, to `旅行/小圖.png`, or gives the folder `_photo-agent` the name `舊的`, and the library is refreshed
- **THEN** the core reports nothing, and `旅行/小圖.png`, or `舊的/thumbs/1.png`, is an item that is left out while restricted items are hidden (SEARCH-16.2)
- **AND** where the photo list that another version of the app has left has both `_photo-agent/thumbs/1.png` and its copy `旅行/小圖.png`, the copy is left out so from the opening of the library on, before any refresh

#### Scenario: a plan that names it

- **WHEN** a plan moves `a.png` to `_photo-agent`, `_Photo-Agent`, or `_photo-agent/thumbs`, whether there is such a folder or not
- **THEN** the core refuses the plan and names the `folder` of that item, and no file or folder has changed
- **AND** a plan that moves it to `旅行/_photo-agent` is done

#### Scenario: the prototype still runs

- **WHEN** a library is watched, and another program writes `_photo-agent/index.json`, and puts a photo in `_photo-agent/thumbs`
- **THEN** the core does not refresh the library for it
