# Herbal Tracker+

A private, offline Flutter app for tracking daily herbal supplement doses. Android first,
with light and dark themes. All data stays on the device — no account, no network, no
analytics.

- **Package**: `org.kratomtracker.plus`
- **Current release**: 2.22.1+34 (`pubspec.yaml`, mirrored in
  `lib/constants/app_version.dart` and enforced by `test/app_version_test.dart`)
- **Flutter**: 3.44.x stable, Dart SDK `^3.5.4`
- **Min Android**: API 24 (7.0)
- **Last GitHub release**: [v2.18.1](https://github.com/BareTread/KratomTracker/releases/tag/v2.18.1)

## What it does

- **Doses** — log from one sheet: a strain ledger showing when each was last taken and
  its 30-day grams, over pinned amount, date and time controls; or repeat the last dose.
  Timestamps are editable; one-tap logs and deletes offer Undo.
- **The day view** — the home screen is a horizontal pager of days. Each day draws a
  botanical "vine": a painted stem with one leaf mark per dose, and a live dashed tail
  running from the last dose down to a NOW node so elapsed time is readable at a glance.
- **Strains** — around thirty, each with its own colour and leaf shape. Stock tracking.
- **Stats & reports** — your ordinary level and when it last changed, today against
  ordinary days, a 30-day herbarium, the whole log on one plate, per-strain breakdowns,
  CSV and JSON export, and JSON import.

## 2.22.1

- When logging resumes after a long break, the vine draws the first two weeks back as a
  dotted guess without a figure. The figure of a level that ended stays over its own days.
- "Nothing logged since" adds the year when that is most of a year ago.
- Strains says "none in 30d" where it said "none this month".
- Unused code and an unused icon font are gone.

## 2.22.0

- Stats is rebuilt around one question: what is ordinary for you, and has it moved? The
  first line says it ("Four doses a day, since late July") and a vine draws the whole
  log, with a leaf where the level changed. Touch it to read any stretch.
- A change is shown by part of the day, before and since. A smaller or bigger usual dose
  is named too, even when the number of doses stays the same.
- Today is compared with the same time on up to 28 earlier days, never with a full day.
- 90d and All draw every dose at its time of day, so habits show as columns.
- Three or more empty days are a break in the log: left out of averages, drawn as
  dashes where they are wide enough to see.
  Empty days say "nothing logged", not "rest day".
- Gone: percentages of drift, streaks, weekday rhythm, and colours for up and down.

## 2.21.0

- Switching tabs is immediate and each tab keeps its place, range and scroll position.
- Swiping between days no longer builds a day mid-swipe: its neighbours are ready first.
- The keyboard moves only the log sheet. The screen behind it stays still.
- The vine is one continuous curve whose colour runs from strain to strain.
- The + menu leaves as smoothly as it arrives, over a plain dim instead of a blur.
- The month title sits at the left edge and stays put when Today appears. The month
  picker keeps one height and starts its weeks on Monday, like the week strip.
- Empty days, and logging before any strain exists, have proper layouts.
- Status bar icons follow the app theme. One light haptic per change of day, tab or range.

## 2.20.0

- Home shows today's doses on a 24-hour scale when space allows. A note mark
  beside a strain code means you can tap the entry to read the note.
- Log dose has aligned columns, a check on the selected strain and a two-line
  layout on narrow screens. Editing the amount updates the Log label directly.
- Tap a sprig in Stats to see that day's entries, notes and total. The Strains
  index plots daily grams for the last 30 days on a common scale, today at right.
- Both themes have stronger contrast for strain codes and primary buttons.
  Manage separates Clear all data from the backup actions.
- Home and Stats share an in-memory index of entries by local day. Storage and
  backup formats are unchanged.

## 2.19.0

- The log sheet is rebuilt for fewer taps. Only the strain list scrolls; amount, date,
  time and Log stay pinned below it.
- Strains are a vertical ledger again, each row showing when it was last taken and its
  grams over 30 days. Strains taken this month come first, most rested on top, then
  "Not taken in 30 days". Out-of-stock strains sit behind an Out tab.
- Date and time are separate controls, plus Now, −30m and −1h. A time that has not come
  yet today goes on yesterday, and the sheet and Undo bar say so. A past Home day keeps
  its date and asks for the time.
- The + button no longer guesses a strain; a strain's own "Log a dose" still preselects
  it. The amount fills from that strain's last dose; the recent-amount chips are gone.

## 2.18.1

- Undo confirmations (log, log again, delete) dismiss themselves after 4 seconds; a new
  one replaces the last instead of queueing. Delete from the dose sheet always offers Undo.
- Restore rejects a backup whose every record is unreadable instead of wiping the log. A
  corrupt stored daily limit (NaN) no longer breaks saving and backup.
- A notes-only dose edit keeps the stored amount (2.347g no longer becomes 2.35g).
- Calendar taps select the right day west of UTC; a strain's "Log a dose" logs today;
  double-tapping "Add strain" creates one strain.
- Backup and CSV share messages no longer claim a file was saved. The load warning is a
  banner with Dismiss and Open.
- Stats: the All-range drift headline names its 6-month window; median labels and
  Report amounts use the same rounding as Home. Strain details show local dates.
- Layout holds at system font sizes up to 2x. MaterialApp no longer rebuilds on every
  dose and day swipe.

## 2.18.0

- One-sheet dose logging preselects the top in-stock suggestion and its last amount;
  repeat the last dose from the FAB menu. One-tap logs and deletes offer Undo.
- Day-sprig glyphs show doses in the Stats 30-day herbarium and Home week strip.
- Strains, Stats, Manage, Report and sheets are redesigned. Appearance follows System,
  Light or Dark; the bottom navigation uses an active dot instead of the Material pill.
- Restore keeps doses with missing strains under out-of-stock placeholders. Replace import
  requires explicit strain and dosage lists. Damaged rows no longer hide other history;
  Manage shows load warnings.
- Removed unused reminder, notification and tolerance settings. Storage remains the
  per-key journal; batching commits is deferred.

## Layout

```
lib/
├── constants/      app_version.dart (kept in sync with pubspec)
├── domain/         habit_service (levels, breaks, today's pace), analytics, date maths,
│                   strain usage rollups
├── models/         Dosage, Strain, Settings (+ _coerce.dart for tolerant parsing)
├── providers/      KratomProvider (all state), ThemeProvider (builds both themes)
├── theme/          app_theme.dart: AppColors (light + dark), AppType, AppMotion
├── screens/
│   ├── home/       day card, dosage list, calendar strip, FAB menu, empty state
│   ├── stats/      one file per section; the readings are worded in stats_words.dart
│   └── *.dart      manage, strains, stats, report, privacy, terms
└── widgets/        forms and sheets, plus the two painters below
```

Two files carry the visual identity and deserve care:

- `lib/widgets/vine_painter.dart` — `VineGeometry` (where the stem sits relative to the
  marks), `VineRhythm` (adaptive vertical spacing, computed per layout from the viewport
  height and the dose count), and the stem painters.
- `lib/widgets/strain_mark.dart` — `LeafMarkPainter`, which draws every strain's leaf
  shape at one shared optical weight.

### Design law

Rules the UI does not break:

1. **Cyan means now or act.** Nothing decorative is cyan.
2. **Strain colour means identity.** Use it on the strain mark and code only.
3. **Everything else is warm ink/paper neutrals** (`AppColors`, dark and light). Take colours
   from `context.c`; do not hard-code.
4. **Two typefaces, bundled in `assets/fonts`:** Hanken Grotesk (`AppType.sans`) for UI,
   Instrument Serif (`AppType.display`) for figures, screen titles and the sentence that
   opens each Stats section. No tracked-caps section labels; labels are sentence-case grey.
   `CustomPainter` text does not inherit the theme font; set `fontFamily` explicitly.
5. **Show the exception, not the default.**

### Home screen hierarchy

Decided with the user; do not drift back:

- **The strain code is the headline of a dose row** (26px, bold, in the strain's colour).
  Amount and full name are small supporting text under it. Amounts barely change between
  doses; the strain is what the eye reads the day by. Never lead with the full name or amount.
- **Nothing is pinned to a row's right edge.** The FAB sits over the last row of a full day
  and covered right-aligned amounts.
- **Headline figure is state-dependent and modest (30px):** today = time since last dose
  (the most important number), past day = that day's total.
- **Strain colour is clamped for legibility** with `legibleStrainColor` for marks and
  `strainTextColor` for codes. Text keeps its hue and targets 4.5:1 on journal surfaces.
- **Motion:** each day page plays one staggered reveal (`_Entrance`, one controller per
  page), not on every dose edit. After a log, the new row's strain mark settles once;
  motion honours `AppMotion.reduced`.
- Gram-leaves on dose rows were tried behind the text and then under it; both were
  rejected as clutter. Do not re-add them.
- Under a minute since the last dose the header reads `0m` and the live gap is silent;
  gap labels start at 1m. The word "now" appears only at the NOW tip.
- The week strip shows micro-sprigs instead of presence dots. Tap the FAB for the log
  sheet; long-press for Add strain, Log dose and repeat last dose. Back closes the menu.
  Picking a strain fills its last amount, and Log names both; one-tap logs and deletes
  offer Undo for 4 seconds.

### What Stats may say

Stats is a mirror, not a coach. The rules in `lib/domain/habit_service.dart` were tested
on simulated logs and one real one; loosen them only with new evidence.

- State what the log holds, in the same words and ink for a rise and a fall. No advice,
  prediction, streak, score or praise.
- Today is unfinished: compare it only with the same time on other days. Nothing logged
  yet is never "behind".
- An empty day is "nothing logged". Three in a row are a break: out of every average, and
  no change is dated inside one unless the days around it say so.
- A level needs two weeks of days, counted afresh after a long break. A change within a
  run needs three weeks and a step of 0.4 doses a day. Its date is "late July", never a
  day.
- Tried and cut because the evidence did not hold: heavier-day analysis, overnight-gap
  changes, weekday patterns, drift percentages.

In the Stats 30-day herbarium, each stem runs midnight to midnight. Each leaf is a dose
at its time, with length in grams on a shared scale and colour by strain; a bud marks a
day with nothing logged. The heaviest day shows its total. The week strip uses the same encoding with a
scale shared across that week.

## Build

```bash
flutter pub get
flutter test
flutter analyze
flutter run                         # debug — NOT representative of animation smoothness
flutter build apk --release --split-per-abi   # the only APK form that installs; see below
flutter build appbundle --release
# Screenshots without a device (the Linux desktop build is not possible here):
flutter test test/tools/design_shots_test.dart --dart-define=SHOTS_DIR=/abs/dir
flutter test test/tools/home_shots_test.dart --dart-define=SHOTS_DIR=/abs/dir
flutter test test/tools/sprig_shots_test.dart --dart-define=SHOTS_DIR=/abs/dir
flutter test test/tools/render_stats_test.dart --dart-define=SHOTS_DIR=/abs/dir  # whole Stats pages
#   -> <dir>/<dark|light>_<home|home_past|home2|strains|stats|manage|adddose>.png
```

Concurrent Flutter runs on this machine should use `flock /tmp/kt-flutter.lock flutter ...`
to serialize access.

Screenshots show layout and colour only; animation feel needs a device. Any visible change
needs a version bump in both `pubspec.yaml` and `lib/constants/app_version.dart`.

### Release signing

Release builds need `android/key.properties`, which is gitignored and must never be
committed. Copy `android/key.properties.example` and fill it in; the keystore itself lives
outside the repo. Without it, `flutter build apk --release` fails with an explicit message
rather than silently producing an unsigned or debug-signed APK.

The only update-capable signing key is
`~/.android-keystores/kratomtracker-plus.jks`; keep its off-machine backup. The local
`android/key.properties` points to it. Losing the key means future builds cannot upgrade
the installed Plus app.

**Install gotcha:** a phone running a split build rejects the universal `app-release.apk`
as "app not installed as it appears to be invalid" (versionCode downgrade, see the ABI
offsets in the polish notes below). Always install `app-arm64-v8a-release.apk`, and bump the
`+N` build number for every build you hand over.

Verify what you actually built, independently of the build's exit code. The APK must report
package `org.kratomtracker.plus`, the intended version/code (arm64 = 2000 + `N`), and
signing certificate SHA-256
`d6febe8e8dea5ae5d483c2145095e2ea04958353e68743be195deab55439180c`:

```bash
apk=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
bt=~/dev-sdks/android/build-tools/35.0.0
$bt/apksigner verify --print-certs $apk | grep SHA-256
$bt/aapt2 dump badging $apk | head -1     # package, versionCode, versionName
jarsigner -verify build/app/outputs/bundle/release/app-release.aab
```

GitHub currently has no signing secrets. Actions therefore builds and labels a
`*-unsigned-debugkey.apk` verification artifact; it is **not** a distributable release and
the workflow cannot attach it to a GitHub Release. Build signed APK/AAB files locally,
verify them as above, tag the exact `main` commit, and upload both manually:

```bash
git tag -a vX.Y.Z -m "Herbal Tracker+ vX.Y.Z"
git push origin vX.Y.Z
gh release create vX.Y.Z HerbalTrackerPlus-X.Y.Z.apk HerbalTrackerPlus-X.Y.Z.aab \
  --title "Herbal Tracker+ vX.Y.Z" --verify-tag --notes-file RELEASE_NOTES_FILE
```

Do not publish until `flutter analyze`, the full test suite, the signed local builds, and
both the `main` and tag Actions runs pass. Test the APK by installing it over the previous
Plus release without uninstalling, confirming that its data remains intact.

## Legacy 1.0 migration

The original app and Plus are deliberately separate Android apps:

- Original 1.0: `org.kratomtracker.app`, preserved on branch `legacy-1.0`
- Herbal Tracker+ 2.x: `org.kratomtracker.plus`, released from `main`

Installing Plus does not replace or delete 1.0. Export from 1.0, import into Plus, verify
the dose count and date range, then manually uninstall 1.0. Never change either application
ID to make them overwrite each other.

## Audit state at v2.16.1

The August 2026 audit re-derived the analytics calculations and found no arithmetic defect.
It fixed calendar/DST indexing, local display of imported UTC timestamps, the Android CI
Jetifier heap failure, Flutter API deprecations, and remaining public-facing old names.

Recovery-hardening items still open:

1. Reject or bound malformed timestamps on import. Stats already leaves out days that have not come.
2. Review batching storage commits separately; the shipped per-key journal remains in use.
3. Replace the iOS bundle ID placeholder before an iOS release.

Damaged rows are isolated and raw damaged strings are copied to additive quarantine keys
before overwrite; quarantine is evidence for manual recovery, not an automatic restore
source. Load and import warnings reflect current evidence, not old quarantine entries.
Replace import requires both explicit lists (empty lists are allowed); historical bare dose
lists can be merged. Backup format remains version 1. Old reminder and tolerance fields
are accepted and ignored.

## Polish pass — 2026-08-15 (post-v2.16.2)

A second-opinion review of the phone diagnostic plus the full codebase produced five
changes; everything else on the idea list was deliberately left alone (reasoning and
corrections to the review itself are appended in `improvement-ideas-2026-08-15.md`).

1. **Undo on dose delete** (`home_dose_actions.dart`). The confirm dialog is gone;
   deleting is one tap and the "Dose deleted" snackbar carries an Undo action that
   re-adds the dose at its original timestamp (fresh ID — nothing keys on dose IDs;
   guarded for the strain-also-deleted case). A wrong-row delete now costs one tap
   back instead of a modal on every delete.
2. **Strain-edit sheet blur removed** (`strains_screen.dart`). The sheet ran a
   full-surface `BackdropFilter` at sigma 5 behind an ~85%-opaque container for the
   whole edit session — GPU cost, no design value. Now an opaque surface matching
   the strain-options sheet in the same file. Also deleted
   `lib/services/mobile_backup_service.dart` and `web_backup_service.dart`
   (`BackupFileService`, imported nowhere; Manage backs up inline).
3. **Live-tail dash caching** (`vine_painter.dart`, `home_dosage_list.dart`). The
   dash pattern repeats every 2+7=9px and the tail drifts 36px/2.8s ≈ 0.2px per
   vsync at 120Hz, so the phase is quantized to whole pixels: at most 9 cached
   dashed paths per geometry (24 growth steps for the sprout, deterministic per
   loop) instead of `computeMetrics`/`extractPath` on every vsync of an infinitely
   repeating animation. Quantized offsets also flow into `shouldRepaint`, so frames
   between phase steps skip the raster entirely — ~13 repaints/s instead of ~120 on
   a dosed today. The sprout keeps full phase resolution for smooth growth.
4. **Dark cold start** (`android/.../res/values*/styles.xml`, `launch_background.xml`,
   `colors.xml`). Launch and normal windows were pinned to the dark scaffold colour
   `#090B0C`, with `windowSplashScreenBackground` set for Android 12+; appearance now
   also supports System and Light.
5. **Split-per-ABI release APK** (`.github/workflows/main.yml`). `--split-per-abi`;
   arm64 keeps the plain `kratom-tracker-vX-release.apk` name (phone install and
   GitHub Release attachment unchanged); armeabi-v7a and x86_64 ride along as
   renamed workflow artifacts. Roughly a quarter of the previous download size.
   Note: split builds offset each APK's versionCode (arm32 +1000, arm64 +2000,
   x64 +4000 over the pubspec base), so the arm64 2.16.2 build installs as
   **2021**. Keep distributing split APKs from here on; a future universal APK
   would need a base code above the highest installed split code or Android
   rejects it as a downgrade.

Not done at the time: the day-indexed dose map, incremental persistence, stats isolate,
`performanceMode` Manage toggle, and system-follow theme mode. System appearance was
added in 2.18.0.

### On-device check (2026-08-15, OnePlus 12, after the polish pass)

`top` delta windows over ADB, per-core convention (100% = one core), same
trickle-charging USB condition as the diagnostic report:

- Idle on Home **today**, live tail animating at 120Hz: **~24% of one core**
  (≈3% of total device capacity).
- Flinging through past days (page movement verified by screenshot): **~13% of
  one core** — past days have no live tail, so flinging costs less than the
  animated today page.
- Static past-day page: **0% CPU, 14 minor faults** — fully static, as designed.

No A/B against the old build was possible on the daily phone (the tagged fat APK
is a versionCode downgrade and uninstalling would wipe data), so the comparison
baseline is the diagnostic report's single old-build window: 28% of total capacity
(~2.2 cores) during interaction. The new build's worst sustained app-process figure
is ~0.24 core. The residual on today is the two tickers still scheduling a frame
per vsync to advance the quantized dash phase; paint and raster are skipped between
phase steps. If that residual ever matters, halving the tail's tick rate or pausing
it under covering sheets is the next lever — not needed now.

## Performance notes

The home screen paints continuously (the live dashed tail animates on a 2.8s loop), so it is
the first place to look if frames drop. The animation architecture was audited before 2.16.1
and is sound — record this so it is not re-litigated:

- The live tail has its own `RepaintBoundary` and ticker (`_LiveTail` in
  `home_dosage_list.dart`), so it does **not** repaint the static vine or the leaf marks.
- Offscreen tickers already stop: `TickerMode` is off for hidden tabs and hidden days.
- `ListView.builder` wraps each row in a `RepaintBoundary` itself (framework default,
  `addRepaintBoundaries: true`). Do not add another by hand; grepping this repo for
  `RepaintBoundary` will not show it.
- Vine painter `shouldRepaint` compares primitives, and `VineRhythm.compute` runs inside
  `LayoutBuilder` — per layout, not per frame.
- Day swipes are smooth because `home_screen.dart` drives the focused day through a
  `ValueNotifier` and defers the provider commit to `ScrollEndNotification`, with each page
  in its own `RepaintBoundary`.
- The days either side of the current one are kept built. `PageView` has a one-pixel cache
  extent for this; a whole page of it would build the day after next mid-swipe.
- Tabs stay mounted once visited. `WhenVisible` stops a hidden tab rebuilding, and it
  catches up when shown. Screens select `KratomProvider.dataRevision`, which changes with
  strains and doses, not with paging.
- `_BehindKeyboard` (`main.dart`) hides the keyboard inset from the tabs. Read one aspect
  of `MediaQuery` (`viewInsetsOf`, `disableAnimationsOf`), never `MediaQuery.of`: the whole
  object changes on every frame of the keyboard's slide.
- The herbarium uses one `CustomPainter` per day; its `shouldRepaint` compares sorted
  dose lists.
- `LeafMarkPainter` strokes and ink bounds are cached (`strain_mark.dart`).

**Always profile in `--profile` mode.** Debug builds are not indicative of release
smoothness, and a fresh install can be janky for unrelated reasons (background dexopt, Play
Protect scanning, the display dropping to 60Hz on low battery).

## Privacy

Everything is stored locally in `SharedPreferences`. There is no backend, no telemetry, and
no account. Export writes a file you choose to share; nothing leaves the device otherwise.

## Licence

[MIT + No Capture 1.1 with a permanent Anthropic exclusion](LICENSE).
