<img src="docs/logo.svg" width="128" alt="">

# Trackheart

Reads your pulse from one fingertip resting on a Force Touch trackpad.

Each heartbeat swells the fingertip slightly, which changes how much of it touches the trackpad.
Trackheart measures that contact area about 125 times a second and looks for a rhythm in it.

For curiosity, not for medical use.

Created by Omar Hamama, OmarHamamax@gmail.com. Website: https://trackheart.github.io

## Install

1. Download `Trackheart.dmg` from [Releases](../../releases), open it, and drag Trackheart to
   Applications.
2. Open it. Apple has not notarized the app, so macOS will block it the first time. Go to
   System Settings > Privacy & Security and click Open Anyway.

Needs macOS 15 and a Force Touch trackpad: the built-in one on a MacBook Air or MacBook Pro, or a
Magic Trackpad 2 or later. It has been tested on one Mac, an M1 Max MacBook Pro.

## Use it

Rest one fingertip on the trackpad as lightly as you can while it still touches, let your hand go
loose, and keep still. A reading takes 20 to 40 seconds, and moving starts it over.

The app follows your Mac's language: English, Arabic, French, Spanish, German or Turkish. To pick one
just for Trackheart, go to System Settings > General > Language & Region > Applications.

Once it has your heart rate, each beat plays a soft chord over a low double thump. The sound keeps the
measured rate, not the exact moment of each beat, which the signal is too faint to show. The speaker
button at the top right turns it off.

The History button, next to it, keeps your readings if you turn on saving. Each touch that gets
a number becomes one reading: its date, average heart rate and length. Export writes them to a CSV file
for Numbers or Excel.

If several people use the Mac, add each of them in the menu next to the History button, and pick your
name before taking a reading. Everyone has their own history and their own saving switch, which starts
off. The names only keep readings apart, they do not hide them: anyone using the same macOS account can
switch to any name. For private histories, use separate macOS accounts.

Nothing leaves your Mac. The app does not use the network. History is in
`~/Library/Application Support/Trackheart/history.json`, which only your account can read.

## Compared with a watch, a band and a chest strap

In an informal check by Omar Hamama, Trackheart showed the same heart rate as an Apple Watch, a WHOOP and a
heart rate monitor. It wasn't a study. The others also measure through the day and while you move, which
Trackheart can't do.

| | Trackheart | Apple Watch | WHOOP | Chest strap monitor |
|---|---|---|---|---|
| **What it senses** | Your fingertip swelling on the trackpad | Blood flow in your wrist, using light | Blood flow under the band, using light | Your heart's electrical signal |
| **What you wear** | Nothing | A watch | A band on your wrist or arm | A strap around your chest |
| **When it measures** | Only while your finger rests on the trackpad | Through the day and in workouts | Day and night | While you have it on, usually for a workout |
| **While you exercise** | No, you have to keep still | Yes | Yes | Yes, it's made for it |
| **Accuracy** | Same value as Apple Watch, WHOOP and a monitor in an informal check | Close to a chest strap in some exercises, less so in others [1] | Close to a chest strap at rest, less so in hard exercise [2] | The reference in both studies |
| **What you pay for** | Nothing, for noncommercial use | The watch, and it needs an iPhone | A membership | The strap |

Trackheart has no connection to Apple, WHOOP or Polar. Checked in December 2026 against the makers' own pages
([Apple](https://support.apple.com/en-us/120277),
[WHOOP](https://www.whoop.com/us/en/thelocker/a-look-behind-the-data-how-whoop-measures-heart-rate/),
[Polar](https://www.polar.com/us-en/sensors/h10-heart-rate-sensor)) and two studies that used a Polar H10
chest strap as the reference:

1. [Apple Watch Series 6 during resistance exercises](https://pubmed.ncbi.nlm.nih.gov/36803578/), 2022, 29 people.
2. [WHOOP 4.0 at rest and during exercise](https://pubmed.ncbi.nlm.nih.gov/41516615/), 2025, 28 people.

## Build it

Needs Xcode.

```bash
./build.sh && open build/Trackheart.app
```

```bash
./build.sh --dmg
```

Translations are in `Resources`, one folder per language. The icon is `Design/Trackheart.icon`, which
opens in Icon Composer. The installer window is in `Design/installer`.

The website has one page per language. Edit `Design/site/page.html` or `languages.json`, then run
`python3 Design/site/build.py`. It writes `docs`, which is what trackheart.github.io serves.

## How it works

1. **Read.** `Sources/CMultitouch` gets force, contact area and position from Apple's private
   MultitouchSupport framework. No permission prompt is needed, but the framework is undocumented:
   a macOS update could break it, and the App Store would not accept it.
2. **Pick the signal.** Contact area, not force. The force reading sticks until it has changed by
   about a gram, which hides the pulse and makes breathing look like one.
3. **Add up the beats.** Each beat is smaller than the sensor's jitter, so no single one can be seen.
   The spectrum of the last 40 seconds gathers them: a pulse shows up at the heart rate and at two
   and three times that rate.
4. **Decide.** Show a number only when it stands above what noise alone can do, and estimates agree
   for 3 seconds. Otherwise say so. In simulation, noise alone showed a number in 0 to 1.5% of
   one-minute sessions.

So far this has been tried on one person's finger. Across a 9-minute recording, most of it not used
for tuning, every number it showed stayed within a range of 10 BPM. That recording had no
reference heart rate to compare to. The informal check above was separate.

## Recordings

```bash
open -n build/Trackheart.app --args --record "$PWD/recordings/session.csv"
```

```bash
open -n build/Trackheart.app --args --replay "$PWD/recordings/session.csv"
```

`--record` saves everything the trackpad senses while the app is open, including where you touch.
The file stays on this Mac, and git ignores the folder. An existing file is overwritten.

A replay stays out of your own history. Add `--history <file>` to save its readings to a separate file.

## Tests

```bash
swift test -c release
```

The tests use a simulated finger (`Tests/PulseKitTests/SimulatedFinger.swift`) whose noise is matched
to a recording of a real one. Passing tests show the math works, not that it works on your finger.

## License

Free to use, change and share for noncommercial purposes, under the
[PolyForm Noncommercial License 1.0.0](LICENSE). Commercial use needs separate permission from
Omar Hamama: OmarHamamax@gmail.com
