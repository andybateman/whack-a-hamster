# Whack-a-Hamster

<!-- Project metadata: read by the project tools, hidden when the README is rendered.
**Keywords:** Whack-a-Hamster, whack-a-mole, hamster game, MX Creative Keypad, MX Creative Console, Logitech, LCD keys, macOS app, Swift, HID++, notarised, open source
**Status:** Active
**Start Date:** 2026-12-28
**Last Updated:** 2026-12-28
**Repository:** https://github.com/andybateman/whack-a-hamster
-->

A small Mac app that plays whack-a-mole on the screen keys of the Logitech MX Creative Keypad, starring hamsters.

## Why

Nine little screens you can hit. It would have been rude not to.

## Status

Released, signed and notarised. The version is in `VERSION`. Tested on one keypad and one Apple Mac (as at 2026-12-28).

## Where things live

- [.github/README.md](.github/README.md): the guide, which is what GitHub shows
- `Sources/`: `OpenKeypad` talks to the keypad, `Hamsters` is the game and `WhackAHamster` is the window
- `build.sh`: tests, builds, signs and notarises
- [CHANGELOG.md](CHANGELOG.md): history
