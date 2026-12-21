# Tags

## Purpose

The tag list of a library: categories, the tags in them, their names and paths, the pins, and what a change to the list means for the tags that photos carry.

## Requirements

### Requirement: TAGS-1.1 Categories hold categories and tags, and tags hold nothing

The core SHALL let a category, and the top level of the tag list, hold categories and tags, and SHALL NOT let a tag hold anything.

#### Scenario: a category in a category, and tags at every level

- **WHEN** the category `角色` is added at the top level, the category `原神` to `角色`, the tag `雷電將軍` to `角色|原神`, the tag `路人` to `角色`, and the tag `待整理` at the top level
- **THEN** the tag list has the categories `角色` and `角色|原神`
- **AND** it has the tags `角色|原神|雷電將軍`, `角色|路人`, and `待整理`

#### Scenario: something is put in a tag

- **WHEN** a tag or a category is added to the tag `人物|家人`, or the tag `人物|朋友` is moved into it
- **THEN** the core refuses, and the tag list is unchanged

### Requirement: TAGS-2.1 A tag is identified by its path

The core SHALL identify a tag by the names of its categories, outermost first, followed by its own name, and SHALL write that path with `|` between the names.

#### Scenario: a tag two categories deep

- **WHEN** the tag `雷電將軍` is in the category `原神`, which is in the category `角色`
- **THEN** the tag's path has the names `角色`, `原神`, `雷電將軍`, and is written `角色|原神|雷電將軍`

#### Scenario: the same name in two places

- **WHEN** the tag list has the tag `海邊` in `場景` and the tag `海邊` in `主題`
- **THEN** `場景|海邊` and `主題|海邊` are two tags

#### Scenario: a name with a slash

- **WHEN** the path `作品|Fate/stay night` is read
- **THEN** it has the two names `作品` and `Fate/stay night`

#### Scenario: a tag outside every category

- **WHEN** the tag `待整理` is at the top level
- **THEN** its path is written `待整理`

### Requirement: TAGS-3.1 A name is kept without the white space around it

WHEN a category or a tag is given a name, the core SHALL keep the name without the white space at its start and at its end.

#### Scenario: spaces typed around a name

- **WHEN** the tag ` 雷電將軍 ` is added to `角色` with a space on each side, and the category `角色` is renamed to `Game Characters ` with a space at the end
- **THEN** the tag's path has the names `Game Characters` and `雷電將軍`

#### Scenario: full-width spaces

- **WHEN** the category `地點` is added with a full-width space before it and after it
- **THEN** the category's name is `地點`

### Requirement: TAGS-4.1 A name is not empty and has no `|`

IF the name given to a category or a tag is empty, is only white space, or contains `|`, THEN the core SHALL refuse the change.

#### Scenario: names that are refused

- **WHEN** a tag or a category is added with an empty name, with the name `   ` (three spaces), or with the name `A|B`, or the tag `人物|家人` is renamed to one of them
- **THEN** the core refuses, and the tag list is unchanged

### Requirement: TAGS-5.1 Names that differ only in case, width, or Chinese script are the same name

The core SHALL treat two names as the same when they differ only in letter case, in full-width versus half-width characters, or in Simplified versus Traditional Chinese characters, and as different names when they differ in anything else.

#### Scenario: the same name

- **WHEN** two names are compared
- **THEN** `Cosplay` and `cosplay` are the same name
- **AND** `Ｃｏｓｐｌａｙ` and `Cosplay` are the same name, as are `２Ｂ` and `2b`, and `ﾐｸ` and `ミク`
- **AND** `雷电将军` and `雷電將軍` are the same name, as are `鬼灭之刃` and `鬼滅之刃`
- **AND** `头发` and `頭髮` are the same name, although `发` is the Simplified form of both `發` and `髮`

#### Scenario: different names

- **WHEN** two names are compared
- **THEN** `Pokémon` and `Pokemon` are different names
- **AND** `ミク` and `みく` are different names, as are `原神` and `原神2`

### Requirement: TAGS-6.1 A category and a tag with the same parent cannot share a name

IF a category and a tag with the same parent would share a name, THEN the core SHALL refuse the change and SHALL say which name it collides with.

#### Scenario: a tag is added where a category has the name

- **WHEN** `角色` holds the category `原神`, and the tag `原神` is added to `角色`
- **THEN** the core refuses and names the category `角色|原神`
- **AND** the tag list is unchanged

#### Scenario: a category is added where a tag has the name, written differently

- **WHEN** `類型` holds the tag `Cosplay`, and the category `ＣＯＳＰＬＡＹ` is added to `類型`
- **THEN** the core refuses and names the tag `類型|Cosplay`

#### Scenario: at the top level

- **WHEN** the top level holds the tag `待整理`, and the category `待整理` is added at the top level
- **THEN** the core refuses and names the tag `待整理`

#### Scenario: a rename

- **WHEN** `角色` holds the category `原神` and the tag `路人`, and the tag is renamed to `原神`
- **THEN** the core refuses and names the category `角色|原神`

#### Scenario: a move

- **WHEN** `作品` holds the tag `原神` and `角色` holds the category `原神`, and the tag `作品|原神` is moved into `角色`
- **THEN** the core refuses and names the category `角色|原神`

#### Scenario: a merge of two categories

- **WHEN** `角色|Genshin` holds the tag `璃月` and `角色|原神` holds the category `璃月`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the core refuses and names the category `角色|原神|璃月`
- **AND** the tag list is unchanged

### Requirement: TAGS-7.1 A second one of the same name and kind under one parent is a merge

WHEN a tag would get the name of another tag with the same parent, or a category the name of another category with the same parent, the core SHALL report the pair as something to merge and SHALL NOT create a second one.

#### Scenario: a tag is added twice, written differently

- **WHEN** `類型` holds the tag `Cosplay`, and the tag `cosplay` is added to `類型`
- **THEN** the core reports that `類型|Cosplay` already has the name
- **AND** `類型` still holds one tag, `Cosplay`

#### Scenario: a tag is renamed to its neighbour's name

- **WHEN** `類型` holds the tags `插圖` and `插畫`, and `類型|插圖` is renamed to `插畫`
- **THEN** the core reports `類型|插圖` as something to merge into `類型|插畫`
- **AND** `類型` still holds both tags

#### Scenario: a category is moved to where another has its name

- **WHEN** the tag list has the categories `場景|戶外` and `主題|戶外`, and `主題|戶外` is moved into `場景`
- **THEN** the core reports `主題|戶外` as something to merge into `場景|戶外`
- **AND** both categories are where they were

#### Scenario: a category is added twice

- **WHEN** the top level holds the category `人物`, and the category `人物` is added at the top level
- **THEN** the core reports that `人物` already has the name, and the top level still holds one category `人物`

#### Scenario: a name is only written differently

- **WHEN** the tag `類型|cosplay` is renamed to `Cosplay`
- **THEN** the tag's path is `類型|Cosplay`, and nothing is reported as something to merge

### Requirement: TAGS-8.1 The same name elsewhere is reported, and the change is made

WHEN a name is added, renamed, or moved and the same name exists elsewhere in the tag list, the core SHALL report every place it exists and SHALL allow the change.

#### Scenario: a tag is added

- **WHEN** the tag list has the tag `作品|原神` and the category `角色|原神`, and the tag `原神` is added to `周邊`
- **THEN** the tag list has the tag `周邊|原神`
- **AND** the core reports the tag `作品|原神` and the category `角色|原神`

#### Scenario: a tag is renamed

- **WHEN** the tag list has the tags `主題|海边` and `場景|沙灘`, and `場景|沙灘` is renamed to `海邊`
- **THEN** the tag list has the tag `場景|海邊`
- **AND** the core reports the tag `主題|海边`

#### Scenario: a category is moved

- **WHEN** the tag list has the categories `主題|戶外` and `戶外`, and the tag `運動|戶外`, and the category `戶外` is moved into `場景`
- **THEN** the tag list has the category `場景|戶外`
- **AND** the core reports the category `主題|戶外` and the tag `運動|戶外`

#### Scenario: the name exists nowhere else

- **WHEN** the tag `胡桃` is added to `角色|原神`, and no other category or tag has that name
- **THEN** the core reports no other place

### Requirement: TAGS-9.1 The core lists the names that are used more than once

The core SHALL list every group of categories and tags that share a name.

#### Scenario: two shared names

- **WHEN** the tag list has the tags `作品|原神`, `作品|原創`, `主題|海邊`, `場景|海边`, and `角色|原神|胡桃`, and the categories `作品`, `主題`, `場景`, `角色`, and `角色|原神`
- **THEN** the core lists two groups: the tag `作品|原神` with the category `角色|原神`, and the tag `主題|海邊` with the tag `場景|海边`

#### Scenario: no shared name

- **WHEN** the tag list is empty, or has only the tags `人物|家人` and `人物|朋友`
- **THEN** the core lists no group

### Requirement: TAGS-10.1 A change reports where each tag went

WHEN a tag or category is renamed, moved, merged into another, or deleted, the core SHALL report each tag's old path and new path, so the photos that carry it can follow.

#### Scenario: a tag is renamed

- **WHEN** the tag `角色|原神|雷电将军` is renamed to `雷電將軍`
- **THEN** the core reports `角色|原神|雷电将军` → `角色|原神|雷電將軍`

#### Scenario: a category is renamed

- **WHEN** `角色|原神` holds the tag `胡桃` and the category `璃月` with the tag `刻晴`, `角色` also holds the tag `路人`, and the category `角色|原神` is renamed to `Genshin`
- **THEN** the core reports `角色|原神|胡桃` → `角色|Genshin|胡桃` and `角色|原神|璃月|刻晴` → `角色|Genshin|璃月|刻晴`, and nothing for `角色|路人`

#### Scenario: a category is moved

- **WHEN** the category `場景`, which holds the tag `夜景` and the category `戶外` with the tag `海邊`, is moved into `主題`
- **THEN** the core reports `場景|夜景` → `主題|場景|夜景` and `場景|戶外|海邊` → `主題|場景|戶外|海邊`

#### Scenario: a tag is moved to the top level

- **WHEN** the tag `人物|小明` is moved to the top level
- **THEN** the core reports `人物|小明` → `小明`

#### Scenario: a tag is merged into another

- **WHEN** the tag `人物|小明` is merged into the tag `朋友|阿明`
- **THEN** the tag list no longer has `人物|小明`, and still has `朋友|阿明`
- **AND** the core reports `人物|小明` → `朋友|阿明`

#### Scenario: a category is merged into another

- **WHEN** `角色|Genshin` holds the tags `雷电将军` and `鍾離` and the category `璃月` with the tag `刻晴`, `角色|原神` holds the tags `雷電將軍` and `胡桃`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the tag list no longer has the category `角色|Genshin`
- **AND** `角色|原神` holds the tags `雷電將軍`, `胡桃`, and `鍾離`, and the category `璃月` with the tag `刻晴`
- **AND** the core reports `角色|Genshin|雷电将军` → `角色|原神|雷電將軍`, `角色|Genshin|鍾離` → `角色|原神|鍾離`, and `角色|Genshin|璃月|刻晴` → `角色|原神|璃月|刻晴`

#### Scenario: a tag is deleted

- **WHEN** the tag `人物|同事` is deleted
- **THEN** the core reports `人物|同事` with no new path

#### Scenario: a category is deleted

- **WHEN** the category `場景`, which holds the tag `夜景` and the category `戶外` with the tag `海邊`, is deleted
- **THEN** the tag list has neither `場景` nor anything that was in it
- **AND** the core reports `場景|夜景` and `場景|戶外|海邊`, each with no new path

### Requirement: TAGS-11.1 A category does not go inside itself

IF a category would be moved into itself or into a category inside it, or merged with itself, with a category inside it, or with a category it is inside, THEN the core SHALL refuse the change.

#### Scenario: moved into its own subcategory

- **WHEN** the category `場景` is moved into `場景|戶外`, or into `場景`
- **THEN** the core refuses, and the tag list is unchanged

#### Scenario: merged with a category above or below it

- **WHEN** the category `場景` is merged into `場景|戶外`, or `場景|戶外` into `場景`, or `場景` into itself
- **THEN** the core refuses, and the tag list is unchanged

### Requirement: TAGS-12.1 A merge joins two of the same kind

IF a tag would be merged into a category, or a category into a tag, THEN the core SHALL refuse the change.

#### Scenario: a tag and a category of the same name

- **WHEN** the tag `作品|原神` is merged into the category `角色|原神`, or that category into that tag
- **THEN** the core refuses, and the tag list is unchanged

### Requirement: TAGS-13.1 A change names what the tag list has

IF a change names a category or a tag that the tag list does not have, THEN the core SHALL refuse the change.

#### Scenario: a path that is not there

- **WHEN** `人物|同事` is renamed, moved, merged, deleted, or pinned in a tag list whose only tag is `人物|家人`
- **THEN** the core refuses, and the tag list is unchanged

#### Scenario: a category that is not there

- **WHEN** the tag `胡桃` is added to `角色|原神`, or the tag `人物|家人` is moved into `朋友`, in a tag list that has neither category
- **THEN** the core refuses, and creates neither the category nor the tag

### Requirement: TAGS-14.1 The tag list holds the pins, in order

The core SHALL keep an ordered list of pinned categories and tags in the tag list.

#### Scenario: pins are set

- **WHEN** the pins of a library are set to the tag `人物|家人`, then the category `地點`
- **THEN** the core reports the pins `人物|家人`, `地點`, in that order
- **AND** opening the folder again reports the same pins in the same order

#### Scenario: pins written by hand

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "tags": ["家人"]}, {"name": "地點"}], "pinned": ["地點", "人物|家人"]}`
- **THEN** the core reports the pins `地點`, `人物|家人`, in that order

#### Scenario: every pin is removed

- **WHEN** the pins of a library with the top-level category `人物` are set to an empty list
- **THEN** the core reports no pins, also after the folder is opened again

### Requirement: TAGS-15.1 Without a list of pins, the top-level categories are pinned

WHERE a library has no list of pins, the core SHALL report its top-level categories as pinned.

#### Scenario: a tag list written by hand without pins

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "categories": [{"name": "家人"}]}, {"name": "地點"}], "tags": ["待整理"]}`
- **THEN** the core reports the pins `人物`, `地點`, in that order

#### Scenario: an empty tag list

- **WHEN** a library has no tag list
- **THEN** the core reports no pins

### Requirement: TAGS-16.1 Pins follow what they name

WHEN a category or a tag is renamed, moved, merged into another, or deleted, the core SHALL change each pin that names it, or anything inside it, to the new path, and SHALL remove the pins of what was deleted.

#### Scenario: a pinned category is renamed

- **WHEN** the pins are `角色|原神`, `角色|原神|胡桃`, `人物`, and the category `角色|原神` is renamed to `Genshin`
- **THEN** the pins are `角色|Genshin`, `角色|Genshin|胡桃`, `人物`

#### Scenario: a pinned tag is moved

- **WHEN** the pins are `人物|小明`, `地點`, and the tag `人物|小明` is moved into `朋友`
- **THEN** the pins are `朋友|小明`, `地點`

#### Scenario: a pinned tag is merged into another pinned tag

- **WHEN** the pins are `人物|小明`, `地點`, `朋友|阿明`, and `人物|小明` is merged into `朋友|阿明`
- **THEN** the pins are `朋友|阿明`, `地點`

#### Scenario: a pinned category is deleted

- **WHEN** the pins are `場景`, `場景|戶外|海邊`, `人物`, and the category `場景` is deleted
- **THEN** the pins are `人物`

### Requirement: TAGS-17.1 A top-level category has a colour and an icon

The core SHALL keep a colour and an icon for each top-level category.

#### Scenario: a colour and an icon are set

- **WHEN** the top-level category `人物` is given the colour `orange` and the icon `person.2.fill`
- **THEN** the core reports that colour and that icon for `人物`, also after the folder is opened again
- **AND** it reports neither a colour nor an icon for the top-level category `地點`, which was given none

#### Scenario: written by hand

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "分級", "color": "red", "icon": "exclamationmark.shield.fill"}]}`
- **THEN** the core reports the colour `red` and the icon `exclamationmark.shield.fill` for `分級`

#### Scenario: the category is renamed

- **WHEN** the category `人物`, with the colour `orange` and the icon `person.2.fill`, is renamed to `People`
- **THEN** the core reports that colour and that icon for `People`
