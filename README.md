# LOKI Walks (alpha 2)

Apple Watch + iPhone app that tracks a dog's walks, jogs, play and bathroom breaks.

## What's in it

**Apple Watch**
- One activity per screen. Turn the Digital Crown to move between Walk, Pee & Poop, Play and Jog.
- Walk and Jog track time and distance (HealthKit, with the watch's own GPS as a backup). Play tracks time.
- Bathroom is a one-tap Pee or Poop log.
- Live walk screen: three big round buttons for pee, poop and end.
- Summary has no text (words are saved for badges) and closes itself after 10 seconds, with a countdown around the screen edge. Tap anywhere to close sooner.
- Pause and resume. "Count for me too" saves the walk to your own Apple Health.
- If the app closes mid-walk, the walk is picked back up.
- Can be started from the iPhone ("Start on Apple Watch").
- Animated reward when a session unlocks a badge.

**iPhone**
- Start a walk, jog or play session on the iPhone alone, with GPS distance (alpha 2).
- Today: minutes vs. goal, the week's chart and today's log, in any order (arrows button, top right). Tap + to add something you forgot to track.
- Catches walks and runs from Apple's Workout app and asks whether your dog came along.
- Rewards: streak and 41 badges, including one-day-a-year special days and a birthday badge. Tap a badge for its own animation and a joke (or, if locked, how to earn it and a different joke).
- Dogs: photo, profile, health profile (conditions, allergies, medications, behavior, diet, microchip, vet), vaccines with reminders a week before they're due, goal suggestion by size and age, weight history. Weigh-ins also appear in Today's log.
- Lock screen and Dynamic Island timer while a walk runs on the iPhone.
- Floating tab bar with an "unfold" transition between screens.
- Vet: PDF report. Page 1 is the health profile and vaccines; then 7, 30, 90 day or 1 year activity, bathroom and weight.
- Settings (gear on the Dogs tab): miles or kilometers, your name on walks, gentle reminders, Apple Watch status.

**Privacy:** data stays on your devices and syncs to your own private iCloud, so a new iPhone gets it back. No LOKI accounts, no LOKI servers, no analytics, no ads. AI helpers are optional, off until you turn them on, and run only on the iPhone (Apple Intelligence).

**Household sharing:** partners, family or a dog walker share the same dogs. No accounts; every record is encrypted on the phone (AES-GCM 256) before it reaches the sync server (Supabase), and the key travels only inside the invite link. The format is plain JSON + standard AES-GCM so a future Android app can use it.

**Sitter passes:** lend one dog to a sitter who has LOKI until a set time (Share tab, Sitter). They see only that dog; what they log comes back to the owner; the dog leaves their phone when the pass ends. Needs `supabase/update-2-sitter-and-remove.sql` run once in Supabase (SQL Editor), which also lets the person who started a household remove someone.

**Server updates:** run each file in `supabase/` once, in order, in Supabase (SQL Editor). `update-3-hardening.sql` tightens server rules. `update-4-live.sql` turns on live household updates (changes show in seconds while LOKI is open, plus "heads out" notices); without it, phones still check every 30 to 90 seconds.

## Siri

Works on the watch and the iPhone, no setup needed:
- "Start a LOKI walk" / "Start a LOKI jog" / "Start a LOKI play session"
- "Log a LOKI poop" / "Log a LOKI pee" (mid-walk it counts for the dogs on the walk)
- No dog named? It uses the dogs from last time on the watch, or the dog showing in the app on the iPhone.
- "Walk Biscuit with LOKI" / "Take Biscuit for a walk with LOKI"
- "Log a poop for Biscuit in LOKI" / "Log a pee for Biscuit in LOKI"
- "Log a poop in LOKI" / "Log a pee in LOKI" (works mid-walk too)
- "End the walk in LOKI"

## Uploading to TestFlight

Raise `CURRENT_PROJECT_VERSION` in `project.yml` by 1 for every upload, run `xcodegen`, pick LOKI and Any iOS Device (arm64), then Product → Archive → Distribute App → TestFlight Internal Only.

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
   The team is already set in `project.yml`, so this is only needed if you use a different Apple account.
5. Plug in your iPhone, choose the **LOKI** scheme and your iPhone, and press Run.

Run `xcodegen` again whenever you pull new code.

## If the watch app won't install

The watch must be paired with the Mac in Xcode first. On watchOS 27 this is done directly between the watch and the Mac:

1. Turn off any VPN on the iPhone and Mac.
2. In Xcode, open the devices window (click the run destination at the top, then **Manage Devices…**), then **+ → Pair Nearby Device…** and leave it open.
3. On the watch: **Settings → Privacy & Security → Developer Mode**, turn it on, then open the paired devices option and wait for **Pair with [your Mac]**. Enter the code shown on the Mac.
4. Some people only got this working with the iPhone turned off during pairing.
5. If the iPhone and watch run a beta, use the matching Xcode beta.

## Setting up household sharing (once)

1. In Supabase, open your project, then **SQL Editor → New query**. Paste all of `supabase/schema.sql` and click **Run**.
2. **Authentication → Sign In / Providers**: turn on **Allow anonymous sign-ins**.
3. **Project Settings → API**: copy the **Project URL** and the **anon public** key into `iOS/Sync/SupabaseConfig.swift`.
