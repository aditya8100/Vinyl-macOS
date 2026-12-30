# Changelog

## [1.4] — 2026-12-29

- In-app updates via Sparkle: automatic checks plus “Check for Updates…” in
  the menu. This is the last version you have to fetch by hand.

## [1.2] — 2026-12-29

- Fixed Automation permission on signed builds: v1.1's hardened runtime was
  missing its entitlement, so macOS refused every request without ever
  showing the prompt. Permission now asks properly.
- Guided permission flow: the app explains before asking, the menu offers
  Connect and Reset & Ask Again, and the desktop note points at the right
  next step.

## [1.1] — 2026-12-29

- Signed with a Developer ID certificate and notarized: downloads open
  cleanly with no malware warning.
- New app icon, sharper README with a scene screenshot.
- License changed from MIT to All rights reserved (the app stays free to
  download and use).

## [1.0] — 2026-12-29

- First release: the Listening Room, After Hours, and Turntable scenes,
  live Spotify and Apple Music tracking, synced lyrics, and menu-bar
  controls.
