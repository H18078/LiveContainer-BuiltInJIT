// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Built-in StikJIT, phase 1: LiveContainer starts its own helper extension
// (LCJITHelper.appex, which links StikJIT) and has it attach a debugger to
// LiveContainer itself. See LCJITHelper/LCJITHelper.swift for the helper and
// LCBootstrap.m (LiveContainerMain) for when it is run at launch.

#import <Foundation/Foundation.h>
#include <sys/types.h>

NS_ASSUME_NONNULL_BEGIN

/// The pairing file kept for the built-in StikJIT enabler, in LiveContainer's
/// own container (Library/StikJIT/pairingFile.plist). Imported in Settings > JIT.
FOUNDATION_EXPORT NSString *LCJITPairingPath(void);

/// Whether LCJITHelper.appex is in this app's bundle.
FOUNDATION_EXPORT BOOL LCJITHelperAvailable(void);

/// Sends one request to LCJITHelper.appex and waits (blocking) for its reply.
/// `request` carries "op" ("prepare"), "pairing" (NSData) and optionally "port".
/// Returns the reply ({"ok", "summary", "log"}), or nil with `error` set.
/// Call off the main thread: the reply may arrive on the main queue.
FOUNDATION_EXPORT NSDictionary *_Nullable LCJITHelperRun(NSDictionary *request,
                                                        NSTimeInterval timeout,
                                                        NSError *_Nullable *_Nullable error);

/// Asks LCJITHelper.appex to attach a debugger to `pid` (this process) and
/// waits until this process is marked debugged (CS_DEBUGGED). Returns YES when
/// the debugger is there; the helper then keeps running in its own process
/// until its script (StikJIT's legacy.js, answering the guest's brk #0x69)
/// detaches. Returns NO with `errorMessage` set when the helper failed or
/// `timeout` passed first.
/// Phase 1 always uses legacy.js; app secrets/timing: call it where it is safe
/// for this process to be stopped for a moment (before the guest loads).
FOUNDATION_EXPORT BOOL LCJITHelperAttach(pid_t pid, NSTimeInterval timeout,
                                         NSString *_Nullable *_Nullable errorMessage);

NS_ASSUME_NONNULL_END
