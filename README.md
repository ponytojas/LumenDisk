# LumenDisk

LumenDisk is a fast macOS space explorer. It scans a folder, builds an in-memory index, and shows it as an interactive sunburst map next to a size-sorted list. Around that map it has four tools (Large Files, Duplicates, Cleanup, and Apps) and an overview that brings their results together.

## What works

- Native SwiftUI macOS interface, light and dark, in English and Spanish
- An overview the app opens on: the startup disk, free space day by day, the current scan, recent scans, the largest files, what each tool found, and shortcuts to the usual actions
- Cancellable background scanning on a screen of its own, with live file, folder, byte, and access-error counts, and a bar that measures the scan against the size the folder had the last time
- Allocated-size accounting, rather than logical file size alone; hard links are counted once
- Symlink-safe traversal that stays on the scanned volume
- Sunburst disk map with drill-down navigation, linked to the list by hover; opening a folder zooms into its slice, and going back zooms out
- Breadcrumbs, folder filter, and "last changed" for every folder
- Home, Downloads, Applications, startup disk, and arbitrary folder entry points
- Finished scans stay in memory and on disk: returning to a location shows it at once, at the folder you left, and the last scan is there again when the app opens
- Update (⌘R) reads what changed since the scan from the system's file-event history instead of walking everything again; Scan Again from Scratch (⇧⌘R) does the full walk. Both show the same screen while they work, and an update gives back the screen it was asked from, saying first what it read
- The scan on screen keeps itself up to date: Lumen watches its folder and applies what changed, in place, while the app is in front (a setting turns this off)
- Compare with the earlier scan of the same folder: the list shows what grew, what shrank, and what is new, sorted by growth
- A history of each scanned folder's size, one reading per day it was scanned, charted in the overview
- A bar under the map breaks the current folder down by kind of file
- Quick Look from the context menu, or with the space bar for the item under the pointer
- The list works from the keyboard: ↑ and ↓ move the selection, → or Return opens a folder, ← goes back, ⌘⌫ moves the item to the Bin, and the space bar previews it
- Full startup-disk analysis with mounted volumes and APFS implementation volumes excluded
- Exact-size collapsed dependency stores (`node_modules`, Pods, build caches, virtual environments, and common package caches)
- Large Files: the 200 biggest files of the scan wherever they are, filtered by kind and by age
- Duplicates: files of 1 MB or more with identical contents; one copy of each always stays, and APFS clones, which share their storage, are not counted as space to recover
- Cleanup suggestions, removed only after you select and confirm them
- Apps: remove an app together with what it left in `~/Library`
- An optional menu-bar item with the startup disk's free space, and a notification when it falls below a threshold you choose
- An option to open at login

## Overview

The first item of the sidebar, and the screen the app opens on. The last scan loads behind it.

- **Shortcuts** to scan the startup disk, the home folder, or any folder, update the current scan, open Cleanup, and open the Bin.
- **Startup disk**, at the top: free space as the headline, and the disk as a bar, solid for what is used and striped for what is purgeable. Under it, used, purgeable, and empty space, how free space changed since the first day on record, and how much has been removed with Lumen. The bar is yellow, orange from 85% full, and red from 95%; the bar in the sidebar follows the same rule.
- **Free space over time**: one reading a day, for the last 90 days on which the app ran. Lumen only records while it is open, so days it was closed are missing.
- **Current scan**: its size and item count, when it was scanned, the change since the earlier scan of the same folder, its split by kind of file, its size on each day it was scanned (once there are two), and its five biggest items; a click opens one in the map.
- **Recent scans**: every scan in memory or saved, with its size and change; a click opens it.
- **Largest files**: the six biggest of the current scan; a click shows the file in the map.
- **Analyses**: what Cleanup, Duplicates, and Apps found. They read the disk, and Cleanup runs `simctl`, `docker`, and `tmutil`, so the overview does not run them by itself: each tile has a button, and Run All starts the ones without a result. Results last until the app quits.

The free-space history and the removal totals are kept in the app's preferences.

The overview uses the system's text styles and controls, and the grouped boxes of the other screens. What is its own is restraint: large figures, one colour, which belongs to the data (controls keep the accent colour), and lists whose separators double as bars.

## Cleanup

The Cleanup screen lists ten kinds of things. Most go to the Bin, where they can be put back, and the space is reclaimed when you empty it. Four cannot go to the Bin and are deleted for good: simulators, Docker data, local snapshots, and the Bin's own contents (a merged branch is deleted too, though its commits stay in the main branch). Those rows say so, are never selected for you, and the confirmation names each one.

| Category | Where it comes from | Selected by default |
| --- | --- | --- |
| Developer caches | Known cache folders of Xcode, SwiftPM, npm, pnpm, pip, uv, Gradle, Maven, Cargo, Go, Homebrew, and others | Yes |
| Project build artifacts | Folders such as `node_modules`, `.build`, `target`, or `dist` found in the current scan | Only when the project has been idle for 7 days and nothing suggests the folder is part of the project |
| Git worktrees | Linked worktrees found in the current scan, plus those registered by its repositories that live elsewhere | Never |
| Xcode | Device support files and archives under `~/Library/Developer/Xcode`, and simulators whose system is no longer installed | Device support other than the newest; archives and simulators never |
| Merged branches | Local branches of the scan's repositories that add nothing to the main branch and are checked out nowhere | Never |
| Docker | Images, stopped containers, volumes, and build cache nothing uses, as `docker system df` reports them | Never |
| App caches | `~/Library/Caches`, except Apple's | No |
| Logs | `~/Library/Logs` | No |
| Local snapshots | Time Machine's local snapshots of the startup disk | Never |
| Bin | What is already in your Bin | Never |

The rules that keep suggestions safe:

- A build folder counts only next to the file that identifies its project (`node_modules` beside `package.json`, `target` beside `Cargo.toml`, and so on). A folder that merely shares the name is ignored.
- Hidden folders, `~/Library`, and app bundles are not searched for projects, so the `node_modules` of an installed tool is never offered. The exceptions are the folders where coding agents keep worktrees (`.claude/worktrees`, `.codex/worktrees`, `.cursor/worktrees`, `.t3/worktrees`, `.worktrees`).
- Inside a Git repository, Lumen asks Git whether the folder is ignored. A folder Git does not ignore may be committed, so it is flagged and left unselected. Names that are sometimes committed (`dist`, `build`, `coverage`) need that confirmation.
- Tool homes that also hold settings or credentials are listed by their cache subfolder only: `~/.gradle/caches`, `~/.m2/repository`, `~/.cargo/registry/cache`.
- Whether a worktree is finished is not something Lumen can decide, so it shows what removing one would lose and leaves the choice to you. Commits survive in the repository; what exists only in the folder is uncommitted work, and commits made with no branch. Each row, grouped by repository, says whether there are uncommitted changes, whether the work is already merged into the main branch, whether its remote branch was deleted, how many commits are on no remote or on no branch, and when the last commit was. Files Git ignores, such as `.env`, are not checked. A worktree's entry in the main repository (`.git/worktrees/<name>`) goes to the Bin with it, so Git stops listing it and putting both back restores it.
- Git is only read (`check-ignore`, `status`, `rev-list`, `merge-base`, `for-each-ref`, `log`) with optional locks disabled, so asking never rewrites a repository's index. The one write is deleting a merged branch, and it checks again that the branch is still merged and unused just before doing it.
- Docker is asked only while a Docker engine app is open; Lumen does not start one. Removing uses Docker's own `prune` commands.
- Simulators are removed with `simctl delete`, snapshots with `tmutil deletelocalsnapshots`.
- "Never Suggest This" in a row's context menu hides a path, and everything inside it, from then on. Settings lists those paths and lets you allow them again.
- Settings has an option to delete developer caches, app caches, and logs immediately instead of moving them to the Bin. It is off by default.

Suggestions are worked out once. Caches and logs are measured the first time the screen opens, and each scan's projects and worktrees are analysed once; switching screens or scans reuses the results until you press Refresh.

The category list and the safety rules follow [Mole](https://github.com/tw93/Mole)'s `clean` and `purge` commands.

## Run from Xcode

Open `Package.swift` in Xcode, select the `LumenDisk` scheme, and press Run.

## Build a launchable app

```sh
./scripts/build-app.sh
open .build/LumenDisk.app
```

The script creates an ad-hoc signed app at `.build/LumenDisk.app`. Pass `debug` to package a debug build. `LUMEN_UNIVERSAL=1` builds for Apple silicon and Intel, and `LUMEN_VERSION` (such as `v0.2.0`) and `LUMEN_BUILD_NUMBER` replace the versions in `Support/Info.plist`.
It automatically uses a full Xcode installation from `/Applications` when `xcode-select` is pointed at the standalone Command Line Tools. You can override the selection with `DEVELOPER_DIR`.

Quit a running copy before rebuilding: the script replaces the app's executable in place.

An ad-hoc signature is enough to run the app on the Mac that built it. To give it to someone else, sign it with a Developer ID and have Apple notarise it:

```sh
LUMEN_SIGN_IDENTITY="Developer ID Application: Daniel Villalobos (C37X783MLM)" \
LUMEN_NOTARY_PROFILE=refract-notary \
./scripts/build-app.sh
```

`LUMEN_SIGN_IDENTITY` signs with the hardened runtime and a timestamp. `LUMEN_NOTARY_PROFILE` names a profile saved with `xcrun notarytool store-credentials` (or, as in CI, `LUMEN_NOTARY_KEY_PATH`, `LUMEN_NOTARY_KEY_ID`, and `LUMEN_NOTARY_ISSUER` give an App Store Connect API key); with it the script submits the app, waits, staples the ticket, and leaves `.build/LumenDisk.zip` ready to hand out: unzip it on any Mac with macOS 15 or later and move `LumenDisk.app` to Applications, and Gatekeeper opens it without warnings. The notary profile is the one already saved in this Mac's keychain for the same Apple team.

## Releases

Pushing a version tag publishes a release on GitHub, signed and notarised:

```sh
git tag v0.2.0
git push origin v0.2.0
```

`.github/workflows/release.yml` runs the tests, builds a universal app (Apple silicon and Intel) with the tag as its version and the run number as its build, signs it with the Developer ID, has Apple notarise it with an App Store Connect API key, staples the ticket, checks the unpacked zip with Gatekeeper, and attaches `LumenDisk-<version>.zip` and its SHA-256 to the release. An existing tag can be released again by hand from Actions, which replaces its files.

The workflow needs six repository secrets, the same ones Refract uses. GitHub never hands a secret back, so they are set again from the original files, once:

```sh
./scripts/set-release-secrets.sh path/to/DeveloperID.p12 path/to/AuthKey_<key id>.p8
```

It asks for the `.p12`'s password and the App Store Connect issuer id, reads the identity from the certificate and the key id from the key's file name, and saves them with `gh secret set`. A run with a secret missing fails instead of publishing an unsigned app.

The app icon is `Support/AppIcon.icns`, which the script copies into the bundle: a black disk cropped by a yellow tile, and a white square, lit from above as system icons are. It is drawn by code; to change it, edit `scripts/make-icon.swift` and run:

```sh
swift scripts/make-icon.swift
```

## Tests

```sh
swift test
```

To review the interface without launching the app, render the main screens, and stills of the map's transitions, to PNG files:

```sh
LUMEN_SNAPSHOT_DIR=/tmp/lumen swift test --filter SnapshotTests
```

`LUMEN_SNAPSHOT_SCAN` chooses the folder the screens show (default `/Library`). The sidebar and the Settings window are not in the images: AppKit does not draw lists or grouped forms in a window that is off screen.

To time the scanner alone, built with optimisation, on a folder:

```sh
./scripts/benchmark.sh ~/Developer
```

It prints the time, the counts, and the peak memory. Run it twice and read the second result; the first also pays for a cold cache.

## Localization

The app's text is English in the source, and each translation is a `Support/<language>.lproj/Localizable.strings` file that `build-app.sh` copies into the bundle; Spanish is the one there is. A string shown to the user is either a literal handed to a SwiftUI view or a `String(localized:)`. After changing or adding text:

```sh
./scripts/check-localization.sh
```

It asks the compiler for every string the sources use and compares them with the translation: what is missing, what is no longer used, and where the placeholders differ. A translation only shows in the built app, not under `swift run` or the tests, which have no bundle to read it from.

## Architecture

The scanner runs on its own threads, off the main actor and off Swift's cooperative pool, because its work is blocking filesystem calls. Each worker walks its part of the tree depth-first, reading a folder with one `getattrlistbulk` call per batch of entries (name, kind, allocated size, modification date, and hard-link identity together) instead of a `stat` per file; when another worker is idle, it hands over the folders it has waiting, nearest the root first, instead of descending into them. This keeps every worker busy however unevenly the tree is shaped. Collapsed dependency folders go through the same queue: they are measured, not indexed, but about half the folders of a developer's home are inside one, so their folders are shared out among the workers like any others and added up in a counter per dependency folder. `LUMEN_SCAN_WORKERS` overrides the worker count (default: one per core, at most 16).

The completed tree is immutable and size-sorted, so navigation and map layout do not redo filesystem or sorting work. A node stores its name and its parent's path; siblings share the parent path's buffer, which roughly halves the memory of the index compared with one full path per file. What only folders have (their counts, their children, their dependency kind) lives in a separate object, so a file, and most nodes are files, does not pay for it.

On a home folder of 2.4 million files and 580,000 folders (14 cores), scans take between 41 and 56 seconds and peak at 560 MB. A folder of projects (40,000 files, most of its weight in 22 dependency folders) takes 1.2 seconds, against 2.2 when one worker measured each dependency folder alone. On the whole home folder that change makes no difference that can be told from the variation between runs. The `fts` scanner before this one took 50 to 65 seconds and 680 MB on the same folder, and the fixed two-level partition before that, 301 seconds and 1.4 GB. The time varies from run to run and is not the scanner's own: on that Mac an endpoint-security product inspects every folder that is opened, and the workers spend most of the scan waiting for it. Asking for fewer attributes, or using more workers than cores, changes nothing there.

Up to three finished scans, and at most eight million items in total, are kept in memory; the oldest is dropped first. Moving something to the Bin updates every kept scan that contains it.

Motion is small and shared: `AppMotion` names the few animations there are (a number rolling, a highlight arriving, a row leaving, a bar drawing itself, one screen giving way to another), and views apply them with `motion(_:value:)`, which leaves them out when Reduce Motion is on. The scanner reports far more often than anyone can read, so the model gives the screen new numbers every 0.2 seconds, the time one roll of the digits takes.

The disk map is drawn in a single SwiftUI `Canvas`. Hit testing is separate and pure, and every slice is still exposed to assistive technologies as a button. Transitions are computed, not view-based: `SunburstTransition` places each slice between its position inside the parent's map and its position in its own, and the canvas animates along a single number. They are skipped when Reduce Motion is on.

Finished scans are also written to `~/Library/Application Support/LumenDisk/Scans`, one compressed file per location (`FileNodeArchive`: a pre-order walk of the tree with variable-length numbers, LZFSE-compressed), for the eight most recent locations. Writing the scan of three million items takes 0.8 seconds, nearly all of it compression, done in one call over the whole buffer. When a location is saved again, the previous file becomes the baseline that Compare reads when there is none yet, and otherwise on the first save of a later day, once the baseline is a day old. Scanning twice in a row therefore still compares against something meaningful, and a scan that live updates save all day is compared with how it was at the end of the day before. Next to each file the store keeps the folder's size on each day it was scanned, for the last 90 such days; that is what the overview charts.

Update works from a checkpoint taken just before each scan: the volume's file-event ID. `FileEventHistory` replays the events since then, and `ScanUpdater` lists again only the folders they name, scanning new folders in full and re-measuring collapsed dependency folders. It falls back to a full scan when the history is gone (another volume, or events the system has discarded), when the system asks for a recursive rescan of the root, or when more than 20,000 folders changed. Hard links are the one approximation: an update keeps what the scan decided for names it already knew and counts new names in full, so a tree that gains many hard links can read slightly high until the next full scan.

The same update keeps the scan on screen current. `FileEventWatcher` is a live file-event stream on the scan's folder, used only as a signal that something changed: the changes themselves are still read from the history, since the checkpoint. An update runs at most every ten seconds and only while the app is in front; what happened meanwhile is applied when it comes back. It replaces the scan in place, so the folder you are in and the tools' results stay, it never turns into a full scan by itself, and the saved copy is rewritten at most every two minutes. Lumen's own removals are not echoed back: the stream ignores the app's own changes.

Duplicates are found in three passes, each over fewer files: same length, same SHA-256 of the first 64 KB, same SHA-256 of the whole file. Hidden folders, `~/Library`, and app bundles are left out. Copies made with APFS cloning share their storage, so removing one frees nothing while another remains. For the groups it finds, Lumen reads each file's clone ID: clones are labelled, a group that is all clones of one file is not listed, and the space to recover counts shared storage once. A clone that has since been written to gets an ID of its own, and is counted in full although it may still share part of its storage. The groups are kept for as long as the scan is, so before anything goes to the Bin each file of its group is checked against the length and date it had when it was compared; a group with a file that changed is left alone.

Apps are matched to their leftovers by bundle identifier. Folders that only match the app's name are listed too, flagged and unselected.

## Next milestones

1. Decide how updates reach people (builds are signed with a Developer ID and notarised; see above).
2. Decide what a scan does with cloud folders that are not downloaded. Listing one asks its provider to fetch the listing; `setiopolicy_np` can turn that off for the scan's threads, at the price of counting those folders as unreadable. It needs testing on a Mac with iCloud Drive, OneDrive, or Dropbox.
3. Make an update cost what changed, not the size of the folders it changed in: a folder of 100,000 entries is listed again whole for one new file.
4. Read folders whose path is longer than 1,024 bytes, which are now counted as unreadable.
5. Count the storage shared by clones and snapshots across the whole scan, not only among duplicates.
