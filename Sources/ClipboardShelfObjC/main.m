#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>

static NSInteger const kMaxHistory = 10;

@interface ClipboardShelf : NSObject <NSApplicationDelegate>
@property(nonatomic, strong) NSStatusItem *statusItem;
@property(nonatomic, strong) NSMenu *menu;
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, strong) NSStackView *historyStack;
@property(nonatomic) EventHotKeyRef hotKey;
@property(nonatomic, strong) NSMutableArray<NSMutableDictionary *> *history;
@property(nonatomic, strong) NSURL *storageURL;
@property(nonatomic) NSInteger lastChangeCount;
- (void)showWindow;
@end

static OSStatus clipboardHotKey(EventHandlerCallRef nextHandler, EventRef event, void *userData) {
    ClipboardShelf *shelf = (__bridge ClipboardShelf *)userData;
    [shelf showWindow];
    return noErr;
}

@implementation ClipboardShelf

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSApp.activationPolicy = NSApplicationActivationPolicyRegular;
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 460, 440)
                                               styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                                                 backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Clipboard Shelf";
    NSTextField *title = [[NSTextField alloc] initWithFrame:NSMakeRect(28, 380, 404, 28)];
    title.stringValue = @"Clipboard Shelf is running";
    title.font = [NSFont systemFontOfSize:20 weight:NSFontWeightSemibold];
    title.bezeled = NO; title.drawsBackground = NO; title.editable = NO; title.selectable = NO;
    NSTextField *detail = [[NSTextField alloc] initWithFrame:NSMakeRect(28, 348, 404, 28)];
    detail.stringValue = @"Press ⌘⇧V anywhere to open history. Click an item to paste it.";
    detail.font = [NSFont systemFontOfSize:13]; detail.textColor = NSColor.secondaryLabelColor;
    detail.bezeled = NO; detail.drawsBackground = NO; detail.editable = NO; detail.selectable = NO;
    [self.window.contentView addSubview:title]; [self.window.contentView addSubview:detail];
    self.historyStack = [[NSStackView alloc] initWithFrame:NSMakeRect(28, 48, 404, 285)];
    self.historyStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.historyStack.alignment = NSLayoutAttributeWidth;
    self.historyStack.spacing = 6;
    [self.window.contentView addSubview:self.historyStack];
    self.window.releasedWhenClosed = NO;
    [self.window center]; [self.window orderFrontRegardless]; [self.window makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES];
    NSURL *support = [[[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
    self.storageURL = [support URLByAppendingPathComponent:@"ClipboardShelf" isDirectory:YES];
    [[NSFileManager defaultManager] createDirectoryAtURL:self.storageURL withIntermediateDirectories:YES attributes:nil error:nil];
    self.history = [NSMutableArray array];
    self.lastChangeCount = NSPasteboard.generalPasteboard.changeCount;
    [self loadHistory];
    [self refreshWindow];
    EventTypeSpec hotKeyEvent = { kEventClassKeyboard, kEventHotKeyPressed };
    InstallApplicationEventHandler(&clipboardHotKey, 1, &hotKeyEvent, (__bridge void *)self, NULL);
    EventHotKeyID hotKeyID = { 'CSHF', 1 };
    RegisterEventHotKey(kVK_ANSI_V, cmdKey | shiftKey, hotKeyID, GetApplicationEventTarget(), 0, &_hotKey);

    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.statusItem.button.image = [NSImage imageWithSystemSymbolName:@"clipboard" accessibilityDescription:@"Clipboard Shelf"];
    self.statusItem.button.title = @" Clip";
    self.statusItem.button.toolTip = @"Clipboard Shelf";
    self.menu = [[NSMenu alloc] initWithTitle:@"Clipboard Shelf"];
    self.statusItem.menu = self.menu;
    [self refreshMenu];
    [NSTimer scheduledTimerWithTimeInterval:0.35 target:self selector:@selector(checkClipboard:) userInfo:nil repeats:YES];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self showWindow];
    return YES;
}

- (void)showWindow {
    [self.window center];
    [self.window orderFrontRegardless];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)checkClipboard:(NSTimer *)timer {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    if (pb.changeCount == self.lastChangeCount) return;
    self.lastChangeCount = pb.changeCount;
    NSImage *image = [[NSImage alloc] initWithPasteboard:pb];
    if (image) {
        NSUUID *uuid = [NSUUID UUID];
        NSString *name = [uuid.UUIDString stringByAppendingPathExtension:@"png"];
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithData:image.TIFFRepresentation];
        NSData *data = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (data) {
            [data writeToURL:[self.storageURL URLByAppendingPathComponent:name] options:NSDataWritingAtomic error:nil];
            [self addEntry:[@{ @"kind": @"image", @"file": name, @"date": [NSDate date] } mutableCopy]];
        }
    } else {
        NSString *text = [pb stringForType:NSPasteboardTypeString];
        if (text.length) [self addEntry:[@{ @"kind": @"text", @"text": text, @"date": [NSDate date] } mutableCopy]];
    }
}

- (void)addEntry:(NSMutableDictionary *)entry {
    NSString *kind = entry[@"kind"];
    NSString *value = [kind isEqualToString:@"text"] ? entry[@"text"] : entry[@"file"];
    NSIndexSet *duplicates = [self.history indexesOfObjectsPassingTest:^BOOL(NSDictionary *old, NSUInteger idx, BOOL *stop) {
        return [old[@"kind"] isEqual:kind] && [old[[kind isEqualToString:@"text"] ? @"text" : @"file"] isEqual:value];
    }];
    [self.history removeObjectsAtIndexes:duplicates];
    [self.history insertObject:entry atIndex:0];
    while (self.history.count > kMaxHistory) {
        NSDictionary *old = self.history.lastObject;
        if ([old[@"kind"] isEqual:@"image"]) [[NSFileManager defaultManager] removeItemAtURL:[self.storageURL URLByAppendingPathComponent:old[@"file"]] error:nil];
        [self.history removeLastObject];
    }
    [self saveHistory];
    [self refreshMenu];
    [self refreshWindow];
}

- (void)refreshWindow {
    for (NSView *view in [self.historyStack.arrangedSubviews copy]) {
        [self.historyStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    if (!self.history.count) {
        NSTextField *empty = [NSTextField labelWithString:@"No copied items yet"];
        empty.textColor = NSColor.secondaryLabelColor;
        [self.historyStack addArrangedSubview:empty];
        return;
    }
    for (NSUInteger i = 0; i < self.history.count; i++) {
        NSDictionary *entry = self.history[i];
        NSString *text = [entry[@"kind"] isEqual:@"image"] ? @"Screenshot / Image" : [entry[@"text"] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        if (text.length > 54) text = [[text substringToIndex:51] stringByAppendingString:@"…"];
        NSButton *button = [NSButton buttonWithTitle:[NSString stringWithFormat:@"%lu  %@", (unsigned long)(i + 1), text] target:self action:@selector(copyWindowEntry:)];
        button.tag = (NSInteger)i;
        button.alignment = NSTextAlignmentLeft;
        button.bezelStyle = NSBezelStyleRounded;
        [self.historyStack addArrangedSubview:button];
    }
}

- (void)copyWindowEntry:(NSButton *)sender { [self copyEntry:(NSMenuItem *)sender]; }

- (void)refreshMenu {
    [self.menu removeAllItems];
    NSMenuItem *heading = [[NSMenuItem alloc] initWithTitle:@"Clipboard Shelf · Last 10" action:nil keyEquivalent:@""];
    heading.enabled = NO; [self.menu addItem:heading];
    [self.menu addItem:[NSMenuItem separatorItem]];
    if (!self.history.count) {
        NSMenuItem *empty = [[NSMenuItem alloc] initWithTitle:@"Copy something to start" action:nil keyEquivalent:@""];
        empty.enabled = NO; [self.menu addItem:empty];
    }
    for (NSUInteger i = 0; i < self.history.count; i++) {
        NSDictionary *entry = self.history[i];
        NSString *title = [entry[@"kind"] isEqual:@"image"] ? @"Screenshot / Image" : [entry[@"text"] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        if (title.length > 70) title = [[title substringToIndex:67] stringByAppendingString:@"…"];
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(copyEntry:) keyEquivalent:@""];
        item.target = self; item.tag = (NSInteger)i; [self.menu addItem:item];
    }
    [self.menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"Quit Clipboard Shelf" action:@selector(quit:) keyEquivalent:@"q"];
    quit.target = self; [self.menu addItem:quit];
}

- (void)copyEntry:(NSMenuItem *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.history.count) return;
    NSDictionary *entry = self.history[sender.tag];
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    [pb clearContents];
    if ([entry[@"kind"] isEqual:@"text"]) [pb setString:entry[@"text"] forType:NSPasteboardTypeString];
    else {
        NSImage *image = [[NSImage alloc] initWithContentsOfURL:[self.storageURL URLByAppendingPathComponent:entry[@"file"]]];
        if (image) [pb writeObjects:@[image]];
    }
    self.lastChangeCount = pb.changeCount;
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    if (source) {
        CGEventRef down = CGEventCreateKeyboardEvent(source, (CGKeyCode)9, true);
        CGEventRef up = CGEventCreateKeyboardEvent(source, (CGKeyCode)9, false);
        CGEventSetFlags(down, kCGEventFlagMaskCommand);
        CGEventSetFlags(up, kCGEventFlagMaskCommand);
        CGEventPost(kCGHIDEventTap, down); CGEventPost(kCGHIDEventTap, up);
        CFRelease(down); CFRelease(up); CFRelease(source);
    }
}

- (void)quit:(id)sender { [NSApp terminate:nil]; }

- (void)saveHistory {
    NSMutableArray *serializable = [NSMutableArray array];
    for (NSDictionary *entry in self.history) {
        NSMutableDictionary *copy = [entry mutableCopy];
        copy[@"date"] = [entry[@"date"] timeIntervalSince1970] ? @([entry[@"date"] timeIntervalSince1970]) : @0;
        [serializable addObject:copy];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:serializable options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToURL:[self.storageURL URLByAppendingPathComponent:@"history.json"] options:NSDataWritingAtomic error:nil];
}

- (void)loadHistory {
    NSData *data = [NSData dataWithContentsOfURL:[self.storageURL URLByAppendingPathComponent:@"history.json"]];
    NSArray *saved = data ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:nil] : nil;
    for (NSDictionary *raw in saved) {
        if ([raw[@"kind"] isEqual:@"image"] && ![[NSFileManager defaultManager] fileExistsAtPath:[self.storageURL URLByAppendingPathComponent:raw[@"file"]].path]) continue;
        NSMutableDictionary *entry = [raw mutableCopy]; entry[@"date"] = [NSDate dateWithTimeIntervalSince1970:[raw[@"date"] doubleValue]];
        [self.history addObject:entry];
    }
    if (self.history.count > kMaxHistory) [self.history removeObjectsInRange:NSMakeRange(kMaxHistory, self.history.count - kMaxHistory)];
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        ClipboardShelf *delegate = [ClipboardShelf new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
