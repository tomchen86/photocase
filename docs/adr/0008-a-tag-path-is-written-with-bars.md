# ADR-0008: A tag's path is written with `|` between its names

- Date: 2026-12-21
- Status: Accepted

## Context

A tag is identified by the names of its categories followed by its own name. A library's files (ADR-0007) and the tag files beside the photos (ADR-0004) need one way to write that path: the settings name the restricted tags, the tag list names the pins, and a tag file names the tags of each photo. An agent reads and writes these files directly.

Names of works often contain a slash, such as `Fate/stay night`. Lightroom, and the hierarchical keywords inside photo files, write `|` between the names. The other way is a JSON list of names, which allows any character in a name but is longer in every file and is not what any other tool writes.

## Decision

A tag's path is written as one text, its names with `|` between them, outermost category first: `角色|原神|雷電將軍`. Every file of a library writes it this way. A name cannot contain `|`.

## Consequences

- A path reads the same in the settings, the tag list, and the tag files, and matches what Lightroom and the keywords inside photo files write.
- A name with `|` in it has to be written another way.
- Changing to a list of names later touches every file that holds a path, the tag files beside the photos included.
