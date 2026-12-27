# ADR-0021: Without the library's newest list, a device goes by its own

- Date: 2026-12-27
- Status: Accepted

## Context

The photo list is a cache that all devices share (ADR-0010). Each refresh that finds something new replaces it, so on a phone it is out of date whenever the Mac has done anything. A drive tells the phone at once that there is a newer list, and brings it later, or never while the phone has no network.

A device that knew the last list went on without a network (ADR-0017). One that had heard of a newer list did not: every refresh failed, and an app that hides private photos showed nothing at all. So a phone in a plane showed nothing because the Mac had tagged a photo an hour before. It knew the photos, the settings, the tag list, the tag files, and the logs of a moment ago.

The newer list is not needed for what it says of the photos, which a refresh works out from the files. It is needed for one thing that is nowhere else: which records are lost (PHOTOLIST-37). A photo whose private record a drive has dropped is hidden only because a list remembers the record.

## Decision

- **Where the library's list is not known and cannot be fetched, a device goes by the list that its own last refresh gave.** It keeps that one already (ADR-0017). Without one, as on a device that opens the library for the first time, the refresh fails as before.
- **What only the newer list could tell is not known, and hidden like everything that is not known.** A lost record leaves a photo without one, or with one that was read from the photo and has no time. So the record of each such photo is not known until the list has come. Every photo that a person has changed has a time, and shows as always.
- **The library's list stays as it is.** The device writes neither it nor the thumbnails, and refreshes once the list has come.
- **What a person may change does not depend on the list.** A change needs the tag file and the device's log, as before.

This narrows ADR-0017, by which a photo list that this device has not read stops everything without a network, and ADR-0010 where it says that such a device cannot refresh.

Other ways:

- Go by the device's own list, and hide nothing more. A photo whose private record was lost since would show.
- Trust a photo without a record if its tag file is still the one of the last refresh. That shows more. But a drive can bring an older tag file, too, and then the same private photo shows.
- Write lost records into the logs, so that the list is nothing but a cache. A device cannot log what another one changed (ADR-0009), and this would be a new kind of line for a rare case.

## Consequences

- A phone in a plane shows the library as of its last refresh, with everything that has come since.
- While private photos are hidden, photos that nobody has ever changed are hidden on it, too, until the list comes, also those whose tags were read from the photo. In a library that was converted, these are the ones that had no tag, title, or other value there. In a new one it is most of them.
- A photo that another device has just made private shows for as long as the drive has told this one of the newer list only, and not yet of the log and the tag file that say so. A device that has not heard of a change shows what was before it, as ADR-0011 says.
- The settings, the tag list, a tag file, or a log that this device has not read still stop everything without a network. Each of them can hold what hides a photo, and there is nothing else to go by.
