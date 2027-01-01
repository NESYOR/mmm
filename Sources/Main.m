#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <ApplicationServices/ApplicationServices.h>
#import "Mouse.h"
#import "Sensitivity.h"

static NSString *const global = @"*";

static NSString *gesture(int fingers, GestureKind kind) {
    if (fingers == 1) return @"1 finger · Tap";
    NSArray *names = @[@"", @"Left", @"Right", @"Up", @"Down", @"Tap", @"Pinch", @"Spread"];
    return [NSString stringWithFormat:@"%d fingers · %@", fingers, names[kind]];
}

static void message(NSString *title, NSString *detail) {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = detail;
    [alert runModal];
}

static BOOL canPostEvents(void) {
    NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}

static TapSequence taps;

static void clickAtPointer(void) {
    if (!AXIsProcessTrusted()) return;
    CGEventRef current = CGEventCreate(NULL);
    if (!current) return;
    CGPoint location = CGEventGetLocation(current);
    CFRelease(current);

    CGEventRef down = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseDown, location, kCGMouseButtonLeft);
    CGEventRef up = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseUp, location, kCGMouseButtonLeft);
    if (down && up) {
        int clicks = tapClickCount(&taps, NSProcessInfo.processInfo.systemUptime,
                                   location.x, location.y, NSEvent.doubleClickInterval);
        CGEventSetIntegerValueField(down, kCGMouseEventClickState, clicks);
        CGEventSetIntegerValueField(up, kCGMouseEventClickState, clicks);
        CGEventPost(kCGHIDEventTap, down);
        CGEventPost(kCGHIDEventTap, up);
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
}

static void pressKey(CGKeyCode key, CGEventFlags flags) {
    if (!canPostEvents()) return;
    CGEventRef down = CGEventCreateKeyboardEvent(NULL, key, true);
    CGEventRef up = CGEventCreateKeyboardEvent(NULL, key, false);
    if (down && up) {
        CGEventSetFlags(down, flags);
        CGEventSetFlags(up, flags);
        CGEventPost(kCGHIDEventTap, down);
        CGEventPost(kCGHIDEventTap, up);
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
}

// Quartz gesture fields are private. HID phase values differ from NSEventPhase.
typedef enum { ZoomBegan = 1, ZoomChanged = 2, ZoomEnded = 4 } ZoomPhase;

static void postZoom(ZoomPhase phase, double delta) {
    CGEventRef event = CGEventCreate(NULL);
    if (!event) return;
    CGEventSetType(event, 29); // Gesture
    CGEventSetIntegerValueField(event, 110, 8); // Magnify
    CGEventSetIntegerValueField(event, 132, phase);
    CGEventSetDoubleValueField(event, 113, delta);
    CGEventPost(kCGHIDEventTap, event);
    CFRelease(event);
}

static ZoomHandler startZoom(BOOL zoomIn, BOOL continuous) {
    if (!canPostEvents()) return nil;
    postZoom(ZoomBegan, 0);
    double scale = continuous ? 1.06 : 1.2;
    postZoom(ZoomChanged, zoomIn ? scale - 1 : 1 / scale - 1);
    if (!continuous) {
        postZoom(ZoomEnded, 0);
        return nil;
    }
    return ^(double delta, bool ended) {
        postZoom(ended ? ZoomEnded : ZoomChanged, delta);
    };
}

static ZoomHandler runAction(NSDictionary *action, GestureKind gestureKind) {
    NSString *kind = action[@"kind"];
    NSString *value = action[@"value"];
    if ([kind isEqual:@"Control Center"]) {
        pressKey(8, kCGEventFlagMaskSecondaryFn); // Fn-C
    } else if ([kind isEqual:@"Mission Control"]) {
        pressKey(126, kCGEventFlagMaskControl);
    } else if ([kind isEqual:@"Spotlight"]) {
        pressKey(49, kCGEventFlagMaskCommand);
    } else if ([kind isEqual:@"Zoom Out"]) {
        return startZoom(NO, gestureKind == Pinch);
    } else if ([kind isEqual:@"Zoom In"]) {
        return startZoom(YES, gestureKind == Spread);
    } else if ([kind isEqual:@"Open"]) {
        if (![NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:value]])
            message(@"Couldn’t open item", value);
    } else if ([kind isEqual:@"Shortcut"]) {
        NSURLComponents *url = [NSURLComponents componentsWithString:@"shortcuts://run-shortcut"];
        url.queryItems = @[[NSURLQueryItem queryItemWithName:@"name" value:value]];
        if (![NSWorkspace.sharedWorkspace openURL:url.URL])
            message(@"Couldn’t open Shortcuts", value);
    }
    return nil;
}

@interface App : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property(strong) NSStatusItem *status;
@property(strong) SensitivityController *sensitivity;
@property(copy) NSString *connection;
@property(copy) NSString *lastGesture;
@property(copy) NSString *scope;
@property(strong) NSMutableDictionary *bindings;
@property BOOL tapToClick;
@property BOOL paused;
@property BOOL editing;
@end

@implementation App
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.scope = global;
    self.tapToClick = [NSUserDefaults.standardUserDefaults boolForKey:@"tapToClick"];
    self.bindings = [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"bindings"] mutableCopy]
        ?: [NSMutableDictionary dictionary];
    self.status = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    NSBundle *bundle = NSBundle.mainBundle;
    NSURL *iconURL = [bundle URLForResource:@"MenuMouse" withExtension:@"png"];
    NSImage *icon = iconURL ? [[NSImage alloc] initWithContentsOfURL:iconURL] : nil;
    if (!icon.isValid) {
        NSLog(@"Could not load MenuMouse.png from %@", bundle.resourceURL);
        icon = [NSApp.applicationIconImage copy];
    }
    icon.size = NSMakeSize(16, 16);
    icon.template = NO;
    icon.accessibilityDescription = @"Multi Magic Mouse";
    self.status.button.image = icon;
    self.status.button.imagePosition = NSImageOnly;
    NSMenu *menu = [NSMenu new];
    menu.delegate = self;
    self.status.menu = menu;
    self.sensitivity = [SensitivityController new];
    [self scan:nil];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    disconnectMouse();
}

- (NSDictionary *)actionFor:(NSString *)name scope:(NSString *)scope {
    return self.bindings[scope][name] ?: self.bindings[global][name];
}

- (void)scan:(id)sender {
    taps.pending = false;
    self.connection = connectMouse(^ZoomHandler(int count, GestureKind kind) {
        if (count == 1 && !self.tapToClick) return nil;
        self.lastGesture = gesture(count, kind);
        if (self.paused || self.editing) return nil;
        if (count == 1 && kind == Tap) {
            clickAtPointer();
            return nil;
        }
        taps.pending = false;
        NSString *bundle = NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
        return runAction([self actionFor:self.lastGesture scope:bundle ?: global], kind);
    });
}

- (NSMenuItem *)add:(NSString *)title to:(NSMenu *)menu action:(SEL)selector data:(id)data {
    NSMenuItem *item = [menu addItemWithTitle:title action:selector keyEquivalent:@""];
    item.target = self;
    item.representedObject = data;
    return item;
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [self add:self.connection to:menu action:NULL data:nil];
    if (self.lastGesture)
        [self add:[@"Last gesture · " stringByAppendingString:self.lastGesture] to:menu action:NULL data:nil];
    [self add:self.paused ? @"Resume actions" : @"Pause actions" to:menu action:@selector(toggle:) data:nil];
    NSMenu *settings = [NSMenu new];
    [self add:@"Settings" to:menu action:NULL data:nil].submenu = settings;
    NSMenuItem *tap = [self add:@"Tap to Click" to:settings action:@selector(toggleTapToClick:) data:nil];
    tap.state = self.tapToClick ? NSControlStateValueOn : NSControlStateValueOff;
    [self add:@"Sensitivity…" to:settings action:@selector(showSensitivity:) data:nil];
    [self add:@"Rescan devices" to:menu action:@selector(scan:) data:nil];
    [menu addItem:NSMenuItem.separatorItem];

    NSString *label = [self.scope isEqual:global] ? @"All apps" : self.scope;
    NSMenu *scopes = [NSMenu new];
    [self add:[@"Editing · " stringByAppendingString:label] to:menu action:NULL data:nil].submenu = scopes;
    [self add:@"All apps" to:scopes action:@selector(selectScope:) data:global];
    for (NSString *bundle in [self.bindings.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (![bundle isEqual:global])
            [self add:bundle to:scopes action:@selector(selectScope:) data:bundle];
    }
    [self add:@"Choose application…" to:scopes action:@selector(selectScope:) data:nil];

    for (int count = 2; count <= 4; count++) {
        [menu addItem:NSMenuItem.separatorItem];
        GestureKind last = count == 2 ? Spread : Tap;
        for (GestureKind kind = Left; kind <= last; kind++) {
            NSString *name = gesture(count, kind);
            NSDictionary *action = [self actionFor:name scope:self.scope];
            NSString *summary = action[@"kind"] ?: @"Off";
            if ([summary isEqual:@"Open"]) summary = [action[@"value"] lastPathComponent];
            if ([summary isEqual:@"Shortcut"]) summary = [@"Shortcut · " stringByAppendingString:action[@"value"]];
            if (![self.scope isEqual:global] && !self.bindings[self.scope][name])
                summary = [summary stringByAppendingString:@" (default)"];
            NSString *title = [NSString stringWithFormat:@"%@    %@", name, summary];
            NSMenu *choices = [NSMenu new];
            [self add:title to:menu action:NULL data:nil].submenu = choices;
            if (action && ![action[@"kind"] isEqual:@"Off"]) {
                [self add:@"Test action" to:choices action:@selector(test:) data:action];
                [choices addItem:NSMenuItem.separatorItem];
            }
            for (NSString *kind in @[@"Open app, file or folder…", @"Run Shortcut…",
                                     @"Control Center", @"Mission Control", @"Spotlight",
                                     @"Zoom Out", @"Zoom In", @"Off"]) {
                [self add:kind to:choices action:@selector(assignAction:) data:name];
            }
            if (![self.scope isEqual:global])
                [self add:@"Use default" to:choices action:@selector(assignAction:) data:name];
        }
    }
    [menu addItem:NSMenuItem.separatorItem];
    [self add:@"Quit Multi Magic Mouse" to:menu action:@selector(quit:) data:nil];
}

- (void)toggleTapToClick:(id)sender {
    taps.pending = false;
    self.tapToClick = !self.tapToClick;
    [NSUserDefaults.standardUserDefaults setBool:self.tapToClick forKey:@"tapToClick"];
    if (self.tapToClick) canPostEvents();
}

- (void)showSensitivity:(id)sender {
    [NSApp activateIgnoringOtherApps:YES];
    [self.sensitivity showWindow:sender];
}

- (void)toggle:(id)sender {
    taps.pending = false;
    self.paused = !self.paused;
}
- (void)quit:(id)sender { [NSApp terminate:nil]; }
- (void)test:(NSMenuItem *)sender { runAction(sender.representedObject, NoGesture); }

- (NSURL *)pickItem:(BOOL)appOnly {
    self.editing = YES;
    [NSApp activateIgnoringOtherApps:YES];
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.directoryURL = [NSURL fileURLWithPath:@"/Applications"];
    panel.canChooseDirectories = !appOnly;
    if (appOnly) panel.allowedContentTypes = @[UTTypeApplicationBundle];
    NSURL *result = [panel runModal] == NSModalResponseOK ? panel.URL : nil;
    self.editing = NO;
    return result;
}

- (void)selectScope:(NSMenuItem *)sender {
    if (sender.representedObject) {
        self.scope = sender.representedObject;
        return;
    }
    NSURL *url = [self pickItem:YES];
    if (!url) return;
    NSString *bundle = [NSBundle bundleWithURL:url].bundleIdentifier;
    if (bundle) self.scope = bundle;
    else message(@"Choose an application with a bundle identifier", url.path);
}

- (void)assignAction:(NSMenuItem *)sender {
    NSString *kind = sender.title;
    NSString *value = @"";
    if ([kind hasPrefix:@"Open app"]) {
        kind = @"Open";
        value = [self pickItem:NO].path;
        if (!value) return;
    } else if ([kind hasPrefix:@"Run Shortcut"]) {
        kind = @"Shortcut";
        self.editing = YES;
        [NSApp activateIgnoringOtherApps:YES];
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"Enter the exact name from Shortcuts";
        NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0,0,320,24)];
        alert.accessoryView = field;
        [alert addButtonWithTitle:@"Save"];
        [alert addButtonWithTitle:@"Cancel"];
        alert.window.initialFirstResponder = field;
        NSModalResponse response = [alert runModal];
        self.editing = NO;
        value = field.stringValue;
        if (response != NSAlertFirstButtonReturn || !value.length) return;
    }
    NSMutableDictionary *rules = [self.bindings[self.scope] mutableCopy] ?: [NSMutableDictionary dictionary];
    if ([kind isEqual:@"Use default"] || ([kind isEqual:@"Off"] && [self.scope isEqual:global]))
        [rules removeObjectForKey:sender.representedObject];
    else
        rules[sender.representedObject] = @{@"kind":kind, @"value":value};
    if (rules.count) self.bindings[self.scope] = rules;
    else [self.bindings removeObjectForKey:self.scope];
    [NSUserDefaults.standardUserDefaults setObject:self.bindings forKey:@"bindings"];
}
@end

// Used by make run. Leave copies installed in other directories alone.
static int quitRunningCopy(void) {
    NSBundle *bundle = NSBundle.mainBundle;
    NSString *target = bundle.bundlePath.stringByResolvingSymlinksInPath;
    for (NSRunningApplication *app in
         [NSRunningApplication runningApplicationsWithBundleIdentifier:bundle.bundleIdentifier]) {
        if (app.processIdentifier == NSProcessInfo.processInfo.processIdentifier) continue;
        if (![app.bundleURL.path.stringByResolvingSymlinksInPath isEqual:target]) continue;
        [app terminate];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
        while (!app.isTerminated && deadline.timeIntervalSinceNow > 0) {
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
        if (!app.isTerminated) {
            NSLog(@"Quit Multi Magic Mouse from the menu bar and retry make run.");
            return 1;
        }
    }
    return 0;
}

int main(void) {
    @autoreleasepool {
        if ([NSProcessInfo.processInfo.arguments containsObject:@"--quit-running-copy"])
            return quitRunningCopy();
        NSApplication *application = NSApplication.sharedApplication;
        App * __attribute__((objc_precise_lifetime)) delegate = [App new];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}
