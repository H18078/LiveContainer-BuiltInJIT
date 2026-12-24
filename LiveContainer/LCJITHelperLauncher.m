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
#import "utils.h"

#import <dlfcn.h>
#import <sys/time.h>
#import <unistd.h>

// CS_DEBUGGED: the code-signing flag iOS sets on a process a debugger has attached
// to (csops, as checkJITEnabled in LCBootstrap.m reads it).
#define LC_CS_DEBUGGED 0x10000000u

// NSExtension's private completion block; FoundationPrivate.h declares the others.
@interface NSExtension (LCJITHelperCompletion)
- (void)setRequestCompletionBlock:(void (^)(NSUUID *requestID, NSArray *items))block;
@end

// Each NSExtension is kept until its request ends: released mid-request, it
// drops it.
static NSMutableArray *liveExtensions;
static NSObject *liveLock;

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

static BOOL LCJITIsDebugged(void) {
    uint32_t flags = 0;
    if (csops(getpid(), 0, &flags, sizeof flags) != 0) return NO;
    return (flags & LC_CS_DEBUGGED) != 0;
}

BOOL LCJITHelperAttach(pid_t pid, NSTimeInterval timeout, NSString **errorMessage) {
    NSData *pairing = [NSData dataWithContentsOfFile:LCJITPairingPath()];
    if (pairing.length == 0) {
        if (errorMessage) *errorMessage = @"No pairing file. Import one in LiveContainer Settings > JIT.";
        return NO;
    }
    NSMutableDictionary *request = [@{
        @"op": @"enable",
        @"pid": @(pid),
        @"pairing": pairing,
        @"script": @"legacy",
    } mutableCopy];
    NSInteger port = [[NSUserDefaults standardUserDefaults] integerForKey:@"LCBuiltInJITPort"];
    if (port > 0 && port <= 65535) request[@"port"] = @(port);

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
        NSLog(@"[LCJITHelper] enable reply: %@%@%@", ok ? @"ok" : @"FAILED", summary.length ? @": " : @"", summary ?: @"");
        NSDictionary *result = @{@"ok": @(ok), @"summary": summary ?: @"", @"at": @([[NSDate date] timeIntervalSince1970])};
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setObject:result forKey:@"LCBuiltInJITLastResult"];
        [defaults synchronize];
    });

    // This runs before the guest loads (LiveContainerMain, before
    // invokeAppMain), so the main thread is ours to wait on. Pumping the run
    // loop lets the helper's reply (which may come on the main queue) through,
    // so a helper that failed before attaching is noticed at once. While the
    // debugger is attached every thread of this process is stopped; the poll
    // goes on when the script continues it.
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while ([deadline timeIntervalSinceNow] > 0) {
        if (LCJITIsDebugged()) return YES;
        @synchronized (token) {
            if (answered && !helperOK) {
                if (errorMessage) *errorMessage = helperSummary ?: @"The JIT helper failed.";
                return NO;
            }
        }
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
    if (LCJITIsDebugged()) return YES;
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
