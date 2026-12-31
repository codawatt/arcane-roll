<p align="center">
  <img src="docs/media/banner.jpg" alt="Arcane Roll: a D20 showing 20 in rainbow light, sparkles flying out from behind it, and the other six kinds of dice">
</p>

<p align="center">
  <b>Seven kinds of dice, carved from runic stone with a core of molten gold.</b><br>
  Tap, or shake your phone. Free, no ads, no account, no internet, not a single permission.
</p>

<p align="center">
  <b><a href="https://github.com/codawatt/arcane-roll/releases/latest">Download for Android</a></b><br>
  Plain edition, Android 7 or newer
</p>

| Choose and roll | The best roll | The worst roll |
| :---: | :---: | :---: |
| <img src="docs/media/roll.webp" width="270" alt="Choosing two dice for a D100, unlocking, rolling an 87"> | <img src="docs/media/highest.webp" width="270" alt="A 20 on the D20: the die jumps forward in rainbow light, sparkles form a galaxy"> | <img src="docs/media/lowest.webp" width="270" alt="A 1 on the D6: the die drops, stumbles and hangs its head"> |

**The pictures show the full version with its carved stone dice, which is not out yet. The download and this repository have plain dice instead:** same rules, same numbers, same animations.

## What is in it

- **D4, D6, D8, D10, D12, D20 and D100**, the last one with two dice for tens and ones.
- **Roll with your hand.** Shake the phone to throw, twist it like a key to unlock and to roll again. How hard you shake and which way you turn shapes the throw, never the result.
- **Fair.** The number is drawn first, every one with the same chance. The die then lands on it.
- **No squinting.** The result turns to face you and lights up, all other numbers fade.
- **A 20 feels like a 20, and a 1 like a 1.** The highest roll of every die gets rainbow light and sparkles in one of three patterns. The lowest gets a deep thud and a die that hangs its head.
- **Your colors** for the background, the stars and the buttons.

<p align="center">
  <img src="docs/media/1-customize.jpg" width="19%" alt="Customize: colors, sound and gestures">
  <img src="docs/media/2-d4.jpg" width="19%" alt="A 3 at the upper corner of the D4">
  <img src="docs/media/3-d20.jpg" width="19%" alt="A 20 on the D20, sparkles in the shape of a star">
  <img src="docs/media/4-d100.jpg" width="19%" alt="80 and 7 make 87 on the D100">
  <img src="docs/media/5-d12.jpg" width="19%" alt="A 9 on the D12, with green and gold as colors">
</p>

## Try it on your computer

It needs the [Godot 4.8](https://godotengine.org) editor and nothing else:

```bash
export GODOT=/path/to/godot
./play.sh              # play in a window, with buttons instead of gestures
tests/run_tests.sh     # automatic tests, about 10 seconds
```

## How a roll works

1. `RollResolver` decides the number first, evenly random. Shaking and animation cannot change it.
2. The dice tumble and land with that number **on top**, like real dice.
3. The app reads the numbers back from how the dice lie and compares them with step 1.
4. The dice turn until the result looks straight into the camera, upright. The figure appears, light runs over the face, its runes stay lit and all other numbers fade.

Two results get a show of their own, for every kind of dice:

- **The highest** (20 on a D20, 100 on a D100): the die jumps toward the player, a rainbow crosses the face twice, and sparkles fly out from behind it as a galaxy, a star or a flower.
- **The lowest** (always 1): the die drops with a deep thud, stumbles, hangs its head and pulls itself together.

Both only move the visible model (`die_model.gd`). The die itself, from which the number is read, stands still.

Three dice have rules of their own:

- **D4:** it has no face on top. The number at the upper corner counts, and it stands upright on all three sides. So the corner leans toward the player and only its runes stay lit, not the whole face.
- **D10:** says 10 where other dice say 0.
- **D100:** two dice, tens and ones. 00 and 0 together are 100. It is still one draw from 1 to 100.

How each die shows its result is in its table (`.tres`, next to the model): `show_turn` (degrees away from straight, only for D4 and D6, which would look flat otherwise) and `show_move` (right, up, toward the camera).

## Where things are

| Folder | What |
| --- | --- |
| `scenes/main` | Root: camera, light, background, changing screens, Android Back |
| `scenes/menu` | Menu, Customize, Credits |
| `scenes/roll` | Roll screen, lock, deciding the result, phone sensors |
| `scenes/die` | `die` (one die and its movements), `dice_tray` (the dice in play), `dice_kind` (which kinds there are), `sparkles`, shaders |
| `assets/dice_plain` | The plain dice: models, textures and number tables. Written by a program, not by hand. If `assets/dice` exists, the app takes the dice from there |
| `assets/app_icon` | The app icon in the sizes Android and Google Play want |
| `ui` | Theme, accent color, buttons, the animated phone (`phone_gesture.gd`) |
| `assets/icons` | Own icons: 96 x 96 grid, white strokes 7 wide, round ends. The theme colors them |
| `autoload` | Saved settings, sounds |
| `docs/media` | Banner, films and screenshots, all taken in the app itself. Shoot them again when the look changes |
| `tests` | Automatic tests, and scenes to try things by hand. Not part of the exported app |

## Make an APK

```bash
./release.sh           # a signed APK for Android, about 15 seconds
```

It needs Godot's export templates and the Android SDK. The script exports a private copy, then Android's own `apksigner` asks for the password of your key in the terminal. The script checks the signature, and that the key is the same as last time: Android refuses updates from another key. The APK lands in `builds/android`.

`./release.sh --plain` makes the version for the releases page: only plain dice, with its own name and ID, so that it can be installed beside the full version.

Your own key: `./release.sh /path/to/my.keystore`, with `KEY_ALIAS=name` if its alias is not `arcaneroll`.

To make a key (it asks for a new password, twice; keep key and password in a safe place, because without them the app can never be updated):

```bash
(umask 077; keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 4096 -validity 10000 \
	-alias arcaneroll -dname "CN=your name" -keystore /path/to/my.keystore)
```

Signing from Godot's export window fails with some passwords, see `docs/bugs/bug-report-c-2-2.md`.

## License

The source is here to read, build and change **for yourself**, or to propose a contribution. Passing it on, selling it or putting it in an app store is not allowed. The full terms are in `LICENSE`.

The carved dice are only in the full version. The font, the sounds and the engine keep their own terms: `THIRD_PARTY_NOTICES.md`.
