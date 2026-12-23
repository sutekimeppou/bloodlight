// The few AppKit calls Blood's UI package has no API for.
#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>

// From Blood's UI host: queues an input event for the window and wakes it.
uint64_t blood_ui_post_event(uint64_t host, uint64_t kind, uint64_t mods, int64_t a, int64_t b);

enum { EVENT_HOTKEY = 11 };

static uint64_t g_host;
static bool g_launched_at_login;
static NSPanel *g_panel;

static NSString *string(const uint8_t *bytes, size_t len) {
    return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding];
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

void bloodlight_attach(uint64_t host) {
    static BloodlightEvents *events;
    g_host = host;
    if (events) return;
    for (NSWindow *window in NSApp.windows) {
        if (![window isKindOfClass:NSPanel.class]) continue;
        g_panel = (NSPanel *)window;
        // The panel fades by itself; AppKit's own animation would run on top of that.
        g_panel.animationBehavior = NSWindowAnimationBehaviorNone;
        g_panel.alphaValue = 0;
        // The host paints a square behind the panel, which would show at its round corners.
        g_panel.contentView.layer.cornerRadius = 5;
        g_panel.contentView.layer.masksToBounds = YES;
    }
    events = [BloodlightEvents new];
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:events
                                                     andSelector:@selector(reopen:reply:)
                                                   forEventClass:kCoreEventClass
                                                      andEventID:kAEReopenApplication];
}

void bloodlight_set_opacity(uint32_t thousandths) { g_panel.alphaValue = thousandths / 1000.0; }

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

static int by_value(const void *a, const void *b) { return *(const uint8_t *)a - *(const uint8_t *)b; }

void bloodlight_icon(const uint8_t *path, size_t len, uint8_t *out, size_t count) {
    @autoreleasepool {
        size_t side = (size_t)sqrt((double)count);
        // The path behind a link, or the icon would carry an alias arrow.
        NSString *file = string(path, len).stringByResolvingSymlinksInPath;
        uint8_t *rgba = calloc(count, 4);
        uint8_t *sorted = malloc(count);
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef context = CGBitmapContextCreate(rgba, side, side, 8, side * 4, space, (uint32_t)kCGImageAlphaPremultipliedLast);
        if (file && context) {
            NSRect rect = NSMakeRect(0, 0, side, side);
            CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
            CGContextDrawImage(context, rect, [[NSWorkspace.sharedWorkspace iconForFile:file] CGImageForProposedRect:&rect context:nil hints:nil]);
            size_t shown = 0;
            for (size_t i = 0; i < count; i++) {
                const uint8_t *p = rgba + i * 4;
                if (p[3] < 128) { out[i] = 0; continue; }
                out[i] = (uint8_t)MIN(255, (0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2]) * 255 / p[3]);
                sorted[shown++] = out[i];
            }
            // Every icon gets the full range from dark to light, so they all read alike.
            qsort(sorted, shown, 1, by_value);
            double low = shown ? sorted[shown / 20] : 0;
            double range = shown ? MAX(sorted[shown * 19 / 20] - low, 38) : 1;
            for (size_t i = 0; i < count; i++) {
                if (rgba[i * 4 + 3] >= 128) out[i] = (uint8_t)(1 + 254 * MAX(0, MIN(1, (out[i] - low) / range)));
            }
        }
        CGContextRelease(context);
        CGColorSpaceRelease(space);
        free(sorted);
        free(rgba);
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
