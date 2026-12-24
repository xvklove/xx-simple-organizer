// SPDX-License-Identifier: MIT
//
// LurosBootstrap.h — spell a bootstrap path the way your own compiled
// code must open it, on both roothide and rootless, from one source.
#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>

#if defined(LUROS_BOOTSTRAP_ROOTHIDE) || defined(JBO_ROOTHIDE) || defined(PO2_ROOTHIDE)
#define JB_BUILD_ROOTHIDE 1
#endif

static inline NSString *_Nullable LurosBootstrapRoot(void) {
#if defined(JB_BUILD_ROOTHIDE)
    static NSString *root;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        static const char anchor = 0;
        Dl_info info;
        if (dladdr(&anchor, &info) == 0 || info.dli_fname == NULL) {
            return;
        }
        NSArray<NSString *> *parts =
            [@(info.dli_fname) componentsSeparatedByString:@"/"];
        for (NSUInteger i = 0; i < parts.count; i++) {
            if ([parts[i] hasPrefix:@".jbroot-"]) {
                root = [[parts subarrayWithRange:NSMakeRange(0, i + 1)]
                    componentsJoinedByString:@"/"];
                break;
            }
        }
    });
    return root;
#elif defined(LUROS_BOOTSTRAP_ROOTLESS) || defined(JBO_ROOTLESS) || defined(PO2_ROOTLESS)
    return @"/var/jb";
#else
    return @"";  // rootful: no prefix
#endif
}

static inline NSString *_Nullable LurosBootstrapPath(NSString *_Nonnull path) {
    NSString *root = LurosBootstrapRoot();
    return root == nil ? nil : [root stringByAppendingString:path];
}
