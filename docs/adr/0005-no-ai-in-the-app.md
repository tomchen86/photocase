# ADR-0005: The app has no AI; the user's agent organizes through the tool

- Date: 2026-12-01
- Status: Accepted

## Context

Looking at new photos and deciding their tags, titles, and folders is work for an AI model. Building a model into the app means the app pays for a service or asks users for a key, and it ties the app to one provider. The users this app is for already have an agent of their own.

## Decision

- The app calls no AI service.
- The user's own agent organizes photos through the command-line tool. The steps it follows are packaged as an agent skill.
- An organizing run shows what it would change before it changes anything, and logs what it changed so the run can be undone.
- The skill tells the agent never to name a person from their face. Names come only from the user.

## Consequences

- The app costs nothing to run, and no photo leaves the device because of the app.
- Organizing with an agent needs a Mac and an agent. On iPhone and iPad, photos are organized by hand.
- How well photos are organized depends on the user's agent, not on the app.
- A wrong run by an agent can be undone as a whole.
