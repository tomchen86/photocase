# Library

## Purpose

A folder opened as a photo library: where its own files are, its organizing rules, and its templates. The rules for categories and tags are in `docs/specs/tags/spec.md`.

## Requirements

### Requirement: LIBRARY-1.1 Any folder opens as a library

WHEN the core opens a folder, the core SHALL treat it as a library, with the default organizing rules where it has no settings and an empty tag list where it has no tag list, and SHALL write nothing until something is changed.

#### Scenario: a folder of photos that was never a library

- **WHEN** the core opens a folder that holds only `IMG_0001.jpg` and `旅行/IMG_0002.jpg`
- **THEN** the library has the default organizing rules, no categories, no tags, and no templates
- **AND** the folder still holds exactly those two files

#### Scenario: the first change writes the first file

- **WHEN** the folder rule of that library is changed to `{yyyy}`
- **THEN** the folder holds `_photocase/settings.json` beside the two photos

#### Scenario: settings without a tag list

- **WHEN** the core opens a folder whose only library file is `_photocase/settings.json`
- **THEN** the library has the rules from that file and an empty tag list
- **AND** the folder holds no `_photocase/tag-list.json`

### Requirement: LIBRARY-2.1 A library keeps its own files in `_photocase`

The core SHALL keep a library's settings in `_photocase/settings.json`, its tag list in `_photocase/tag-list.json`, and each of its templates in `_photocase/templates/<the template's name>.json`, as JSON files in the library's folder.

#### Scenario: files written by hand

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}"}` and `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "tags": ["家人"]}], "tags": ["待整理"]}`
- **THEN** the library's folder rule is `{yyyy}`
- **AND** its tag list has the category `人物` and the tags `人物|家人` and `待整理`

#### Scenario: changes are written to the same files

- **WHEN** a library that has no files of its own gets the folder rule `{yyyy}` and the tag `人物|家人`
- **THEN** `_photocase/settings.json` and `_photocase/tag-list.json` each hold one JSON object
- **AND** opening the folder again gives the folder rule `{yyyy}` and the tag `人物|家人`

#### Scenario: a template written by hand

- **WHEN** `_photocase/templates/旅行.json` holds `{"tagList": {"categories": [{"name": "地點", "tags": ["京都"]}]}, "rules": {"folderRule": "{yyyy}/{event}"}}`
- **THEN** the library's templates are `旅行`
- **AND** that template has the tag `地點|京都` and the folder rule `{yyyy}/{event}`

#### Scenario: other files among the templates

- **WHEN** `_photocase/templates` holds `旅行.json`, `.DS_Store`, and `說明.txt`
- **THEN** the library's templates are `旅行`

### Requirement: LIBRARY-3.1 Fields the core does not recognize are kept

WHEN the core rewrites the settings, the tag list, or a template, the core SHALL keep every field of that file it does not recognize.

#### Scenario: the settings

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}", "x-agent": {"lastRun": "2026-12-01", "count": 3}}` and the folder rule is changed to `{yyyy}/{mm}`
- **THEN** the file's `folderRule` is `{yyyy}/{mm}`
- **AND** its `x-agent` is still `{"lastRun": "2026-12-01", "count": 3}`

#### Scenario: the tag list, at the top and inside a category

- **WHEN** `_photocase/tag-list.json` holds `{"x-note": "手動整理過", "categories": [{"name": "人物", "x-sort": "manual", "tags": ["家人"]}]}` and the tag `朋友` is added to `人物`
- **THEN** the file's `x-note` is still `手動整理過`
- **AND** the category `人物` in the file still has `x-sort` with the value `manual`, and holds the tags `家人` and `朋友`

#### Scenario: a template saved again under its name

- **WHEN** `_photocase/templates/旅行.json` holds `{"x-author": "小明", "tagList": {}, "rules": {}}` and the library is saved as the template `旅行`
- **THEN** the file's `x-author` is still `小明`
- **AND** the template `旅行` has the library's tags

### Requirement: LIBRARY-4.1 A file that cannot be read is reported and left alone

IF the settings, the tag list, or a template is not valid JSON, or holds a value of another kind than the core expects there, THEN the core SHALL report which file and SHALL leave it unchanged.

#### Scenario: a file cut off in the middle

- **WHEN** `_photocase/settings.json`, or `_photocase/tag-list.json`, holds `{"folderRule": ` and the core opens the folder
- **THEN** the core reports that file and opens no library
- **AND** the file still holds `{"folderRule": `, and nothing else is written

#### Scenario: a value of the wrong kind

- **WHEN** `_photocase/settings.json` holds `{"renaming": "yes"}` or `["folderRule", "{yyyy}"]`, or `_photocase/tag-list.json` holds `{"categories": "人物"}` or `{"categories": [{"name": "人物", "tags": [1, 2]}]}`, and the core opens the folder
- **THEN** the core reports that file and opens no library
- **AND** the file is unchanged, and nothing else is written

#### Scenario: one template among others

- **WHEN** `_photocase/templates/壞掉的.json` holds `not json` and `_photocase/templates/旅行.json` is a template
- **THEN** reading the template `壞掉的` reports `_photocase/templates/壞掉的.json` and leaves it unchanged
- **AND** the library opens, and the template `旅行` can be read

### Requirement: LIBRARY-5.1 The settings hold the organizing rules

The core SHALL keep these organizing rules in a library's settings: the folder rule, the folder rule for screenshots and documents, whether renaming is on, the filename rule, the instructions for the agent, and the tags that count as restricted.

#### Scenario: all six rules are changed

- **WHEN** a library's rules are changed to the folder rule `{yyyy}/{mm}`, the folder rule for screenshots and documents `截圖/{yyyy}`, renaming on, the filename rule `{date} {original}`, the instructions `同一趟旅行放在一起。`, and the restricted tags `分級|限制級` and `人物|家人`
- **THEN** opening the folder again gives exactly these six rules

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

### Requirement: LIBRARY-8.1 Two templates are built in

The core SHALL offer two built-in templates: `生活照片` for everyday photos, and `插畫與動漫收藏` for illustration and anime collections.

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

#### Scenario: illustration and anime collections

- **WHEN** the built-in template `插畫與動漫收藏` is read
- **THEN** its top-level categories are, in this order, `類型` (colour `blue`, icon `square.stack.fill`), `作品` (`purple`, `books.vertical.fill`), `角色` (`pink`, `theatermasks.fill`), `作者` (`orange`, `paintbrush.pointed.fill`), `人物` (`mint`, `person.fill`), `服裝` (`teal`, `tshirt.fill`), `主題` (`indigo`, `sparkles`), and `分級` (`red`, `exclamationmark.shield.fill`)
- **AND** `類型` holds the tags `插畫`, `漫畫`, `寫真`, `Cosplay`, `影片`, `動圖`, `設定集`
- **AND** `作品` holds the tags `原創`, `原神`, `鬼滅之刃`
- **AND** `角色` holds the categories `原創` (no tags), `原神` (tags `雷電將軍`, `胡桃`), `鬼滅之刃` (`竈門禰豆子`)
- **AND** `作者` and `人物` hold nothing
- **AND** `服裝` holds the tags `水手服`, `西裝制服`, `泳裝`, `和服`, `浴衣`, `女僕裝`, `禮服`, `便服`, `運動服`
- **AND** `主題` holds the categories `節日` (`聖誕`, `萬聖節`, `新年`), `季節` (`春`, `夏`, `秋`, `冬`), `場景` (`海邊`, `教室`, `城市`, `夜景`), `人數` (`單人`, `多人`)
- **AND** `分級` holds the tags `全年齡`, `限制級`
- **AND** its organizing rules are the defaults, with renaming off and the restricted tag `分級|限制級`

### Requirement: LIBRARY-9.1 A library is created from a template

WHEN a library is created from a template, the core SHALL write the template's categories, tags, and organizing rules into it.

#### Scenario: a new library for illustrations

- **WHEN** a library is created from `插畫與動漫收藏` in a folder that holds only `封面.png`
- **THEN** the folder holds `_photocase/settings.json`, `_photocase/tag-list.json`, and `封面.png`
- **AND** opening the folder gives that template's categories, with their colours and icons, its tags, and its rules, with the restricted tag `分級|限制級`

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

WHEN a library is saved as a template, the core SHALL write its categories, tags, and organizing rules to the one file that has the template's name among the library's templates.

#### Scenario: saved under a new name

- **WHEN** a library with the category `人物` (colour `orange`, icon `person.2.fill`), the tags `人物|家人` and `待整理`, and the folder rule `{yyyy}` is saved as the template `我的收藏`
- **THEN** the folder holds `_photocase/templates/我的收藏.json`
- **AND** the library's templates are `我的收藏`
- **AND** that template has the category `人物` with its colour and icon, the tags `人物|家人` and `待整理`, and the folder rule `{yyyy}`

#### Scenario: saved again under the same name

- **WHEN** the tag `人物|朋友` is added and the library is saved as `我的收藏` again
- **THEN** the library's templates are still only `我的收藏`
- **AND** that template has the tags `人物|家人`, `人物|朋友`, and `待整理`

#### Scenario: pins are not part of a template

- **WHEN** a library whose only pin is `人物|家人` is saved as a template, and a library is created from that template
- **THEN** the new library reports its top-level category `人物` as pinned, and not `人物|家人`

### Requirement: LIBRARY-12.1 A template's name can be a file's name

IF the name given for a template is empty or contains `/`, THEN the core SHALL refuse to save the template and SHALL write nothing.

#### Scenario: names that are refused

- **WHEN** a library is saved as a template with an empty name, or with the name `旅行/2026`
- **THEN** the core refuses, and the folder holds no `_photocase/templates`

### Requirement: LIBRARY-13.1 A template is applied to a library

WHEN a template is applied to a library, the core SHALL add the categories and tags the library lacks, and SHALL replace the organizing rules only when asked to.

#### Scenario: the library has some of the template's names

- **WHEN** a library with the category `類型` holding the tags `cosplay` and `照片`, the top-level category `我的最愛`, and the folder rule `{yyyy}` gets `插畫與動漫收藏` applied without replacing the rules
- **THEN** `類型` holds `cosplay`, `照片`, `插畫`, `漫畫`, `寫真`, `影片`, `動圖`, and `設定集`, and no `Cosplay`
- **AND** the tag list has nine top-level categories: its own `類型` and `我的最愛`, and the template's `作品`, `角色`, `作者`, `人物`, `服裝`, `主題`, and `分級`
- **AND** the tag list has `角色|原神|胡桃` and `分級|限制級`
- **AND** the folder rule is still `{yyyy}`, and no tag counts as restricted

#### Scenario: asked to replace the rules

- **WHEN** the same template is applied to that library, replacing the rules
- **THEN** the folder rule is `{yyyy}/{yyyy}-{mm} {event}`, and the restricted tag is `分級|限制級`

### Requirement: LIBRARY-14.1 A template that cannot be applied changes nothing

IF applying a template would give a category and a tag with the same parent the same name, THEN the core SHALL refuse to apply it, SHALL say which name in the library it collides with, and SHALL leave the library unchanged.

#### Scenario: the library's tag meets the template's category

- **WHEN** a library whose only tag is `角色|原神`, and which has no settings, gets a template applied that has the tags `角色|原神|胡桃` and `作品|原神`, replacing the rules
- **THEN** the core refuses and names the tag `角色|原神`
- **AND** the tag list still has only the category `角色` and the tag `角色|原神`
- **AND** `_photocase/tag-list.json` is unchanged, and no settings are written
