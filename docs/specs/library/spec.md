# Library

## Purpose

A folder opened as a photo library: where its own files are, its organizing rules, and its templates. The rules for categories and tags are in `docs/specs/tags/spec.md`.

Bringing a library up to date is one step that the app and the tool ask for (`docs/specs/records/spec.md`). The other versions of a file are the ones a cloud drive keeps beside it when two devices changed it before they synced. A device, and its log, are described in `docs/specs/records/spec.md`.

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

### Requirement: LIBRARY-3.1 Fields the core does not recognize are kept

WHEN the core rewrites the settings, the tag list, or a template, the core SHALL keep every field it does not recognize at the top of that file and in each category of the tag list, also when the category is renamed or moved.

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

### Requirement: LIBRARY-8.1 Two templates are built in

The core SHALL offer two built-in templates, in this order: `生活照片` for everyday photos, and `插畫與動漫收藏` for illustration and anime collections.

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

WHEN a library is created from a template, the core SHALL write the template's categories, with their colours and icons, its tags, and each of its organizing rules into it.

#### Scenario: a new library for illustrations

- **WHEN** a library is created from `插畫與動漫收藏` in a folder that holds only `封面.png`
- **THEN** the folder holds `_photocase/settings.json`, `_photocase/tag-list.json`, and `封面.png`
- **AND** opening the folder gives that template's categories, with their colours and icons, its tags, and its rules, with the restricted tag `分級|限制級`

#### Scenario: a template with rules of its own

- **WHEN** a library is created from a template with the tag `人物|家人`, the folder rule `{yyyy}/{mm}`, the folder rule for screenshots and documents `截圖/{yyyy}`, renaming on, the filename rule `{date} {original}`, the instructions `同一趟旅行放在一起。`, and the restricted tag `人物|家人`
- **THEN** opening the folder gives exactly these six rules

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

### Requirement: LIBRARY-13.1 A template is applied to a library

WHEN a template is applied to a library, the core SHALL add each category and tag of the template that the library lacks, after what its parent already holds and in the template's order, SHALL give each top-level category it adds the template's colour and icon, SHALL replace the organizing rules only when asked to, and SHALL write what it changed to the library's files.

#### Scenario: the library has some of the template's names

- **WHEN** a library with the top-level category `我的最愛`, the category `類型` (no colour, no icon) holding the tags `cosplay` and `照片`, the tag `角色|原神|刻晴`, and the folder rule `{yyyy}` gets `插畫與動漫收藏` applied without replacing the rules
- **THEN** `類型` holds `cosplay`, `照片`, `插畫`, `漫畫`, `寫真`, `影片`, `動圖`, and `設定集`, in this order, and no `Cosplay`
- **AND** its top-level categories are, in this order, its own `我的最愛`, `類型`, and `角色`, then the template's `作品`, `作者`, `人物`, `服裝`, `主題`, and `分級`
- **AND** the tag list has one category `角色|原神`, which holds `刻晴`, `雷電將軍`, and `胡桃`
- **AND** `類型` still has no colour and no icon, and `作品` has the colour `purple` and the icon `books.vertical.fill`
- **AND** the folder rule is still `{yyyy}`, and no tag counts as restricted
- **AND** opening the folder again gives the same tag list and rules

#### Scenario: tags outside every category

- **WHEN** a library with the tags `待整理` and `人物|朋友` gets a template applied that has the tags `待整理`, `精選`, and `人物|家人`
- **THEN** the library's tags are `待整理`, `人物|朋友`, `精選`, and `人物|家人`

#### Scenario: asked to replace the rules

- **WHEN** a template with the folder rule `{yyyy}/{mm}`, the folder rule for screenshots and documents `截圖/{yyyy}`, renaming on, the filename rule `{date} {original}`, the instructions `同一趟旅行放在一起。`, and the restricted tag `人物|家人` is applied to a library with the folder rule `{yyyy}`, replacing the rules
- **THEN** the library has exactly the template's six rules, also after the folder is opened again

#### Scenario: names that are also used elsewhere

- **WHEN** `插畫與動漫收藏`, which has the tag `作品|原神` and the category `角色|原神`, is applied to a library
- **THEN** both are added, and the core reports no name used elsewhere and nothing to merge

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

### Requirement: LIBRARY-17.2 Restricted tags follow what they name

WHEN a tag list is saved in which a category or a tag was renamed, moved, merged into another, or deleted, and no earlier save, through any library value, applied that change, the core SHALL change each restricted tag in the settings that names it, or anything inside it, to the new path, SHALL keep only the earliest of the restricted tags that then name the same category or tag, SHALL remove the restricted tags of what was deleted, SHALL leave every other restricted tag as it is written, and SHALL write the settings only when a restricted tag changed.

#### Scenario: a restricted tag is renamed

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, the tag `分級|限制級` is renamed to `R18`, and the tag list is saved
- **THEN** the restricted tags are `分級|R18` and `人物|家人`, also after the folder is opened again
- **AND** the `restrictedTags` of `_photocase/settings.json` are the two texts `分級|R18` and `人物|家人`
- **AND** every other rule, and every field of the settings the core does not recognize, is as it was

#### Scenario: a restricted category is renamed

- **WHEN** the restricted tags are `角色|原神`, `角色|原神|胡桃`, `人物|家人`, the category `角色|原神` is renamed to `Genshin`, and the tag list is saved
- **THEN** the restricted tags are `角色|Genshin`, `角色|Genshin|胡桃`, `人物|家人`

#### Scenario: a restricted tag is moved

- **WHEN** the restricted tags are `人物|家人` and `分級|限制級`, the tag `人物|家人` is moved into `私人`, and the tag list is saved
- **THEN** the restricted tags are `私人|家人` and `分級|限制級`

#### Scenario: a restricted tag inside a moved category

- **WHEN** the restricted tags are `分級|成人|限制級` and `人物|家人`, the category `分級` is moved into `其他`, and the tag list is saved
- **THEN** the restricted tags are `其他|分級|成人|限制級` and `人物|家人`

#### Scenario: a restricted tag is merged into another restricted tag

- **WHEN** the restricted tags are `分級|R18`, `人物|家人`, `分級|限制級`, the tag `分級|R18` is merged into `分級|限制級`, and the tag list is saved
- **THEN** the restricted tags are `分級|限制級` and `人物|家人`

#### Scenario: a category with restricted tags inside it is merged into another

- **WHEN** `角色|Genshin` holds the tags `雷电将军` and `鍾離`, `角色|原神` holds the tag `雷電將軍`, the restricted tags are `角色|Genshin|鍾離`, `角色|Genshin`, `角色|原神|雷電將軍`, `角色|Genshin|雷电将军`, `角色|原神`, `角色|Genshin` is merged into `角色|原神`, and the tag list is saved
- **THEN** the restricted tags are `角色|原神|鍾離`, `角色|原神`, `角色|原神|雷電將軍`

#### Scenario: a restricted tag is deleted

- **WHEN** the restricted tags are `分級|限制級`, `人物|家人`, `分級`, the category `分級` is deleted, and the tag list is saved
- **THEN** the restricted tag is `人物|家人`

#### Scenario: deleted, then added again

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, the tag `分級|限制級` is deleted, a tag `限制級` is added to `分級`, and the tag list is saved
- **THEN** the restricted tag is `人物|家人`, and the tag list has the tag `分級|限制級`

#### Scenario: two changes before one save

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, the tag `分級|限制級` is renamed to `R18`, the category `分級` is then moved into `其他`, and the tag list is saved once
- **THEN** the restricted tags are `其他|分級|R18` and `人物|家人`

#### Scenario: a restricted tag written another way

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制级"]}`, the tag list has the tag `分級|限制級`, the category `分級` is renamed to `Rating`, and the tag list is saved
- **THEN** the restricted tag is `Rating|限制級`

#### Scenario: a change is applied once

- **WHEN** the restricted tag is `分級|限制級`, the tag is renamed to `R18` and the tag list is saved, a tag `限制級` is then added to `分級` and the tag list is saved, the restricted tags are set to `分級|R18` and `分級|限制級`, a tag `朋友` is then added to `人物`, and the tag list is saved
- **THEN** the restricted tags are `分級|R18` and `分級|限制級`, also after the folder is opened again
- **AND** this holds whether each change is made to the tag list that was saved before or to the one the library has after the save

#### Scenario: a change saved through a library opened after it

- **WHEN** the restricted tag is `分級|限制級`, the tag is renamed to `R18` in the tag list a library has, the folder is opened again as a second library, and the second library saves that tag list
- **THEN** the restricted tag is `分級|R18`, also after the folder is opened again

#### Scenario: a change one library saved is not applied again by another

- **WHEN** the restricted tag is `分級|限制級`, the tag is renamed to `R18` and a library saves the tag list, a tag `限制級` is then added to `分級` and the library saves the tag list, the restricted tags are set to `分級|R18` and `分級|限制級`, the folder is opened again as a second library, a tag `朋友` is then added to `人物` in the same tag list, and the second library saves it
- **THEN** the restricted tags are `分級|R18` and `分級|限制級`, also after the folder is opened again

#### Scenario: deleted and saved, then added and restricted again

- **WHEN** the restricted tag is `分級|限制級`, the tag is deleted and the tag list is saved, a tag `限制級` is then added to `分級` and the tag list is saved, the restricted tag is set to `分級|限制級`, a tag `朋友` is then added to `人物`, and the tag list is saved
- **THEN** the restricted tag is `分級|限制級`

#### Scenario: the restricted tags beside one that follows

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制级", "舊的|標籤", "人物|家人"]}`, the tag list has the tags `分級|限制級` and `人物|家人`, the tag `人物|家人` is renamed to `親人`, and the tag list is saved
- **THEN** the `restrictedTags` of `_photocase/settings.json` are the three texts `分級|限制级`, `舊的|標籤`, `人物|親人`

#### Scenario: a change that names no restricted tag

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制级", "舊的|標籤"],   "folderRule": "{yyyy}"}`, the tag list has the tags `分級|限制級` and `人物|家人`, the tag `人物|家人` is renamed to `親人`, and the tag list is saved
- **THEN** `_photocase/settings.json` is unchanged, and the restricted tags are `分級|限制级` and `舊的|標籤`

#### Scenario: a library without settings

- **WHEN** a library without settings has the tag `人物|家人`, the tag is renamed to `親人`, and the tag list is saved
- **THEN** the core writes no settings

### Requirement: LIBRARY-18.1 Two versions of the tag list become one

WHEN a library is brought up to date and the cloud drive keeps other versions of the tag list, the core SHALL add to the tag list each category and tag of each other version that it lacks, as it adds those of a template (LIBRARY-13.1), SHALL take nothing from a version that cannot be added (LIBRARY-14.1), SHALL keep that version and say which name in the tag list it collides with, without reporting the tag list as a file that cannot be read, SHALL write the tag list only where something was added, and SHALL then remove the versions it added.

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

### Requirement: LIBRARY-19.1 Two versions of the settings become one

WHEN a library is brought up to date and the cloud drive keeps other versions of the settings, the core SHALL keep every rule as the settings have it, SHALL add, after the restricted tags of the settings and in each version's order, each restricted tag of an other version whose path has the same names (TAGS-5.1) as none of them, SHALL write the settings only where a restricted tag was added, and SHALL then remove the other versions.

#### Scenario: each device changed the settings

- **WHEN** `_photocase/settings.json` holds `{"folderRule": "{yyyy}", "restrictedTags": ["分級|限制級"], "x-agent": 1}`, the cloud drive keeps another version that holds `{"folderRule": "{yyyy}/{mm}", "renaming": true, "restrictedTags": ["人物|家人", "分級|限制级", "私人"], "x-agent": 2}`, and the library is brought up to date
- **THEN** the folder rule is `{yyyy}`, renaming is off, and the restricted tags are `分級|限制級`, `人物|家人`, `私人`, in this order
- **AND** the library that was brought up to date has these rules, and so has the folder when it is opened again
- **AND** the file's `x-agent` is 1
- **AND** the cloud drive keeps no other version of the settings, and at the moment the other version was removed, the file already held the restricted tag `人物|家人`

#### Scenario: the other version restricts nothing more

- **WHEN** `_photocase/settings.json` holds `{"restrictedTags": ["分級|限制級"],   "folderRule": "{yyyy}"}`, and the other version holds `{"folderRule": "{yyyy}/{mm}", "restrictedTags": ["分級|限制級"]}`
- **THEN** `_photocase/settings.json` is unchanged, and the cloud drive keeps no other version of it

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

### Requirement: LIBRARY-22.1 A device's change to the restricted tags goes to its log first

WHEN a device changes the restricted tags, by saving the rules or by saving a tag list that they follow (LIBRARY-17.2), the core SHALL give them the time of the change, or the time one millisecond after the latest of the one that the settings file states at that moment and the times (`changed`) of the changes to the restricted tags that the logs hold, where the time of the change is not later than that, SHALL append to the device's log, in the line of that change (RECORDS-15.1) and before it writes the settings, a `restrictedTags` with that time as `changed`, the tags that the change added to the restricted tags that library had as `added`, and the tags that it took from them as `removed`, and SHALL write that time to the settings as `restrictedTagsChanged`.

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

#### Scenario: another rule changes

- **WHEN** a device saves rules with another folder rule and the same restricted tags
- **THEN** the log has no new line, and the `restrictedTagsChanged` of the settings is as it was

#### Scenario: a restricted tag follows the tag list

- **WHEN** the restricted tags are `分級|限制級` and `人物|家人`, a record has the tag `分級|限制級`, the tag is renamed to `R18`, and a device saves the tag list at 09:00
- **THEN** the log has one new line, with one entry in `records` and a `restrictedTags` with the `added` `分級|R18` and the `removed` `分級|限制級`
- **AND** the settings state the `restrictedTagsChanged` `2026-12-20T09:00:00.000Z`

#### Scenario: the settings cannot be written

- **WHEN** nothing can be written in `_photocase` but the device's log, and the device restricts the tag `私人`
- **THEN** the core reports that the change failed, the device's log holds the change, and the settings are unchanged
- **AND** once the settings can be written again and the library is brought up to date, `私人` is a restricted tag

#### Scenario: a library opened without a device

- **WHEN** the settings state the `restrictedTagsChanged` `2026-12-20T09:00:00.000Z`, and a library opened without naming a device restricts the tag `私人` at 10:00
- **THEN** `私人` is a restricted tag, no log has a new line, and the `restrictedTagsChanged` is as it was

### Requirement: LIBRARY-23.1 Every change to the restricted tags in a log is applied to the settings

WHEN a library is brought up to date, the core SHALL take the changes to the restricted tags that the devices' logs hold, whatever time the settings state, in the order of the times they gave (`changed`), those of the same time in the order of the code points of the devices' identifiers and then of the lines of the log, and, taking two paths with the same names (TAGS-5.1) as one tag, SHALL remove each restricted tag that the last of the changes that name it stopped restricting, SHALL add, after the restricted tags of the settings and in the order of those changes, each tag that the last of the changes that name it made restricted and that the settings lack, SHALL leave every other restricted tag where it is, SHALL state the latest of those times as `restrictedTagsChanged` where it is later than the one the settings state, SHALL write the settings only where the restricted tags or that time changed, and SHALL log nothing.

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

#### Scenario: a save from an older copy

- **WHEN** the settings hold the restricted tag `人物|家人`, the `MacBook` opens the library, the `iPhone` then restricts `私人` at 09:00, and the `MacBook` sets the restricted tags of the library it opened to `人物|家人` and `工作` at 08:30 by its own clock
- **THEN** the `MacBook`'s line in the log has the `added` `工作` and nothing in `removed` and the `changed` `2026-12-20T09:00:00.001Z`
- **AND** once the library is brought up to date, the restricted tags are `人物|家人`, `工作`, `私人`

#### Scenario: a library without settings

- **WHEN** a library has no settings, and a log holds a change of 09:00 that restricted `私人`
- **THEN** the core writes settings with the restricted tag `私人` and the `restrictedTagsChanged` `2026-12-20T09:00:00.000Z`

#### Scenario: the change is undone

- **WHEN** a save of the tag list renamed the tag `分級|限制級`, which a record has and which is restricted, to `R18`, and that change is undone
- **THEN** the record has the tag `分級|限制級` again
- **AND** the restricted tag is still `分級|R18`, with the time it had, and the undo in the log states no `restrictedTags`
