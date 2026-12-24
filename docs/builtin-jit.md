# Built-in StikJIT (phase 1)

LiveContainer can carry its own JIT enabler: a small helper app extension,
`LCJITHelper.appex`, links [StikJIT](https://github.com/StikDebug/StikJIT)
(StikDebug's library, MPL-2.0) and attaches a debugger to LiveContainer
itself. No StikDebug app is needed for this path.

> **Scope of phase 1.** Classic (non-multitask) launches, with StikJIT's
> `legacy.js` only: the app must request JIT with `brk #0x69` (crate, UTM,
> DolphiniOS and the other legacy-script apps). Apps that need `universal.js`
> (most emulators and games), multitasking, and on-device pairing are not
> supported yet — use StikDebug for those.

> **Tested on a device (2026-12-25):** with the standalone IPA from this repository's Actions build, crate opened with JIT through the built-in helper (classic mode, legacy.js): the helper attached before the guest loaded, legacy.js answered crate's `brk #0x69` and detached, and crate reported JIT on.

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

1. Build LiveContainer with StikJIT present (`./Scripts/fetch-stikjit.sh`,
   see the README) and install it with its extensions.
2. Settings > JIT > **JIT Enabler**: *Built-in StikJIT (beta)*.
3. **Import Pairing File…** and pick the pairing file. It is kept in
   LiveContainer's container at `Library/StikJIT/pairingFile.plist`.
4. Connect LocalDevVPN, then **Open LocalDevVPN** / connect it and come back;
   **Check LocalDevVPN** should say *Connected*.
5. **Prepare JIT** once: the helper reaches the device through the tunnel and
   downloads and mounts Apple's developer disk image (needs network the first
   time; cached in the helper's `Library/StikJIT`). The result shows whether
   the device has TXM.
6. In the app's settings turn on **Launch with JIT** (or use *Run with JIT*),
   then run it. LiveContainer shows its JIT dialog; tap **JIT Launch Now**.
   LiveContainer restarts into the guest: before the guest is loaded,
   `LiveContainerMain` (`LiveContainer/LCBootstrap.m`) starts
   `LCJITHelper.appex` with `{op: "enable", pid: getpid(), pairing, script:
   "legacy"}` and waits until the process is marked debugged (`CS_DEBUGGED`
   via `csops`, as `checkJITEnabled()` reads it). The guest then loads and its
   first `brk #0x69` is answered by legacy.js: the requested code region is
   prepared page by page and the script detaches. For an app like crate that
   is all it needs: its region is authorized, it maps its writable alias and
   runs.

## Flow

```
Settings (LCUtils.askForJIT, builtInStikJIT)
  → checks pairing + LocalDevVPN tunnel; sets UserDefaults LCBuiltInJIT
  → "JIT Launch Now" → LCSharedUtils.launchToGuestApp (self relaunch)
LiveContainerMain (LCBootstrap.m)
  → reads selected; LCBuiltInJIT set → LCJITHelperAttach(getpid(), 600)
      → NSExtension private API starts LCJITHelper.appex
        (LiveContainer/LCJITHelperLauncher.m, modeled on crate's helper)
      → helper: StikJIT.enableJIT(targetPID:, pairingFile:, ddiPaths:,
                 configuration:, script: .legacy)
          → tunnel → RSD → mount DDI if needed → vAttach → legacy.js
      → poll csops until CS_DEBUGGED (run loop pumped so the helper's reply
        can arrive); helper failure is reported at once
  → invokeAppMain loads the guest (it sees CS_DEBUGGED, bypasses dyld
    validation as usual); guest's brk #0x69 is answered by legacy.js, which
    detaches → helper replies
```

## Files

| File | What it is |
|---|---|
| `LCJITHelper/` | The app extension target (`LCJITHelper.appex`): `LCJITHelper.swift` (NSExtensionRequestHandling; `op` = `prepare`/`enable`), `Info.plist` (AR viewer extension point + FALSEPREDICATE, like `LiveProcess.appex`) |
| `LiveContainer/LCJITHelperLauncher.{h,m}` | Starts the extension with NSExtension's private API; `LCJITHelperRun` (prepare), `LCJITHelperAttach` (enable + wait for `CS_DEBUGGED`) |
| `LiveContainer/LCBootstrap.m` | In `LiveContainerMain`, before `invokeAppMain`: if `LCBuiltInJIT` is set, attach first |
| `LiveContainerSwiftUI/Utilities/LCBuiltInJIT.swift` | Settings-side glue: pairing file, tunnel probe, `prepareBlocking` |
| `LiveContainerSwiftUI/Utilities/LCUtilsExtensions.swift` | `askForJIT` branch for `.builtInStikJIT` |
| `LiveContainerSwiftUI/Views/Settings/LCSettingsView.swift` | The enabler picker entry and its rows |
| `LiveContainerSwiftUI/Models/LCAppModel.swift`, `Views/AppList/LCAppListView.swift` | Multitasking refuses the built-in enabler for now |
| `Scripts/fetch-stikjit.sh` | Downloads StikJIT 2.0.1 into `Frameworks/` (not committed) |
| `xcconfigs/LCJITHelper.xcconfig` | Bundle id: the app's, `.LCJITHelper` |

## Notes and known limits

- The attach happens before `UIApplicationMain` (the guest loads there), so
  the helper is started from a running main run loop that is not yet the UI:
  `LCJITHelperAttach` pumps `NSRunLoop` while it waits. If an iOS build
  refuses to start extensions that early, nothing attaches and LiveContainer
  reports the failure — fall back to StikDebug.
- Attaching stops every thread of LiveContainer for a moment (the helper
  runs in its own process); the guest is not loaded yet, so nothing is lost.
- StikJIT's `enableJIT` returns when the script ends. legacy.js detaches after
  the first `brk #0x69`; an app that never sends one leaves the script
  attached and the helper waiting (its reply never arrives) until the app
  quits. Only launch apps that use legacy.js in phase 1.
- `LCJITHelperAttach` times out after 600 s (first DDI download included).
  `Prepare JIT` in Settings does the download with the UI up.
- The helper must be in the bundle's `PlugIns`; if a sideloader dropped the
  extensions, the enabler says the helper is missing and StikDebug can still
  be used.
