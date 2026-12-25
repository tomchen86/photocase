# Tags

## Purpose

The tag list of a library: categories, the tags in them, their names and paths, the pins, and what a change to the list means for the tags that photos carry.

## Requirements

### Requirement: TAGS-1.2 Categories hold categories and tags, and tags hold nothing

The core SHALL let a category, and the top level of the tag list, hold categories and tags in order, where one that is added, moved in, or put in by a merge comes after those of its kind already there, those that one merge puts in keep the order they had, and a renamed one keeps its place, and SHALL NOT let a tag hold anything.

#### Scenario: a category in a category, and tags at every level

- **WHEN** the category `角色` is added at the top level, the category `原神` to `角色`, the tag `雷電將軍` to `角色|原神`, the tag `路人` to `角色`, and the tag `待整理` at the top level
- **THEN** the tag list has the categories `角色` and `角色|原神`
- **AND** it has the tags `角色|原神|雷電將軍`, `角色|路人`, and `待整理`

#### Scenario: the order of what a category holds

- **WHEN** the categories `地點`, `人物`, and `主題` are added at the top level in this order, `人物` is renamed to `People`, and `地點` is moved into `主題` and then back to the top level
- **THEN** the top-level categories are `People`, `主題`, `地點`, in this order

#### Scenario: the order of what a merge puts in

- **WHEN** `角色|Genshin` holds the tags `鍾離`, `胡桃`, `魈` and the categories `蒙德`, `璃月`, `須彌`, in this order, `角色|原神` holds the tags `胡桃` and `雷電將軍` and the categories `璃月` and `稻妻`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** `角色|原神` holds the tags `胡桃`, `雷電將軍`, `鍾離`, `魈`, and the categories `璃月`, `稻妻`, `蒙德`, `須彌`, in this order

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

#### Scenario: a name that begins with a joining character

- **WHEN** the path `私人|🏽` is read, whose second name is a skin tone alone, which joins whatever stands before it, or a path whose second name begins with another such character, U+200D or U+0301
- **THEN** it has two names, of which the first is `私人`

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

- **WHEN** a tag or a category is added with an empty name, with the name `   ` (three spaces), with the name `A|B`, or with `A|🏽`, whose `|` a skin tone joins, or the tag `人物|家人` is renamed to one of them
- **THEN** the core refuses, and the tag list is unchanged

### Requirement: TAGS-5.1 Names that differ only in case, width, or Chinese script are the same name

The core SHALL treat two names as the same name when they are equal after each full-width character is made half-width, each letter lower case, and each Traditional Chinese character Simplified, and as different names otherwise.

#### Scenario: the same name

- **WHEN** two names are compared
- **THEN** `Cosplay` and `cosplay` are the same name
- **AND** `Ｃｏｓｐｌａｙ` and `Cosplay` are the same name, as are `２Ｂ` and `2b`, and `ﾐｸ` and `ミク`
- **AND** `雷电将军` and `雷電將軍` are the same name, as are `鬼灭之刃` and `鬼滅之刃`

#### Scenario: Traditional characters with one Simplified form

- **WHEN** two names are compared
- **THEN** `頭髮` and `頭發` are the same name, and each is the same name as `头发`, because `髮` and `發` are both `发` in Simplified Chinese
- **AND** `之後` and `之后` are the same name, as are `皇后` and `皇後`

#### Scenario: each character for itself

- **WHEN** two names are compared
- **THEN** `銀髮` and `银发` are the same name, as are `著作` and `着作`, and `乾坤` and `干坤`, because the characters beside one do not change its Simplified form
- **AND** the tag `银发` is not added to a category that has the tag `銀髮` (TAGS-7.1)

#### Scenario: different names

- **WHEN** two names are compared
- **THEN** `Pokémon` and `Pokemon` are different names
- **AND** `ミク` and `みく` are different names, as are `原神` and `原神2`
- **AND** `①` and `1` are different names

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

#### Scenario: two Traditional characters with one Simplified form

- **WHEN** `時間` holds the tag `之後`, and the category `之后` is added to `時間`
- **THEN** the core refuses and names the tag `時間|之後`

#### Scenario: a rename

- **WHEN** `角色` holds the category `原神` and the tag `路人`, and the tag is renamed to `原神`, or the category is renamed to `路人`
- **THEN** the core refuses and names the category `角色|原神`, or the tag `角色|路人`
- **AND** the tag list is unchanged

#### Scenario: a move

- **WHEN** `作品` holds the tag `原神` and `角色` holds the category `原神`, and the tag `作品|原神` is moved into `角色`
- **THEN** the core refuses and names the category `角色|原神`

#### Scenario: a category is moved to where a tag has its name

- **WHEN** `作品` holds the tag `原神` and `角色` holds the category `原神`, and the category `角色|原神` is moved into `作品`
- **THEN** the core refuses and names the tag `作品|原神`

#### Scenario: a merge of two categories

- **WHEN** `角色|Genshin` holds the tag `璃月` and `角色|原神` holds the category `璃月`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the core refuses and names the category `角色|原神|璃月`
- **AND** the tag list is unchanged

#### Scenario: a merge of two categories, the other way round

- **WHEN** `角色|Genshin` holds the category `璃月` and `角色|原神` holds the tag `璃月`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the core refuses and names the tag `角色|原神|璃月`
- **AND** the tag list is unchanged

#### Scenario: a merge, one category further in

- **WHEN** `角色|Genshin|璃月` holds the tag `七星`, `角色|原神|璃月` holds the category `七星`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the core refuses and names the category `角色|原神|璃月|七星`
- **AND** the tag list is unchanged

### Requirement: TAGS-7.1 A second one of the same name and kind under one parent is a merge

WHEN adding, renaming, or moving a tag would give it the name of another tag with the same parent, or a category the name of another category with the same parent, the core SHALL report the pair as something to merge and SHALL leave the tag list unchanged.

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

#### Scenario: a tag is moved to where another has its name

- **WHEN** the tag list has the tags `主題|海边` and `場景|海邊`, and `主題|海边` is moved into `場景`
- **THEN** the core reports `主題|海边` as something to merge into `場景|海邊`
- **AND** both tags are where they were

#### Scenario: a category is renamed to its neighbour's name

- **WHEN** `角色` holds the categories `Genshin` and `原神`, and `角色|Genshin` is renamed to `原神`
- **THEN** the core reports `角色|Genshin` as something to merge into `角色|原神`
- **AND** `角色` still holds both categories

#### Scenario: a category is added twice

- **WHEN** the top level holds the category `人物`, and the category `人物` is added at the top level
- **THEN** the core reports that `人物` already has the name, and the top level still holds one category `人物`

#### Scenario: a name is only written differently

- **WHEN** the tag `類型|cosplay` is renamed to `Cosplay`
- **THEN** the tag's path is `類型|Cosplay`, and nothing is reported as something to merge

### Requirement: TAGS-8.1 The same name elsewhere is reported, and the change is made

WHEN a category or a tag is added, renamed, or moved and its name exists elsewhere in the tag list, the core SHALL report every place it exists and SHALL allow the change.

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

#### Scenario: a category is added

- **WHEN** the tag list has the tag `作品|原神`, and the category `原神` is added to `角色`
- **THEN** the tag list has the category `角色|原神`
- **AND** the core reports the tag `作品|原神`

#### Scenario: a category is renamed

- **WHEN** the tag list has the tag `作品|原神` and the category `角色|Genshin`, and that category is renamed to `原神`
- **THEN** the tag list has the category `角色|原神`
- **AND** the core reports the tag `作品|原神`

#### Scenario: a tag is moved

- **WHEN** the tag list has the tags `主題|海邊` and `海邊`, and the category `場景`, and the tag `海邊` is moved into `場景`
- **THEN** the tag list has the tag `場景|海邊`
- **AND** the core reports the tag `主題|海邊`

#### Scenario: the name exists nowhere else

- **WHEN** the tag `胡桃` is added to `角色|原神`, and no other category or tag has that name
- **THEN** the core reports no other place

### Requirement: TAGS-9.1 The core lists the names that are used more than once

The core SHALL list every group of categories and tags that share a name.

#### Scenario: two shared names

- **WHEN** the tag list has the tags `作品|原神`, `作品|原創`, `主題|海邊`, `場景|海边`, and `角色|原神|胡桃`, and the categories `作品`, `主題`, `場景`, `角色`, and `角色|原神`
- **THEN** the core lists two groups: the tag `作品|原神` with the category `角色|原神`, and the tag `主題|海邊` with the tag `場景|海边`

#### Scenario: three ways to write one name

- **WHEN** the tag list has the tags `外觀|頭髮`, `造型|頭發`, and `特徵|头发`
- **THEN** the core lists one group, with all three tags

#### Scenario: no shared name

- **WHEN** the tag list is empty, or has only the tags `人物|家人` and `人物|朋友`
- **THEN** the core lists no group

### Requirement: TAGS-10.1 A change reports where each tag went

WHEN a tag or category is renamed, moved, merged into another, or deleted, the core SHALL report the old path and the new path of each tag whose path changed, so the photos that carry it can follow.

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

- **WHEN** `人物|同事` is renamed, moved, merged, deleted, or pinned, or the category `地點` is given a colour, in a tag list whose only tag is `人物|家人`
- **THEN** the core refuses, and the tag list is unchanged

#### Scenario: a category that is not there

- **WHEN** the tag `胡桃` is added to `角色|原神`, or the tag `人物|家人` is moved into `朋友`, in a tag list that has neither category
- **THEN** the core refuses, and creates neither the category nor the tag

### Requirement: TAGS-14.1 The tag list holds the pins, in order

The core SHALL keep an ordered list of pinned categories and tags in the tag list, with each category or tag in it once, at its earliest place.

#### Scenario: pins are set

- **WHEN** the pins of a library are set to the tag `人物|家人`, then the category `地點`
- **THEN** the core reports the pins `人物|家人`, `地點`, in that order
- **AND** opening the folder again reports the same pins in the same order
- **AND** the `pinned` of `_photocase/tag-list.json` are the two texts `人物|家人` and `地點`, in that order

#### Scenario: pins written by hand

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "tags": ["家人"]}, {"name": "地點"}], "pinned": ["地點", "人物|家人"]}`
- **THEN** the core reports the pins `地點`, `人物|家人`, in that order

#### Scenario: every pin is removed

- **WHEN** the pins of a library with the top-level category `人物` are set to an empty list
- **THEN** the core reports no pins, also after the folder is opened again

#### Scenario: the same one is pinned twice

- **WHEN** the pins are set to `地點`, `人物|家人`, `地點`
- **THEN** the core reports the pins `地點`, `人物|家人`

### Requirement: TAGS-15.1 Without a list of pins, the top-level categories are pinned

WHERE a library has no list of pins, the core SHALL report its top-level categories as pinned, and SHALL give it no list of pins until its pins are set.

#### Scenario: a tag list written by hand without pins

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "人物", "categories": [{"name": "家人"}]}, {"name": "地點"}], "tags": ["待整理"]}`
- **THEN** the core reports the pins `人物`, `地點`, in that order

#### Scenario: an empty tag list

- **WHEN** a library has no tag list
- **THEN** the core reports no pins

#### Scenario: the tag list is changed without setting the pins

- **WHEN** a library whose tag list file has the top-level category `人物` and no `pinned` gets the tag `人物|家人`, is opened again, and gets the top-level category `地點`
- **THEN** the core reports the pins `人物`, `地點`, also after the folder is opened once more
- **AND** `_photocase/tag-list.json` has no `pinned`

### Requirement: TAGS-16.1 Pins follow what they name

WHEN a category or a tag is renamed, moved, merged into another, or deleted, the core SHALL change each pin that names it, or anything inside it, to the new path, SHALL keep only the earliest of the pins that then name the same category or tag, and SHALL remove the pins of what was deleted.

#### Scenario: a pinned category is renamed

- **WHEN** the pins are `角色|原神`, `角色|原神|胡桃`, `人物`, and the category `角色|原神` is renamed to `Genshin`
- **THEN** the pins are `角色|Genshin`, `角色|Genshin|胡桃`, `人物`

#### Scenario: a pinned tag is moved

- **WHEN** the pins are `人物|小明`, `地點`, and the tag `人物|小明` is moved into `朋友`
- **THEN** the pins are `朋友|小明`, `地點`

#### Scenario: a category with pins inside it is moved

- **WHEN** the pins are `場景|戶外|海邊`, `場景|戶外`, `人物`, and the category `場景|戶外` is moved into `主題`
- **THEN** the pins are `主題|戶外|海邊`, `主題|戶外`, `人物`

#### Scenario: a pinned tag is merged into another pinned tag

- **WHEN** the pins are `人物|小明`, `地點`, `朋友|阿明`, and `人物|小明` is merged into `朋友|阿明`
- **THEN** the pins are `朋友|阿明`, `地點`

#### Scenario: a category with pins inside it is merged into another

- **WHEN** `角色|Genshin` holds the tags `雷电将军` and `鍾離`, `角色|原神` holds the tag `雷電將軍`, the pins are `角色|Genshin|鍾離`, `角色|Genshin`, `角色|原神|雷電將軍`, `角色|Genshin|雷电将军`, `角色|原神`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the pins are `角色|原神|鍾離`, `角色|原神`, `角色|原神|雷電將軍`

#### Scenario: a pinned category is deleted

- **WHEN** the pins are `場景`, `場景|戶外|海邊`, `人物`, and the category `場景` is deleted
- **THEN** the pins are `人物`

### Requirement: TAGS-17.1 A top-level category has a colour and an icon

The core SHALL keep a colour and an icon for each top-level category, SHALL refuse to give either to a tag or to a category inside another, and SHALL keep neither for a category once it is moved into another.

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

#### Scenario: a category inside another, or a tag

- **WHEN** the category `人物|家人`, or the tag `人物|小明`, is given the colour `orange`
- **THEN** the core refuses, and reports neither a colour nor an icon for it

#### Scenario: the category is moved into another and back

- **WHEN** the category `人物`, with the colour `orange` and the icon `person.2.fill`, is moved into `主題`, and then back to the top level
- **THEN** the core reports neither a colour nor an icon for `主題|人物`, and neither for `人物` once it is back

### Requirement: TAGS-18.1 A merge puts what one holds into the other

WHEN a tag or a category is merged into another of its kind, the core SHALL remove it, SHALL keep the other with its own name, colour, icon, and unrecognized fields and with none of the removed one's, and SHALL put what a merged category holds into the other, where each tag or category that has the name of one of its kind already there is merged into that one in the same way.

#### Scenario: a tag is merged into another

- **WHEN** the tag `人物|小明` is merged into the tag `朋友|阿明`
- **THEN** the tag list no longer has `人物|小明`, and still has `朋友|阿明`

#### Scenario: categories that hold the same names

- **WHEN** `角色|Genshin` holds the tag `鍾離` and the category `璃月` with the tags `刻晴` and `凝光`, `角色|原神` holds the tag `胡桃` and the category `璃月` with the tags `刻晴` and `香菱`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the tag list has the categories `角色`, `角色|原神`, and one `角色|原神|璃月`, and no other
- **AND** `角色|原神` holds the tags `胡桃` and `鍾離`
- **AND** `角色|原神|璃月` holds the tags `刻晴`, `香菱`, and `凝光`, each once
- **AND** the core reports `角色|Genshin|鍾離` → `角色|原神|鍾離`, `角色|Genshin|璃月|刻晴` → `角色|原神|璃月|刻晴`, and `角色|Genshin|璃月|凝光` → `角色|原神|璃月|凝光`

#### Scenario: categories that hold the same names two levels down

- **WHEN** `角色|Genshin|璃月|七星` holds the tags `刻晴` and `凝光`, `角色|原神|璃月|七星` holds the tags `刻晴` and `甘雨`, and `角色|Genshin` is merged into `角色|原神`
- **THEN** the tag list has the categories `角色`, `角色|原神`, `角色|原神|璃月`, and one `角色|原神|璃月|七星`, and no other
- **AND** `角色|原神|璃月|七星` holds the tags `刻晴`, `甘雨`, and `凝光`, each once
- **AND** the core reports `角色|Genshin|璃月|七星|刻晴` → `角色|原神|璃月|七星|刻晴` and `角色|Genshin|璃月|七星|凝光` → `角色|原神|璃月|七星|凝光`
- **AND** the tag list is the same after it is saved and the folder is opened again

#### Scenario: the other keeps its name, its colour, and its icon

- **WHEN** the top-level category `People`, with the colour `blue` and the icon `person.fill`, is merged into the top-level category `人物`, with the colour `orange` and the icon `person.2.fill`
- **THEN** the tag list has the category `人物` and no `People`
- **AND** the core reports the colour `orange` and the icon `person.2.fill` for `人物`

#### Scenario: the other has neither a colour nor an icon

- **WHEN** the top-level category `People`, with the colour `blue` and the icon `person.fill`, is merged into the top-level category `人物`, which has neither
- **THEN** the core reports neither a colour nor an icon for `人物`

#### Scenario: fields the core does not recognize

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "People", "x-sort": "name", "x-note": "old", "tags": ["小明"]}, {"name": "人物", "x-sort": "manual"}]}`, `People` is merged into `人物`, and the tag list is saved
- **THEN** the file has one category, `人物`, with `x-sort` of the value `manual`, no `x-note`, and the tag `小明`

### Requirement: TAGS-19.1 A path names a category or a tag however its names are written

WHEN a path is given to name a category or a tag, the core SHALL take it as naming the one whose names are, from the outermost on, the same names as the path's, and SHALL report that one by the names it has in the tag list.

#### Scenario: a change names a tag in another case and script

- **WHEN** the tag list has the tag `類型|Cosplay`, and `类型|cosplay` is renamed to `角色扮演`
- **THEN** the tag list has the tag `類型|角色扮演`
- **AND** the core reports `類型|Cosplay` → `類型|角色扮演`

#### Scenario: a tag is added to a category named in another script

- **WHEN** the tag list has the category `類型`, and the tag `插畫` is added to `类型`
- **THEN** the tag list has the tag `類型|插畫`, and one category `類型`

#### Scenario: a pin

- **WHEN** the tag list has the tag `類型|Cosplay`, and the pins are set to `類型|ｃｏｓｐｌａｙ`
- **THEN** the core reports the pin `類型|Cosplay`

#### Scenario: a colour

- **WHEN** the tag list has the category `類型`, and `类型` is given the colour `blue`
- **THEN** the core reports the colour `blue` for `類型`

### Requirement: TAGS-20.1 A pin that names nothing is not reported

WHERE the list of pins in a library's tag list file has a pin that names no category or tag of the tag list, the core SHALL leave that pin out of the pins it reports and SHALL keep it in the file until the pins are set.

#### Scenario: a pin written by hand for a tag that is not there

- **WHEN** `_photocase/tag-list.json` holds `{"categories": [{"name": "地點"}, {"name": "人物"}], "pinned": ["人物|同事", "地點"]}`
- **THEN** the core reports the pin `地點`
- **AND** after the tag `人物|家人` is added, the `pinned` of the file are still `人物|同事` and `地點`

#### Scenario: the pins are set

- **WHEN** the pins of that library are then set to `人物`
- **THEN** the `pinned` of the file is `人物` alone
