// Gives a CI runner a Retina main display for as many seconds as you ask, because its own has a scale of 1.
// The classes are private to Core Graphics. Bloodsnap itself never uses them.
#import <AppKit/AppKit.h>

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned)w height:(unsigned)h refreshRate:(double)r;
@end
@interface CGVirtualDisplaySettings : NSObject
@property unsigned hiDPI;
@property(copy) NSArray *modes;
@end
@interface CGVirtualDisplayDescriptor : NSObject
@property(strong) dispatch_queue_t queue;
@property(copy) NSString *name;
@property unsigned maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)s;
@property(readonly) unsigned displayID;
@end

static void turn(double seconds) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

int main(int argc, char **argv) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    CGVirtualDisplayDescriptor *d = [CGVirtualDisplayDescriptor new];
    d.queue = dispatch_get_main_queue();
    d.name = @"Retina test";
    d.maxPixelsWide = 2880;
    d.maxPixelsHigh = 1800;
    d.sizeInMillimeters = CGSizeMake(330, 206);
    d.productID = d.vendorID = d.serialNum = 1;
    CGVirtualDisplay *display = [[CGVirtualDisplay alloc] initWithDescriptor:d];
    CGVirtualDisplaySettings *s = [CGVirtualDisplaySettings new];
    s.hiDPI = 1;
    s.modes = @[[[CGVirtualDisplayMode alloc] initWithWidth:1440 height:900 refreshRate:60]];
    if (![display applySettings:s]) return 1;
    turn(2);
    CGDirectDisplayID before = CGMainDisplayID();
    CGDisplayConfigRef change;
    CGBeginDisplayConfiguration(&change);
    CGConfigureDisplayOrigin(change, display.displayID, 0, 0);
    CGConfigureDisplayOrigin(change, before, 1440, 0);
    if (CGCompleteDisplayConfiguration(change, kCGConfigureForSession)) return 2;
    turn(2);
    for (NSScreen *x in NSScreen.screens) printf("%s %s scale %.1f\n", x.localizedName.UTF8String, NSStringFromRect(x.frame).UTF8String, x.backingScaleFactor);
    printf("ready\n");
    fflush(stdout);
    turn(atof(argv[1]));
  }
}
