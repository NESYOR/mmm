#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <ApplicationServices/ApplicationServices.h>
#import "Mouse.h"

static NSString *const global = @"*";

static NSString *gesture(int fingers, Direction direction) {
    NSArray *names = @[@"", @"Left", @"Right", @"Up", @"Down"];
    return [NSString stringWithFormat:@"%d fingers · %@", fingers, names[direction]];
}

static void message(NSString *title, NSString *detail) {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = detail;
    [alert runModal];
}

static void pressKey(CGKeyCode key, CGEventFlags flags) {
    NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
    if (!AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options)) return;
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

static void runAction(NSDictionary *action) {
    NSString *kind = action[@"kind"];
    NSString *value = action[@"value"];
    if ([kind isEqual:@"Control Center"]) {
        pressKey(8, kCGEventFlagMaskSecondaryFn); // Fn-C
    } else if ([kind isEqual:@"Mission Control"]) {
        pressKey(126, kCGEventFlagMaskControl);
    } else if ([kind isEqual:@"Spotlight"]) {
        pressKey(49, kCGEventFlagMaskCommand);
    } else if ([kind isEqual:@"Open"]) {
        if (![NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:value]])
            message(@"Couldn’t open item", value);
    } else if ([kind isEqual:@"Shortcut"]) {
        NSURLComponents *url = [NSURLComponents componentsWithString:@"shortcuts://run-shortcut"];
        url.queryItems = @[[NSURLQueryItem queryItemWithName:@"name" value:value]];
        if (![NSWorkspace.sharedWorkspace openURL:url.URL])
            message(@"Couldn’t open Shortcuts", value);
    }
}

@interface App : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property(strong) NSStatusItem *status;
@property(copy) NSString *connection;
@property(copy) NSString *lastSwipe;
@property(copy) NSString *scope;
@property(strong) NSMutableDictionary *bindings;
@property BOOL paused;
@property BOOL editing;
@end

@implementation App
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.scope = global;
    self.bindings = [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"bindings"] mutableCopy]
        ?: [NSMutableDictionary dictionary];
    self.status = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.status.button.image = [NSImage imageWithSystemSymbolName:@"computermouse"
                                      accessibilityDescription:@"Multi Magic Mouse"];
    self.status.button.imagePosition = NSImageLeading;
    NSMenu *menu = [NSMenu new];
    menu.delegate = self;
    self.status.menu = menu;
    [self scan:nil];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    disconnectMouse();
}

- (NSDictionary *)actionFor:(NSString *)name scope:(NSString *)scope {
    return self.bindings[scope][name] ?: self.bindings[global][name];
}

- (void)scan:(id)sender {
    self.status.button.title = @"";
    self.connection = connectMouse(^(int count, Direction direction) {
        self.status.button.title = count ? [NSString stringWithFormat:@" %d", count] : @"";
        if (!direction) return;
        self.lastSwipe = gesture(count, direction);
        if (self.paused || self.editing) return;
        NSString *bundle = NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
        runAction([self actionFor:self.lastSwipe scope:bundle ?: global]);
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
    if (self.lastSwipe)
        [self add:[@"Last swipe · " stringByAppendingString:self.lastSwipe] to:menu action:NULL data:nil];
    [self add:self.paused ? @"Resume actions" : @"Pause actions" to:menu action:@selector(toggle:) data:nil];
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
        for (Direction d = Left; d <= Down; d++) {
            NSString *name = gesture(count,d);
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
                                     @"Control Center", @"Mission Control", @"Spotlight", @"Off"]) {
                [self add:kind to:choices action:@selector(assignAction:) data:name];
            }
            if (![self.scope isEqual:global])
                [self add:@"Use default" to:choices action:@selector(assignAction:) data:name];
        }
    }
    [menu addItem:NSMenuItem.separatorItem];
    [self add:@"Quit Multi Magic Mouse" to:menu action:@selector(quit:) data:nil];
}

- (void)toggle:(id)sender { self.paused = !self.paused; }
- (void)quit:(id)sender { [NSApp terminate:nil]; }
- (void)test:(NSMenuItem *)sender { runAction(sender.representedObject); }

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

int main(void) {
    @autoreleasepool {
        NSApplication *application = NSApplication.sharedApplication;
        App * __attribute__((objc_precise_lifetime)) delegate = [App new];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}
