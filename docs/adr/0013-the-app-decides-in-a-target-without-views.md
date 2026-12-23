# ADR-0013: The app decides in a target without views

- Date: 2026-12-23
- Status: Accepted

## Context

The app has more to decide than to draw: what the sidebar lists, how many columns a pinch leads to, when a library is refreshed, whose result is still wanted when it arrives, and that no restricted photo shows for a moment. Some of it is about privacy. In a SwiftUI view, only a UI test reaches a decision, and those take minutes, need a simulator, and see pixels instead of reasons. The core cannot take these decisions either: it knows libraries, not what is on a screen (ADR-0002).

## Decision

- The Swift package has a target `PhotocaseAppModel` between the core and the app. It uses the core and imports no interface framework: neither SwiftUI, UIKit, nor AppKit. `Observation` is allowed.
- Its public boundary is one class, `AppModel`, on the main actor. It takes what a person does as calls (choose a folder, show a place, pinch to 1.4, lift the fingers, come to the front), and gives what is on the screen as values that can be compared (`Screen.swift`): the sidebar, the grid with its sections, the menus, the texts.
- What is around the app comes in through `Surroundings`: the kind of device, the app's own folder, the system's saved access to folders, the cloud drive, the clock, and the locale. The app gives the real ones, and a test its own.
- **A view draws these values and hands over what a person does. It may not decide** which photos, places, numbers, or texts are there, in which order, size, or number of columns, what is hidden, what can be used now, when something is read, refreshed, or saved, or what is remembered. A view never calls the core and keeps nothing between two starts. When a view needs an `if` about a library, the answer belongs in the model.
- A view decides what only the system knows or only eyes can judge: fonts, distances outside the grid, animations, the system's sheets and pickers, which rows are built while one scrolls, and how a gesture is recognized.
- The app has one window: a `Window` on a Mac, and no second scene on an iPad. Several would need a model for each and one for what they share. The settings of a library are a sheet in it on every device.
- The acceptance tests call the model. What is left for eyes is a `(manual)` requirement with steps in `Tests/Manual`.
- The model's texts are in a String Catalog of its target, with the Traditional Chinese text as the key.

## Consequences

- Nearly every rule of the app is tested in seconds, without a device, also what happens between two moments, since a test holds the drive and the clock.
- The iPhone, the iPad, and the Mac have one set of decisions, and the kind of device is a value, so a test on a Mac covers all three.
- A view that forgets to draw a value, or draws it wrongly, passes every test. The manual steps cover this, and UI tests can come later beside them.
- The model is large, and its values are made again when a library changes. They have to stay cheap for 30,000 photos, and what changes with every movement of the fingers or every arrow key is a value of its own, apart from the photos.
