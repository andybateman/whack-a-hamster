<p align="center"><img src="../docs/icon.png" width="160" alt="A cartoon hamster looking out of his burrow"></p>

# Whack-a-Hamster

Whack-a-mole for the nine screen keys of the Logitech MX Creative Keypad, starring hamsters. The moles were on a break.

It's a small Mac app. The game plays on the keypad itself, so you hit real buttons with real hamsters on them (the buttons are real, the hamsters are drawn).

<p align="center"><img src="../docs/panel.jpg" width="420" alt="The keypad showing the end of a game: score 144, a new best, with a hamster dancing"></p>

![The game's screens: hamsters and bunnies in play, then the title screen in Light, Random and Dark](../docs/screens.png)

## No keypad? Play it on your phone

There's a web version at [andybateman.com/hamster](https://www.andybateman.com/hamster/): the same rules and the same drawings, with the nine keys on your screen. Add `?possums` to the address to open it in possum mode. The crowds arrive sooner there than on the keypad (two at 5 points, three at 15, four at 30), so the two best scores don't compare. On a computer the keys Q W E, A S D and Z X C are the nine buttons. It has the tune from the keypad's story video and a noise for every way a hamster can have a bad day.

## What you need

- The keypad half of a Logitech **MX Creative Console**, plugged in by USB. The dial isn't used.
- A Mac with macOS 13 or later, Apple or Intel.

I've only been able to test it on one keypad (firmware 66.00.0017) and one Apple Mac on macOS 27. If yours behaves differently, please open an issue.

## Getting it

With [Homebrew](https://brew.sh):

```sh
brew install --cask andybateman/tap/whack-a-hamster
```

Or download the zip from the [latest release](https://github.com/andybateman/whack-a-hamster/releases/latest), unzip it and drag Whack-a-Hamster to your Applications folder. Apple has checked it for malware (they call it notarising), so it opens without a fuss.

## Playing

1. Open the app. The game appears on the keypad.
2. Press any picture button apart from Possums, Light, Random, Dark and Best.
3. Hit the hamsters before they hide. Letting one get away or hitting an empty burrow costs a life. You have three.
4. **Don't hit the bunny.** She costs a life too. Past 100 points she may be wearing a hamster onesie, so check for ears.

It starts gently and gets very hard by 200.

### Possum mode

Press **Possums** on the title screen and every hamster becomes a possum in a green water tank. The button turns gold when they're in and it's remembered for next time. The rules and the best score are the same. The bunny stays a bunny, though past 100 her onesie is a possum one.

It's there for the New Zealanders, where possums are a pest and whacking them is close to a civic duty. The tank is from life: one turned up in ours.

![Possum mode: possums and bunnies in water tanks, then the title screen with Possums switched on](../docs/possums.png)

| Button | Title screen | In a game | Last screen |
|---|---|---|---|
| Left page button | Previous look, hold to quit | Quit | Quit |
| Right page button | Next look | Stop and see the score | Back to the title |
| Possums | Hamsters or possums | | |
| Best score | Hold to reset | | Hold to reset |

Reaction times run from the keypad accepting the hamster's picture to your press reaching the Mac. Any delay inside the keypad itself is included, as I can't measure it.

## Logi Options+

Leave it running if you like. The game borrows the keypad while it's open and gives it back when you quit. Your mouse carries on as normal.

The hamsters stop dancing after 30 seconds without a press, to save power. They start again at the next one.

If macOS asks for Input Monitoring, that's so the app can read the keypad's buttons. It doesn't read your keyboard.

If the app says something else has the keypad, quit that app and the game takes over by itself.

## Building it yourself

You need Xcode or its command line tools.

```sh
./build.sh
open build/Whack-a-Hamster.app
```

The code comes in three parts: `OpenKeypad` talks to the keypad, `Hamsters` is the game and every hamster in it (they're drawn in code) and `WhackAHamster` is the app's window. `web/index.html` is the phone version, one file with no build step: the rules and drawings again in JavaScript, so a change to either wants making in both.

## Privacy

It doesn't use the network. It keeps three small files, your best score, your chosen look and whether the possums are in, in `~/Library/Application Support/Whack-a-Hamster`.

## Thanks

To Julusian for [node-logitech-mx-creative-console](https://github.com/Julusian/node-logitech-mx-creative-console), whose code taught me how the keypad talks. None of it is copied here.

This is an unofficial project. Logitech didn't make it, doesn't support it and hasn't approved it. Logitech, MX and Logi Options+ are its trademarks.

[MIT licence](../LICENSE). No hamsters were harmed, only mildly inconvenienced.
