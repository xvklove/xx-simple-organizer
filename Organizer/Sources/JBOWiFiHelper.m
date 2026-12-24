// jbowifihelper — 读取当前已保存 WiFi 的密码并写入缓存，供设置里的二维码使用。
// 独立进程运行，带 com.apple.wifi.manager-access 权限；不注入任何进程。
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <unistd.h>
#import <string.h>
#import <sys/stat.h>

typedef void *JBOMRef;
typedef JBOMRef (*JBOMCreateFn)(CFAllocatorRef, uint32_t);
typedef CFArrayRef (*JBOMCopyNetworksFn)(JBOMRef);
typedef CFStringRef (*JBOMGetSSIDFn)(JBOMRef);
typedef CFStringRef (*JBOMCopyPasswordFn)(JBOMRef);

static int JBODumpPasswords(void) {
    void *handle = dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi", RTLD_NOW);
    if (!handle) return 3;
    JBOMCreateFn create = (JBOMCreateFn)dlsym(handle, "WiFiManagerClientCreate");
    JBOMCopyNetworksFn copyNetworks = (JBOMCopyNetworksFn)dlsym(handle, "WiFiManagerClientCopyNetworks");
    JBOMGetSSIDFn getSSID = (JBOMGetSSIDFn)dlsym(handle, "WiFiNetworkGetSSID");
    JBOMCopyPasswordFn copyPassword = (JBOMCopyPasswordFn)dlsym(handle, "WiFiNetworkCopyPassword");
    if (!create || !copyNetworks || !getSSID || !copyPassword) return 4;

    usleep(600 * 1000); // 等 wifi daemon 完成 XPC 握手
    JBOMRef manager = create(kCFAllocatorDefault, 0);
    if (!manager) return 5;
    CFArrayRef known = copyNetworks(manager);
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    if (known) {
        CFIndex count = CFArrayGetCount(known);
        for (CFIndex i = 0; i < count; i++) {
            JBOMRef net = (JBOMRef)CFArrayGetValueAtIndex(known, i);
            if (!net) continue;
            CFStringRef name = getSSID(net);
            if (!name || CFGetTypeID(name) != CFStringGetTypeID() || CFStringGetLength(name) == 0) continue;
            NSString *ssid = (__bridge NSString *)name;
            CFStringRef pass = copyPassword(net);
            NSString *password = @"";
            if (pass && CFGetTypeID(pass) == CFStringGetTypeID()) password = (__bridge NSString *)pass;
            if (ssid.length && password.length) out[ssid] = password;
        }
    }
    NSString *dir = @"/var/mobile/Library/Application Support/com.xx.simpleorganizer";
    NSError *dirError = nil;
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&dirError];
    if (dirError) fprintf(stderr, "mkdir: %s\n", dirError.description.UTF8String);
    NSString *path = [dir stringByAppendingPathComponent:@"wifi_passwords.plist"];
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:out
                                                             format:NSPropertyListBinaryFormat_v1_0
                                                            options:0
                                                              error:NULL];
    if (!data) return 6;
    NSError *writeError = nil;
    if (![data writeToFile:path options:NSDataWritingAtomic error:&writeError]) {
        fprintf(stderr, "write: %s\n", writeError.description.UTF8String);
        if (![data writeToFile:path atomically:NO]) return 7;
    }
    chmod(path.fileSystemRepresentation, 0600);
    return 0;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc >= 2 && strcmp(argv[1], "dump") == 0) return JBODumpPasswords();
        return 2;
    }
}
