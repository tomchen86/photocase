# ADR-0024: What a raw has from its photo says nothing else

- Date: 2026-12-28
- Status: Accepted

## Context

The raw of a private photo has the photo's private tag in its own record, with the time of the photo's record, and no log says so (ADR-0022). A device also writes such a record where it finds the raw without one, or with less than another device has given it. This is often the later record, and one that no line gave its time wins as a whole (ADR-0023). So a raw lost its own tags, its title, and its rating on every device. One step in Finder was enough: somebody moves the raw alone, and the drive brings another device the old tag file first. What no log tells of was gone for good.

## Decision

- **Such a record says that the raw is private, and nothing else,** as long as it has only what the raw had before anyway. Everything else is as it would be without it. What a person took off the raw stays away, since the log that says so counts there.
- **It is known by what it has:** the time of a record that its private photo has or had, and beside the photo's private tags nothing, or just the values that a line of the logs has from before or after a change of the raw. No new field is needed, and it holds for the records that are there already.
- **The raw keeps the time of this record, and the private tags that it has from the photo.** So all devices come to the same one, an app from before this decision leaves it alone, and nothing shows that the photo hides. For the same reason, a device that has not heard that a person said of the raw "this is not restricted" still takes that back (ADR-0019). A private tag that the photo never had is the raw's own, like a title: where a person took it off, it stays away. But as long as no log has said why a later record lacks it, it stays.

This narrows ADR-0022 and ADR-0023. Where one device changes the raw and another one its photo, the later record of the raw does not win as a whole any longer, but for what is named below. And a record that no line gave its time stays as a whole unless it is such a one.

Other ways:

- Only a record with nothing but private tags. It is one clause shorter. But a raw that had a rating before still loses the title that another device gave it, and what a person took off comes back for good where the drive brings the tag file before the log.
- A new field that marks such a record. An older app would write it without the field, and those that are there have none.
- No time for such a record. Then an older one without the tag wins, and the raw shows.
- Compare each value by itself. Then a title comes back that another program took off before the photo got its tag.

## Consequences

- A raw keeps what is its own, in whatever order the drive brings the tag files and the logs. The logs have the last word: what they say of the raw counts, also where it comes late.
- Nobody can tell a device that has not heard of a value from another program that took it off. So where another program has put a raw back to what it had before its last change in the app, or has emptied its record, the values come back with the next private tag of its photo. A person can take them off in the app, for good. ADR-0023 says the same of every photo that two devices have changed.
- What another program gave the raw, and no log tells of, is still lost where the other device has some other values of it, such as those that the file carries.
- A raw that is moved beside its private photo can lie in both folders of another device for a while. The new file can then get a record as a copy, which has the private tag alone and keeps the file. Only where two versions of a tag file are joined does the raw get it back. Else its own record stays in the old folder without a file: nothing is deleted, but nobody sees it. Which file is which photo is not decided here.
- An app from before this decision still drops the values where it is the first to see both records.
