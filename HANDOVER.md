# Handover: Whack-a-Hamster

Open items (as at 2026-12-31). The version is in `VERSION`.

## Waiting on Andy

1. **Play possum mode on the real keypad.** It passes its tests and the pictures look right, but nobody has played a game of it on the panel. The 1.1.0 release notes say so.
2. **Try the web version on a real phone.** It's only been run in Chrome at phone size. Check the sound (on an iPhone the silent switch mutes it), the Share button and that the screen stays on.
3. **Listen to it.** The web game's tune and effects and the story film's new sounds were written without anyone hearing them.

## Worth knowing

- The rules and the drawings are in Swift (`Sources/Hamsters`) and again in JavaScript (`web/index.html`). A change to either goes in both.
- The web crowds arrive sooner than the keypad's on purpose, so the two best scores don't compare.
- Build a release with `OUT=` pointing outside this folder. It's synced and codesign refuses the app as "detritus" when it's built here. The comment at the top of `build.sh` has the details.
- A release has three parts: the tag and GitHub release, the zip and the cask in `andybateman/homebrew-tap` (`Casks/whack-a-hamster.rb`: version and sha256).
- The site's copy of the page (`hamster/index.html`) is a copy of `web/index.html`. Edit it here and copy it over. The story film (`story.mp4`, `story.jpg`) is only in the site repository.
- The story film's scripts and frames are in `~/Library/Caches/open-creative-keypad/video`. That's a cache folder, so they could be cleared. Moving them into the keypad project hasn't been decided.
- The keypad project's own older copy of the game (`Sources/keypad-game`, one folder up) has no possum mode.
