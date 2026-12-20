# Guide

## Installing

<a href="https://f-droid.org/packages/com.sleepsecret.sleep_secret/"><img src="https://f-droid.org/badge/get-it-on.png" alt="Get it on F-Droid" height="60"></a> <a href="https://play.google.com/store/apps/details?id=com.sleepsecret.sleep_secret"><img src="https://play.google.com/intl/en_us/badges/static/images/badges/en_badge_web_generic.png" alt="Get it on Google Play" height="60"></a>

**F-Droid (recommended)**: <https://f-droid.org/packages/com.sleepsecret.sleep_secret/>.
The F-Droid build uses the **same signing key** as the GitHub release, so you can
switch between them with an in-place upgrade and keep your data. F-Droid's index
updates with a delay, so its version may lag the Releases page by a few days.

**Google Play**: <https://play.google.com/store/apps/details?id=com.sleepsecret.sleep_secret>.
The Play build uses the **same signing key** as the F-Droid / GitHub builds, but the
version codes differ: Play uses the base code (23501) while the per-ABI GitHub /
F-Droid APKs use `base × 10 + ABI bit` (235012 for arm64). So installing the Play
build over a per-ABI APK is **rejected as a downgrade** — export your data first
("About → Export data"), uninstall, then install the Play build and import the
backup. Going the other way (Play → per-ABI APK, which has the higher version code)
works as a normal in-place upgrade. Review takes time, so the Play version may lag
the Releases page by a few days.

You can also download the latest APK from
[Releases](https://github.com/14790897/sleep-secret/releases):

| File | For |
|---|---|
| `app-arm64-v8a-release.apk` | **Almost every phone.** Pick this if unsure |
| `app-armeabi-v7a-release.apk` | Older 32-bit devices |
| `app-x86_64-release.apk` | Emulators |

The app is not on any other app store besides Google Play and F-Droid, so installing from GitHub means allowing
installs from unknown sources. The APKs are split per CPU architecture for size:
one universal APK would be about 68 MB, each split is 25–29 MB.

The Windows build is in the same release, but it is **for testing only** —
desktop has no foreground-service keep-alive, so overnight recording requires
mains power and a power plan that never sleeps.

## First launch: three things

!!! tip "Skip these and you will probably get an empty report tomorrow"

### 1. Allow microphone access

Without it the app cannot do anything at all.

### 2. Allow notifications — don't skip this one

A persistent notification shows while recording. Denying notifications does not
stop the recording itself, but **the system is much more likely to kill the app
during background cleanup**:

> Notification permission denied. No persistent notification will be shown while
> recording. Recording itself is unaffected, but the system is more likely to
> kill the app during background cleanup.

### 3. Set the battery policy to "unrestricted"

Xiaomi, Huawei and similar Android skins are aggressive about background apps.
Besides the battery policy you usually also need to:

- allow **autostart**
- **lock** the app in the recent-apps list (so "clear all" doesn't kill it)
- exclude it from battery optimisation

Without this, the phone may kill your recording in the small hours. The app itself
has no way to prevent that.

## How a night goes

1. **Before bed**: on the *Sleep* tab, tap the big button to start recording.
2. **Overnight**: you can turn the screen off. A persistent notification stays in
   the shade. If you want to check the microphone is working, the level meter is
   on the recording screen. Put the phone by your pillow, screen up, nothing on top.
3. **In the morning**: tap the button again to stop. The analysis is generated
   automatically and appears on the *Reports* tab.

## The numbers on the recording screen

| Label | Meaning |
|---|---|
| Windows processed | How many 3-second analysis windows were cut |
| Sent to model | How many of them were actually run through the model |
| Skipped | Skipped by the energy gate (quiet stretches) |
| Input level | Current and peak level — use it to check the mic isn't covered |

!!! note "You can turn the detection threshold on — but check the level meter first"

    By default the app runs **no energy gate**: every window goes to the
    model, quiet ones included. That is a measured decision — gating's only real
    effect is saving compute; it was not filtering false positives, the model was.
    So "Skipped" stays at 0 and there is no red line on the level meter.

    To save power, turn on **Skip quiet stretches** on the About tab. A red line
    then appears on the level meter and "Skipped" starts counting.

    **The threshold is adjustable on the same card** (30–60 dB). Unsure where to put
    it? Check the report: whatever dB your snoring events show, set it a little below
    that. The red line on the recording screen follows as you drag, so you can see
    immediately whether your sound clears it.

    ⚠️ Why the caution: the threshold's lower bound used to be **hard-coded**
    (a quarter of the configured RMS), and with the phone far away or under bedding,
    real snoring can peak below that — the whole night is then skipped, the report is
    empty, and **nothing warns you**. The bound now moves with the threshold you set,
    but it is **not removed**: the range still spans at most 4× down and 2× up from
    the base, which guards against the threshold drifting up until heavy snoring
    stops being detected at all.

## "Audio clips"

On the *About* tab. On by default: snore events and airway signals (gasps) are kept
**in full**, one file per event, inside the app's private directory. Coughing is not
kept; sleep talking is kept by default and can be turned off separately on the same
tab. Those events can be played back from the report.

That is about **1.9 MB per minute** — a night with 20 minutes of snoring is roughly
38 MB. Turn the switch off here if that is too much; recordings after that write no
audio at all (whatever is already stored stays, and you can delete it night by night
from the report).

Turn it off and the app writes no audio files at all, keeping only event timing and
category — which also means no playback in history.

!!! warning "With this on, exported files contain audio"

    That part of the export **is the sound itself**. If your export folder is inside
    a cloud-sync folder, it will be uploaded to the cloud. Turn the switch off first
    if that bothers you. See [Data & privacy](privacy.md).

## Moving your history to another device

*About* → *Export data*. You can export to a cloud-sync folder (your cloud client does
the syncing) or configure Nutstore / WebDAV and let the app upload by itself.

Imports are de-duplicated by **start time**, so the same night never lands twice:
export first, let the folder sync, then import on the new device.

## Updating

There is no auto-update. When a new version appears in
[Releases](https://github.com/14790897/sleep-secret/releases), download the APK for
your architecture and install it over the old one — **your history is kept**.

!!! danger "Don't uninstall to start over"

    Uninstalling takes the private database and audio clips with it, and
    **history cannot be recovered**. Export before switching phones.
