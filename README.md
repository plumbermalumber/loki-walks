# LOKI Walks (alpha 1)

Apple Watch + iPhone app that tracks a dog's walks, jogs, play and bathroom breaks.

## What's in alpha 1

**Apple Watch**
- One activity per screen. Turn the Digital Crown to move between Walk, Jog, Play and Bathroom.
- Walk and Jog track time and GPS distance. Play tracks time.
- Bathroom is a one-tap Pee or Poop log.
- Pause and resume. "Count for me too" saves the walk to your own Apple Health.
- Animated reward when a session unlocks a badge.

**iPhone**
- Today: minutes vs. goal, the week's chart and today's log. Tap + to add something you forgot to track.
- Catches walks and runs from Apple's Workout app and asks whether your dog came along.
- Rewards: streak and 6 badges.
- Dogs: profile and a size and age based goal suggestion.
- Vet: 7, 30 or 90 day PDF report you can send anywhere.

**Privacy:** everything stays on your iPhone and watch. No accounts, no servers, no analytics, no ads.

Not yet: partner sharing, packs, tracking from iPhone alone, multiple-page PDF, iCloud backup.

## Build it

You need a Mac with Xcode, an iPhone and an Apple Watch.

1. Install [Homebrew](https://brew.sh) if you don't have it, then XcodeGen:
   ```bash
   brew install xcodegen
   ```
2. In this folder, generate the Xcode project:
   ```bash
   xcodegen
   ```
3. Open `LOKI.xcodeproj`.
4. For both the **LOKI** and **LOKIWatch** targets, open Signing & Capabilities and pick your Team.
   If Xcode says the bundle ID is taken, change `com.plumbermalumber.lokiwalks` in `project.yml`
   (keep the watch one as the same ID plus `.watchkitapp`, and update `WKCompanionAppBundleIdentifier`), then run `xcodegen` again.
5. Plug in your iPhone, choose the **LOKI** scheme and your iPhone, and press Run. The watch app installs with it.

Run `xcodegen` again whenever files are added or `project.yml` changes.
