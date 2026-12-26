// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Starts LCJITHelper.appex (LiveContainer's built-in StikJIT enabler) and reads
// its replies. Modelled on crate's JITHelper launcher: NSExtension's private
// calls, the ones LiveContainer and other built-in JIT enablers use: look the
// extension up by bundle ID (which survives a sideloader renaming the app),
// begin a request with input items, and take the reply in the completion block.

#import "LCJITHelperLauncher.h"
#import "FoundationPrivate.h"
#import "LCSharedUtils.h"
#import "utils.h"

#import <dlfcn.h>
#import <sys/time.h>
#import <unistd.h>

// CS_DEBUGGED: the code-signing flag iOS sets on a process a debugger has attached
// to (csops, as checkJITEnabled in LCBootstrap.m reads it).
#define LC_CS_DEBUGGED 0x10000000u

// App group defaults: LiveContainer (the UI) asks LiveProcess.appex to wait for
// the debugger, and tells it when the helper could not be started.
#define LC_SHARED_PENDING_KEY @"LCBuiltInJITShared"

// NSExtension's private completion block; FoundationPrivate.h declares the others.
@interface NSExtension (LCJITHelperCompletion)
- (void)setRequestCompletionBlock:(void (^)(NSUUID *requestID, NSArray *items))block;
@end

// Each NSExtension is kept until its request ends: released mid-request, it
// drops it.
static NSMutableArray *liveExtensions;
static NSObject *liveLock;
static uintptr_t lcJITLowHoleFlagAddress;

void LCJITHelperSetLowHoleFlag(uintptr_t flagAddress) {
    lcJITLowHoleFlagAddress = flagAddress;
}

static void LCJITEnsure(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        liveLock = [NSObject new];
        liveExtensions = [NSMutableArray array];
    });
}

NSString *LCJITPairingPath(void) {
    return [[NSHomeDirectory() stringByAppendingPathComponent:@"Library"] stringByAppendingPathComponent:@"StikJIT/pairingFile.plist"];
}

static NSBundle *LCJITHelperBundle(void) {
    NSURL *url = [NSBundle.mainBundle.builtInPlugInsURL URLByAppendingPathComponent:@"LCJITHelper.appex"];
    return url ? [NSBundle bundleWithURL:url] : nil;
}

BOOL LCJITHelperAvailable(void) {
    return LCJITHelperBundle().bundleIdentifier != nil;
}

/// get-task-allow of this process: SecTaskCreateFromSelf +
/// SecTaskCopyValueForEntitlement, looked up with dlsym so nothing here links
/// Security directly (the helper's framework search does not need it either).
BOOL LCJITHostHasGetTaskAllow(void) {
    static int cached = -1;
    if (cached != -1) return cached == 1;
    BOOL allowed = NO;
    void *security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW);
    typedef void *(*CreateFromSelfFn)(CFAllocatorRef);
    typedef CFTypeRef (*CopyValueFn)(void *, CFStringRef, CFErrorRef *);
    CreateFromSelfFn createTask = security ? (CreateFromSelfFn)dlsym(security, "SecTaskCreateFromSelf") : NULL;
    CopyValueFn copyValue = security ? (CopyValueFn)dlsym(security, "SecTaskCopyValueForEntitlement") : NULL;
    if (createTask && copyValue) {
        void *task = createTask(kCFAllocatorDefault);
        if (task) {
            CFTypeRef value = copyValue(task, CFSTR("get-task-allow"), NULL);
            if (value) {
                if (CFGetTypeID(value) == CFBooleanGetTypeID()) {
                    allowed = CFBooleanGetValue((CFBooleanRef)value);
                }
                CFRelease(value);
            }
            CFRelease(task);
        }
    }
    cached = allowed ? 1 : 0;
    return allowed;
}

static NSUserDefaults *LCJITSharedDefaults(void) {
    NSString *group = [LCSharedUtils appGroupID];
    return group.length ? [[NSUserDefaults alloc] initWithSuiteName:group] : nil;
}

/// Lets LiveProcess stop waiting for a debugger that will not come.
static void LCJITCancelMultitask(void) {
    NSUserDefaults *shared = LCJITSharedDefaults();
    [shared removeObjectForKey:LC_SHARED_PENDING_KEY];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:LC_SHARED_PENDING_KEY];
    [shared removeObjectForKey:@"LCBuiltInJITSharedScript"];
    [shared synchronize];
}

/// Begins one request; `done` is called once, from any thread.
static void LCJITBegin(NSDictionary *request, void (^done)(NSDictionary *_Nullable reply, NSString *_Nullable failure)) {
    LCJITEnsure();
    NSString *identifier = LCJITHelperBundle().bundleIdentifier;
    if (!identifier) {
        done(nil, @"LiveContainer's JIT helper (LCJITHelper.appex) is missing from the app. Install LiveContainer with its extensions kept.");
        return;
    }
    Class extensionClass = NSClassFromString(@"NSExtension");
    if (!extensionClass) {
        dlopen("/System/Library/Frameworks/ExtensionFoundation.framework/ExtensionFoundation", RTLD_NOW);
        extensionClass = NSClassFromString(@"NSExtension");
    }
    if (!extensionClass) {
        done(nil, @"This iOS has no way to start LiveContainer's JIT helper.");
        return;
    }
    NSError *error = nil;
    NSExtension *extension = [extensionClass extensionWithIdentifier:identifier error:&error];
    if (!extension) {
        done(nil, [NSString stringWithFormat:@"iOS wouldn't find LiveContainer's JIT helper (%@).",
                   error.localizedDescription ?: @"no reason given"]);
        return;
    }
    @synchronized (liveLock) {
        [liveExtensions addObject:extension];
    }

    // Exactly one of the blocks below answers, whichever comes first.
    NSObject *lock = [NSObject new];
    __block BOOL answered = NO;
    __weak NSExtension *weakExtension = extension;
    void (^finish)(NSDictionary *, NSString *) = ^(NSDictionary *reply, NSString *failure) {
        @synchronized (lock) {
            if (answered) return;
            answered = YES;
        }
        @synchronized (liveLock) {
            if (weakExtension) [liveExtensions removeObject:weakExtension];
        }
        done(reply, failure);
    };
    [extension setRequestCompletionBlock:^(NSUUID *requestID, NSArray *items) {
        NSExtensionItem *item = items.firstObject;
        NSDictionary *reply = [item isKindOfClass:NSExtensionItem.class] ? item.userInfo : nil;
        finish([reply isKindOfClass:NSDictionary.class] ? reply : @{}, nil);
    }];
    [extension setRequestCancellationBlock:^(NSUUID *requestID, NSError *cancelError) {
        finish(nil, [NSString stringWithFormat:@"The JIT helper was cancelled (%@).",
                     cancelError.localizedDescription ?: @"no reason given"]);
    }];
    [extension setRequestInterruptionBlock:^(NSUUID *requestID) {
        finish(nil, @"The JIT helper stopped before it answered.");
    }];

    NSExtensionItem *item = [NSExtensionItem new];
    item.userInfo = request;
    [extension beginExtensionRequestWithInputItems:@[item] completion:^(NSUUID *requestID) {
        if (!requestID) finish(nil, @"iOS wouldn't start the JIT helper.");
    }];
}

static NSError *LCJITError(NSString *message) {
    return [NSError errorWithDomain:@"LCJITHelper" code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

NSDictionary *LCJITHelperRun(NSDictionary *request, NSTimeInterval timeout, NSError **error) {
    NSObject *token = [NSObject new];
    __block BOOL answered = NO;
    __block NSDictionary *reply = nil;
    __block NSString *failure = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    LCJITBegin(request, ^(NSDictionary *r, NSString *f) {
        @synchronized (token) {
            if (answered) return;
            answered = YES;
            reply = r;
            failure = f;
        }
        dispatch_semaphore_signal(sem);
    });
    if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC))) != 0) {
        if (error) *error = LCJITError(@"The JIT helper did not answer in time.");
        return nil;
    }
    if (!reply) {
        if (error) *error = LCJITError(failure ?: @"The JIT helper failed.");
        return nil;
    }
    return reply;
}

static BOOL LCJITProcessIsDebugged(pid_t pid) {
    uint32_t flags = 0;
    if (csops(pid, 0, &flags, sizeof flags) != 0) return NO;
    return (flags & LC_CS_DEBUGGED) != 0;
}

/// Logs the helper's reply and keeps it for Settings ("Last result").
static void LCJITStoreResult(NSDictionary *reply, NSString *failure) {
    NSString *summary = [reply[@"summary"] isKindOfClass:NSString.class] ? reply[@"summary"] : nil;
    if (!summary.length) summary = failure ?: @"no reply";
    BOOL ok = [reply[@"ok"] boolValue];
    NSLog(@"[LCJITHelper] enable reply: %@%@%@", ok ? @"ok" : @"FAILED", summary.length ? @": " : @"", summary ?: @"");
    NSDictionary *result = @{@"ok": @(ok), @"summary": summary ?: @"", @"at": @([[NSDate date] timeIntervalSince1970])};
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:result forKey:@"LCBuiltInJITLastResult"];
    [defaults synchronize];
}

/// The "enable" request for `pid`: pairing bytes from LCJITPairingPath() and
/// the script ("universal", "legacy" or "js:<base64>"). Nil and `message` set
/// when there is no pairing file or no helper.
static NSMutableDictionary *LCJITEnableRequest(pid_t pid, NSString *_Nullable script, NSString *_Nullable *_Nullable message) {
    NSData *pairing = [NSData dataWithContentsOfFile:LCJITPairingPath()];
    if (pairing.length == 0) {
        if (message) *message = @"No pairing file. Import one in LiveContainer Settings > JIT.";
        return nil;
    }
    if (!LCJITHelperBundle().bundleIdentifier) {
        if (message) *message = @"LiveContainer's JIT helper (LCJITHelper.appex) is missing from the app. Install LiveContainer with its extensions kept.";
        return nil;
    }
    NSMutableDictionary *request = [@{
        @"op": @"enable",
        @"pid": @(pid),
        @"pairing": pairing,
        @"script": script.length ? script : @"universal",
    } mutableCopy];
    NSInteger port = [[NSUserDefaults standardUserDefaults] integerForKey:@"LCBuiltInJITPort"];
    if (port > 0 && port <= 65535) request[@"port"] = @(port);
    if (lcJITLowHoleFlagAddress) request[@"flag"] = @(lcJITLowHoleFlagAddress);
    return request;
}

BOOL LCJITHelperAttach(pid_t pid, NSString *_Nullable script, NSTimeInterval timeout,
                       NSString *_Nullable *_Nullable errorMessage) {
    NSMutableDictionary *request = LCJITEnableRequest(pid, script, errorMessage);
    if (!request) return NO;

    NSObject *token = [NSObject new];
    __block BOOL answered = NO;
    __block BOOL helperOK = NO;
    __block NSString *helperSummary = nil;
    LCJITBegin(request, ^(NSDictionary *reply, NSString *failure) {
        NSString *summary = [reply[@"summary"] isKindOfClass:NSString.class] ? reply[@"summary"] : (failure ?: @"no reply");
        BOOL ok = [reply[@"ok"] boolValue];
        @synchronized (token) {
            answered = YES;
            helperOK = ok;
            helperSummary = summary;
        }
        LCJITStoreResult(reply, failure);
    });

    // This runs before the guest loads (LiveContainerMain, before
    // invokeAppMain), so the main thread is ours to wait on. Pumping the run
    // loop lets the helper's reply (which may come on the main queue) through,
    // so a helper that failed before attaching is noticed at once. While the
    // debugger is attached every thread of this process is stopped; the poll
    // goes on when the script continues it.
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while ([deadline timeIntervalSinceNow] > 0) {
        if (LCJITProcessIsDebugged(pid)) return YES;
        @synchronized (token) {
            if (answered && !helperOK) {
                if (errorMessage) *errorMessage = helperSummary ?: @"The JIT helper failed.";
                return NO;
            }
        }
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
    if (LCJITProcessIsDebugged(pid)) return YES;
    NSString *detail = nil;
    @synchronized (token) {
        detail = helperSummary;
    }
    if (errorMessage) {
        if (detail.length) {
            *errorMessage = [NSString stringWithFormat:@"Timed out waiting for the debugger (%@). Check LocalDevVPN and the pairing file, then try again.", detail];
        } else {
            *errorMessage = @"Timed out waiting for the debugger. Check that LocalDevVPN is connected and a pairing file is imported, then try again.";
        }
    }
    return NO;
}

BOOL LCJITHelperAttachInBackground(pid_t pid, NSString *_Nullable script,
                                   NSString *_Nullable *_Nullable errorMessage) {
    NSMutableDictionary *request = LCJITEnableRequest(pid, script, errorMessage);
    if (!request) return NO;

    NSObject *token = [NSObject new];
    __block BOOL finished = NO;
    __block BOOL ok = NO;
    __block NSString *message = nil;
    LCJITBegin(request, ^(NSDictionary *reply, NSString *failure) {
        @synchronized (token) {
            finished = YES;
            ok = reply[@"ok"] != nil && [reply[@"ok"] boolValue];
            message = reply ? nil : (failure ?: @"The JIT helper failed.");
        }
        LCJITStoreResult(reply, failure);
        // A helper that answered with a failure before attaching leaves
        // LiveProcess.appex waiting for a debugger that will not come: stop it.
        if (!reply || !ok) LCJITCancelMultitask();
    });
    @synchronized (token) {
        if (finished && !ok) {
            if (errorMessage) *errorMessage = message ?: @"The JIT helper failed.";
            return NO;
        }
    }
    return YES;
}

BOOL LCJITWaitForDebugger(NSTimeInterval timeout, NSString *_Nullable *_Nullable errorMessage) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while ([deadline timeIntervalSinceNow] > 0) {
        if (LCJITProcessIsDebugged(getpid())) return YES;
        // The pending flag comes from the app group when the signing shares it,
        // or from LiveProcess's own defaults when LiveContainer passed it in the
        // extension request (AppSceneViewController -> LiveProcess/main.m).
        NSUserDefaults *shared = LCJITSharedDefaults();
        if (![shared boolForKey:LC_SHARED_PENDING_KEY] && ![NSUserDefaults.standardUserDefaults boolForKey:LC_SHARED_PENDING_KEY]) {
            if (errorMessage) *errorMessage = @"The JIT helper could not be started.";
            return NO;
        }
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
    if (LCJITProcessIsDebugged(getpid())) return YES;
    if (errorMessage) *errorMessage = @"Timed out waiting for the debugger.";
    return NO;
}
