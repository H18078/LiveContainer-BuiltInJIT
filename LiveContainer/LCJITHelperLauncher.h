// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Built-in StikJIT: LiveContainer starts its own helper extension
// (LCJITHelper.appex, which links StikJIT) and has it attach a debugger to the
// guest's process: LiveContainer itself (classic mode) or LiveProcess.appex
// (multitask). See LCJITHelper/LCJITHelper.swift for the helper and
// LCBootstrap.m (LiveContainerMain) for when it is run at launch.
//
// "script" is one of:
//   "universal"    StikJIT's universal.js (`brk #0xf00d`; stays attached until
//                  the app detaches or quits)
//   "legacy"       StikJIT's legacy.js (`brk #0x69`; one region, detaches)
//   "js:<base64>"  the app's own script (its jitLaunchScriptJs)

#import <Foundation/Foundation.h>
#include <sys/types.h>

NS_ASSUME_NONNULL_BEGIN

/// The pairing file kept for the built-in StikJIT enabler, in LiveContainer's
/// own container (Library/StikJIT/pairingFile.plist). Imported in Settings > JIT.
FOUNDATION_EXPORT NSString *LCJITPairingPath(void);

/// Whether LCJITHelper.appex is in this app's bundle.
FOUNDATION_EXPORT BOOL LCJITHelperAvailable(void);

/// Whether this process (the host app, LiveContainer itself) is signed with
/// get-task-allow -- the entitlement a debugger can attach to. StikJIT's
/// integration guide asks the host to check it before it starts the helper or
/// attaches anything (SecTaskCopyValueForEntitlement; Security framework SPI).
FOUNDATION_EXPORT BOOL LCJITHostHasGetTaskAllow(void);

/// Where LiveContainer's "low hole probe flag" is (LCBootstrap.m, classic
/// launch): the helper's universal script writes 1 there, through the debugger,
/// when the app makes its brk #0x69 attach probe, so LiveContainer lets the low
/// hole go just before the app asks debugserver for its region. 0, the default,
/// sends nothing.
FOUNDATION_EXPORT void LCJITHelperSetLowHoleFlag(uintptr_t flagAddress);

/// Sends one request to LCJITHelper.appex and waits (blocking) for its reply.
/// `request` carries "op" ("prepare"), "pairing" (NSData) and optionally "port".
/// Returns the reply ({"ok", "summary", "log"}), or nil with `error` set.
/// Call off the main thread: the reply may arrive on the main queue.
FOUNDATION_EXPORT NSDictionary *_Nullable LCJITHelperRun(NSDictionary *request,
                                                        NSTimeInterval timeout,
                                                        NSError *_Nullable *_Nullable error);

/// Asks LCJITHelper.appex to attach a debugger to `pid` with `script` (see
/// above) and waits until that process is marked debugged (CS_DEBUGGED).
/// Returns YES when the debugger is there; the helper then keeps running in its
/// own process until its script ends (legacy.js: after the one region;
/// universal.js: when the app detaches or quits). Returns NO with `errorMessage`
/// set when the helper failed or `timeout` passed first. Waits on the run loop,
/// so call it where this process may be stopped for a moment (before the guest
/// loads).
FOUNDATION_EXPORT BOOL LCJITHelperAttach(pid_t pid, NSString *_Nullable script, NSTimeInterval timeout,
                                         NSString *_Nullable *_Nullable errorMessage);

/// Like LCJITHelperAttach without the wait: starts the request for `pid` and
/// returns (for multitask, where the guest is LiveProcess.appex and the UI
/// process calls this while LiveProcess waits for the debugger itself). NO with
/// `errorMessage` when the helper could not be started at all.
FOUNDATION_EXPORT BOOL LCJITHelperAttachInBackground(pid_t pid, NSString *_Nullable script,
                                                     NSString *_Nullable *_Nullable errorMessage);

/// Waits (pumping the run loop) until this process is marked debugged
/// (CS_DEBUGGED): LiveProcess.appex, in multitask mode, after LiveContainer
/// started the helper to attach to it. Stops early when LiveContainer clears
/// LCBuiltInJITShared from the app group defaults (the helper failed to start).
FOUNDATION_EXPORT BOOL LCJITWaitForDebugger(NSTimeInterval timeout,
                                            NSString *_Nullable *_Nullable errorMessage);

NS_ASSUME_NONNULL_END
