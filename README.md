# Whack-a-Hamster

<!-- Project metadata: read by the project tools, hidden when the README is rendered.
**Keywords:** Whack-a-Hamster, whack-a-mole, hamster game, possum mode, web version, MX Creative Keypad, MX Creative Console, Logitech, LCD keys, macOS app, Swift, HID++, notarised, Homebrew cask, story film, phone game, open source
**Status:** Active
**Start Date:** 2026-12-28
**Last Updated:** 2026-12-31
**Repository:** https://github.com/andybateman/whack-a-hamster
-->

A small Mac app that plays whack-a-mole on the screen keys of the Logitech MX Creative Keypad, starring hamsters.

## Why

Nine little screens you can hit. It would have been rude not to.

## Status

Released, signed and notarised, on GitHub and Homebrew. The version is in `VERSION`. Possum mode and the web version haven't been played on the real keypad or a real phone (as at 2026-12-31). Open items: [HANDOVER.md](HANDOVER.md).

## Where things live

- [.github/README.md](.github/README.md): the guide, which is what GitHub shows
- `Sources/`: `OpenKeypad` talks to the keypad, `Hamsters` is the game and `WhackAHamster` is the window
- `web/index.html`: the phone version, one self-contained file, live at https://www.andybateman.com/hamster/ (copy it to `hamster/index.html` in the site repository, which also holds the story film it shows, `story.mp4` and `story.jpg`)
- `build.sh`: tests, builds, signs and notarises
- [CHANGELOG.md](CHANGELOG.md): history
