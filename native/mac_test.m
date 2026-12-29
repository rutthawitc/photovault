// Checks the parts of mac.m that need no one at the keyboard. Run with scripts/test-mac.sh.
#include "mac.m"
#include <assert.h>

// A w x h HEIC, red on the left half and blue on the right, tagged with an EXIF orientation.
static NSData *heic(size_t w, size_t h, int orientation) {
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, srgb, (uint32_t)kCGImageAlphaNoneSkipLast);
    CGContextSetRGBFillColor(c, 1, 0, 0, 1);
    CGContextFillRect(c, CGRectMake(0, 0, w / 2.0, h));
    CGContextSetRGBFillColor(c, 0, 0, 1, 1);
    CGContextFillRect(c, CGRectMake(w / 2.0, 0, w / 2.0, h));
    CGImageRef image = CGBitmapContextCreateImage(c);
    NSMutableData *out = [NSMutableData data];
    CGImageDestinationRef to = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, CFSTR("public.heic"), 1, NULL);
    assert(to);
    CGImageDestinationAddImage(to, image, (__bridge CFDictionaryRef) @{(__bridge id)kCGImagePropertyOrientation : @(orientation)});
    assert(CGImageDestinationFinalize(to));
    CFRelease(to);
    CGImageRelease(image);
    CGContextRelease(c);
    CGColorSpaceRelease(srgb);
    return out;
}

static int is_red(const uint8_t *p) { return p[0] > 200 && p[2] < 60 && p[3] == 255; }
static int is_blue(const uint8_t *p) { return p[2] > 200 && p[0] < 60 && p[3] == 255; }

static void test_heic(void) {
    static uint8_t out[64 * 32 * 4];
    NSData *flat = heic(64, 32, 1);
    assert(photo_vault_heic_size(flat.bytes, flat.length) == ((int64_t)64 << 32 | 32));
    assert(photo_vault_heic_pixels(flat.bytes, flat.length, out, sizeof out) == 1);
    assert(is_red(out + (16 * 64 + 8) * 4) && is_blue(out + (16 * 64 + 56) * 4));
    // Orientation 6 is a quarter turn clockwise: the left half ends up on top.
    NSData *turned = heic(64, 32, 6);
    assert(photo_vault_heic_size(turned.bytes, turned.length) == ((int64_t)32 << 32 | 64));
    assert(photo_vault_heic_pixels(turned.bytes, turned.length, out, sizeof out) == 1);
    assert(is_red(out + (8 * 32 + 16) * 4) && is_blue(out + (56 * 32 + 16) * 4));
    assert(photo_vault_heic_pixels(flat.bytes, flat.length, out, 16) == -1);
    assert(photo_vault_heic_size((const uint8_t *)"not a photo", 11) == -1);
}

static void test_recycle(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                                                 [NSString stringWithFormat:@"photo-vault-test-%@.txt", NSUUID.UUID.UUIDString]];
    assert([@"x" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    const char *utf8 = path.UTF8String;
    assert(photo_vault_recycle((const uint8_t *)utf8, strlen(utf8)) == 1);
    assert(![NSFileManager.defaultManager fileExistsAtPath:path]);
    assert(photo_vault_recycle((const uint8_t *)utf8, strlen(utf8)) == 0);
}

@interface TestDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@end
@implementation TestDrag
@end
@interface TestDelegate : NSObject <NSWindowDelegate>
@end
@implementation TestDelegate
@end

static void test_drops(void) {
    [NSApplication sharedApplication];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered
                                                       defer:YES];
    TestDelegate *delegate = [TestDelegate new];
    window.delegate = delegate;
    accept_drops_on(window);
    TestDrag *drag = [TestDrag new];
    drag.draggingPasteboard = [NSPasteboard pasteboardWithUniqueName];
    [drag.draggingPasteboard clearContents];
    [drag.draggingPasteboard writeObjects:@[ [NSURL fileURLWithPath:@"/tmp/a b.jpg"], [NSURL fileURLWithPath:@"/tmp/วันหยุด.heic"] ]];
    id<NSDraggingDestination> to = (id)delegate;
    assert([to draggingEntered:(id)drag] == NSDragOperationCopy);
    assert([to performDragOperation:(id)drag]);
    assert(photo_vault_drops_waiting() == 2);
    uint8_t out[256];
    int64_t n = photo_vault_take_drops(out, sizeof out);
    NSString *got = [[NSString alloc] initWithBytes:out length:(NSUInteger)n encoding:NSUTF8StringEncoding];
    assert([got isEqualToString:@"/tmp/a b.jpg\n/tmp/วันหยุด.heic\n"]);
    assert(photo_vault_drops_waiting() == 0);
    [drag.draggingPasteboard releaseGlobally];
}

static void test_icons(void) {
    photo_vault_register_icons();
    photo_vault_register_icons(); // harmless twice
    CTFontRef font = CTFontCreateWithName(CFSTR("Photo Vault Icons"), 16, NULL);
    assert([CFBridgingRelease(CTFontCopyFamilyName(font)) isEqualToString:@"Photo Vault Icons"]);
    UniChar lock = 0xE72E;
    CGGlyph glyph = 0;
    assert(CTFontGetGlyphsForCharacters(font, &lock, &glyph, 1) && glyph);
    CFRelease(font);
}

int main(void) {
    @autoreleasepool {
        test_heic();
        test_recycle();
        test_drops();
        test_icons();
        assert(photo_vault_is_mac() == 1);
        puts("mac.m: all checks passed");
    }
}
