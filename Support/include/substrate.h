// SPDX-License-Identifier: MIT
// The substrate-compatible hooking interface Luros's tweak templates call.
#pragma once

#include <objc/runtime.h>

#ifdef __cplusplus
extern "C" {
#endif

#define LUROS_SUBSTRATE_EXPORT extern __attribute__((visibility("default")))

typedef const void *MSImageRef;

LUROS_SUBSTRATE_EXPORT void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
LUROS_SUBSTRATE_EXPORT void MSHookFunction(void *symbol, void *replace, void **result);
LUROS_SUBSTRATE_EXPORT MSImageRef MSGetImageByName(const char *file);
LUROS_SUBSTRATE_EXPORT void *MSFindSymbol(MSImageRef image, const char *name);

#undef LUROS_SUBSTRATE_EXPORT

#ifdef __cplusplus
}
#endif
