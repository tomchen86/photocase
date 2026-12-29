# Search

## Purpose

Which items of a photo list a person finds, and in what order: search expressions, filters with the number of items beside each option, sorting, and groups by date. All of it works on the items that the caller gives, such as those of one folder, and reads no file.

What an item is, and its kind, format, date, and other data, is in `docs/specs/photo-list/spec.md`. Everything here goes by what the list says of an item, which is about its main file. Only hiding restricted items looks at the tags of its other files too, and at those of the photos that it looks like (SEARCH-16.2). An item without a record, and one whose record is not known, has no tags, title, description, or source.

An expression is what a person types to search. Its terms stand between white space, brackets, `|`, and `&`, and a text in quotes is part of the term it stands in (SEARCH-3.1). A term that starts with `#` is a condition, one that starts with `@` is a date, and any other is a word. A group is what stands in brackets.

A tag is within a category or another tag when it has the same path, or a path that goes on from that one, where names are compared as TAGS-5.1 says. The restricted tags are those that the caller gives, which are the library's (`docs/specs/library/spec.md`), and an item has a restricted tag when one of its tags is within one of them.

## Requirements

### Requirement: SEARCH-1.1 How terms and groups are combined

The core SHALL find by an expression the items that match both of two terms or groups that stand side by side or have `AND` or `&` between them, either of two that have `OR` or `|` between them, and not a term or a group that has a `-` right before it, SHALL let groups hold groups to any depth, and SHALL apply `-` first, then AND, then OR.

#### Scenario: words, operators, and brackets

- **WHEN** there is an item for each of the eight ways to have some of the words `海`, `山`, and `夜` in its title, and each expression is asked for
- **THEN** it finds exactly the items of its row

| Expression | Finds the items with |
|---|---|
| `海 山`, `海 AND 山`, `海 & 山`, `海&山` | `海` and `山` |
| `海 OR 山`, `海 \| 山`, `海\|山` | `海` or `山`, or both |
| `-海` | no `海` |
| `海 -山` | `海` and no `山` |
| `-海 山` | `山` and no `海` |
| `海 OR 山 夜`, `山 夜 OR 海`, `海 \| 山 & 夜` | `海`, or both `山` and `夜` |
| `海 OR -山 夜` | `海`, or `夜` and no `山` |
| `(海 OR 山) 夜`, `夜 (海 OR 山)`, `(海\|山)夜` | `夜`, and `海` or `山` |
| `-(海 OR 山)` | neither `海` nor `山` |
| `-(海 山)` | not both `海` and `山` |
| `((海) (山 OR (夜)))` | `海`, and `山` or `夜` |
| `海 OR -(山 OR -(夜 OR 海))` | `海`, or `夜` and no `山` |

### Requirement: SEARCH-2.1 How operators and signs are written

The core SHALL read `AND` and `OR` as operators only in capitals and only as a whole term, and `-` as "not" only right before a term or a group and not inside or at the end of a term, SHALL take any white space between terms, and SHALL read each of `(`, `)`, `|`, `&`, and `-`, and in a condition or a date also `#`, `@`, `:`, `>`, `<`, and `=`, and besides the quotes of SEARCH-3.1 no other character, the same in its full-width form.

#### Scenario: words that look like operators

- **WHEN** the titles are `海 山`, `海 and 山`, `海 or 山`, `ORANGE 海`, `海-山`, and `夜`, and each expression is asked for
- **THEN** `海 and 山` finds only `海 and 山`, `海 or 山` and `海 ＯＲ 山` only `海 or 山`, `ORANGE` only `ORANGE 海`, and `海-山`, `海-(山)`, and `#title:海-(山)` only `海-山`

#### Scenario: full-width signs

- **WHEN** an expression is typed with full-width signs or a full-width space
- **THEN** it finds what the same expression finds with half-width ones

| Full-width | Half-width |
|---|---|
| `（海｜山）＆夜` | `(海\|山)&夜` |
| `海　－山` | `海 -山` |
| `－（海｜山）` | `-(海\|山)` |
| `＃video` | `#video` |
| `＃title：海` | `#title:海` |
| `＃rating＞＝3`, `＃rating＜3`, `＃rating＝2－4` | `#rating>=3`, `#rating<3`, `#rating=2-4` |
| `#duration>1：30` | `#duration>1:30` |
| `＠2025/1－2025/3` | `@2025/1-2025/3` |

### Requirement: SEARCH-3.1 A text in quotes is kept together

WHERE a text stands in double quotes, straight, curly, or full-width, any of which opens and any closes it, the core SHALL look for that whole text, with its white space, SHALL read nothing in it as an operator, a bracket, a condition, or a date, SHALL compare it as any other text (SEARCH-5.1), and SHALL take it also as a piece of a longer word and as the value of a condition or a date, where a number or a date is read as it is without the quotes.

#### Scenario: quoted texts

- **WHEN** there is a video without a title, and the titles of photos are `海 邊`, `邊 海`, `海  邊` with two spaces, `海 OR 山`, `海 山`, `#video`, `@2025`, `(1)`, `-夜`, and `a|b`, and each expression is asked for
- **THEN** it finds only the items of its row

| Expression | Finds the titles |
|---|---|
| `"海 邊"`, `“海 邊”`, `＂海 邊＂`, `"海 邊”` | `海 邊` |
| `海" "邊` | `海 邊` |
| `海 "OR" 山`, `"ｏｒ 山"` | `海 OR 山` |
| `"#video"` | `#video` |
| `"@2025"` | `@2025` |
| `"(1)"` | `(1)` |
| `"-夜"` | `-夜` |
| `"a\|b"` | `a\|b` |
| `海 -"海 邊"` | `邊 海`, `海  邊`, `海 OR 山`, `海 山` |
| `#title:"海 邊"`, `#title:“海 邊”` | `海 邊` |

### Requirement: SEARCH-4.2 Where a word is looked for

The core SHALL find an item by a word that is in its filename, title, description, source, the path of its folder, in which `#folder:` looks too (SEARCH-7.1), or the path of one of its tags, as TAGS-2.1 writes it, and SHALL look nowhere else.

#### Scenario: one word in each place

- **WHEN** the word `京都` is only in the filename of one item, and only in the title, the description, the source, the name of a tag, the name of a tag's category, the folder, the camera, and the tag of another file (PHOTOLIST-34.1) of one item each, and `京都` is asked for
- **THEN** the first seven are found, and the last two are not

#### Scenario: another file of an item

- **WHEN** an item has the files `IMG_0001.jpg` and `IMG_0001.mov`
- **THEN** `jpg` finds it, and `mov` does not

#### Scenario: words in different places

- **WHEN** one item has the title `京都` and the tag `主題|夜景`, another has only the title, and `京都 夜景` is asked for
- **THEN** only the first is found

#### Scenario: one text in two places

- **WHEN** an item has the title `京都`, the description `夜景`, and the tags `主題|海邊` and `地點|日本`
- **THEN** none of `"京都 夜景"`, `京都夜景`, `"海邊 地點"`, `海邊地點`, and `#tag:"海邊 地點"` finds it

#### Scenario: the path of a tag

- **WHEN** an item has the tag `角色|原神|雷電將軍`
- **THEN** `"原神|雷電"` finds it, and `神雷` does not

#### Scenario: the path of a folder

- **WHEN** the items are `旅行/京都/夜/a.jpg`, `旅行/b.jpg`, and `c.jpg`, which is in no folder, and each expression is asked for
- **THEN** it finds the items of its row

| Expression | Finds |
|---|---|
| `旅行` | `a.jpg`, `b.jpg` |
| `京都`, `旅行/京都`, `行/京`, `旅行 夜` | `a.jpg` |
| `-京都` | `b.jpg`, `c.jpg` |
| `-旅行` | `c.jpg` |
| `旅行京都`, `夜/a`, `旅行/b.jpg` | none |

### Requirement: SEARCH-5.1 How a text is looked for in another

The core SHALL find the text of a word, or of a condition's value, in another text where it is the same name (TAGS-5.1) as one or more characters there that follow each other, wherever they start and whatever stands before or after them.

#### Scenario: words and titles

- **WHEN** an item has the title of a row, and the word of the row is asked for, alone and with `#title:`
- **THEN** both find the item, or neither does, as the row says

| Word | Title | Found |
|---|---|---|
| `雷电` | `雷電將軍` | yes |
| `將軍` | `雷电将军` | yes |
| `cos` | `Ｃｏｓｐｌａｙ` | yes |
| `ＰＬＡＹ` | `cosplay` | yes |
| `ミク` | `初音ﾐｸ` | yes |
| `銀` | `銀髮` | yes |
| `髮` | `銀髮` | yes |
| `銀发` | `銀髮少女` | yes |
| `著` | `著作` | yes |
| `畫` | `計畫` | yes |
| `乾` | `乾坤` | yes |
| `é` in one character | `Pokémon` with `e` and an accent | yes |
| `が` in one character | `ながれ` with `か` and a separate mark | yes |
| `Pokemon` | `Pokémon` | no |
| `ハ` | `バス` | no |
| `みく` | `初音ミク` | no |
| `1` | `①` | no |
| `雷電將軍` | `雷電` | no |

#### Scenario: words and names agree

- **WHEN** a word is as long as a title, such as `计划` and `計畫`, `什么` and `甚麼`, or `银发` and `銀髮`
- **THEN** the word finds the title exactly where the two are the same name

### Requirement: SEARCH-6.1 Conditions that have no value

The core SHALL support these conditions, with their names in capitals or not, and SHALL find by each the items that its row says.

| Condition | Finds |
|---|---|
| `#photo`, `#video`, `#ani`, `#raw` | the photos, videos, animated images, and raws (PHOTOLIST-2.1) |
| `#` and an extension of a photo, a raw, or a video (`docs/specs/photo-list/spec.md`, Purpose) | the items of the format that PHOTOLIST-2.1 gives a file with this extension |
| `#portrait`, `#landscape`, `#square` | the items that are higher than wide, wider than high, and as wide as high |
| `#tag`, `#title`, `#caption`, `#source`, `#location`, `#rating`, `#camera` | the items that have a tag, a title, a description, a source, coordinates, a rating from 1 to 5, and a camera |

#### Scenario: kinds

- **WHEN** the items are a photo and an animated image of the format `png`, a raw, and a video
- **THEN** `#photo`, `#ani`, `#raw`, and `#video` each find one of them, and `#VIDEO` finds the video

#### Scenario: formats

- **WHEN** there is an item of each format, and `#` with each of the 37 extensions is asked for
- **THEN** each finds the one item of its format, such as `#png` the PNG, and both `#jpeg` and `#jpg` the item of the format `jpg`

#### Scenario: orientation

- **WHEN** the items are 600 x 800, 800 x 600, and 700 x 700 pixels
- **THEN** `#portrait` finds the first, `#landscape` the second, and `#square` the third

#### Scenario: what is there

- **WHEN** there is one item for each of the seven, which has only that, and one that has none of them and whose record has the rating 0
- **THEN** each condition finds only its own item

### Requirement: SEARCH-7.1 Conditions on the text of one field

WHEN a condition is `#title`, `#caption`, `#source`, `#filename`, `#tag`, `#folder`, or `#camera` with `:` and a text, the core SHALL find the items that have the text in their title, description, source, filename, the path of a tag, the path of the folder, or camera, and SHALL take everything in the term after the first `:` as the text.

#### Scenario: the same word in each field

- **WHEN** there are the items of SEARCH-4.2, each with the word `京都` in one place only, and each condition is asked for with `京都`, its name in small letters and in capitals
- **THEN** it finds only the item that has the word in its field, and `#tag:京都` both the one with the tag and the one with the category

#### Scenario: signs in the text

- **WHEN** the items have the sources `https://example.com/a-b?id=1`, `https://example.com/2`, and `http://example.com/a-b?id=1`
- **THEN** `#source:https://example.com/a-b?id=1` finds only the first, and `#source:https://example.com/` the first two

#### Scenario: folders and tags inside others

- **WHEN** an item is in `旅行/京都/夜` and has the tag `角色|原神|胡桃`
- **THEN** `#folder:京都`, `#folder:旅行/京都`, `#tag:原神`, and `#tag:"角色|原神"` find it

### Requirement: SEARCH-8.1 Conditions that compare a number

WHEN a condition is `#rating`, `#duration`, `#filesize`, `#width`, or `#height` with `>`, `>=`, `<`, `<=`, or `=` and a value, or with `=` and two values with a `-` between them, the core SHALL find the items whose number compares so with the value, or is from the smaller to the larger of the two, both included, where the value and the number are these.

| Condition | Value | Number of an item |
|---|---|---|
| `#rating` | a whole number from 0 to 5 | its rating; that of an item with no rating, as far as its record is known, is 0, and counts only where a value is 0 |
| `#duration` | a number of seconds, or of `s`, `m`, or `h`, such as `90s` or `1.5m`, or minutes and seconds such as `1:30` and `90:00`, or hours, minutes, and seconds such as `1:30:50`, where what follows a `:` has two digits and is at most 59 | its duration in whole seconds, without the rest |
| `#filesize` | a number of bytes, or of `kb`, `mb`, or `gb`, also written `k`, `m`, or `g`, such as `1.5mb` or `800k`, where 1 kB is 1,000 bytes, 1 MB 1,000,000, and 1 GB 1,000,000,000 | its file size |
| `#width`, `#height` | a whole number of pixels | its width, its height |

A unit is read in capitals or not. A number is written with the digits 0 to 9, and that of a duration or a file size can also have a `.` with digits on both sides. It can be larger than that of any item.

#### Scenario: ratings

- **WHEN** the items have the ratings 1 to 5, a record with the rating 0, no record, and a record that is not known
- **THEN** each condition finds the items of its row

| Condition | Finds |
|---|---|
| `#rating>=4` | 4, 5 |
| `#rating>4` | 5 |
| `#rating<3`, `#rating<=2` | 1, 2 |
| `#rating=3` | 3 |
| `#rating=2-4`, `#rating=4-2`, `#rating="2－4"` | 2, 3, 4 |
| `#rating=0`, `#rating<=0` | the record with 0, and no record |
| `#rating=0-2`, `#rating=2-0` | the record with 0, no record, 1, 2 |
| `-#rating>=3` | the record with 0, no record, the record that is not known, 1, 2 |

#### Scenario: durations

- **WHEN** videos last 59.9, 60, 89.2, 90.7, 91, 1800, 3600, and 5450 seconds
- **THEN** each condition finds the videos of its row

| Condition | Finds |
|---|---|
| `#duration=90`, `#duration=90s`, `#duration=1.5m`, `#duration=1:30`, `#duration=1.5M` | 90.7 |
| `#duration<1m` | 59.9 |
| `#duration<=1:30` | 59.9, 60, 89.2, 90.7 |
| `#duration>1:30` | 91, 1800, 3600, 5450 |
| `#duration=30m-1h`, `#duration=1h-30m` | 1800, 3600 |
| `#duration=1:30:50`, `#duration>=90:00` | 5450 |

#### Scenario: file sizes

- **WHEN** files have 999, 1,000, 1,500,000, 8,200,000, 150,000,000, and 2,000,000,000 bytes
- **THEN** each condition finds the files of its row

| Condition | Finds |
|---|---|
| `#filesize<1000`, `#filesize<1kb`, `#filesize<1K` | 999 |
| `#filesize=1.5mb`, `#filesize=1500000` | 1,500,000 |
| `#filesize=1000-1.5mb` | 1,000, 1,500,000 |
| `#filesize=1m-8.2m` | 1,500,000, 8,200,000 |
| `#filesize>150MB`, `#filesize>=2gb`, `#filesize>1g` | 2,000,000,000 |

#### Scenario: numbers larger than any item has

- **WHEN** a video of 60 seconds, 1,000 bytes, and 800 x 600 pixels is in the list
- **THEN** `#duration<99999999999999999999h`, `#duration<99999999999999999999:00`, `#filesize<99999999999999999999gb`, and `#width<99999999999999999999` find it, and the same with `>` do not

#### Scenario: pixels

- **WHEN** items are 3000 x 2000, 2999 x 3000, and 800 x 600 pixels
- **THEN** `#width>=3000` finds the first, `#height>=3000` the second, `#width=800-2999` the second and the third, and `#height<2000` the third

### Requirement: SEARCH-9.1 Dates

WHEN a term is `@` with a year from 0001 to 9999 in four digits, a month of a year, or a day of a month, written `@2025`, `@2025/3`, and `@2025/3/14`, or two of these with a `-` between them, the core SHALL find the items whose date taken in the list, whatever says so (PHOTOLIST-4.1), is in that year, month, or day, or from the start of the first of the two to the end of the second, or, where the first starts after the second ends, from the start of the second to the end of the first.

#### Scenario: years, months, days, and ranges

- **WHEN** items were taken at the first and the last second of 2025, of March 2025, and of March 14, 2025, at the last second before and the first second after each of these three, and at noon on October 5, 2025, and on February 29, 2024, the last only by the file's date
- **THEN** each date finds the items that were taken in its row

| Date | From | To |
|---|---|---|
| `@2025` | 2025-01-01 00:00:00 | 2025-12-31 23:59:59 |
| `@2025/3`, `@2025/03`, `@"2025/3"` | 2025-03-01 00:00:00 | 2025-03-31 23:59:59 |
| `@2025/1` | 2025-01-01 00:00:00 | 2025-01-31 23:59:59 |
| `@2025/3/14` | 2025-03-14 00:00:00 | 2025-03-14 23:59:59 |
| `@2024/2/29` | 2024-02-29 00:00:00 | 2024-02-29 23:59:59 |
| `@2025/1-2025/3`, `@2025/3-2025/1` | 2025-01-01 00:00:00 | 2025-03-31 23:59:59 |
| `@2024-2025/3/14` | 2024-01-01 00:00:00 | 2025-03-14 23:59:59 |
| `@2025-2025/3` | 2025-01-01 00:00:00 | 2025-03-31 23:59:59 |
| `@2025/3-2025` | 2025-03-01 00:00:00 | 2025-12-31 23:59:59 |

### Requirement: SEARCH-10.1 An item without the data does not match

IF an item lacks what a condition or a date needs, THEN the core SHALL NOT take the item as matching it.

#### Scenario: an item of which little is known

- **WHEN** an item is pending, has no record or one that is not known, lies in the library's folder itself, and has neither a date, pixels, a duration, coordinates, nor a camera
- **THEN** none of these finds it, and each of them with a `-` before it does: `#portrait`, `#landscape`, `#square`, `#tag`, `#title`, `#caption`, `#source`, `#location`, `#rating`, `#camera`, `#title:a`, `#caption:a`, `#source:a`, `#tag:a`, `#folder:a`, `#camera:a`, `#rating<3`, `#rating>=1`, `#duration<1h`, `#duration>=0`, `#width<9999`, `#width>=0`, `#height<9999`, `#height>=0`, `@2025`, and `@1000-9999`

### Requirement: SEARCH-11.1 A part that is wrong or unfinished is left out and reported

IF a part of an expression cannot be understood, or is unfinished (SEARCH-12.1), THEN the core SHALL leave it out with the `-` before it, except a quote that is not closed (SEARCH-12.1) and a `(` (SEARCH-13.1), SHALL apply the rest as though the part had not been typed, where of the operators that then have no term and no group between them an OR counts and not an AND, and find every item where nothing is left, and SHALL report each such part in the order they were typed, with the part as it was typed without that `-`, whether it is unfinished, and in Traditional Chinese what is wrong, where the text has the part in it and, for a condition or a date, an example of how to write it.

#### Scenario: the rest applies

- **WHEN** there are the eight items of SEARCH-1.1, and each expression is asked for
- **THEN** it finds what its row says

| Expression | Finds what this finds |
|---|---|
| `海 #nosuch`, `海 OR #nosuch`, `#nosuch OR 海`, `海 -#nosuch`, `海 OR -#nosuch` | `海` |
| `海 (#nosuch OR 山)`, `海 -(#nosuch OR -山)` | `海 山` |
| `海 OR #nosuch 山`, `海 OR #nosuch AND 山`, `海 AND #nosuch OR 山` | `海 OR 山` |
| `海 OR -(#nosuch)`, `海 OR (@2025/13 -#nosuch)` | `海` |
| `#nosuch`, `-#nosuch`, `#nosuch OR @2025/13`, `-(#nosuch)`, an empty expression, and one of white space | every item |

#### Scenario: what cannot be understood

- **WHEN** each of these is asked for, alone and as `海 -` with the part right after it
- **THEN** alone it finds every item, and after `海 -` what `海` finds, and the core reports the part, not as unfinished, with an example that it understands of the same condition, or of a date, or of any condition where no condition has the name

| Part | Why |
|---|---|
| `#nosuch`, `#nosuch:海`, `#nosuch>=3`, `#nosuch:`, `#影片`, `#animated`, `#size>3`, `＃ｖｉｄｅｏ`, `#nosuch:"海` | no condition has the name |
| `#title>3`, `#title=海`, `#rating:3`, `#video:海`, `#video=1` | the sign is not one for this condition |
| `#rating>=6`, `#rating>=2.5`, `#rating=a`, `#rating>2-4`, `#rating=1-2-3`, `#rating>=３`, `#rating=9-`, `#rating>2-`, `#rating>="9` | the value is not one for this condition |
| `#duration>abc`, `#duration>5x`, `#duration>1:75`, `#duration>1:5`, `#duration>1e3`, `#duration>nan`, `#filesize>5tb`, `#filesize>5b`, `#width>=3m`, `#width>=+3` | the value is not one for this condition |
| `@2025/13`, `@2025/0`, `@2025/2/29`, `@2025/4/31`, `@0000`, `@2025/13/`, `@2025/13-` | there is no such year, month, or day |
| `@25`, `@abc`, `@2025.3`, `@2025-03`, `@2025-03-14`, `@2025/1/2/3`, `@2025/3/14/`, `＠２０２５`, `@2025／3` | it is not how a date is written |

#### Scenario: several parts

- **WHEN** `#nosuch (海 OR @2025/13) -#rating>=9 ＃title＞3 山 OR -` is asked for
- **THEN** the core reports `#nosuch`, `@2025/13`, `#rating>=9`, and `＃title＞3`, and then `OR` and `-` as unfinished, in this order

#### Scenario: nothing is wrong

- **WHEN** `(海"" OR "山 夜") -#video #title:夜 @2025/1-2025/3` or an empty expression is asked for
- **THEN** the core reports nothing

### Requirement: SEARCH-12.1 What is unfinished

The core SHALL take as unfinished, and not as wrong, `AND`, `&`, `OR`, or `|` with no term and no group, not even one that is left out, before it or after it in its group, and, of several with none between them, each but the last `OR` or `|`, or, where there is neither, each but the last; a `-` with no term and no group right after it, as before white space, an operator, or another `-`; brackets with nothing but white space in them, and a term that is only quotes with nothing in them; `#` or `@` alone; a condition of SEARCH-7.1 or SEARCH-8.1 with nothing, or only quotes with nothing in them, after its sign, with nothing after the `-` of a range that starts with a value of the condition, or with its name alone where that is no condition of SEARCH-6.1; a date, or a range of dates, that ends with `/` or `-` where a month, a day, or a date can follow; and a term with a quote that is not closed, which it SHALL apply as though the quote closed at the end of the expression, unless the term could not be understood then either.

#### Scenario: a part that is still being typed

- **WHEN** there are the eight items of SEARCH-1.1, and each expression is asked for
- **THEN** it finds what its row says, and the core reports the one part of its row, as unfinished

| Expression | Finds what this finds | Reports |
|---|---|---|
| `海 OR`, `OR 海`, `(海 OR)`, `海 AND` | `海` | `OR`, `OR`, `OR`, `AND` |
| `海 \|`, `海 &` | `海` | `\|`, `&` |
| `海 AND OR 山`, `海 OR AND 山`, `海 & \| 山` | `海 OR 山` | `AND`, `AND`, `&` |
| `海 AND & 山` | `海 山` | `AND` |
| `海 -` | `海` | `-` |
| `海 - 山` | `海 山` | `-` |
| `海 --山` | `海 -山` | `-` |
| `海 -OR 山` | `海 OR 山` | `-` |
| `海 ()`, `海 ( )`, `海 ""`, `海 "`, `海 -()`, `海 OR ()` | `海` | `()`, `( )`, `""`, `"`, `()`, `()` |
| `海 #`, `海 OR @`, `海 -#` | `海` | `#`, `@`, `#` |
| `海 #title:`, `海 -#rating>=`, `海 #duration=30m-`, `海 #TITLE：`, `海 #width`, `海 #folder`, `海 #title:""`, `海 #title:"`, `海 -#rating>="` | `海` | the condition |
| `海 @2025/`, `海 @2025/3/`, `海 @2025/1-` | `海` | the date |
| `海 "山`, `海 “山`, `海 #title:"山` | `海 山` | `"山`, `“山`, `#title:"山` |
| `海 -"山` | `海 -山` | `"山` |

#### Scenario: a quote that is not closed

- **WHEN** the titles are `山 OR 夜`, `山`, and `夜`, and `"山 OR 夜` is asked for
- **THEN** only `山 OR 夜` is found

### Requirement: SEARCH-13.1 A bracket that is missing or too many

IF a bracket has no other that belongs to it, THEN the core SHALL report the bracket as wrong, not as unfinished, SHALL take a `(` as closed at the end of the expression, and SHALL leave out a `)`, which still ends the term before it.

#### Scenario: brackets without the other

- **WHEN** there are the eight items of SEARCH-1.1, and each expression is asked for
- **THEN** it finds what its row says, and the core reports the bracket of its row

| Expression | Finds what this finds | Reports |
|---|---|---|
| `(海 OR 山` | `海 OR 山` | `(` |
| `夜 (海 OR 山` | `夜 (海 OR 山)` | `(` |
| `夜 -((海 OR 山)` | `夜 -(海 OR 山)` | `(` |
| `海 (` | `海` | `(` |
| `海 OR 山) 夜` | `海 OR 山 夜` | `)` |
| `海)山` | `海 山` | `)` |
| `海) OR 山`, `海 OR) 山` | `海 OR 山` | `)` |
| `（海 OR 山` | `海 OR 山` | `（` |
| `海） 山` | `海 山` | `）` |

### Requirement: SEARCH-14.1 How an expression was understood, in words

The core SHALL say in Traditional Chinese what it applies of an expression, with ` 且 ` for AND, ` 或 ` for OR, `不含 ` before a term and `不是` before a group that is not to match, `（` and `）` around a group that stands beside something else or after `不是`, without a space next to these two, a word, a condition, and a date as they were typed, and a word with quotes in it as its whole text between `「` and `」`, SHALL put brackets around an AND beside an OR, SHALL put none around a single term, except for a term with a `-` after `不是`, or around an AND in an AND or an OR in an OR, and SHALL say nothing where nothing applies.

#### Scenario: expressions in words

- **WHEN** each expression is asked for
- **THEN** the core says the text of its row

| Expression | In words |
|---|---|
| `(原神 OR 崩壞) -漫畫` | `（原神 或 崩壞）且 不含 漫畫` |
| `原神 & 插畫` | `原神 且 插畫` |
| `原神 OR 插畫 漫畫` | `原神 或（插畫 且 漫畫）` |
| `漫畫 (原神 \| 崩壞) 插畫` | `漫畫 且（原神 或 崩壞）且 插畫` |
| `原神 -(漫畫 OR 插畫)` | `原神 且 不是（漫畫 或 插畫）` |
| `-(原神 崩壞)` | `不是（原神 且 崩壞）` |
| `(原神) AND (崩壞 AND (插畫))` | `原神 且 崩壞 且 插畫` |
| `原神 OR (崩壞 OR 插畫)` | `原神 或 崩壞 或 插畫` |
| `-(原神)` | `不含 原神` |
| `“雷電 將軍” -"a OR b"` | `「雷電 將軍」 且 不含 「a OR b」` |
| `"（a） b" 原神` | `「（a） b」 且 原神` |
| `原神－崩壞` | `原神－崩壞` |
| `原神"崩壞 插畫"` | `「原神崩壞 插畫」` |
| `原神 "插畫` | `原神 且 「插畫」` |
| `-(-原神)` | `不是（不含 原神）` |
| `#video OR -＠2025/1－2025/3` | `#video 或 不含 ＠2025/1－2025/3` |
| `#title:"雷電 將軍"` | `#title:"雷電 將軍"` |
| `(原神 OR #nosuch) 漫畫` | `原神 且 漫畫` |
| `原神 -(#nosuch 漫畫) OR` | `原神 且 不含 漫畫` |
| `#nosuch`, `-(#nosuch)`, `()`, and an empty expression | nothing |

### Requirement: SEARCH-15.1 Filters

The core SHALL find by a filter the items that meet each condition that is set in it: to be of any of the chosen kinds or any of the chosen formats; to have the chosen rating or a higher one; to have a tag within each of the required tags, or within any of them, as chosen; to have no tag within any of the excluded tags; and to be untagged (PHOTOLIST-27.1); where a category can be chosen in place of a tag.

#### Scenario: kinds and formats

- **WHEN** the items are a video of the format `mp4`, an animated image of the format `gif`, one of the format `webp`, and photos of the formats `jpg` and `webp`
- **THEN** the kind video finds the first, the kinds video and photo find the first and the last two, the format `webp` finds the third and the last, the kind video with the format `gif` finds the first two, and a filter with nothing set finds all, whether all or any of the required tags are asked for

#### Scenario: ratings

- **WHEN** the items have the ratings 2, 3, and 5, a record with the rating 0, no record, and a record that is not known
- **THEN** the rating 3 finds those with 3 and 5, and the rating 1 those with 2, 3, and 5

#### Scenario: tags and categories

- **WHEN** the items have the tags below, and each filter is applied
- **THEN** it finds the items of its row

| Item | Tags |
|---|---|
| A | `角色\|原神\|胡桃`, `類型\|插畫` |
| B | `角色\|原神\|胡桃`, `角色\|原神\|鍾離` |
| C | `角色\|崩壞\|符華`, `類型\|Cosplay` |
| D | `角色扮演\|服裝`, and `類型\|插畫` only of another file |
| E | none, and it looks like a photo with `類型\|插畫` |
| F | a record that is not known |

| Filter | Finds |
|---|---|
| requires `角色\|原神\|胡桃` | A, B |
| requires all of `角色\|原神\|胡桃` and `類型\|插畫` | A |
| requires any of `角色\|原神\|鍾離` and `類型\|插畫` | A, B |
| requires `角色` | A, B, C |
| requires all of `角色\|原神` and `類型` | A |
| requires any of `角色\|原神` and `類型` | A, B, C |
| requires `类型\|ｃｏｓｐｌａｙ` | C |
| excludes `角色\|原神\|鍾離` | A, C, D, E, F |
| excludes `角色\|原神\|鍾離` and `類型\|插畫` | C, D, E, F |
| excludes `角色` | D, E, F |
| requires `角色`, and excludes `類型` | B |
| untagged | E |

#### Scenario: conditions together

- **WHEN** the items are a photo with the tag `類型|插畫` and the rating 4, one with the tag and the rating 2, a video with both the tag and the rating 4, and a photo with only the rating 4
- **THEN** the kind photo, the rating 3, and the required tag `類型|插畫` together find only the first

### Requirement: SEARCH-16.2 Hiding restricted items

WHILE restricted items are hidden, the core SHALL leave out of what a filter finds each item where its record or that of another of its files has a restricted tag, each item that looks like a photo with a restricted tag (PHOTOLIST-39.2), unless its record states that a person has said that it is not restricted (RECORDS-49.1), and, where the library restricts any tag, each item whose record is not known.

#### Scenario: which items are hidden

- **WHEN** the items below are filtered, once with the restricted tag `分級|限制級`, alone and after the restricted tag `人物|家人`, once with the restricted category `分級`, and once with no restricted tag
- **THEN** the items of each column are hidden

| Item | `分級\|限制級` | `分級` | none |
|---|---|---|---|
| the tags `類型\|插畫` and `分級\|限制級` | hidden | hidden | |
| the tag `分级\|限制级` | hidden | hidden | |
| the tag `分級\|限制級\|R18` | hidden | hidden | |
| the tag `分級\|全年齡` | | hidden | |
| the tag `分級說明\|限制級` | | | |
| the tag `分級\|🏽`, whose second name is a skin tone alone | | hidden | |
| no record, and `分級\|限制級` on another file | hidden | hidden | |
| the tag `類型\|插畫` and the rating 5, and `分級\|限制級` on another file | hidden | hidden | |
| a record that is not known | hidden | hidden | |
| no record | | | |
| no record, and it looks like a photo with `分級\|限制級` | hidden | hidden | |
| the tag `類型\|插畫` and the rating 5, and it looks like a photo with `分級\|限制級` | hidden | hidden | |
| no record, and it looks like a photo with `分級\|全年齡` | | hidden | |
| a person has said that it is not restricted, and it looks like a photo with `分級\|限制級` | | | |
| the same, and the tag `分級\|限制級` | hidden | hidden | |
| the same, and `分級\|限制級` on another file | hidden | hidden | |

#### Scenario: hidden, whatever else is chosen

- **WHEN** an item has the tags `分級|限制級` and `類型|插畫`, another only `類型|插畫`, `分級|限制級` is restricted and hidden, and `類型|插畫` is required, or any of `分級|限制級` and `類型|插畫`
- **THEN** only the second is found

#### Scenario: hidden, with each option

- **WHEN** the items above are filtered by a kind, a format, a rating, a required tag, a required category, an excluded tag, and untagged only, each with each of the restricted tags above
- **THEN** each filter finds what it finds with nothing hidden, without the items that are hidden

### Requirement: SEARCH-17.1 The number beside each option

The core SHALL report for each kind, each format, each rating from 1 to 5 as the lowest, each tag, each category, and untagged how many of the items that the caller gives a filter with only that option finds, without the items that are hidden (SEARCH-16.2), and whatever else is chosen.

#### Scenario: numbers

- **WHEN** the items below are given, once with nothing hidden, and once with `分級|限制級`, or the category `分級`, restricted and hidden
- **THEN** each option has the numbers of its row

| Item | Kind and format | Rating | Tags |
|---|---|---|---|
| 1 | photo, `jpg` | 5 | `角色\|原神\|胡桃`, `角色\|原神\|鍾離` |
| 2 | photo, `png` | 3 | `角色\|原神\|胡桃`, `分級\|限制級` |
| 3 | video, `mp4` | none | `角色\|崩壞\|符華` |
| 4 | animated image, `png` | none | no record |
| 5 | photo, `jpg` | 1 | none, and `分級\|限制級` on another file |
| 6 | photo, `jpg` | not known | a record that is not known |
| 7 | photo, `jpg` | none | `類型\|插畫`, and `分級\|限制級` on another file |

| Option | Nothing hidden | Hidden |
|---|---|---|
| photo, video, animated image, raw | 5, 1, 1, 0 | 1, 1, 1, 0 |
| `jpg`, `png`, `mp4`, `gif` | 4, 2, 1, 0 | 1, 1, 1, 0 |
| the rating 1, 2, 3, 4, 5 | 3, 2, 2, 1, 1 | 1, 1, 1, 1, 1 |
| `角色` | 3 | 2 |
| `角色\|原神` | 2 | 1 |
| `角色\|原神\|胡桃` | 2 | 1 |
| `角色\|原神\|鍾離`, `角色\|原神\|钟离` | 1 | 1 |
| `分級\|限制級` | 1 | 0 |
| `類型\|插畫` | 1 | 0 |
| `地點` | 0 | 0 |
| untagged | 2 | 1 |

### Requirement: SEARCH-18.2 Sorting

The core SHALL sort items by date taken, by filename, by title, where an item without one goes by its filename, or by rating, in ascending order or in the reverse of it, except that items without a date come last in both when sorted by date, and items without a rating when sorted by rating; SHALL put names in the order that the Finder has in the person's language; and SHALL put items of the same date or title in the order of their filenames, those of the same filename in that of their folders, and those of the same rating always in the descending order by date taken, the newest first, whatever order they were given in, except among names with full-width digits, which the Finder puts in no one order.

#### Scenario: by date taken

- **WHEN** `f2/IMG_10.jpg` and `f2/IMG_2.jpg` were taken in the same second, `f1/b.jpg` a second later, `f1/a.jpg` a year earlier, and `f1/IMG_2.jpg` and `f1/IMG_1.jpg` have no date
- **THEN** ascending they are `f1/a.jpg`, `f2/IMG_2.jpg`, `f2/IMG_10.jpg`, `f1/b.jpg`, `f1/IMG_1.jpg`, `f1/IMG_2.jpg`
- **AND** descending they are `f1/b.jpg`, `f2/IMG_10.jpg`, `f2/IMG_2.jpg`, `f1/a.jpg`, `f1/IMG_2.jpg`, `f1/IMG_1.jpg`

#### Scenario: by filename

- **WHEN** the items are `f1/IMG_10.jpg`, `f10/IMG_2.jpg`, `f2/IMG_2.jpg`, `f3/img_3.jpg`, `f4/B.jpg`, `f5/a.jpg`, `f6/１.jpg`, and `f6/1.jpg`
- **THEN** ascending they are `f6/1.jpg`, `f6/１.jpg`, `f5/a.jpg`, `f4/B.jpg`, `f2/IMG_2.jpg`, `f10/IMG_2.jpg`, `f3/img_3.jpg`, `f1/IMG_10.jpg`, and descending the other way round

#### Scenario: by title

- **WHEN** `5.jpg` has the title `a`, `4.jpg` and `3.jpg` both `c 10`, `1.jpg` the title `c 9`, `b.jpg` a record without a title, `d.jpg` no record, and `e.jpg` a record that is not known
- **THEN** ascending they are `5.jpg`, `b.jpg`, `1.jpg`, `3.jpg`, `4.jpg`, `d.jpg`, `e.jpg`, and descending the other way round

#### Scenario: by rating

- **WHEN** `a.jpg` has the rating 5, `b.jpg`, `c.jpg`, `c10.jpg`, and `d.jpg` the rating 3 and were taken in 2024, both `c` in one second of 2026, and at no known date, `e.jpg` has the rating 1, and `f.jpg` with a record, `g.jpg` without one, and `h.jpg`, whose record is not known, have no rating and were taken in 2023, 2025, and 2024
- **THEN** ascending they are `e.jpg`, `c10.jpg`, `c.jpg`, `b.jpg`, `d.jpg`, `a.jpg`, `g.jpg`, `h.jpg`, `f.jpg`
- **AND** descending they are `a.jpg`, `c10.jpg`, `c.jpg`, `b.jpg`, `d.jpg`, `e.jpg`, `g.jpg`, `h.jpg`, `f.jpg`

#### Scenario: the person's language

- **WHEN** `山.jpg`, `安.jpg`, and `海.jpg` are sorted by filename, ascending
- **THEN** in Traditional Chinese as in Taiwan they are `山.jpg`, `安.jpg`, `海.jpg`, and in Simplified Chinese as in China `安.jpg`, `海.jpg`, `山.jpg`

### Requirement: SEARCH-19.1 Groups by date

WHEN items are to be shown by date taken in groups of a year, a month, or a day, the core SHALL give them sorted (SEARCH-18.2) in one group for each year, each month of a year, or each day in which an item was taken, with that year, month, or day, and the items without a date in one group without a date at the end.

#### Scenario: years, months, and days

- **WHEN** items were taken at 2024-03-14 12:00:00, 2025-03-14 12:00:00, 2025-03-14 18:00:00, 2025-03-15 12:00:00, and 2025-04-14 12:00:00, and two have no date
- **THEN** by year there are groups for 2024 with 1 item, 2025 with 4, and no date with 2
- **AND** by month for 2024-03 with 1, 2025-03 with 3, 2025-04 with 1, and no date with 2
- **AND** by day for 2024-03-14 with 1, 2025-03-14 with 2, 2025-03-15 with 1, 2025-04-14 with 1, and no date with 2
- **AND** descending the groups with a date are in the reverse order, the later item of 2025-03-14 comes first in its group, and the group without a date is still the last

#### Scenario: nothing to group

- **WHEN** there are no items
- **THEN** there are no groups

### Requirement: SEARCH-20.1 The signs and the words of an expression

The core SHALL say whether an expression has signs, which are brackets, `AND`, `OR`, `&`, `|`, conditions, and dates, also where they are wrong or unfinished (SEARCH-11.1), but not a `-`, and SHALL give its words in the order they were typed, each with its whole text without the quotes, whether a `-` stands right before it, and where it stands in the expression, with that `-`.

#### Scenario: words

- **WHEN** each expression is asked for, none of which has signs
- **THEN** the core gives the words of its row, each at the place that is named

| Expression | Words | With a `-` |
|---|---|---|
| `海邊 -漫畫 夜` | `海邊`, `夜` | `漫畫` at `-漫畫` |
| `　－漫畫　海邊　` | `海邊` | `漫畫` at `－漫畫` |
| `-"雷電 將軍" 雷電"將 軍"` | `雷電將 軍` at `雷電"將 軍"` | `雷電 將軍` at `-"雷電 將軍"` |
| `海-山 or "OR" "" "夜` | `海-山`, `or`, `OR` at `"OR"`, `夜` at `"夜` | |
| `海 --山 - 夜 -` | `海`, `夜` | `山` at `-山` |
| `-`, `""`, white space, and an empty expression | | |

#### Scenario: signs

- **WHEN** each expression is asked for
- **THEN** the core says that it has signs, and gives the words of its row

| Expression | Words |
|---|---|
| `(海`, `海)`, `海 ()`, `海 AND`, `OR 海`, `海 &`, `海｜` | `海` |
| `海 #video`, `海 -#nosuch`, `海 #`, `海 ＃title：山`, `海 @2025`, `海 ＠`, `海 @2025/13` | `海` |
| `-(海 -山)` | `海`, and `山` with a `-` |

### Requirement: SEARCH-21.1 Items with a heart

The core SHALL find by `#favorite`, a condition without a value as those of SEARCH-6.1 are, the items that have a heart (PHOTOLIST-43.1), SHALL let a filter ask for these alone, together with each other condition that is set in it (SEARCH-15.1), and SHALL report how many of them there are as it does of the other options (SEARCH-17.1).

#### Scenario: which items

- **WHEN** the items are a photo with a heart, a video with a heart, the tag `類型|插畫`, and the rating 4, one with a heart and the restricted tag `分級|限制級`, one whose heart was taken away, one with the rating 5, one without a record, and one whose record is not known
- **THEN** `#favorite` and `#FAVORITE` find the first three, `-#favorite` the other four, and `#favorite #rating>=3` the second
- **AND** the filter finds the first three, with the kind video or the rating 3 the second, with untagged only the first, and with `分級|限制級` restricted and hidden the first two
- **AND** the number of the option is 3, and 2 while that tag is hidden, whatever else is chosen
