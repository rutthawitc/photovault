// The macOS side of dialogs.blood and heic.blood: what dialogs_win.c and heic_win.c do on Windows.
// Paths are UTF-8, one per line. Functions that return paths give the number of bytes written,
// 0 if the user cancelled, or -1 on failure.
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#include <stdint.h>
#include <string.h>

#include "icons_mac.h"

static NSString *text_of(const uint8_t *bytes, size_t len) {
    return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding];
}

// Writes each path and a newline. Paths that don't fit, or hold a newline, are left out.
static int64_t write_paths(NSArray<NSURL *> *urls, uint8_t *out, size_t cap) {
    size_t at = 0;
    for (NSURL *url in urls) {
        const char *path = url.fileSystemRepresentation;
        size_t n = strlen(path);
        if (n + 1 > cap - at || strchr(path, '\n')) continue;
        memcpy(out + at, path, n);
        out[at + n] = '\n';
        at += n + 1;
    }
    return (int64_t)at;
}

static int64_t pick(NSOpenPanel *panel, uint8_t *out, size_t cap) {
    if ([panel runModal] != NSModalResponseOK) return 0;
    int64_t written = write_paths(panel.URLs, out, cap);
    return written > 0 ? written : -1;
}

int64_t photo_vault_pick_photos(uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.message = @"Import photos";
        panel.allowsMultipleSelection = YES;
        NSMutableArray<UTType *> *types = [NSMutableArray array];
        for (NSString *ext in @[ @"jpg", @"jpeg", @"heic", @"heif", @"png", @"webp", @"gif", @"bmp", @"tif", @"tiff", @"tga", @"qoi" ]) {
            UTType *type = [UTType typeWithFilenameExtension:ext];
            if (type) [types addObject:type];
        }
        panel.allowedContentTypes = types;
        return pick(panel, out, cap);
    }
}

int64_t photo_vault_pick_folder(const uint8_t *title, size_t title_len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.message = text_of(title, title_len) ?: @"";
        panel.canChooseDirectories = YES;
        panel.canChooseFiles = NO;
        panel.canCreateDirectories = YES;
        return pick(panel, out, cap);
    }
}

// Moves one file to the Trash. Returns 1 only if the file is gone afterwards. Where there's no
// Trash, such as some network drives, the file stays.
int64_t photo_vault_recycle(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSString *file = text_of(path, len);
        if (!file.length) return 0;
        NSFileManager *files = NSFileManager.defaultManager;
        return [files trashItemAtURL:[NSURL fileURLWithPath:file] resultingItemURL:nil error:NULL] &&
               ![files fileExistsAtPath:file];
    }
}

// For problems before the window opens.
void photo_vault_alert(const uint8_t *text, size_t len) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        [NSApp activateIgnoringOtherApps:YES];
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"Photo Vault";
        alert.informativeText = text_of(text, len) ?: @"Photo Vault couldn't start.";
        [alert runModal];
    }
}

// Files dropped on the window wait here until the app asks for them.
static NSArray<NSURL *> *dropped;
static __weak NSWindow *drop_target;

static NSArray<NSURL *> *files_in(id<NSDraggingInfo> drag) {
    return [drag.draggingPasteboard readObjectsForClasses:@[ NSURL.class ]
                                                  options:@{NSPasteboardURLReadingFileURLsOnlyKey : @YES}];
}

static NSDragOperation drag_entered(id self, SEL cmd, id<NSDraggingInfo> drag) {
    (void)self, (void)cmd;
    return files_in(drag).count ? NSDragOperationCopy : NSDragOperationNone;
}

static BOOL perform_drag(id self, SEL cmd, id<NSDraggingInfo> drag) {
    (void)self, (void)cmd;
    NSArray<NSURL *> *urls = files_in(drag);
    if (!urls.count) return NO;
    dropped = [urls copy];
    [NSApp activateIgnoringOtherApps:YES];
    // The app loop sleeps until there's an event. This empty one is what its library wakes it with.
    NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                       location:NSZeroPoint
                                  modifierFlags:0
                                      timestamp:0
                                   windowNumber:0
                                        context:nil
                                        subtype:0
                                          data1:0
                                          data2:0];
    [NSApp postEvent:wake atStart:NO];
    return YES;
}

// The window belongs to the UI library. AppKit offers drags to a window's delegate, so the two
// methods that take them are added to the delegate's class.
static void accept_drops_on(NSWindow *window) {
    id<NSWindowDelegate> delegate = window.delegate;
    if (!delegate) return;
    class_addMethod([delegate class], @selector(draggingEntered:), (IMP)drag_entered, "Q@:@");
    class_addMethod([delegate class], @selector(performDragOperation:), (IMP)perform_drag, "c@:@");
    [window registerForDraggedTypes:@[ NSPasteboardTypeFileURL ]];
    drop_target = window;
}

// Lets the app's window take dropped files. Safe to call often.
void photo_vault_accept_drops(void) {
    if (drop_target) return;
    @autoreleasepool {
        for (NSWindow *window in NSApp.windows) {
            if (window.visible && ![window isKindOfClass:NSPanel.class]) {
                accept_drops_on(window);
                return;
            }
        }
    }
}

int64_t photo_vault_take_drops(uint8_t *out, size_t cap) {
    @autoreleasepool {
        int64_t written = write_paths(dropped ?: @[], out, cap);
        dropped = nil;
        return written;
    }
}

int64_t photo_vault_drops_waiting(void) { return (int64_t)dropped.count; }

// 1 when macOS itself is shown in Thai.
int64_t photo_vault_is_thai(void) {
    @autoreleasepool {
        return [NSLocale.preferredLanguages.firstObject hasPrefix:@"th"];
    }
}

int64_t photo_vault_is_mac(void) { return 1; }

// The icon font is built into the app, so there's no file to lose.
void photo_vault_register_icons(void) {
    static BOOL done;
    if (done) return;
    done = YES;
    CGDataProviderRef data = CGDataProviderCreateWithData(NULL, icon_font, sizeof icon_font, NULL);
    CGFontRef font = CGFontCreateWithDataProvider(data);
    // Its replacement only takes files.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (font) CTFontManagerRegisterGraphicsFont(font, NULL);
#pragma clang diagnostic pop
    CGFontRelease(font);
    CGDataProviderRelease(data);
}

// HEIC and HEIF photos. macOS can always read them, so there's no "missing extension" answer here.

static CGImageSourceRef open_photo(const uint8_t *data, size_t len) {
    if (len == 0 || len > 0x7fffffff) return NULL;
    CFDataRef bytes = CFDataCreateWithBytesNoCopy(NULL, data, (CFIndex)len, kCFAllocatorNull);
    CGImageSourceRef source = CGImageSourceCreateWithData(bytes, NULL);
    CFRelease(bytes);
    return source;
}

// The size as shown, after the photo's own rotation.
static int upright_size(CGImageSourceRef source, size_t *w, size_t *h) {
    if (!source) return 0;
    NSDictionary *about = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), NULL));
    size_t width = [about[(__bridge id)kCGImagePropertyPixelWidth] unsignedLongValue];
    size_t height = [about[(__bridge id)kCGImagePropertyPixelHeight] unsignedLongValue];
    int turned = [about[(__bridge id)kCGImagePropertyOrientation] intValue] >= 5;
    *w = turned ? height : width;
    *h = turned ? width : height;
    return width > 0 && height > 0 && width <= 0xffff && height <= 0xffff;
}

// The width in the high 32 bits and the height in the low ones.
int64_t photo_vault_heic_size(const uint8_t *data, size_t len) {
    @autoreleasepool {
        CGImageSourceRef source = open_photo(data, len);
        size_t w = 0, h = 0;
        int ok = upright_size(source, &w, &h);
        if (source) CFRelease(source);
        return ok ? (int64_t)w << 32 | (int64_t)h : -1;
    }
}

// Fills `out` with sRGB RGBA rows. `cap` must be exactly width * height * 4. Returns 1.
int64_t photo_vault_heic_pixels(const uint8_t *data, size_t len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        CGImageSourceRef source = open_photo(data, len);
        size_t w = 0, h = 0;
        CGImageRef image = NULL;
        if (upright_size(source, &w, &h) && (uint64_t)w * h * 4 == cap) {
            // A "thumbnail" as large as the photo is the way to have ImageIO turn it upright.
            image = CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), (__bridge CFDictionaryRef) @{
                (__bridge id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
                (__bridge id)kCGImageSourceCreateThumbnailWithTransform : @YES,
                (__bridge id)kCGImageSourceThumbnailMaxPixelSize : @(MAX(w, h)),
            });
        }
        int64_t result = -1;
        if (image) {
            // Drawing into sRGB converts the Display P3 colours iPhones save.
            CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGContextRef canvas = CGBitmapContextCreate(out, w, h, 8, w * 4, srgb, (uint32_t)kCGImageAlphaPremultipliedLast);
            if (canvas) {
                memset(out, 0, cap);
                CGContextDrawImage(canvas, CGRectMake(0, 0, w, h), image);
                CGContextRelease(canvas);
                // The window expects colours that aren't multiplied by their transparency.
                for (size_t i = 0; i < cap; i += 4) {
                    unsigned a = out[i + 3];
                    if (a > 0 && a < 255)
                        for (int c = 0; c < 3; c++) out[i + c] = (uint8_t)MIN(255u, (out[i + c] * 255u + a / 2) / a);
                }
                result = 1;
            }
            CGColorSpaceRelease(srgb);
            CGImageRelease(image);
        }
        if (source) CFRelease(source);
        return result;
    }
}
