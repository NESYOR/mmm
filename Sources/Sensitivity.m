#import "Sensitivity.h"
#import "Mouse.h"
#include <math.h>

typedef NS_ENUM(NSInteger, Setting) {
    SwipeDistance, PinchDistance, ZoomSpeed, PlacementDelay, TapDuration, MotionTimeout, SettingCount
};

typedef struct {
    NSString * __unsafe_unretained key;
    NSString * __unsafe_unretained label;
    NSString * __unsafe_unretained format;
    double minimum, maximum, step;
} SliderSpec;

static const SliderSpec specs[SettingCount] = {
    [SwipeDistance] = {@"swipeDistance", @"Swipe distance", @"%.0f%%", 6, 30, 1},
    [PinchDistance] = {@"pinchDistance", @"Pinch / spread distance", @"%.0f%%", 8, 30, 1},
    [ZoomSpeed] = {@"zoomSpeed", @"Zoom sensitivity", @"%.1f×", 0.5, 4, 0.1},
    [PlacementDelay] = {@"placementDelay", @"Finger placement delay", @"%.0f ms", 0, 200, 5},
    [TapDuration] = {@"tapDuration", @"Maximum tap duration", @"%.0f ms", 100, 500, 10},
    [MotionTimeout] = {@"motionTimeout", @"Swipe / pinch timeout", @"%.0f ms", 550, 1500, 25}
};

@implementation SensitivityController {
    NSSlider *sliders[SettingCount];
    NSTextField *values[SettingCount];
    double currentValues[SettingCount];
}

- (instancetype)init {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 520, 356)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
    self = [super initWithWindow:window];
    if (!self) return nil;
    window.title = @"Gesture Sensitivity";
    window.releasedWhenClosed = NO;
    [window center];

    NSTextField *hint = [NSTextField wrappingLabelWithString:
        @"Shorter distances trigger gestures sooner. Changes apply to your next gesture in all apps."];
    hint.frame = NSMakeRect(22, 296, 476, 40);
    hint.textColor = NSColor.secondaryLabelColor;
    [window.contentView addSubview:hint];

    for (NSInteger i = 0; i < SettingCount; i++) {
        const SliderSpec *spec = &specs[i];
        CGFloat y = 256 - i * 38;
        NSTextField *label = [NSTextField labelWithString:spec->label];
        label.frame = NSMakeRect(22, y, 166, 20);
        [window.contentView addSubview:label];

        NSSlider *slider = [NSSlider sliderWithValue:spec->minimum minValue:spec->minimum
            maxValue:spec->maximum target:self action:@selector(change:)];
        slider.frame = NSMakeRect(192, y, 222, 22);
        slider.tag = i;
        slider.continuous = YES;
        [slider setAccessibilityLabel:spec->label];
        sliders[i] = slider;
        [window.contentView addSubview:slider];

        NSTextField *value = [NSTextField labelWithString:@""];
        value.frame = NSMakeRect(420, y, 78, 20);
        value.alignment = NSTextAlignmentRight;
        value.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];
        values[i] = value;
        [window.contentView addSubview:value];
    }

    NSButton *restore = [NSButton buttonWithTitle:@"Restore Defaults" target:self action:@selector(restore:)];
    restore.frame = NSMakeRect(14, 12, 150, 32);
    [window.contentView addSubview:restore];
    NSButton *done = [NSButton buttonWithTitle:@"Done" target:window action:@selector(performClose:)];
    done.frame = NSMakeRect(408, 12, 98, 32);
    done.keyEquivalent = @"\r";
    [window.contentView addSubview:done];

    [self loadSettings];
    return self;
}

- (void)loadSettings {
    NSDictionary *saved = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"sensitivity"];
    const double defaults[SettingCount] = {
        [SwipeDistance] = defaultSensitivity.swipeDistance * 100,
        [PinchDistance] = defaultSensitivity.pinchDistance * 100,
        [ZoomSpeed] = defaultSensitivity.zoomSensitivity,
        [PlacementDelay] = defaultSensitivity.placementDelay * 1000,
        [TapDuration] = defaultSensitivity.tapDuration * 1000,
        [MotionTimeout] = defaultSensitivity.motionTimeout * 1000
    };
    for (NSInteger i = 0; i < SettingCount; i++) {
        NSNumber *number = saved[specs[i].key];
        double value = [number isKindOfClass:NSNumber.class] ? number.doubleValue : defaults[i];
        if (!isfinite(value) || value < specs[i].minimum || value > specs[i].maximum)
            value = defaults[i];
        [self displayValue:value forSetting:i];
    }
    [self applySettings];
}

- (void)displayValue:(double)value forSetting:(Setting)i {
    double step = specs[i].step;
    double rounded = round(value / step) * step;
    sliders[i].doubleValue = rounded;
    currentValues[i] = rounded;
    values[i].stringValue = [NSString stringWithFormat:specs[i].format, rounded];
}

- (void)applySettings {
    setSensitivity((GestureSensitivity){
        .swipeDistance = sliders[SwipeDistance].doubleValue / 100,
        .pinchDistance = sliders[PinchDistance].doubleValue / 100,
        .zoomSensitivity = sliders[ZoomSpeed].doubleValue,
        .placementDelay = sliders[PlacementDelay].doubleValue / 1000,
        .tapDuration = sliders[TapDuration].doubleValue / 1000,
        .motionTimeout = sliders[MotionTimeout].doubleValue / 1000
    });
}

- (void)change:(NSSlider *)sender {
    double previous = currentValues[sender.tag];
    [self displayValue:sender.doubleValue forSetting:sender.tag];
    if (currentValues[sender.tag] == previous) return;
    [self applySettings];
    NSMutableDictionary *saved = [NSMutableDictionary dictionary];
    for (NSInteger i = 0; i < SettingCount; i++)
        saved[specs[i].key] = @(sliders[i].doubleValue);
    [NSUserDefaults.standardUserDefaults setObject:saved forKey:@"sensitivity"];
}

- (void)restore:(id)sender {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"sensitivity"];
    [self loadSettings];
}
@end
