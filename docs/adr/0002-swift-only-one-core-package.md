# ADR-0002: Swift only, with one core package

- Date: 2026-12-01
- Status: Accepted

## Context

The prototype had its rules twice: in a Python command-line tool and in a SwiftUI app. The two drifted apart, and a file written by one was sometimes misread by the other. The first release is for Mac, iPhone, and iPad only. Windows and Android are undecided.

## Decision

- Everything is written in Swift.
- A core Swift package holds the library's file formats and every rule about them. It imports no interface framework.
- The app (one target for Mac, iPhone, and iPad) and the command-line tool both use the core. Neither implements a rule the other also needs.
- The minimum is macOS 26 and iOS 26.
- The interface is native: it follows each platform's conventions, with Apple Photos and Finder as the reference, and every button that is only an icon explains itself on hover and to assistive technology.
- Interface text goes through a String Catalog from the first screen.

## Consequences

- A rule changes in one place, and the tool and the app cannot disagree about a file.
- The core can be tested without an app or a device.
- There is one interface to build and test, not one per OS version. Devices that cannot run version 26 cannot run the app.
- The tool needs a Mac. An agent on another system cannot organize a library.
- Windows or Android would mean either Swift on those platforms or rewriting the core. That is decided again if they start.
