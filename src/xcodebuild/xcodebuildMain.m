/* Copyright (C) 2026, LibreDarwin
 * SPDX-License-Identifier: BSD-3-Clause
 */

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <stdlib.h>
#import <string.h>

#import <Xcode3Core/Xcode3CommandLineBuildTool.h>
#import "xcodebuildLoader.h"

extern int xcodebuild_run(int argc, char **argv);

static int (*IDEToolsBuildFunction)(int, char **);

static long
IDEToolsBuildHandler(CFArrayRef arguments, CFDictionaryRef environment,
                     CFTypeRef standardInput, CFTypeRef standardOutput,
                     CFTypeRef standardError)
{
    (void)standardInput;
    (void)standardOutput;
    (void)standardError;

    NSArray<NSString *> *args = (__bridge NSArray *)arguments;
    NSDictionary<NSString *, NSString *> *env =
        (__bridge NSDictionary *)environment;
    int argc = (int)args.count + 1;
    char **argv = calloc((size_t)argc + 1, sizeof(char *));
    long status;
    NSArray *processArguments = [NSProcessInfo processInfo].arguments;
    NSString *executable = processArguments.count > 0
        ? [processArguments objectAtIndex:0] : @"xcodebuild";

    if (argv == NULL)
        return 1;
    argv[0] = strdup(executable.UTF8String ?: "xcodebuild");
    for (int i = 0; i < (int)args.count; i++) {
        const char *value = [args[(NSUInteger)i] UTF8String];
        argv[i + 1] = strdup(value ?: "");
        if (argv[i + 1] == NULL)
            break;
    }

    for (NSString *key in env) {
        const char *name = key.UTF8String;
        const char *value = [env[key] UTF8String];
        if (name != NULL && value != NULL)
            setenv(name, value, 1);
    }

    status = IDEToolsBuildFunction(argc, argv);

    for (int i = 0; i < argc && argv[i] != NULL; i++)
        free(argv[i]);
    free(argv);
    return status;
}

@interface IDEToolsPreIDEHandler : NSObject
@property (nonatomic, strong) NSFileHandle *inputFileHandle;
@property (nonatomic, strong) NSFileHandle *outputFileHandle;
@property (nonatomic, strong) NSFileHandle *errorFileHandle;
- (long)runWithArguments:(NSArray<NSString *> *)arguments;
@end

@implementation IDEToolsPreIDEHandler

- (long)runWithArguments:(NSArray<NSString *> *)arguments
{
    static const char *path = "@rpath/libxcodebuildLoader.dylib";
    XcodeBuildMainFunction entry;
    void *handle = dlopen(path, RTLD_LAZY);
    long status;

    if (handle == NULL)
        return 1;
    entry = (XcodeBuildMainFunction)dlsym(handle, "XcodeBuildMain");
    if (entry == NULL) {
        dlclose(handle);
        return 1;
    }

    Xcode3CommandLineBuildToolSetHandler(IDEToolsBuildHandler);
    status = entry(true, (__bridge CFArrayRef)arguments,
                   (__bridge CFTypeRef)self.inputFileHandle,
                   (__bridge CFTypeRef)self.outputFileHandle,
                   (__bridge CFTypeRef)self.errorFileHandle);
    return status;
}

@end

int
main(int argc, char **argv)
{
    @autoreleasepool {
        IDEToolsPreIDEHandler *handler = [[IDEToolsPreIDEHandler alloc] init];
        NSMutableArray<NSString *> *arguments =
            [NSMutableArray arrayWithCapacity:(NSUInteger)argc];

        handler.inputFileHandle = [NSFileHandle fileHandleWithStandardInput];
        handler.outputFileHandle = [NSFileHandle fileHandleWithStandardOutput];
        handler.errorFileHandle = [NSFileHandle fileHandleWithStandardError];
        for (int i = 0; i < argc; i++) {
            NSString *argument = [NSString stringWithUTF8String:argv[i]];
            [arguments addObject:argument ?: @""];
        }
        IDEToolsBuildFunction = xcodebuild_run;
        return (int)[handler runWithArguments:arguments];
    }
}
