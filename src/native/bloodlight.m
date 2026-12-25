// The few AppKit calls Blood's UI package has no API for.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <ServiceManagement/ServiceManagement.h>
#import <objc/runtime.h>

// From Blood's UI host: queues an input event for the window and wakes it.
uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b);

enum { EVENT_HOTKEY = 11 };

static uint64_t g_host;
static bool g_launched_at_login;
static NSPanel *g_panel;
static bool g_shown;

static NSString *string(const uint8_t *bytes, size_t len) {
    return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding];
}

// macOS takes no frames from a panel it has just put on screen until it counts as visible, some
// 50 ms later. It only has three to give, and asking for another blocks the app for a second.
@interface BloodlightLayer : CAMetalLayer
@end

@implementation BloodlightLayer
- (id<CAMetalDrawable>)nextDrawable {
    static bool waiting;
    if (!g_panel.isVisible || g_panel.occlusionState & NSWindowOcclusionStateVisible) {
        waiting = false;
    } else {
        // Blood draws a frame it could not have again.
        if (waiting) return nil;
        waiting = true;
    }
    return [super nextDrawable];
}
@end

static CALayer *metal_layer(CALayer *layer) {
    if ([layer isMemberOfClass:CAMetalLayer.class]) return layer;
    for (CALayer *inner in layer.sublayers) {
        CALayer *found = metal_layer(inner);
        if (found) return found;
    }
    return nil;
}

@interface BloodlightEvents : NSObject
@end

@implementation BloodlightEvents
// Opening the app again while it runs shows the panel, as hotkey 0.
- (void)reopen:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    (void)event;
    (void)reply;
    if (g_host) blood_ui_post_event(g_host, EVENT_HOTKEY, 0, 0, 0);
}
- (void)panelLostKey:(NSNotification *)note {
    (void)note;
    g_panel.alphaValue = 0;
}
- (void)panelGotKey:(NSNotification *)note {
    (void)note;
    g_panel.alphaValue = g_shown;
}
@end

// The launch event is only current while AppKit finishes launching, which the UI host does
// before Blood code can ask.
__attribute__((constructor)) static void watch_launch(void) {
    [NSNotificationCenter.defaultCenter
        addObserverForName:NSApplicationDidFinishLaunchingNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
        (void)note;
        NSAppleEventDescriptor *event = NSAppleEventManager.sharedAppleEventManager.currentAppleEvent;
        if (event.eventID == kAEOpenApplication) {
            g_launched_at_login =
                [event paramDescriptorForKeyword:keyAEPropData].enumCodeValue == keyAELaunchedAsLogInItem;
        }
    }];
}

// ATSApplicationFontsPath in Info.plist would do this, but it skips WOFF2.
void bloodlight_load_fonts(void) {
    for (NSURL *font in [NSBundle.mainBundle URLsForResourcesWithExtension:@"woff2" subdirectory:@"fonts"]) {
        CFErrorRef error = NULL;
        if (CTFontManagerRegisterFontsForURL((__bridge CFURLRef)font, kCTFontManagerScopeProcess, &error)) continue;
        NSError *reason = CFBridgingRelease(error);
        fprintf(stderr, "bloodlight: could not load %s: %s\n", font.lastPathComponent.UTF8String,
                reason.localizedDescription.UTF8String);
    }
}

void bloodlight_attach(uint64_t host) {
    static BloodlightEvents *events;
    g_host = host;
    if (events) return;
    for (NSWindow *window in NSApp.windows) {
        if (![window isKindOfClass:NSPanel.class]) continue;
        g_panel = (NSPanel *)window;
        g_panel.animationBehavior = NSWindowAnimationBehaviorNone;
        g_panel.alphaValue = 0;
        // Blood has the panel join every Space, but once any app leaves full screen macOS keeps a
        // hidden panel on only one of them. Moving to the active Space on each opening still works.
        g_panel.collectionBehavior =
            NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
        CALayer *layer = metal_layer(window.contentView.layer);
        if (layer) object_setClass(layer, BloodlightLayer.class);
        else fprintf(stderr, "bloodlight: found no layer to draw in\n");
    }
    events = [BloodlightEvents new];
    // AppKit greys the glass as soon as the panel loses the keyboard, which would show until Blood
    // gets to close it.
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:events selector:@selector(panelLostKey:) name:NSWindowDidResignKeyNotification object:g_panel];
    [center addObserver:events selector:@selector(panelGotKey:) name:NSWindowDidBecomeKeyNotification object:g_panel];
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:events
                                                     andSelector:@selector(reopen:reply:)
                                                   forEventClass:kCoreEventClass
                                                      andEventID:kAEReopenApplication];
}

void bloodlight_set_shown(uint32_t shown) {
    g_shown = shown;
    g_panel.alphaValue = g_shown;
}

uint32_t bloodlight_launched_at_login(void) { return g_launched_at_login; }

uint32_t bloodlight_reduce_motion(void) {
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

uint64_t bloodlight_display_name(const uint8_t *path, size_t len, uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSString *file = string(path, len);
        if (!file) return 0;
        NSString *name = [NSFileManager.defaultManager displayNameAtPath:file];
        if ([name hasSuffix:@".app"]) name = name.stringByDeletingPathExtension;
        NSData *utf8 = [name dataUsingEncoding:NSUTF8StringEncoding];
        if (utf8.length == 0 || utf8.length > cap) return 0;
        memcpy(out, utf8.bytes, utf8.length);
        return utf8.length;
    }
}

void bloodlight_icon(const uint8_t *path, size_t len, uint8_t *out, size_t count) {
    @autoreleasepool {
        size_t side = (size_t)sqrt(count / 4.0);
        // The path behind a link, or the icon would carry an alias arrow.
        NSString *file = string(path, len).stringByResolvingSymlinksInPath;
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef context = CGBitmapContextCreate(out, side, side, 8, side * 4, space, (uint32_t)kCGImageAlphaPremultipliedLast);
        if (file && context) {
            NSRect rect = NSMakeRect(0, 0, side, side);
            CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
            CGContextDrawImage(context, rect, [[NSWorkspace.sharedWorkspace iconForFile:file] CGImageForProposedRect:&rect context:nil hints:nil]);
            // The UI host takes colors that are not multiplied by their alpha.
            for (size_t i = 0; i < side * side * 4; i += 4) {
                uint8_t alpha = out[i + 3];
                if (alpha == 0) continue;
                double grey = 0.2126 * out[i] + 0.7152 * out[i + 1] + 0.0722 * out[i + 2];
                memset(out + i, (uint8_t)MIN(255, grey * 255 / alpha + 0.5), 3);
            }
        }
        CGContextRelease(context);
        CGColorSpaceRelease(space);
    }
}

// Opening an app's URL like a document's makes macOS mark the app's files, which it then blocks
// and reports as Bloodlight modifying apps.
static uint32_t open_app(NSURL *app) {
    if (![app checkResourceIsReachableAndReturnError:nil]) return 0;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:app
                                        configuration:NSWorkspaceOpenConfiguration.configuration
                                    completionHandler:^(NSRunningApplication *running, NSError *error) {
        (void)running;
        if (error) NSLog(@"could not open %@: %@", app.path, error.localizedDescription);
    }];
    return 1;
}

uint32_t bloodlight_open_path(const uint8_t *path, size_t len) {
    @autoreleasepool {
        NSString *file = string(path, len);
        return file ? open_app([NSURL fileURLWithPath:file]) : 0;
    }
}

uint32_t bloodlight_open_url(const uint8_t *text, size_t len) {
    @autoreleasepool {
        NSString *address = string(text, len);
        NSURL *url = address ? [NSURL URLWithString:address] : nil;
        return url && [NSWorkspace.sharedWorkspace openURL:url];
    }
}

uint32_t bloodlight_open_bundle(const uint8_t *text, size_t len) {
    @autoreleasepool {
        NSString *identifier = string(text, len);
        if (!identifier) return 0;
        NSURL *app = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:identifier];
        return app ? open_app(app) : 0;
    }
}

// Returns 0 on failure. Without a bundle there is nothing to register, so only enabling fails.
uint32_t bloodlight_set_login_item(uint32_t enabled) {
    @autoreleasepool {
        if (!NSBundle.mainBundle.bundleIdentifier) return !enabled;
        SMAppService *service = SMAppService.mainAppService;
        bool registered = service.status == SMAppServiceStatusEnabled ||
                          service.status == SMAppServiceStatusRequiresApproval;
        if (registered == (enabled != 0)) return 1;
        NSError *error = nil;
        BOOL done = enabled ? [service registerAndReturnError:&error] : [service unregisterAndReturnError:&error];
        if (!done) NSLog(@"could not change the login item: %@", error.localizedDescription);
        return done;
    }
}
