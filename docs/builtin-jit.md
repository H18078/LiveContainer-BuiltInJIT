# Built-in StikJIT

LiveContainer can carry its own JIT enabler: a small helper app extension,
`LCJITHelper.appex`, links [StikJIT](https://github.com/StikDebug/StikJIT)
(StikDebug's library, MPL-2.0) and attaches a debugger to the guest's
process: LiveContainer's own (classic mode) or `LiveProcess.appex` (multitask).
No StikDebug app is needed for this path.

> **Scope.** Classic and multitask (iOS 17.4+) launches, with StikJIT's
> `universal.js` (default), `legacy.js`, or the app's own `.js` script.
> No background keep-alive: a `universal.js` script stays attached for the
> whole run and answers the app's requests, so keep LiveContainer in the
> foreground meanwhile (it is, in classic mode). On-device pairing (iOS 27)
> is not included yet: import a pairing file.

> **Tested on a device (2026-12-25):** with the standalone IPA from this
> repository's Actions build, crate opened with JIT through the built-in
> helper (classic mode, legacy.js): the helper attached before the guest
> loaded, legacy.js answered crate's `brk #0x69` and detached, and crate
> reported JIT on.

## Requirements

- iOS 17.4 or later for the built-in enabler (StikJIT's minimum). On older
  iOS the option is hidden.
- LiveContainer installed with **its app extensions** (AltStore/SideStore's
  "Keep App Extensions"). Without `LCJITHelper.appex` the built-in enabler
  reports that the helper is missing.
- `get-task-allow` on LiveContainer, as with any sideload (development
  signing has it).
- Developer Mode on.
- [LocalDevVPN](https://apps.apple.com/app/localdevvpn/id6755608044) (App
  Store, free) installed and connected: StikJIT reaches this iPhone's own
  Remote Pairing service through its loopback tunnel (10.7.0.1:49152).
  Allow Local Network access for LiveContainer.
- A pairing file: StikDebug's, or one made with `idevice_pair` on a computer.
- iOS 26 and later: LiveContainer still needs its JIT-less certificate
  (Settings > Import Certificate), as for every way of running guest apps.

## Setup

1. Build LiveContainer with StikJIT present (`./Scripts/fetch-stikjit.sh`
   builds it from source with `Scripts/stikjit-address.patch`; needs Xcode and
   `xcodegen`) and install it with its extensions.
2. Settings > JIT > **JIT Enabler**: *Built-in StikJIT (beta)*.
3. **Import Pairing File…** and pick the pairing file. It is kept in
   LiveContainer's container at `Library/StikJIT/pairingFile.plist`.
4. Connect LocalDevVPN (it comes back to LiveContainer); **Check LocalDevVPN**
   should say *Connected*.
5. **Prepare JIT** once: the helper reaches the device through the tunnel and
   downloads and mounts Apple's developer disk image (needs network the first
   time; cached in the helper's `Library/StikJIT`). Next to the result, the
   page shows **TXM / SPTM** (*Present*, *Not Present*, *Unknown*: from
   `StikJIT.isTXMPresent` in the helper) and the **DDI Cache** (how much is
   cached); **Reset Developer Disk Image** removes the cached files
   (`StikJIT.resetCachedDDI`), so the next preparation downloads them again.
   Importing or removing the pairing file clears a shown *Ready*.
6. Pick the script JIT apps get: **Default JIT script** — *Auto* (the
   default) reads the app's code for its breakpoint instruction and picks
   *Universal* (`brk #0xf00d`; Henge, most emulators and games — an app that
   has both, like Henge's `brk #0x69` probe, counts as universal) or *Legacy*
   (`brk #0x69` only; crate), universal when neither is there. *Universal* and
   *Legacy* force one choice. An app with its own script in App settings ›
   **JIT Launch Script** (a `.js` file, e.g. the app's StikDebug script) uses
   that instead.
7. In the app's settings turn on **Launch with JIT** (or use *Run with JIT*),
   then run it: with the built-in enabler LiveContainer restarts straight into
   the guest (no waiting dialog: the helper attaches during the restart). If
   the pairing file or LocalDevVPN is missing, an alert says so instead.

## How it runs

**Classic (guest in LiveContainer's process).** Settings set `LCBuiltInJIT`
and the script (`LCBuiltInJITScript`: `"universal"`, `"legacy"` or
`"js:<base64>"`) in UserDefaults; LiveContainer restarts into the guest. Before
the guest is loaded, `LiveContainerMain` (`LiveContainer/LCBootstrap.m`) starts
`LCJITHelper.appex` with `{op: "enable", pid: getpid(), pairing, script}` and
waits until the process is marked debugged (`CS_DEBUGGED` via `csops`, as
`checkJITEnabled()` reads it). The guest then loads: the helper is attached and
its script answers the guest's `brk` requests. `legacy.js` prepares the one
region crate asks for and detaches; `universal.js` stays and answers every
region the app asks for, until it detaches (its `brk #0xf00d`, x16 = 0) or
quits.

**Multitask (guest in `LiveProcess.appex`, iOS 17.4+).** The app-group
defaults `LCBuiltInJITShared` / `LCBuiltInJITSharedScript` are set before the
LiveProcess extension request is made. `LiveProcess.appex` waits in
`LCBootstrap.m` (`LCJITWaitForDebugger`) until it is marked debugged; the UI
process starts the helper to attach to the LiveProcess pid
(`LCJITHelperAttachInBackground`) when it gets the pid from the multitask
launch. If the helper fails to start, the UI clears `LCBuiltInJITShared` and
LiveProcess stops waiting.

## Flow

```
Settings (LCUtils.askForJIT, builtInStikJIT)
  → checks pairing + LocalDevVPN tunnel; sets UserDefaults LCBuiltInJIT
    and LCBuiltInJITScript
  → continue button → LCSharedUtils.launchToGuestApp (self relaunch)
LiveContainerMain (LCBootstrap.m, classic)
  → reads selected; LCBuiltInJIT set → LCJITHelperAttach(getpid(), script, 600)
      → NSExtension private API starts LCJITHelper.appex
        (LiveContainer/LCJITHelperLauncher.m, modeled on crate's helper)
      → helper: StikJIT.enableJIT(targetPID:, pairingFile:, ddiPaths:,
                 configuration:, script: .universal/.legacy/.customBase64)
          → tunnel → RSD → mount DDI if needed → vAttach → the script
      → poll csops until CS_DEBUGGED (run loop pumped so the helper's reply
        can arrive); helper failure is reported at once
  → invokeAppMain loads the guest (it sees CS_DEBUGGED, bypasses dyld
    validation as usual); the script answers the guest's brk requests
    (legacy.js: one region, detaches; universal.js: until the app detaches or
    quits; then the helper replies)

Multitask: runApp → LCBuiltInJIT.prepareMultitask (pairing, tunnel; sets the
  app-group flags) → LiveProcess.appex waits for CS_DEBUGGED
  → UI: jitLaunch(withPID:) → LCJITHelperAttachInBackground(pid, script)
  → helper attaches to the LiveProcess pid → guest loads and asks for regions
```

## Files

| File | What it is |
|---|---|
| `LCJITHelper/` | The app extension target (`LCJITHelper.appex`): `LCJITHelper.swift` (NSExtensionRequestHandling; `op` = `prepare`/`enable`; script kinds), `Info.plist` (AR viewer extension point + FALSEPREDICATE, like `LiveProcess.appex`), `LCJITHelper.entitlements` |
| `LiveContainer/LCJITHelperLauncher.{h,m}` | Starts the extension with NSExtension's private API: `LCJITHelperRun` (prepare), `LCJITHelperAttach` (enable + wait for `CS_DEBUGGED`), `LCJITHelperAttachInBackground` (multitask), `LCJITWaitForDebugger` (LiveProcess's wait) |
| `LiveContainer/LCBootstrap.m` | In `LiveContainerMain`, before `invokeAppMain`: classic attach, or LiveProcess's wait |
| `LiveContainerSwiftUI/Utilities/LCBuiltInJIT.swift` | Settings-side glue: pairing file, tunnel probe, `prepareBlocking`, `scriptPayload`, `prepareMultitask` |
| `LiveContainerSwiftUI/Utilities/LCUtilsExtensions.swift` | `askForJIT` branch for `.builtInStikJIT` |
| `LiveContainerSwiftUI/Views/Settings/LCSettingsView.swift` | The enabler picker and the link to Built-in StikJIT Settings |
| `LiveContainerSwiftUI/Views/Settings/LCBuiltInJITSettingsView.swift` | The page for the built-in enabler: pairing file, LocalDevVPN, developer disk image, default script (each section with a status icon) |
| `LiveContainerSwiftUI/Models/LCAppModel.swift`, `Views/AppList/LCAppListView.swift` | Multitask: shared flags, then the helper attaches to the LiveProcess pid |
| `LiveContainerSwiftUI/Views/AppList/AppSettings/LCAppSettingsView.swift` | Per-app JIT script picker shown from iOS 17.4 |
| `Scripts/fetch-stikjit.sh` | Clones StikJIT 2.0.1 and builds it into `Frameworks/` (not committed): Xcode + `xcodegen` |
| `Scripts/stikjit-address.patch` | The one change to StikJIT 2.0.1: full-width addresses in the blessing `M` packets (see below) |
| `xcconfigs/LCJITHelper.xcconfig` | Bundle id: the app's, `.LCJITHelper` |

## Checks, like StikJIT's integration guide

StikJIT's `INTEGRATION.md` asks the host to check its own `get-task-allow`
before it starts the helper (`SecTaskCopyValueForEntitlement`; looked up with
`dlsym` in `LCJITHelperLauncher.m`, `LCJITHostHasGetTaskAllow()`). LiveContainer
does that (and iOS 17.4, and the pairing file) before a classic/multitask
launch (`LCBuiltInJIT.hostHasGetTaskAllow` in `LCAppListView.builtInClassicJIT`
and `LCBuiltInJIT.prepareMultitask`) and before **Prepare JIT**. What stays
deliberately different from the guide: the script is a user setting here (the
guide assumes one app with one fixed protocol), and the pairing file lives in
`Library/StikJIT/pairingFile.plist` rather than `Documents/StikJIT`.

## Notes and known limits

- The classic attach happens before `UIApplicationMain` (the guest loads
  there), so the helper is started from a running main run loop that is not
  yet the UI: `LCJITHelperAttach` pumps `NSRunLoop` while it waits. This
  works on the device tested; if an iOS build refuses to start extensions
  that early, nothing attaches and LiveContainer reports the failure — fall
  back to StikDebug.
- Attaching stops every thread of the target process for a moment (the
  helper runs in its own process); in classic mode the guest is not loaded
  yet, so nothing is lost.
- StikJIT's `enableJIT` returns when the script ends, and the helper's request
  stays open until then: `legacy.js` after the first `brk #0x69`;
  `universal.js` when the app detaches or quits; the app's own script when it
  chooses. While the app runs in the foreground the helper keeps running in
  its own process — no extra keep-alive is done (or needed) for that.
- There is no background keep-alive: if LiveContainer is suspended (screen
  locked, switched away), the debugger and the script are frozen with it.
- A script must match the app: `universal.js` answers `brk #0xf00d` and
  rejects legacy `brk #0x69` with an error code (crate then reports "The
  debugger refused…", set Default JIT script to Legacy or pick legacy.js for
  it); `legacy.js` ignores `brk #0xf00d` and the universal app hangs waiting.

## Apps that ask for more: Henge and the address patch

Unchanged StikJIT 2.0.1 writes the address of each page it blesses as **9 hex
digits** (`ScriptRunner.swift`). A region at or above 64 GiB (`0x1000000000`)
is therefore truncated to a different address: the debugger writes `0x69` to
the wrong pages and the region is not executable. Most apps are fine — crate
even checks its mapping is below 64 GiB — but an app that asks debugserver to
allocate a big executable region with `brk #0xf00d`, x16=1, x0=0 (`_M<size>,rx`)
gets it above 64 GiB on some devices (an iPad), accepts it, and then fails its
own execute self-test.

Henge (github.com/Leviidev/Henge) is one: it asks for 512 MB-1.5 GB this way
(1-1.5 GB when the memory limit is 6 GB), and its own builds of StikJIT carry
the same fix (`ci/stikjit-high-address.patch`, on 1.9.0). Its JIT script,
`henge-jit.js`, is a slightly trimmed copy of `universal.js` and speaks the
same `brk #0xf00d` protocol, so nothing else is needed for it: with the patch
built in, the default **Universal** script works — no per-app script.
`Scripts/fetch-stikjit.sh` applies our version of that fix (16 digits) to
2.0.1 when it builds the framework; upstream has no fix yet.

A second condition was in LiveContainer's way: **where** the region is. Henge
only runs generated code below 0x7000000000, and asks debugserver (`_M<size>,rx`)
for the region, which allocates first fit -- the lowest hole that holds it.
Standalone, Henge's 1.5 GB zero-fill reserve sits low and becomes that hole
when Henge lets it go just before asking. Inside LiveContainer the guest is
dlopen'ed: dyld puts Henge's segments above 0x7000000000, so the region came
back there and Henge gave it back ("the JIT region came back at 0x7000458000,
above 0x7000000000 where generated code does not run"). A hole asked for at run time was not dependable. A fixed list of sizes
(1792 ... 1552 MiB) missed a 1545 MiB gap; sizing it from the largest gap
found worked once and then found only 1049 MiB the next launch -- dyld places
what it loads in the low window differently every time, and anything between
0.3 and 1.5 GB can be sitting where the hole would have to go. Letting the hole
go before the guest loaded was no good either: the guest's startup allocations
split it (1002 + 513 MiB gaps).

The hole is therefore **part of LiveContainerShared's own image**:
`LCBootstrap.m` has a 1600 MiB zero-fill block (`lcJITLowHoleBlock`, nothing
backed until touched), which dyld maps with the image before anything else can
land in between. Only a classic launch with the built-in enabler and the
universal script keeps it -- `LCBuiltInJITHoleAtLoad()`, a constructor, hands
the space straight back in every other process and launch (the UI,
LiveProcess, the extensions, plain guest runs). It is held through the guest's
start and let go **when the app makes its `brk #0x69` attach probe**, which
Henge sends ~3 ms before its `brk #0xf00d` region request: the helper, for a
classic launch, runs universal.js with one line added -- the probe handler
writes 1 to `lcJITLowHoleFlag` through the debugger (`M<address>,1:01`) -- and
a thread in LiveContainer watches that flag (100 us polls; 2.5 s timeout, for
apps that never probe) and releases the hole. The hole is then free and low
exactly when debugserver allocates. Built-in StikJIT Settings > **Last Classic
Launch** shows what it did (the block and address, the gaps, when it was let
go).

Without the block (for instance if a launch came without it), pick Henge's
Settings > Performance > Code cache: 1 GB or 512 MB instead of 1.5 GB -- a
1 GB request fits the low gap that is left (~1049-1456 MiB), and debugserver's
first-fit allocation then returns a low address too.

Other protocols are not covered by the bundled scripts: Geode's
`brk #0x70/#0x71` and anything else an app invents needs its own script — put
that `.js` in App settings › **JIT Launch Script** (or ask the app's author
for their script, as Henge ships its own).
- `LCJITHelperAttach` times out after 600 s (first DDI download included).
  `Prepare JIT` in Settings does the download with the UI up.
- Multitask: LiveProcess waits up to 600 s for the debugger, and stops early
  when the UI clears `LCBuiltInJITShared` (helper failed to start). If the
  guest started long before the attach (slow tunnel), an app that checks JIT
  only at launch may have given up already; `Prepare JIT` beforehand keeps the
  attach quick.
- The helper must be in the bundle's `PlugIns`; if a sideloader dropped the
  extensions, the enabler says the helper is missing and StikDebug can still
  be used.
