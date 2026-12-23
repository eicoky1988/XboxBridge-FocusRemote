#import <Foundation/Foundation.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <stdarg.h>
#include <time.h>

typedef int IOReturn;
typedef uint32_t IOHIDReportType;
typedef uint32_t IOOptionBits;
#define kIOReturnSuccess 0
#define kIOHIDReportTypeInput 0

// ===== 触摸合成所需私有类型与常量（iOS 8, 来自 veency / SimulateTouch / KIF 实证值）=====
typedef void *IOHIDEventRef;
typedef void *IOHIDEventSystemClientRef;
typedef struct { uint32_t hi; uint32_t lo; } AbsoluteTimeM68;  // AbsoluteTime 8 字节
// IOHIDDigitizerEventMask
#define kIOHIDDigitizerEventRange     0x00000001
#define kIOHIDDigitizerEventTouch     0x00000002
#define kIOHIDDigitizerEventPosition  0x00000004
#define kIOHIDDigitizerEventIdentity  0x00000020
// kIOHIDEventFieldDigitizer* = 0xB0000 系（kIOHIDEventTypeDigitizer=11）
#define kXBRFieldDigitizerEventMask       0xB0007
#define kXBRFieldDigitizerRange           0xB0008
#define kXBRFieldDigitizerTouch           0xB0009
#define kXBRFieldDigitizerDisplayIntegrated 0xB0019
#define kXBRFieldBuiltIn                  4
#define kIOHIDTransducerTypeHand      3   // iOS 7+
// 非公开 IOKit / BackBoardServices C 接口
typedef IOHIDEventRef (*XBRCreateDigitizerEventFn)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, float, float, float, float, float, Boolean, Boolean, IOOptionBits);
typedef IOHIDEventRef (*XBRCreateFingerEventFn)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, float, float, float, float, float, Boolean, Boolean, IOOptionBits);
// WithQuality 版本（iOS 8 实际导出的 finger 构造函数，SimulateTouch 用的就是它）
// 真实签名（SimulateTouch 作者 hook 打印实证）：(alloc, time, index, identity, eventMask, x, y,
//   z, tipPressure, twist, minorRadius, majorRadius, quality, density, irregularity, range, touch, options)
//   —— x/y 之后是 8 个 float，然后才是 range/touch。v2.x~v3.7 多传了 2 个 0，range/touch 被挤到
//   quality/density 的位置，所有事件 range=touch=0：系统认为没有手指接触，A/B 全部无效。
typedef IOHIDEventRef (*XBRCreateFingerEventQFn)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, float, float, float, float, float, float, float, float, float, float, Boolean, Boolean, IOOptionBits);
typedef void (*XBRSetIntegerValueWithOptionsFn)(IOHIDEventRef, uint32_t, int, IOOptionBits);
typedef void (*XBRAppendEventFn)(IOHIDEventRef, IOHIDEventRef);
typedef void (*XBRSetSenderIDFn)(IOHIDEventRef, uint64_t);
typedef IOHIDEventSystemClientRef (*XBRSystemClientCreateFn)(CFAllocatorRef);
typedef void (*XBRSystemClientDispatchFn)(IOHIDEventSystemClientRef, IOHIDEventRef);

@class UIWindow;
static inline CGFloat CGRectGetMidXHelper(CGRect r) { return r.origin.x + r.size.width / 2; }
static inline CGFloat CGRectGetMidYHelper(CGRect r) { return r.origin.y + r.size.height / 2; }
static inline CGPoint CGPointHelperMake(CGFloat x, CGFloat y) { CGPoint p; p.x = x; p.y = y; return p; }
static inline CGRect CGRectMakeHelper(CGFloat x, CGFloat y, CGFloat w, CGFloat h) {
    CGRect r; r.origin.x = x; r.origin.y = y; r.size.width = w; r.size.height = h; return r;
}
#define CGRectMake(x, y, w, h) CGRectMakeHelper((x), (y), (w), (h))
#define CGPointMake(x, y) CGPointHelperMake((x), (y))
@interface UIView : NSObject
@property (nonatomic, assign) CGRect frame;
@property (nonatomic, readonly, strong) UIView *superview;
@property (nonatomic, readonly, strong) NSArray *subviews;
@property (nonatomic, readonly, strong) UIWindow *window;
- (void)bringSubviewToFront:(UIView *)view;
- (CGRect)convertRect:(CGRect)rect toView:(UIView *)view;
@end

@interface UIApplication : NSObject
+ (id)sharedApplication;
@property (nonatomic, readonly, strong) NSArray *windows;
@property (nonatomic, readonly) NSInteger statusBarOrientation;
@end

@interface CPDistributedMessagingCenter : NSObject
+ (id)centerNamed:(NSString *)name;
- (void)runServer;
@end

@protocol UICoordinateSpace <NSObject>
- (CGPoint)convertPoint:(CGPoint)point fromCoordinateSpace:(id<UICoordinateSpace>)coordinateSpace;
- (CGRect)convertRect:(CGRect)rect fromCoordinateSpace:(id<UICoordinateSpace>)coordinateSpace;
@end

@interface UIScreen : NSObject
+ (UIScreen *)mainScreen;
@property (nonatomic, readonly) CGRect bounds;
@property (nonatomic, readonly) id<UICoordinateSpace> fixedCoordinateSpace;
@end
#import <objc/runtime.h>
#import <objc/message.h>
#import "XBRRemote.h"
#import <dlfcn.h>
#include <syslog.h>
#include <sys/sysctl.h>
#include <unistd.h>
#include <mach/mach_time.h>

static void XBRFileLog(const char *fmt, ...) {
    FILE *file = fopen("/var/mobile/Documents/FocusRemote.log", "a");
    if (!file) {
        file = fopen("/tmp/FocusRemote.log", "a");
        if (!file) return;
    }
    time_t now = time(NULL);
    struct tm *local = localtime(&now);
    char stamp[32];
    strftime(stamp, sizeof(stamp), "%Y-%m-%d %H:%M:%S", local);
    fprintf(file, "[%s] ", stamp);
    va_list args;
    va_start(args, fmt);
    vfprintf(file, fmt, args);
    va_end(args);
    fprintf(file, "
");
    fclose(file);
}

#define XBRLog(...) do { XBRFileLog(__VA_ARGS__); syslog(LOG_NOTICE, __VA_ARGS__); } while (0)

static id XBRSharedIconController(void) {
    Class c = objc_getClass("SBIconController");
    if (!c) return nil;
    SEL sel = @selector(sharedInstance);
    if (![c respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)((id)c, sel);
}

static id XBRSafeCall(id target, SEL sel) {
    if (!target || !sel || ![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, sel);
}

static void XBRSafeCallRectSet(id target, SEL sel, BOOL arg) {
    if (!target || !sel || ![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(target, sel, arg);
}

@interface XBRIconEntry : NSObject
@property (nonatomic, strong) id iconView;
@property (nonatomic, strong) id icon;
@property (nonatomic, assign) CGRect frame;
@end

@implementation XBRIconEntry
@end

@interface XBRFocusRemote : NSObject
@property (nonatomic, strong) NSMutableArray *entries;
@property (nonatomic, assign) NSInteger currentIndex;
@property (nonatomic, strong) id currentIconView;
@property (nonatomic, strong) NSTimer *refreshTimer;
@property (nonatomic, assign) CFAbsoluteTime lastActionTime;   // 动作冷却：翻页/Home 转场期间忽略新动作
@property (nonatomic, assign) CFAbsoluteTime lastPageTime;     // 翻页专用冷却
@end

static XBRFocusRemote *gRemote = nil;
static BOOL gRemoteEnabled = YES;

@implementation XBRFocusRemote

- (instancetype)init {
    self = [super init];
    if (self) {
        _entries = [NSMutableArray array];
        _currentIndex = -1;
    }
    return self;
}

static void XBRCollectListViews(UIView *view, NSMutableArray *result) {
    if (!view) return;
    Class listClass = objc_getClass("SBIconListView");
    if (listClass && [view isKindOfClass:listClass]) {
        [result addObject:view];
    }
    for (UIView *subview in view.subviews) {
        XBRCollectListViews(subview, result);
    }
}

- (void)collectEntries {
    [self.entries removeAllObjects];

    NSMutableArray *listViews = [NSMutableArray array];

    id controller = XBRSharedIconController();
    id rootController = XBRSafeCall(controller, @selector(_rootFolderController));

    NSArray *lists = XBRSafeCall(rootController, @selector(iconListViews));
    if (lists) {
        [listViews addObjectsFromArray:lists];
    }

    id rootView = XBRSafeCall(rootController, @selector(contentView));
    if (rootView && [rootView respondsToSelector:@selector(iconListViewAtIndex:)]) {
        for (NSUInteger pageIndex = 0; pageIndex < 16; pageIndex++) {
            id listView = ((id (*)(id, SEL, unsigned int))objc_msgSend)(rootView, @selector(iconListViewAtIndex:), (unsigned int)pageIndex);
            if (!listView) break;
            if (![listViews containsObject:listView]) {
                [listViews addObject:listView];
            }
        }
    }

    id app = [UIApplication sharedApplication];
    NSArray *windows = XBRSafeCall(app, @selector(windows));
    for (UIView *window in windows) {
        XBRCollectListViews(window, listViews);
    }

    NSMutableSet *seen = [NSMutableSet set];
    void (^enumerate)(id) = ^(id listView) {
        if (!listView) return;
        NSMutableArray *iconViews = [[NSMutableArray alloc] init];
        void (^block)(id) = ^(id iconView) {
            [iconViews addObject:iconView];
        };
        SEL enumSel = @selector(enumerateIconViewsUsingBlock:);
        if ([listView respondsToSelector:enumSel]) {
            ((void (*)(id, SEL, void (^)(id)))objc_msgSend)(listView, enumSel, block);
        }
        for (id iconView in iconViews) {
            if ([seen containsObject:iconView]) continue;
            [seen addObject:iconView];
            UIView *view = (UIView *)iconView;
            if (![view window]) continue;
            id icon = XBRSafeCall(iconView, @selector(icon));
            if (!icon) continue;
            XBRIconEntry *entry = [[XBRIconEntry alloc] init];
            entry.iconView = iconView;
            entry.icon = icon;
            // 关键修正：frame 是父视图局部坐标——5 个页面的列表和 Dock 列表的局部坐标
            // 互相重叠（日志实锤：edge->jump to Dock index=14 跳到的其实是页面末行图标，
            // 二页图标无法导航同理）。必须换算到 window 全局坐标才能做几何邻居/Dock 判定。
            UIView *w = (UIView *)[view window];
            if ([view respondsToSelector:@selector(convertRect:toView:)]) {
                entry.frame = [view convertRect:view.frame toView:w];
            } else {
                entry.frame = view.frame;
            }
            [self.entries addObject:entry];
        }
    };

    for (id listView in listViews) {
        enumerate(listView);
    }

    [self.entries sortUsingComparator:^NSComparisonResult(XBRIconEntry *a, XBRIconEntry *b) {
        if (fabs(a.frame.origin.y - b.frame.origin.y) > 20.0) {
            return a.frame.origin.y < b.frame.origin.y ? NSOrderedAscending : NSOrderedDescending;
        }
        if (a.frame.origin.x != b.frame.origin.x) {
            return a.frame.origin.x < b.frame.origin.x ? NSOrderedAscending : NSOrderedDescending;
        }
        return NSOrderedSame;
    }];

    if (self.entries.count == 0) {
        XBRLog("[FocusRemote] WARN: 0 icons. rootController=%d lists=%lu windows=%lu",
               rootController ? 1 : 0,
               (unsigned long)listViews.count,
               (unsigned long)windows.count);
    } else {
        XBRLog("[FocusRemote] collected %lu icons from %lu lists", (unsigned long)self.entries.count, (unsigned long)listViews.count);
    }
}


- (void)refreshHighlight {
    // 已被 SB 回收的 iconView 指针可能已悬垂（SIGSEGV 保护）：只碰仍在 window 树里的视图。
    for (XBRIconEntry *entry in self.entries) {
        UIView *view = (UIView *)entry.iconView;
        if (![view isKindOfClass:[UIView class]] || ![view window]) continue;
        XBRSafeCallRectSet(entry.iconView, @selector(setHighlighted:), NO);
    }
    if (self.currentIndex >= 0 && self.currentIndex < (NSInteger)self.entries.count) {
        XBRIconEntry *entry = self.entries[self.currentIndex];
        UIView *view = (UIView *)entry.iconView;
        if ([view isKindOfClass:[UIView class]] && [view window]) {
            XBRSafeCallRectSet(entry.iconView, @selector(setHighlighted:), YES);
            self.currentIconView = entry.iconView;
        } else {
            self.currentIconView = nil;
        }
    } else {
        self.currentIconView = nil;
    }
}

- (void)selectIndex:(NSInteger)index {
    if (self.entries.count == 0) return;
    if (index < 0) index = (NSInteger)self.entries.count - 1;
    if (index >= (NSInteger)self.entries.count) index = 0;
    self.currentIndex = index;
    [self refreshHighlight];
}

- (void)scrollToCurrent {
    if (self.currentIndex < 0 || self.currentIndex >= (NSInteger)self.entries.count) return;
    XBRIconEntry *entry = self.entries[self.currentIndex];
    UIView *view = (UIView *)entry.iconView;
    if (![view window]) {
        [self selectIndex:0];
        return;
    }
    [view.superview bringSubviewToFront:view];
}

- (void)moveBy:(NSInteger)delta {
    if (self.entries.count == 0) {
        [self collectEntries];
        [self selectIndex:0];
        return;
    }
    if (self.currentIndex < 0) {
        [self selectIndex:0];
        return;
    }
    [self selectIndex:self.currentIndex + delta];
    [self scrollToCurrent];
}

- (NSInteger)nearestIndexFromCurrentForDirection:(uint8_t)direction {
    if (self.currentIndex < 0) return 0;
    XBRIconEntry *current = self.entries[self.currentIndex];
    CGPoint cur = CGPointHelperMake(CGRectGetMidXHelper(current.frame), CGRectGetMidYHelper(current.frame));

    NSInteger best = -1;
    CGFloat bestDist = 0;

    for (NSInteger i = 0; i < (NSInteger)self.entries.count; i++) {
        if (i == self.currentIndex) continue;
        XBRIconEntry *e = self.entries[i];
        CGPoint p = CGPointHelperMake(CGRectGetMidXHelper(e.frame), CGRectGetMidYHelper(e.frame));
        CGFloat dx = p.x - cur.x;
        CGFloat dy = p.y - cur.y;

        BOOL directionOK = NO;
        switch (direction) {
            case XBRDirLeft: directionOK = (dx < -5); break;
            case XBRDirRight: directionOK = (dx > 5); break;
            case XBRDirUp: directionOK = (dy < -5); break;
            case XBRDirDown: directionOK = (dy > 5); break;
            case XBRDirUpLeft: directionOK = (dx < -5 && dy < -5); break;
            case XBRDirUpRight: directionOK = (dx > 5 && dy < -5); break;
            case XBRDirDownLeft: directionOK = (dx < -5 && dy > 5); break;
            case XBRDirDownRight: directionOK = (dx > 5 && dy > 5); break;
            default: directionOK = NO;
        }
        if (!directionOK) continue;

        CGFloat penalty = 0;
        switch (direction) {
            case XBRDirLeft:
            case XBRDirRight:
                penalty = fabs(dy) * 3.0;
                break;
            case XBRDirUp:
            case XBRDirDown:
                penalty = fabs(dx) * 3.0;
                break;
            default:
                penalty = (fabs(dx) + fabs(dy)) * 2.0;
                break;
        }
        CGFloat dist = fabs(dx) + fabs(dy) + penalty;
        if (best == -1 || dist < bestDist) {
            bestDist = dist;
            best = i;
        }
    }
    return best;
}

- (void)moveDirection:(uint8_t)direction {
    // 翻页动画期（约 0.6s）图标视图正在回收/重建，此时枚举会踩到已释放的 SBIconView。
    // 翻页后的定时重扫会把焦点放到新页面首个图标上，这里直接忽略动画期内的按键。
    if (self.entries.count == 0 && self.lastPageTime > 0 &&
        CFAbsoluteTimeGetCurrent() - self.lastPageTime < 0.6) {
        return;
    }
    if (self.entries.count == 0) {
        [self collectEntries];
        [self selectIndex:0];
        return;
    }
    if (self.currentIndex < 0) {
        [self selectIndex:0];
        return;
    }

    // 自愈：当前焦点图标已失效（翻页后视图被 SB 回收/重挂）时，重扫再试。
    // 症状：翻到第二页后焦点被困在 Dock——页面图标视图翻页后异步重建，
    // 旧 entry 的 iconView 已脱离 window 树，邻居搜索自然全部失配。
    XBRIconEntry *cur = self.entries[self.currentIndex];
    UIView *curView = (UIView *)cur.iconView;
    BOOL curValid = ([curView isKindOfClass:[UIView class]] && [curView window] != nil);
    if (!curValid) {
        XBRLog("[FocusRemote] current icon invalid -> rescan and restart focus");
        [self reset];
        [self collectEntries];
        [self selectIndex:0];
        [self refreshHighlight];
        return;
    }

    NSInteger next = [self nearestIndexFromCurrentForDirection:direction];
    if (next >= 0) {
        self.currentIndex = next;
        [self refreshHighlight];
        [self scrollToCurrent];
        return;
    }

    // ===== 到达边界：按方向意图"环绕/跳转" =====
    // 直觉体验：页面最后一行继续按下 -> 落到 Dock（Dock 在视觉下方）；
    // 页面第一行继续按上 -> 从 Dock 回到页面（Dock 在视觉下方，向上离开）。
    CGFloat curY = CGRectGetMidYHelper(cur.frame);
    CGFloat curX = CGRectGetMidXHelper(cur.frame);

    // 判断 Dock 域：取所有条目的最大 Y（Dock 恒在屏幕最底部一行）。
    CGFloat maxY = -1;
    for (XBRIconEntry *e in self.entries) {
        UIView *v = (UIView *)e.iconView;
        if ([v isKindOfClass:[UIView class]] && [v window]) {
            CGFloat y = CGRectGetMidYHelper(e.frame);
            if (y > maxY) maxY = y;
        }
    }
    CGFloat dockThreshold = (maxY > 0) ? maxY - 60.0 : 100000.0;   // Dock 行中线附近 ±60 视为 Dock 区
    BOOL inDock = (curY > dockThreshold);
    BOOL downward = (direction == XBRDirDown || direction == XBRDirDownLeft || direction == XBRDirDownRight);

    if (downward && !inDock) {
        // 页面（含最后一行）继续按下：跳到 Dock 最左侧图标
        NSInteger dockIdx = -1;
        CGFloat bestX = 100000.0;
        for (NSInteger i = 0; i < (NSInteger)self.entries.count; i++) {
            XBRIconEntry *e = self.entries[i];
            UIView *v = (UIView *)e.iconView;
            if (![v isKindOfClass:[UIView class]] || ![v window]) continue;
            if (CGRectGetMidYHelper(e.frame) <= dockThreshold) continue;
            if (CGRectGetMidXHelper(e.frame) < bestX) {
                bestX = CGRectGetMidXHelper(e.frame);
                dockIdx = i;
            }
        }
        if (dockIdx >= 0) {
            self.currentIndex = dockIdx;
            [self refreshHighlight];
            [self scrollToCurrent];
            XBRLog("[FocusRemote] edge -> jump to Dock index=%ld", (long)dockIdx);
            return;
        }
    }
    if (!downward && inDock) {
        // 从 Dock 继续按上：回到页面最后一行最左侧图标
        NSInteger pageIdx = -1;
        CGFloat bestY = -1;   // 页面里最低的一行；同行取最左
        NSInteger rowIdx = -1;
        CGFloat rowY = -1, rowBestX = 100000.0;
        for (NSInteger i = 0; i < (NSInteger)self.entries.count; i++) {
            XBRIconEntry *e = self.entries[i];
            UIView *v = (UIView *)e.iconView;
            if (![v isKindOfClass:[UIView class]] || ![v window]) continue;
            CGFloat y = CGRectGetMidYHelper(e.frame);
            if (y > dockThreshold) continue;   // 跳过 Dock
            if (y > rowY + 30) { rowY = y; rowIdx = -1; rowBestX = 100000.0; }
            if (y > rowY - 30) {
                CGFloat x = CGRectGetMidXHelper(e.frame);
                if (x < rowBestX) { rowBestX = x; rowIdx = i; }
            }
        }
        pageIdx = rowIdx;
        if (pageIdx >= 0) {
            self.currentIndex = pageIdx;
            [self refreshHighlight];
            [self scrollToCurrent];
            XBRLog("[FocusRemote] edge -> jump from Dock to page index=%ld", (long)pageIdx);
            return;
        }
    }

    if (self.entries.count > 1) {
        // ===== 左右边界：翻页并跳到目标页对应位置的图标 =====
        // 体验需求：选到最右一列再按右 -> 翻下一页并落到该页（首个/同行最左）图标；
        // 选到最左一列再按左 -> 翻上一页并落到该页最右图标。
        BOOL rightward = (direction == XBRDirRight || direction == XBRDirUpRight || direction == XBRDirDownRight);
        BOOL leftward = (direction == XBRDirLeft || direction == XBRDirUpLeft || direction == XBRDirDownLeft);
        if (rightward || leftward) {
            // 页面图标 X 的边界：当前页可见（window 挂着）的非 Dock 图标的最左/最右列
            CGFloat minPageX = 100000.0, maxPageX = -1;
            for (XBRIconEntry *e in self.entries) {
                UIView *v = (UIView *)e.iconView;
                if (![v isKindOfClass:[UIView class]] || ![v window]) continue;
                if (CGRectGetMidYHelper(e.frame) > dockThreshold) continue;   // 排除 Dock
                CGFloat x = CGRectGetMidXHelper(e.frame);
                if (x < minPageX) minPageX = x;
                if (x > maxPageX) maxPageX = x;
            }
            BOOL atLeftEdge = (fabs(CGRectGetMidXHelper(cur.frame) - minPageX) < 40.0);
            BOOL atRightEdge = (fabs(CGRectGetMidXHelper(cur.frame) - maxPageX) < 40.0);
            if (maxPageX > 0 && ((rightward && atRightEdge) || (leftward && atLeftEdge))) {
                XBRLog("[FocusRemote] edge %s -> turn page", rightward ? "right" : "left");
                [self page:(rightward ? 1 : -1)];
                return;
            }
        }
        // 其余边界（上下到头等）：再扫一次，可能页面图标刚挂上
        XBRLog("[FocusRemote] no neighbor found -> rescan");
        [self collectEntries];
    }
}


- (void)activate {
    if (self.entries.count == 0) [self collectEntries];
    if (self.currentIndex < 0 || self.currentIndex >= (NSInteger)self.entries.count) {
        [self selectIndex:0];
    }
    if (self.currentIndex < 0 || self.currentIndex >= (NSInteger)self.entries.count) {
        XBRLog("[FocusRemote] activate FAIL: no icon index=%ld count=%lu",
               (long)self.currentIndex, (unsigned long)self.entries.count);
        return;
    }

    XBRIconEntry *entry = self.entries[self.currentIndex];
    id icon = entry.icon;
    id iconView = entry.iconView;
    id controller = XBRSharedIconController();
    XBRLog("[FocusRemote] activate index=%ld icon=%d view=%d ctrl=%d",
           (long)self.currentIndex, icon ? 1 : 0, iconView ? 1 : 0, controller ? 1 : 0);

    // ===== 启动链路（v2.3：日志实锤 iconTapped: 在本机必崩，彻底移除）=====
    // 崩溃记录：19:09:54 / 19:15:33 / 20:00:43 三次均为 activate -> trying controller iconTapped: -> 崩。
    // 这些图标取不到 application/bundleIdentifier（文件夹/书签），v2.0 的 SBS 路径跳过，
    // 落到 iconTapped: 即崩。现在：优先 SBS（加 displayIdentifier 兜底），其余全部禁用。
    id application = XBRSafeCall(icon, @selector(application));
    NSString *bundleId = nil;
    if (application) {
        bundleId = XBRSafeCall(application, @selector(bundleIdentifier));
    }
    if (!bundleId && icon) {
        bundleId = XBRSafeCall(icon, @selector(bundleIdentifier));
    }
    if (!bundleId && icon) {
        // iOS 8 SBIcon 上 displayIdentifier 通常可用（老 API 的标准取法）
        bundleId = XBRSafeCall(icon, @selector(displayIdentifier));
    }
    if (bundleId) {
        static int (*SBSLaunchAppWithIdentifier)(CFStringRef, BOOL) = NULL;
        static BOOL SBSChecked = NO;
        if (!SBSChecked) {
            void *sbServices = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_LAZY);
            if (sbServices) {
                SBSLaunchAppWithIdentifier = (int (*)(CFStringRef, BOOL))dlsym(sbServices, "SBSLaunchApplicationWithIdentifier");
            }
            SBSChecked = YES;
            XBRLog("[FocusRemote] SBSLaunchApplicationWithIdentifier %s", SBSLaunchAppWithIdentifier ? "found" : "missing");
        }
        if (SBSLaunchAppWithIdentifier) {
            XBRFileLog("[FocusRemote] SBS launch bundleId=%s", [bundleId UTF8String]);
            // 日志实锤：同步调用在主线程阻塞 10 秒（20:19:21 -> 20:19:31 rc=11）。
            // XPC 应答要主线程跑 runloop，同步等 = 自锁死。改后台队列异步调用。
            NSString *bid = [bundleId copy];
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                int rc = SBSLaunchAppWithIdentifier((__bridge CFStringRef)bid, NO);
                XBRLog("[FocusRemote] launch via SBSLaunchApp rc=%d (async)", rc);
            });
            XBRLog("[FocusRemote] SBS launch dispatched (async) index=%ld", (long)self.currentIndex);
            return;
        }
    }

    // 兜底：只允许 launchFromLocation:（老接口，从未在本机崩过）。
    // iconTapped:/iconWasTapped:/clickedIcon:/icon:touchEnded:/_launchIcon: 全部移除——本机实测崩溃。
    if (icon && [icon respondsToSelector:@selector(launchFromLocation:)]) {
        XBRLog("[FocusRemote] trying launchFromLocation:");
        ((void (*)(id, SEL, int))objc_msgSend)(icon, @selector(launchFromLocation:), 0);
        XBRLog("[FocusRemote] launch via launchFromLocation index=%ld", (long)self.currentIndex);
        return;
    }

    XBRLog("[FocusRemote] WARN: no launch path (not app icon?) index %ld", (long)self.currentIndex);
}

- (void)goHome {
    XBRLog("[FocusRemote] X pressed -> home");
    Class sbClass = objc_getClass("SpringBoard");
    if (!sbClass) return;
    id sbApp = XBRSafeCall((id)sbClass, @selector(sharedApplication));
    SEL home = @selector(_menuButtonDown:);
    SEL up = @selector(_menuButtonUp:);
    if (sbApp && [sbApp respondsToSelector:home]) {
        ((void (*)(id, SEL, id))objc_msgSend)(sbApp, home, nil);
        if ([sbApp respondsToSelector:up]) {
            ((void (*)(id, SEL, id))objc_msgSend)(sbApp, up, nil);
        }
    }
    [self reset];
    // Home 转场动画期间视图在回收/重建，立即枚举会踩到已释放的 SBIconView。
    // 崩溃为 SIGSEGV，@try 接不住，只能延迟到转场结束后再扫。
    [self scheduleDelayedCollect:0.8];
}

- (void)scheduleDelayedCollect:(NSTimeInterval)delay {
    __weak XBRFocusRemote *weakself = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        XBRFocusRemote *strongself = weakself;
        if (!strongself) return;
        [strongself reset];
        [strongself collectEntries];
        [strongself selectIndex:0];
        XBRLog("[FocusRemote] delayed rescan done (%lu icons)", (unsigned long)strongself.entries.count);
    });
}

- (void)openSpotlight {
    Class sbClass = objc_getClass("SpringBoard");
    id sbApp = XBRSafeCall((id)sbClass, @selector(sharedApplication));
    SEL reveal = @selector(_revealSpotlight);
    if (sbApp && [sbApp respondsToSelector:reveal]) {
        ((void (*)(id, SEL))objc_msgSend)(sbApp, reveal);
        XBRLog("[FocusRemote] spotlight opened");
    }
}

- (void)closeFolder {
    id controller = XBRSharedIconController();
    SEL close = @selector(closeFolderAnimated:);
    if (controller && [controller respondsToSelector:close]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(controller, close, YES);
        XBRLog("[FocusRemote] folder closed");
    }
}

- (void)page:(NSInteger)delta {
    id controller = XBRSharedIconController();
    id rootController = XBRSafeCall(controller, @selector(_rootFolderController));
    SEL cur = @selector(currentPageIndex);
    if (!rootController || ![rootController respondsToSelector:cur]) return;
    // armv7 上 NSInteger 为 32 位，必须用 32 位 ABI 调用，否则高位垃圾会污染页码。
    NSInteger page = (NSInteger)((unsigned int (*)(id, SEL))objc_msgSend)(rootController, cur);
    NSInteger nextPage = page + delta;

    // 页数上限：优先用 SBRootFolderController.iconListViews 数组数量（真实页数），
    // pageCount/numberOfPages 在 iOS 8.4 上读出 1（错误值，导致右翻页被误判越界）。
    NSInteger pageCount = 0;
    NSArray *iconLists = XBRSafeCall(rootController, @selector(iconListViews));
    if ([iconLists count] > 0) {
        pageCount = (NSInteger)[iconLists count];
    } else {
        SEL countSel = @selector(pageCount);
        if ([rootController respondsToSelector:countSel]) {
            pageCount = (NSInteger)((unsigned int (*)(id, SEL))objc_msgSend)(rootController, countSel);
        }
    }
    if (pageCount <= 0) pageCount = 1;

    // 越界翻页是 SB 崩溃高发点（如第一页再往左翻 -> setCurrentPageIndex:-1）。
    if (nextPage < 0 || nextPage >= pageCount) {
        XBRLog("[FocusRemote] page %ld skipped (out of range 0..%ld, lists=%lu)",
               (long)nextPage, (long)(pageCount - 1), (unsigned long)[iconLists count]);
        return;
    }
    SEL set = @selector(setCurrentPageIndex:animated:);
    if (![rootController respondsToSelector:set]) return;

    // 翻页冷却：滚动动画（约 0.4s）内再按翻页直接忽略。
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (self.lastPageTime > 0 && now - self.lastPageTime < 0.5) {
        XBRLog("[FocusRemote] page ignored (cooling down)");
        return;
    }
    self.lastPageTime = now;

    ((void (*)(id, SEL, unsigned int, BOOL))objc_msgSend)(rootController, set, (unsigned int)nextPage, YES);
    [self reset];
    // 翻页滚动动画期间图标视图正在换页/回收，立即枚举会触发 SIGSEGV（@try 接不住）。
    // iOS 8 翻页后新页图标视图是异步懒挂载的：0.6s 时可能还没挂上（表现为
    // "翻到第二页只剩 Dock 可选"）。因此连续扫 3 次（0.6/1.2/2.0s），
    // 每次重扫都会重打焦点到第一项，等哪次挂上了导航就通了。
    [self scheduleDelayedCollect:0.6];
    [self scheduleDelayedCollect:1.2];
    [self scheduleDelayedCollect:2.0];
    XBRLog("[FocusRemote] page %ld", (long)nextPage);
}

- (void)lockScreen {
    Class sbClass = objc_getClass("SpringBoard");
    id sbApp = XBRSafeCall((id)sbClass, @selector(sharedApplication));
    SEL down = @selector(_lockButtonDown:fromSource:);
    SEL up = @selector(_lockButtonUp:fromSource:);
    if (sbApp && [sbApp respondsToSelector:down]) {
        ((void (*)(id, SEL, id, int))objc_msgSend)(sbApp, down, nil, 0);
        if ([sbApp respondsToSelector:up]) {
            ((void (*)(id, SEL, id, int))objc_msgSend)(sbApp, up, nil, 0);
        }
        XBRLog("[FocusRemote] lock pressed");
    }
}

- (void)reset {
    [self.entries removeAllObjects];
    self.currentIndex = -1;
    self.currentIconView = nil;
}

- (void)homeButton {
    Class sbClass = objc_getClass("SpringBoard");
    if (!sbClass) return;
    id sbApp = XBRSafeCall((id)sbClass, @selector(sharedApplication));
    if (!sbApp) return;
    SEL home = @selector(_menuButtonDown:);
    if ([sbApp respondsToSelector:home]) {
        ((void (*)(id, SEL, id))objc_msgSend)(sbApp, home, nil);
        SEL up = @selector(_menuButtonUp:);
        if ([sbApp respondsToSelector:up]) {
            ((void (*)(id, SEL, id))objc_msgSend)(sbApp, up, nil);
        }
        XBRLog("[FocusRemote] home pressed");
    } else {
        XBRLog("[FocusRemote] home button unavailable");
    }
}

@end

// ============================================================
// 触摸合成引擎（veency / SimulateTouch 方案，iOS 7+ 实证可用）
// 在 SpringBoard 进程内构造 IOHIDEvent，经 IOHIDEventSystemClient
// 投递给 backboardd，由系统按坐标路由到前台 App——不需要向 App 注入。
// ============================================================
static XBRCreateDigitizerEventFn gCreateDigitizerEvent = NULL;
static XBRCreateFingerEventFn gCreateFingerEvent = NULL;
static XBRCreateFingerEventQFn gCreateFingerEventQ = NULL;
static XBRSetIntegerValueWithOptionsFn gSetIntValueOpt = NULL;
static XBRAppendEventFn gAppendEvent = NULL;
static XBRSetSenderIDFn gSetSenderID = NULL;
static XBRSystemClientCreateFn gSystemClientCreate = NULL;
static XBRSystemClientDispatchFn gSystemClientDispatch = NULL;
static IOHIDEventSystemClientRef gTouchClient = NULL;
static BOOL gTouchEngineReady = NO;
static void XBRStartTouchListener(void);

static void XBRInitTouchEngine(void) {
    if (gTouchEngineReady) return;
    gTouchEngineReady = YES;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
    if (!ioKit) { XBRLog("[FocusRemote] touch: IOKit dlopen failed"); return; }
    gCreateDigitizerEvent = (XBRCreateDigitizerEventFn)dlsym(ioKit, "IOHIDEventCreateDigitizerEvent");
    gCreateFingerEvent = (XBRCreateFingerEventFn)dlsym(ioKit, "IOHIDEventCreateDigitizerFingerEvent");
    // iOS 8 实际导出的是 WithQuality 版本（19 参数）
    gCreateFingerEventQ = (XBRCreateFingerEventQFn)dlsym(ioKit, "IOHIDEventCreateDigitizerFingerEventWithQuality");
    gSetIntValueOpt = (XBRSetIntegerValueWithOptionsFn)dlsym(ioKit, "IOHIDEventSetIntegerValueWithOptions");
    gAppendEvent = (XBRAppendEventFn)dlsym(ioKit, "IOHIDEventAppendEvent");
    gSetSenderID = (XBRSetSenderIDFn)dlsym(ioKit, "IOHIDEventSetSenderID");
    gSystemClientCreate = (XBRSystemClientCreateFn)dlsym(ioKit, "IOHIDEventSystemClientCreate");
    gSystemClientDispatch = (XBRSystemClientDispatchFn)dlsym(ioKit, "IOHIDEventSystemClientDispatchEvent");
    XBRLog("[FocusRemote] touch syms: hand=%d finger=%d fingerQ=%d setInt=%d append=%d sender=%d cli=%d disp=%d",
           gCreateDigitizerEvent ? 1 : 0, gCreateFingerEvent ? 1 : 0, gCreateFingerEventQ ? 1 : 0,
           gSetIntValueOpt ? 1 : 0, gAppendEvent ? 1 : 0, gSetSenderID ? 1 : 0,
           gSystemClientCreate ? 1 : 0, gSystemClientDispatch ? 1 : 0);
    if (!gCreateDigitizerEvent || (!gCreateFingerEvent && !gCreateFingerEventQ) || !gSetIntValueOpt ||
        !gAppendEvent || !gSetSenderID || !gSystemClientCreate || !gSystemClientDispatch) {
        XBRLog("[FocusRemote] touch: symbols missing");
        return;
    }
    gTouchClient = gSystemClientCreate(kCFAllocatorDefault);
    XBRLog("[FocusRemote] touch engine ready client=%d", gTouchClient ? 1 : 0);
    XBRStartTouchListener();
}


// 指针状态机：0=无触点 1=按下中
static BOOL gCursorTouching = NO;

// ===== 屏幕尺寸（动态读取，支持横竖屏）=====
// v3.0 硬编码 1024x768（横屏）导致竖屏(768x1024)下：光标卡在 y=768（=底部 1/4 到不了）、
// 归一点全部偏移约 1/4 屏（点击错行=跳动）、返回手势 x 只走 31% 被弹回。
static CGFloat gScreenW = 1024.0f;
static CGFloat gScreenH = 768.0f;
static BOOL gScreenSizeInited = NO;
static void XBRCursorWindowResize(void);

static void XBRRefreshScreenSize(void) {
    Class scrClass = objc_getClass("UIScreen");
    if (!scrClass) return;
    UIScreen *scr = ((UIScreen *(*)(id, SEL))objc_msgSend)((id)scrClass, @selector(mainScreen));
    if (!scr) return;
    CGRect b = scr.bounds;
    if (b.size.width > 0 && b.size.height > 0) {
        if (!gScreenSizeInited || b.size.width != gScreenW || b.size.height != gScreenH) {
            gScreenW = b.size.width;
            gScreenH = b.size.height;
            gScreenSizeInited = YES;
            XBRLog("[FocusRemote] screen size %.0fx%.0f", gScreenW, gScreenH);
            XBRCursorWindowResize();
        }
    }
}

// ===== 触摸坐标映射 =====
static id gCursorWindow = nil;
static SEL XBRSel(const char *name);
// IOHID 触摸事件的 x/y 是"设备固定坐标系"（竖屏：短边为 X、长边为 Y）的归一化值。
// 默认（mode 0）直接用系统 API 换算：光标所在覆盖窗的坐标空间 -> UIScreen.fixedCoordinateSpace，
// 横竖屏都由系统保证正确。坐标换算本身经 v3.9 日志验证无误；触摸不生效的根因在事件
// 取值（见下方"真实触摸学习"），所以 v4.1 起取消手动映射校准，固定使用系统换算。
static int gTouchMapMode = 0;   // 0:系统自动 1:直接 2:X翻转 3:Y翻转 4:对角翻转 5:旋转90 6:旋转270 7:旋转90+翻转 8:旋转270+翻转

static void XBRLoadCalib(void) {
    // v4.1 起：坐标一律由系统自动换算（mode 0）。旧的 FocusRemote.calib 是此前手动校准留下的，
    // 里面可能是错误的翻转映射（日志实锤用户被切到了 mode 4），因此忽略并删除。
    gTouchMapMode = 0;
    if (unlink("/var/mobile/Documents/FocusRemote.calib") == 0) {
        XBRLog("[FocusRemote] stale FocusRemote.calib removed");
    }
}

// 光标（覆盖窗坐标）-> 固定坐标系的像素点
static BOOL XBRFixedPixelPoint(CGPoint pt, CGFloat *fx, CGFloat *fy) {
    id win = gCursorWindow;
    UIScreen *scr = ((UIScreen *(*)(id, SEL))objc_msgSend)((id)objc_getClass("UIScreen"), @selector(mainScreen));
    if (!win || !scr) return NO;
    SEL coordSel = XBRSel("coordinateSpace");
    SEL fixedSel = XBRSel("fixedCoordinateSpace");
    SEL convSel = XBRSel("convertPoint:fromCoordinateSpace:");
    if (![win respondsToSelector:coordSel] || ![scr respondsToSelector:fixedSel]) return NO;
    if (![scr respondsToSelector:convSel]) return NO;
    @try {
        id winSpace = ((id (*)(id, SEL))objc_msgSend)(win, coordSel);
        id fixedSpace = ((id (*)(id, SEL))objc_msgSend)(scr, fixedSel);
        if (!winSpace || !fixedSpace) return NO;
        id<UICoordinateSpace> space = (id<UICoordinateSpace>)fixedSpace;
        CGPoint p = [space convertPoint:pt fromCoordinateSpace:(id<UICoordinateSpace>)winSpace];
        CGFloat shortSide = (gScreenW < gScreenH) ? gScreenW : gScreenH;
        CGFloat longSide = (gScreenW < gScreenH) ? gScreenH : gScreenW;
        if (p.x < -4 || p.y < -4 || p.x > shortSide + 4 || p.y > longSide + 4) return NO;
        *fx = p.x; *fy = p.y;
        return YES;
    } @catch (id ex) {
        return NO;
    }
}

// ===== SpringBoard <-> App semantic command channel =====
// The App polls SpringBoard and receives a reply. This avoids registering an
// IPC server inside a sandboxed App (which is unreliable on iOS 8 without
// additional bootstrap services). UI work still runs on the App main thread.
@interface XBRIPCStore : NSObject
@property (nonatomic, strong) NSMutableDictionary *pendingCommands;
@property (nonatomic, strong) NSMutableSet *seenBundles;
@property (nonatomic, strong) NSMutableSet *repliedSequences;
- (void)enqueueCommand:(NSDictionary *)command forBundle:(NSString *)bundle;
- (BOOL)hasReplyForSequence:(NSUInteger)sequence;
- (NSDictionary *)handlePoll:(NSString *)name userInfo:(NSDictionary *)info;
@end

static XBRIPCStore *gIPCStore = nil;
static id gIPCCenter = nil;
static NSUInteger gIPCSequence = 0;

@implementation XBRIPCStore

- (instancetype)init {
    self = [super init];
    if (self) {
        _pendingCommands = [NSMutableDictionary dictionary];
        _seenBundles = [NSMutableSet set];
        _repliedSequences = [NSMutableSet set];
    }
    return self;
}

- (void)enqueueCommand:(NSDictionary *)command forBundle:(NSString *)bundle {
    if (!command || !bundle) return;
    @synchronized (self) {
        self.pendingCommands[bundle] = command;
    }
}

- (BOOL)hasReplyForSequence:(NSUInteger)sequence {
    @synchronized (self) {
        return [self.repliedSequences containsObject:@(sequence)];
    }
}

- (NSDictionary *)handlePoll:(NSString *)name userInfo:(NSDictionary *)info {
    NSString *bundle = info[@"bundle"];
    if (![bundle isKindOfClass:[NSString class]] || bundle.length == 0) return @{};
    @synchronized (self) {
        if (![self.seenBundles containsObject:bundle]) {
            [self.seenBundles addObject:bundle];
            XBRLog("[FocusRemote] APP channel online: %s", [bundle UTF8String]);
        }
        NSDictionary *result = info[@"result"];
        if ([result isKindOfClass:[NSDictionary class]]) {
            NSUInteger sequence = [result[@"seq"] unsignedIntegerValue];
            if (sequence > 0) [self.repliedSequences addObject:@(sequence)];
            NSString *action = result[@"action"] ?: @"?";
            NSString *detail = result[@"detail"] ?: @"";
            NSString *error = result[@"error"];
            XBRLog("[FocusRemote] APP reply seq=%lu action=%s ok=%d detail=%s%s%s",
                   (unsigned long)sequence, [action UTF8String], [result[@"ok"] boolValue] ? 1 : 0,
                   [detail UTF8String], error ? " error=" : "", error ? [error UTF8String] : "");
        }
        NSDictionary *command = self.pendingCommands[bundle];
        if (!command) return @{};
        [self.pendingCommands removeObjectForKey:bundle];
        CGFloat age = CFAbsoluteTimeGetCurrent() - [command[@"time"] doubleValue];
        if (age > 3.0) {
            XBRLog("[FocusRemote] APP command expired seq=%lu age=%.2f",
                   (unsigned long)[command[@"seq"] unsignedIntegerValue], age);
            return @{};
        }
        return @{ @"command": command };
    }
}

@end

static void XBRStartIPCReceiver(void) {
    if (gIPCCenter) return;
    if (!gIPCStore) gIPCStore = [[XBRIPCStore alloc] init];
    dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_LAZY);
    Class centerClass = objc_getClass("CPDistributedMessagingCenter");
    if (!centerClass) {
        XBRLog("[FocusRemote] IPC ERROR: CPDistributedMessagingCenter unavailable");
        return;
    }
    @try {
        id center = ((id (*)(id, SEL, id))objc_msgSend)((id)centerClass, @selector(centerNamed:), @"com.xboxbridge.focusremote.springboard");
        if (!center) {
            XBRLog("[FocusRemote] IPC ERROR: center creation failed");
            return;
        }
        // 注册必须在 runServer 之前；runServer 会进入服务循环，
        // 两者都放到独立串行后台线程：mach 消息收发可能阻塞，
        // 绝不能占用 SpringBoard 主线程，否则启动期会被 watchdog 杀死。
        dispatch_queue_t ipcQueue = dispatch_queue_create("com.xboxbridge.focusremote.ipc", DISPATCH_QUEUE_SERIAL);
        dispatch_async(ipcQueue, ^{
            SEL registerSelector = @selector(registerServerMessageName:target:selector:);
            if (![center respondsToSelector:registerSelector]) {
                registerSelector = sel_registerName("registerMessageName:target:selector:");
            }
            if (![center respondsToSelector:registerSelector]) {
                XBRLog("[FocusRemote] IPC ERROR: server registration selector missing");
                return;
            }
            ((void (*)(id, SEL, id, id, SEL))objc_msgSend)(center, registerSelector, @"poll", gIPCStore, @selector(handlePoll:userInfo:));
            // 必须先让发送端可用，再进入可能阻塞的服务循环。
            gIPCCenter = center;
            XBRLog("[FocusRemote] semantic IPC receiver started");
            SEL run = @selector(runServer);
            if ([center respondsToSelector:run]) ((void (*)(id, SEL))objc_msgSend)(center, run);
        });
    } @catch (NSException *exception) {
        XBRLog("[FocusRemote] IPC receiver exception: %s", [exception.reason UTF8String]);
    }
}

static NSString *XBRFrontAppBundleIdentifier(void) {
    Class sbClass = objc_getClass("SpringBoard");
    if (!sbClass) return nil;
    id sbApp = XBRSafeCall((id)sbClass, @selector(sharedApplication));
    id frontApp = XBRSafeCall(sbApp, @selector(_accessibilityFrontMostApplication));
    NSString *bundle = XBRSafeCall(frontApp, @selector(bundleIdentifier));
    if (!bundle) bundle = XBRSafeCall(frontApp, @selector(displayIdentifier));
    return bundle;
}


static void XBRSendAppCommand(NSString *action, CGPoint point) {
    if (!gIPCCenter) {
        XBRLog("[FocusRemote] APP command dropped: IPC receiver not ready");
        return;
    }
    NSString *bundle = XBRFrontAppBundleIdentifier();
    if (!bundle) {
        XBRLog("[FocusRemote] APP command dropped: no foreground bundle");
        return;
    }
    CGFloat fixedX = 0, fixedY = 0;
    if (!XBRFixedPixelPoint(point, &fixedX, &fixedY)) {
        XBRLog("[FocusRemote] APP command dropped: fixed coordinate conversion failed");
        return;
    }
    NSUInteger sequence = ++gIPCSequence;
    NSDictionary *command = @{
        @"seq": @(sequence),
        @"action": action,
        @"fixedX": @(fixedX),
        @"fixedY": @(fixedY),
        @"time": @(CFAbsoluteTimeGetCurrent())
    };
    if (!gIPCStore) gIPCStore = [[XBRIPCStore alloc] init];
    [gIPCStore enqueueCommand:command forBundle:bundle];
    XBRLog("[FocusRemote] APP command queued seq=%lu action=%s bundle=%s fixed=(%.1f,%.1f)",
           (unsigned long)sequence, [action UTF8String], [bundle UTF8String], fixedX, fixedY);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (![gIPCStore hasReplyForSequence:sequence]) {
            XBRLog("[FocusRemote] APP command NO REPLY seq=%lu (check FocusTouch injection/App state)",
                   (unsigned long)sequence);
        }
    });
}

static void XBRNormalizedPoint(CGPoint pt, float *outX, float *outY) {
    CGFloat shortSide = (gScreenW < gScreenH) ? gScreenW : gScreenH;
    CGFloat longSide = (gScreenW < gScreenH) ? gScreenH : gScreenW;
    CGFloat fx = 0, fy = 0;
    if (gTouchMapMode == 0 && XBRFixedPixelPoint(pt, &fx, &fy)) {
        // 系统换算成功
    } else {
        CGFloat w = gScreenW, h = gScreenH, x = pt.x, y = pt.y;
        int mode = (gTouchMapMode == 0) ? 1 : gTouchMapMode;   // 系统换算不可用时退化为直接映射
        switch (mode) {
            case 2:  fx = w - x;      fy = y;          break;   // X 翻转
            case 3:  fx = x;          fy = h - y;      break;   // Y 翻转
            case 4:  fx = w - x;      fy = h - y;      break;   // 对角翻转
            case 5:  fx = h - y;       fy = x;          break;   // 旋转 90
            case 6:  fx = y;          fy = w - x;      break;   // 旋转 270
            case 7:  fx = h - y;       fy = w - x;      break;   // 旋转 90 + 翻转
            case 8:  fx = y;          fy = x;          break;   // 旋转 270 + 翻转
            case 1:
            default: fx = x;          fy = y;          break;   // 直接
        }
    }
    float nx = fx / shortSide, ny = fy / longSide;
    if (nx < 0) nx = 0; if (nx > 1) nx = 1;
    if (ny < 0) ny = 0; if (ny > 1) ny = 1;
    *outX = nx; *outY = ny;
}

// ===== 真实触摸学习 =====
// v3.9 日志实证：伪造事件坐标正确、按下/抬起都已发出，但系统完全不当触摸处理。
// 结论：事件里的各项取值必须与真机触摸一致才行（senderID、半径、质量、掩码、父事件的
// range/touch 等）。做法：注册系统事件回调，捕获用户手指的一次真实按下和一次真实抬起，
// 把全部取值记下来；之后发出的每个触摸事件都照抄这组真实取值，只替换坐标。
// 字段编号取自 IOKit IOHIDEventTypes（KIF 头文件实证）：
//   X=0xB0000 Y=0xB0001 Z=0xB0002 Type=0xB0004 Index=0xB0005 Identity=0xB0006
//   EventMask=0xB0007 Range=0xB0008 Touch=0xB0009 Pressure=0xB000A Twist=0xB000C
//   Quality=0xB0011 Density=0xB0012 Irregularity=0xB0013 Major=0xB0014 Minor=0xB0015
//   DisplayIntegrated=0xB0019  IsBuiltIn=0x4  事件类型 Digitizer=11
#define kXBRFieldDigitizerX            0xB0000
#define kXBRFieldDigitizerY            0xB0001
#define kXBRFieldDigitizerZ            0xB0002
#define kXBRFieldDigitizerIndex        0xB0005
#define kXBRFieldDigitizerIdentity     0xB0006
#define kXBRFieldDigitizerPressure     0xB000A
#define kXBRFieldDigitizerTwist        0xB000C
#define kXBRFieldDigitizerQuality      0xB0011
#define kXBRFieldDigitizerDensity      0xB0012
#define kXBRFieldDigitizerIrregularity 0xB0013
#define kXBRFieldDigitizerMajorRadius  0xB0014
#define kXBRFieldDigitizerMinorRadius  0xB0015
#define kXBREventTypeDigitizer         11
#define kXBRSyntheticSenderID          0x000000010000027FULL

typedef int (*XBRGetIntegerValueFn)(IOHIDEventRef, uint32_t);
typedef int (*XBRGetIntegerValueOptFn)(IOHIDEventRef, uint32_t, IOOptionBits);
typedef float (*XBRGetFloatValueOptFn)(IOHIDEventRef, uint32_t, IOOptionBits);
typedef uint32_t (*XBRGetTypeFn)(IOHIDEventRef);
typedef uint64_t (*XBRGetSenderIDFn)(IOHIDEventRef);
typedef void (*XBRClientScheduleFn)(IOHIDEventSystemClientRef, CFRunLoopRef, CFStringRef);
typedef void (*XBRTouchEventCallbackFn)(void *, void *, IOHIDEventSystemClientRef, IOHIDEventRef);
typedef void (*XBRRegisterCallbackFn)(IOHIDEventSystemClientRef, XBRTouchEventCallbackFn, void *, void *);

static XBRGetTypeFn gGetType = NULL;
static XBRGetSenderIDFn gGetSenderID = NULL;
static XBRGetIntegerValueOptFn gGetIntOpt = NULL;
static XBRGetFloatValueOptFn gGetFloatOpt = NULL;

// 一次真实触摸事件的全部取值（down 和 up 各一份）
typedef struct {
    BOOL valid;
    int pIndex, pIdentity, pMask, pRange, pTouch, pDisplay, pBuiltIn;
    int cIndex, cIdentity, cMask, cRange, cTouch, cDisplay;
    float cZ, cTip, cTwist, cQuality, cDensity, cIrregularity, cMajor, cMinor;
    float cX, cY;
} XBRRealTouch;
static XBRRealTouch gRealDown, gRealUp;
static uint64_t gRealSenderID = 0;
static int gRealEchoLogged = 0;
static BOOL gCloneSentValid = NO;
static CFAbsoluteTime gCloneSentTime = 0;
static float gCloneSentX = 0, gCloneSentY = 0;

static int XBRIntP(IOHIDEventRef e, uint32_t field) {   // 父事件自身的值
    return gGetIntOpt ? gGetIntOpt(e, field, 0xF0000000) : 0;
}
static int XBRIntC(IOHIDEventRef e, uint32_t field) {    // 子事件（手指）的值
    return gGetIntOpt ? gGetIntOpt(e, field, 0) : 0;
}
static float XBRFloatC(IOHIDEventRef e, uint32_t field) {
    return gGetFloatOpt ? gGetFloatOpt(e, field, 0) : 0.0f;
}

static void XBRRealDump(const char *tag, IOHIDEventRef e, uint64_t sid, const XBRRealTouch *r) {
    XBRLog("[FocusRemote] REAL %s: sender=0x%llx parent{index=%d identity=%d mask=0x%x range=%d touch=%d display=%d builtin=%d} finger{index=%d identity=%d mask=0x%x range=%d touch=%d display=%d x=%.3f y=%.3f z=%.3f tip=%.3f twist=%.1f quality=%.3f density=%.3f irregular=%.3f major=%.4f minor=%.4f}",
           tag, (unsigned long long)sid, r->pIndex, r->pIdentity, r->pMask, r->pRange, r->pTouch,
           r->pDisplay, r->pBuiltIn, r->cIndex, r->cIdentity, r->cMask, r->cRange, r->cTouch,
           r->cDisplay, r->cX, r->cY, r->cZ, r->cTip, r->cTwist, r->cQuality, r->cDensity,
           r->cIrregularity, r->cMajor, r->cMinor);
}

static void XBRRealLearn(XBRRealTouch *r, IOHIDEventRef e) {
    XBRRealTouch zero; zero.valid = NO;
    zero.pIndex = zero.pIdentity = zero.pMask = zero.pRange = zero.pTouch = zero.pDisplay = zero.pBuiltIn = 0;
    zero.cIndex = zero.cIdentity = zero.cMask = zero.cRange = zero.cTouch = zero.cDisplay = 0;
    zero.cZ = zero.cTip = zero.cTwist = zero.cQuality = zero.cDensity = zero.cIrregularity = zero.cMajor = zero.cMinor = zero.cX = zero.cY = 0.0f;
    *r = zero;
    r->pIndex = XBRIntP(e, kXBRFieldDigitizerIndex) & 0xFFFF;
    r->pIdentity = XBRIntP(e, kXBRFieldDigitizerIdentity);
    r->pMask = XBRIntP(e, kXBRFieldDigitizerEventMask);
    r->pRange = XBRIntP(e, kXBRFieldDigitizerRange);
    r->pTouch = XBRIntP(e, kXBRFieldDigitizerTouch);
    r->pDisplay = XBRIntP(e, kXBRFieldDigitizerDisplayIntegrated);
    r->pBuiltIn = XBRIntP(e, 4);
    r->cIndex = XBRIntC(e, kXBRFieldDigitizerIndex) & 0xFFFF;
    r->cIdentity = XBRIntC(e, kXBRFieldDigitizerIdentity);
    r->cMask = XBRIntC(e, kXBRFieldDigitizerEventMask);
    r->cRange = XBRIntC(e, kXBRFieldDigitizerRange);
    r->cTouch = XBRIntC(e, kXBRFieldDigitizerTouch);
    r->cDisplay = XBRIntC(e, kXBRFieldDigitizerDisplayIntegrated);
    r->cX = XBRFloatC(e, kXBRFieldDigitizerX);
    r->cY = XBRFloatC(e, kXBRFieldDigitizerY);
    r->cZ = XBRFloatC(e, kXBRFieldDigitizerZ);
    r->cTip = XBRFloatC(e, kXBRFieldDigitizerPressure);
    r->cTwist = XBRFloatC(e, kXBRFieldDigitizerTwist);
    r->cQuality = XBRFloatC(e, kXBRFieldDigitizerQuality);
    r->cDensity = XBRFloatC(e, kXBRFieldDigitizerDensity);
    r->cIrregularity = XBRFloatC(e, kXBRFieldDigitizerIrregularity);
    r->cMajor = XBRFloatC(e, kXBRFieldDigitizerMajorRadius);
    r->cMinor = XBRFloatC(e, kXBRFieldDigitizerMinorRadius);
    r->valid = YES;
}

static void XBRTouchEventCallback(void *target, void *refcon,
                                  IOHIDEventSystemClientRef sender, IOHIDEventRef event) {
    if (!event || !gGetType) return;
    if (gGetType(event) != kXBREventTypeDigitizer) return;
    uint64_t sid = gGetSenderID ? gGetSenderID(event) : 0;
    if (sid == kXBRSyntheticSenderID) {
        // 自己发出的事件被回传：说明系统事件通道收到了它
        if (gRealEchoLogged < 6) {
            gRealEchoLogged++;
            XBRLog("[FocusRemote] echo of synthetic (pre-learn) event %d: touch=%d range=%d mask=0x%x (system accepted for delivery)",
                   gRealEchoLogged, XBRIntC(event, kXBRFieldDigitizerTouch),
                   XBRIntC(event, kXBRFieldDigitizerRange), XBRIntC(event, kXBRFieldDigitizerEventMask));
        }
        return;
    }
    // real-clone 事件回传检测：坐标与刚发出的克隆事件一致
    if (gCloneSentValid && CFAbsoluteTimeGetCurrent() - gCloneSentTime < 0.5) {
        float ex = XBRFloatC(event, kXBRFieldDigitizerX), ey = XBRFloatC(event, kXBRFieldDigitizerY);
        if (fabs(ex - gCloneSentX) < 0.003f && fabs(ey - gCloneSentY) < 0.003f) {
            if (gRealEchoLogged < 6) {
                gRealEchoLogged++;
                XBRLog("[FocusRemote] real-clone echo %d: touch=%d range=%d (delivered by system)", gRealEchoLogged,
                       XBRIntC(event, kXBRFieldDigitizerTouch), XBRIntC(event, kXBRFieldDigitizerRange));
            }
            return;
        }
    }
    int touch = XBRIntC(event, kXBRFieldDigitizerTouch);
    XBRRealTouch tmp;
    if (touch == 1) {
        if (!gRealDown.valid) {
            XBRRealLearn(&gRealDown, event);
            gRealSenderID = sid;
            XBRRealDump("DOWN learned", event, sid, &gRealDown);
        }
    } else {
        if (gRealDown.valid && !gRealUp.valid) {
            XBRRealLearn(&gRealUp, event);
            XBRRealDump("UP learned", event, sid, &gRealUp);
            XBRLog("[FocusRemote] real touch learned (down+up); taps now clone real values");
        } else if (!gRealDown.valid) {
            // 只有抬起没有按下（例如开机前就有手指在屏上）：记一行原始值供分析
            XBRRealLearn(&tmp, event);
            XBRRealDump("UP-only (no down seen yet)", event, sid, &tmp);
        }
    }
}

static void XBRStartTouchListener(void) {
    if (!gTouchClient) return;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
    if (!ioKit) return;
    XBRClientScheduleFn sched = (XBRClientScheduleFn)dlsym(ioKit, "IOHIDEventSystemClientScheduleWithRunLoop");
    XBRRegisterCallbackFn reg = (XBRRegisterCallbackFn)dlsym(ioKit, "IOHIDEventSystemClientRegisterEventCallback");
    gGetType = (XBRGetTypeFn)dlsym(ioKit, "IOHIDEventGetType");
    gGetSenderID = (XBRGetSenderIDFn)dlsym(ioKit, "IOHIDEventGetSenderID");
    gGetIntOpt = (XBRGetIntegerValueOptFn)dlsym(ioKit, "IOHIDEventGetIntegerValueWithOptions");
    gGetFloatOpt = (XBRGetFloatValueOptFn)dlsym(ioKit, "IOHIDEventGetFloatValueWithOptions");
    XBRLog("[FocusRemote] touch listener syms: sched=%d reg=%d type=%d sender=%d int=%d float=%d",
           sched ? 1 : 0, reg ? 1 : 0, gGetType ? 1 : 0, gGetSenderID ? 1 : 0, gGetIntOpt ? 1 : 0, gGetFloatOpt ? 1 : 0);
    if (!sched || !reg || !gGetType || !gGetIntOpt) return;
    @try {
        sched(gTouchClient, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
        reg(gTouchClient, XBRTouchEventCallback, NULL, NULL);
        XBRLog("[FocusRemote] touch listener started: waiting for one real finger touch (down+up)");
    } @catch (id ex) {
        XBRLog("[FocusRemote] touch listener failed");
    }
}

// 用真实取值构造并发送一个触摸事件。返回 NO 表示还没有学到真实触摸。
static BOOL XBRSendLearnedTouch(int type, float rX, float rY) {
    if (!gRealDown.valid || !gRealUp.valid || !gTouchClient) return NO;
    int isMove = (type == 0);
    int isUp = (type == 2);
    const XBRRealTouch *src = isUp ? &gRealUp : &gRealDown;
    uint64_t abTime = mach_absolute_time();
    int touchFlag = isUp ? 0 : 1;
    int mask = src->cMask;
    if (isMove) mask = kIOHIDDigitizerEventPosition;          // 移动事件：只带位置掩码
    int range = isUp ? src->cRange : 1;
    int parentMask = isUp ? gRealUp.pMask : (isMove ? gRealDown.pMask : gRealDown.pMask);

    IOHIDEventRef handEvent = gCreateDigitizerEvent(kCFAllocatorDefault, abTime, kIOHIDTransducerTypeHand,
                                                    0, src->pIdentity, 0, 0, 0, 0, 0, 0, 0,
                                                    src->pRange, src->pTouch, 0);
    if (!handEvent) return NO;
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerDisplayIntegrated, gRealDown.pDisplay ? 1 : 1, -268435456);
    gSetIntValueOpt(handEvent, kXBRFieldBuiltIn, gRealDown.pBuiltIn ? 1 : 1, -268435456);

    IOHIDEventRef fingerEvent = NULL;
    if (gCreateFingerEventQ) {
        fingerEvent = gCreateFingerEventQ(kCFAllocatorDefault, abTime, src->cIndex, src->cIdentity, mask,
                                          rX, rY, src->cZ, src->cTip, src->cTwist, src->cMinor, src->cMajor,
                                          src->cQuality, src->cDensity, src->cIrregularity,
                                          range, touchFlag, 0);
    } else if (gCreateFingerEvent) {
        fingerEvent = gCreateFingerEvent(kCFAllocatorDefault, abTime, src->cIndex, src->cIdentity, mask,
                                         rX, rY, src->cZ, src->cTip, src->cTwist, range, touchFlag, 0);
    }
    if (!fingerEvent) { CFRelease(handEvent); return NO; }
    gAppendEvent(handEvent, fingerEvent);
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerEventMask, parentMask, -268435456);
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerRange, src->pRange, -268435456);
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerTouch, src->pTouch, -268435456);
    gSetSenderID(handEvent, gRealSenderID);
    gSystemClientDispatch(gTouchClient, handEvent);
    CFRelease(handEvent);
    gCloneSentValid = YES; gCloneSentTime = CFAbsoluteTimeGetCurrent();
    gCloneSentX = rX; gCloneSentY = rY;
    return YES;
}

// type: 0=移动 1=按下 2=抬起
static void XBRSimulateTouch(int type, CGPoint pt) {
    if (!gCreateDigitizerEvent || !gTouchClient) return;
    XBRInitTouchEngine();
    if (!gTouchClient) return;

    // 坐标必须落在 0..1（veency 归一化域）。越界直接放弃，防 backboardd 断言崩溃。
    float rX, rY;
    XBRNormalizedPoint(pt, &rX, &rY);
    if (XBRSendLearnedTouch(type, rX, rY)) {
        if (type != 0) {
            XBRLog("[FocusRemote] touch %s at (%.0f, %.0f) -> n(%.3f, %.3f) [real-clone]",
                   type == 1 ? "DOWN" : "UP", pt.x, pt.y, rX, rY);
        }
        return;
    }
    if (!(rX >= 0.0f && rX <= 1.0f) || !(rY >= 0.0f && rY <= 1.0f)) {
        XBRLog("[FocusRemote] touch: coord out of range (%f, %f) -> skip", rX, rY);
        return;
    }

    uint64_t abTime = mach_absolute_time();
    // hand 事件（iOS 7+ kIOHIDTransducerTypeHand=3）
    IOHIDEventRef handEvent = gCreateDigitizerEvent(kCFAllocatorDefault, abTime,
                                                    kIOHIDTransducerTypeHand, 0, 1, 0, 0,
                                                    0, 0, 0, 0, 0, 0, 0, 0);
    if (!handEvent) return;
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerDisplayIntegrated, 1, -268435456);
    gSetIntValueOpt(handEvent, kXBRFieldBuiltIn, 1, -268435456);

    int eventM = (type == 0) ? kIOHIDDigitizerEventPosition
                             : (kIOHIDDigitizerEventRange | kIOHIDDigitizerEventTouch);
    int touchFlag = (type == 2) ? 0 : 1;

    // finger 子事件：优先 WithQuality（iOS 8 实际导出），否则退回普通版本。
    IOHIDEventRef fingerEvent = NULL;
    if (gCreateFingerEventQ) {
        // (alloc, time, index, identity, mask, x, y, z, tipPressure, twist,
        //  minorRadius, majorRadius, quality, density, irregularity, range, touch, options)
        // 半径/质量/密度取真机触摸事件的实测值（0.045 / 0.75 / 1.75）
        fingerEvent = gCreateFingerEventQ(kCFAllocatorDefault, abTime, 1, 2, eventM,
                                          rX, rY, 0, 0, 0, 0.045f, 0.045f, 0.75f, 1.75f, 0,
                                          touchFlag, touchFlag, 0);
    } else if (gCreateFingerEvent) {
        // 普通版本是 13 参数签名：(…, x, y, z, tipPressure, twist, range, touch, options)
        fingerEvent = gCreateFingerEvent(kCFAllocatorDefault, abTime, 1, 2, eventM,
                                         rX, rY, 0, 0, 0, touchFlag, touchFlag, 0);
    }
    if (!fingerEvent) { CFRelease(handEvent); return; }
    gAppendEvent(handEvent, fingerEvent);

    int handEventMask = 0;
    int handTouch = 0;
    if (type == 0) {
        handEventMask |= kIOHIDDigitizerEventPosition;
    } else {
        handEventMask |= (kIOHIDDigitizerEventRange | kIOHIDDigitizerEventTouch | kIOHIDDigitizerEventIdentity);
    }
    handTouch = touchFlag;
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerEventMask, handEventMask, -268435456);
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerRange, handTouch, -268435456);
    gSetIntValueOpt(handEvent, kXBRFieldDigitizerTouch, handTouch, -268435456);

    // veency 的 senderID 值：非 0 即可，backboardd 用它区分事件来源
    gSetSenderID(handEvent, 0x000000010000027FULL);

    gSystemClientDispatch(gTouchClient, handEvent);
    CFRelease(handEvent);
    // 只记录 DOWN/UP（关键事件）；MOVE 全程刷屏太厉害，静默。
    if (type != 0) {
        NSInteger orient = 1;
        UIApplication *app = ((UIApplication *(*)(id, SEL))objc_msgSend)((id)objc_getClass("UIApplication"), @selector(sharedApplication));
        if (app) orient = app.statusBarOrientation;
        XBRLog("[FocusRemote] touch %s at (%.0f, %.0f) -> n(%.3f, %.3f) map=%d orient=%d screen=%.0fx%.0f",
               type == 1 ? "DOWN" : "UP", pt.x, pt.y, rX, rY, gTouchMapMode, orient, gScreenW, gScreenH);
    }
}

// v2.7 备用路由：SBIconListView 有 window 时把触摸直接发给 SB 自己的 window 树
// （零依赖：不经过 backboardd，直接 UIApplication sendEvent 路线不可用于 App，
//  但可用于 SB 内 Spotlight/文件夹/主屏滚动——这些是 SB 进程自己的 UI）。
// App 内的点击必须走 backboardd（gSystemClientDispatch），上面已实现。

// ============ App 内虚拟光标状态 ============
static CGPoint gCursor = {512, 384};   // 起始：屏幕中心
static BOOL gInAppMode = NO;           // NO=主屏焦点导航模式, YES=App 虚拟光标模式
static uint64_t gLastTapTime = 0;
static int gTapCount = 0;

// 判断当前是否在 App 内（非 SB 主屏）：多路径探测
static BOOL XBRIsInApp(void) {
    // 路径 1：_accessibilityFrontMostApplication（可能返回 nil 即主屏）
    Class sbClass = objc_getClass("SpringBoard");
    if (!sbClass) return NO;
    id sbApp = XBRSafeCall((id)sbClass, @selector(sharedApplication));
    if (sbApp) {
        id frontApp = XBRSafeCall(sbApp, @selector(_accessibilityFrontMostApplication));
        if (frontApp) return YES;
    }
    // 路径 2：SBUIController isAppVisible / _isAppVisible
    Class uiClass = objc_getClass("SBUIController");
    if (uiClass) {
        id ui = XBRSafeCall((id)uiClass, @selector(sharedInstance));
        if (ui) {
            SEL vis = @selector(isAppVisible);
            if ([ui respondsToSelector:vis]) {
                BOOL visible = ((BOOL (*)(id, SEL))objc_msgSend)(ui, vis);
                if (visible) return YES;
            }
        }
    }
    return NO;
}

// 手动模式切换开关（Menu 长按切换），保底手段
static BOOL gManualAppMode = NO;   // -1 未设置含义由三态模拟：这里用手动优先标记
static BOOL gManualOverride = NO;
static BOOL gStartupGrace = NO;    // 开机 60 秒安全期标志
static CFAbsoluteTime gModeLockUntil = 0;   // 模式锁定期（X 退出后 2 秒内探测不翻转）

// ===== 可见光标覆盖层（App 模式），让用户看得到触点在屏幕上的位置 =====
static id gCursorDot = nil;

static SEL XBRSel(const char *name) { return sel_registerName(name); }


static void XBRCursorOverlayEnsure(void) {
    if (gCursorWindow) return;
    @try {
        Class winClass = objc_getClass("UIWindow");
        Class viewClass = objc_getClass("UIView");
        Class colorClass = objc_getClass("UIColor");
        if (!winClass || !viewClass || !colorClass) return;

        XBRRefreshScreenSize();
        CGRect screen = CGRectMake(0, 0, gScreenW, gScreenH);
        id win = ((id (*)(id, SEL))objc_msgSend)((id)winClass, XBRSel("alloc"));
        win = ((id (*)(id, SEL, CGRect))objc_msgSend)(win, XBRSel("initWithFrame:"), screen);
        if (!win) return;
        id clear = ((id (*)(id, SEL))objc_msgSend)((id)colorClass, XBRSel("clearColor"));
        ((void (*)(id, SEL, id))objc_msgSend)(win, XBRSel("setBackgroundColor:"), clear);
        ((void (*)(id, SEL, CGFloat))objc_msgSend)(win, XBRSel("setWindowLevel:"), (CGFloat)10000001.0);
        ((void (*)(id, SEL, BOOL))objc_msgSend)(win, XBRSel("setUserInteractionEnabled:"), NO);
        ((void (*)(id, SEL, BOOL))objc_msgSend)(win, XBRSel("setHidden:"), YES);

        id dot = ((id (*)(id, SEL))objc_msgSend)((id)viewClass, XBRSel("alloc"));
        dot = ((id (*)(id, SEL, CGRect))objc_msgSend)(dot, XBRSel("initWithFrame:"), CGRectMake(0, 0, 28, 28));
        id fill = ((id (*)(id, SEL, CGFloat, CGFloat, CGFloat, CGFloat))objc_msgSend)((id)colorClass, XBRSel("colorWithRed:green:blue:alpha:"), 1.0, 1.0, 1.0, 0.40);
        ((void (*)(id, SEL, id))objc_msgSend)(dot, XBRSel("setBackgroundColor:"), fill);
        id layer = ((id (*)(id, SEL))objc_msgSend)(dot, XBRSel("layer"));
        if (layer) {
            ((void (*)(id, SEL, CGFloat))objc_msgSend)(layer, XBRSel("setCornerRadius:"), (CGFloat)14.0);
            ((void (*)(id, SEL, CGFloat))objc_msgSend)(layer, XBRSel("setBorderWidth:"), (CGFloat)2.0);
            id black = ((id (*)(id, SEL, CGFloat, CGFloat, CGFloat, CGFloat))objc_msgSend)((id)colorClass, XBRSel("colorWithRed:green:blue:alpha:"), 0.0, 0.0, 0.0, 0.55);
            id cg = ((id (*)(id, SEL))objc_msgSend)(black, XBRSel("CGColor"));
            ((void (*)(id, SEL, id))objc_msgSend)(layer, XBRSel("setBorderColor:"), cg);
        }
        ((void (*)(id, SEL, id))objc_msgSend)(win, XBRSel("addSubview:"), dot);
        gCursorWindow = win;
        gCursorDot = dot;
        XBRLog("[FocusRemote] cursor overlay ready");
    } @catch (id ex) {
        XBRLog("[FocusRemote] cursor overlay failed");
        gCursorWindow = nil;
        gCursorDot = nil;
    }
}

static void XBRCursorOverlayShow(BOOL show) {
    if (show) XBRCursorOverlayEnsure();
    if (!gCursorWindow) return;
    @try {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(gCursorWindow, XBRSel("setHidden:"), !show);
        if (show && gCursorDot) {
            ((void (*)(id, SEL, CGRect))objc_msgSend)(gCursorDot, XBRSel("setFrame:"),
                CGRectMake(gCursor.x - 14, gCursor.y - 14, 28, 28));
        }
    } @catch (id ex) {}
}

static void XBRCursorOverlayMove(void) {
    if (!gCursorDot) return;
    @try {
        ((void (*)(id, SEL, CGRect))objc_msgSend)(gCursorDot, XBRSel("setFrame:"),
            CGRectMake(gCursor.x - 14, gCursor.y - 14, 28, 28));
    } @catch (id ex) {}
}

// 屏幕尺寸变化（横竖屏切换）时重设覆盖窗大小，并把光标夹回新屏幕内
static void XBRCursorWindowResize(void) {
    if (!gCursorWindow) return;
    @try {
        ((void (*)(id, SEL, CGRect))objc_msgSend)(gCursorWindow, XBRSel("setFrame:"),
            CGRectMake(0, 0, gScreenW, gScreenH));
    } @catch (id ex) {}
    if (gCursor.x > gScreenW) gCursor.x = gScreenW;
    if (gCursor.y > gScreenH) gCursor.y = gScreenH;
    XBRCursorOverlayMove();
}

// A 键：把圆点的固定屏幕坐标发送给前台 App，由 FocusTouch 直接触发 UIKit 控件。
static void XBRTapAtCursor(void) {
    XBRRefreshScreenSize();
    gCursorTouching = NO;
    XBRSendAppCommand(@"tap", gCursor);
}

// 滑动手势：from → to，duration 内分 steps 步移动
static void XBRSwipeGesture(CGPoint from, CGPoint to, NSTimeInterval duration, int steps) {
    XBRSimulateTouch(1, from);
    for (int i = 1; i <= steps; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)steps;
        CGPoint p = CGPointMake(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * t * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            XBRSimulateTouch(0, p);
        });
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * 1.06 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        XBRSimulateTouch(2, to);
    });
}

// 摇杆移动光标（App 模式下由 XBRHandleInput 调用，input.leftX/Y 为 -32768..32767）
static void XBRMoveCursor(int16_t sx, int16_t sy) {
    XBRRefreshScreenSize();
    // 死区 2500 防漂移；满偏每报告最多 12 点（约 150-200 点/秒），比之前 40 点慢 3 倍好控制
    const int16_t dz = 2500;
    if (sx > -dz && sx < dz) sx = 0;
    if (sy > -dz && sy < dz) sy = 0;
    if (sx == 0 && sy == 0) return;
    float speed = 12.0f;
    float dx = (float)sx / 32768.0f * speed;
    // 修正：sy 正 = 视觉向下（与方向判定一致），旧代码 -sy 导致 App 内上下反向
    float dy = (float)sy / 32768.0f * speed;
    gCursor.x += dx;
    gCursor.y += dy;
    if (gCursor.x < 0) gCursor.x = 0;
    if (gCursor.x > gScreenW) gCursor.x = gScreenW;
    if (gCursor.y < 0) gCursor.y = 0;
    if (gCursor.y > gScreenH) gCursor.y = gScreenH;
    XBRCursorOverlayMove();
    // 移动中若未按下则只移动不产生触摸；若按下则产生 MOVE 事件
    if (gCursorTouching) {
        XBRSimulateTouch(0, gCursor);
    }
}


static uint8_t XBRDirectionFromStick(int16_t x, int16_t y) {
    const int16_t dead = 6000;
    int sx = 0, sy = 0;
    if (x > dead) sx = 1;
    else if (x < -dead) sx = -1;
    if (y > dead) sy = 1;
    else if (y < -dead) sy = -1;

    if (sx == 0 && sy == 0) return XBRDirNeutral;
    // 真机实测：Y 偏移与视觉方向相反（上推为负），这里取 sy 反向修正。
    int vsy = -sy;
    if (sx == 0) return (vsy > 0) ? XBRDirUp : XBRDirDown;
    if (sy == 0) return (sx > 0) ? XBRDirRight : XBRDirLeft;
    if (sx > 0 && vsy > 0) return XBRDirUpRight;
    if (sx < 0 && vsy > 0) return XBRDirUpLeft;
    if (sx > 0 && vsy < 0) return XBRDirDownRight;
    return XBRDirDownLeft;
}

// 异常保护：任何一个私有 API 调用抛异常都不让 SpringBoard 崩溃。
#define XBR_TRY(expr) do { @try { expr; } @catch (id ex) { XBRLog("[FocusRemote] EXC caught: %s", #expr); } } while (0)

static void XBRHandleInput(XBRInputState input) {
    static uint32_t lastButtons = 0;
    static uint8_t lastDpad = 0;
    static uint64_t lastDpadTime = 0;
    static uint64_t repeatInterval = 180000000ULL;
    static uint8_t lastStickDir = XBRDirNeutral;
    static int stickLogBudget = 12;
    static int btnLogBudget = 40;

    uint32_t pressed = input.buttons & ~lastButtons;

    // ===== 启动安全期：开机后 60 秒内丢弃所有输入 =====
    // 防卡 logo：启动早期调用私有 API / 初始化触摸引擎会把 SB 卡死在开机画面。
    static time_t bootTimeSec = 0;
    static BOOL bootChecked = NO;
    if (!bootChecked) {
        bootChecked = YES;
        struct timeval boottime;
        int mib[2] = { CTL_KERN, KERN_BOOTTIME };
        size_t len = sizeof(boottime);
        if (sysctl(mib, 2, &boottime, &len, NULL, 0) == 0) {
            bootTimeSec = boottime.tv_sec;
            time_t nowSec = time(NULL);
            if (nowSec - bootTimeSec < 60) {
                gStartupGrace = YES;
                XBRLog("[FocusRemote] startup grace active (%ld s since boot)", (long)(nowSec - bootTimeSec));
            }
        }
    }
    if (gStartupGrace) {
        time_t nowSec = time(NULL);
        if (nowSec - bootTimeSec >= 60) {
            gStartupGrace = NO;
            XBRLog("[FocusRemote] startup grace over, enabling input");
        } else {
            lastButtons = input.buttons;
            return;   // 60 秒内：吃掉输入，什么都不做
        }
    }

    // 记录按下和松开，便于核对 X/Y/View/Menu 是否落在正确字节。
    if (input.buttons != lastButtons && btnLogBudget > 0) {
        XBRLog("[FocusRemote] btn raw b14=0x%02X b15=0x%02X mask=0x%04X pressed=0x%04X",
               input.raw14, input.raw15, input.buttons, pressed);
        btnLogBudget--;
    }

    // ===== 模式判定 =====
    // Menu+Y 同时按 = 手动强制切换模式（保底：自动探测失效时用）。
    if ((input.buttons & (XBRBtnMenu | XBRBtnY)) == (XBRBtnMenu | XBRBtnY)) {
        gManualOverride = YES;
        gInAppMode = !gInAppMode;
        gCursorTouching = NO;
        XBRRefreshScreenSize();
        if (gInAppMode) { gCursor.x = gScreenW / 2; gCursor.y = gScreenH / 2; }
        XBRCursorOverlayShow(gInAppMode);
        XBRLog("[FocusRemote] MANUAL toggle -> %s", gInAppMode ? "APP" : "HOME");
        lastButtons = input.buttons;
        return;
    }
    // 每 0.5 秒复核一次前台 App 状态；带 3 次去抖：
    // 页面转场/控制中心下拉等瞬时状态会让探测闪断一次，若直接切换模式，
    // A/B 就会走错分支（表现为"App 里 A 变成启动图标、B 变成按 Home"）。
    // 只有连续 3 次（约 1.5 秒）探测结果一致且不同于当前模式，才真正切换。
    static CFAbsoluteTime lastModeCheck = 0;
    static int pendingFlipCount = 0;
    static BOOL pendingFlipToApp = NO;
    CFAbsoluteTime nowT = CFAbsoluteTimeGetCurrent();
    // 模式锁定期内（X 退出后 2 秒）探测不翻转模式，防转场期误判翻回 APP
    if (gModeLockUntil > 0 && nowT < gModeLockUntil) {
        pendingFlipCount = 0;
        lastButtons = input.buttons;
        // 锁定期内仍执行 HOME 分支逻辑（正常主屏导航），只是锁定模式值
    } else if (!gManualOverride && nowT - lastModeCheck > 0.5) {
        lastModeCheck = nowT;
        XBRRefreshScreenSize();
        BOOL inApp = XBRIsInApp();
        static int modeLogBudget = 10;
        if (modeLogBudget > 0) {
            XBRLog("[FocusRemote] probe inApp=%d curMode=%d", inApp ? 1 : 0, gInAppMode ? 1 : 0);
            modeLogBudget--;
        }
        if (inApp != gInAppMode) {
            if (pendingFlipCount > 0 && pendingFlipToApp != inApp) {
                pendingFlipCount = 0;   // 探测又翻回来了：抖动，清零
            }
            if (pendingFlipCount == 0) pendingFlipToApp = inApp;
            pendingFlipCount++;
            if (pendingFlipCount >= 3) {
                gInAppMode = inApp;
                gCursorTouching = NO;
                if (inApp) { gCursor.x = gScreenW / 2; gCursor.y = gScreenH / 2; }
                XBRCursorOverlayShow(inApp);
                XBRLog("[FocusRemote] mode -> %s (stable)", inApp ? "APP (virtual cursor)" : "HOME (focus nav)");
                pendingFlipCount = 0;
            } else {
                XBRLog("[FocusRemote] mode flip debounce %d/3 -> %s",
                       pendingFlipCount, inApp ? "APP" : "HOME");
            }
        } else {
            pendingFlipCount = 0;
        }
    }

    if (gInAppMode) {
        // ===== App 内：虚拟光标 + FocusTouch 语义操作 =====
        // 不再初始化或投递 IOHID 触摸；A/B/LB/RB 均由 App 内的 UIKit 插件执行。
        gCursorTouching = NO;
        if (pressed & XBRBtnA) {
            XBRLog("[FocusRemote] APP mode: A semantic tap at (%.0f, %.0f)", gCursor.x, gCursor.y);
            XBRTapAtCursor();
        }
        // B = 当前导航控制器返回上一级（支持 iPad 设置的 split view）。
        if (pressed & XBRBtnB) {
            XBRLog("[FocusRemote] APP mode: B semantic back");
            XBRSendAppCommand(@"back", gCursor);
        }
        // LB/RB = 圆点下的滚动视图向上/向下翻一段。
        BOOL lbNew = (pressed & XBRBtnLB) != 0;
        BOOL rbNew = (pressed & XBRBtnRB) != 0;
        if (lbNew) {
            XBRLog("[FocusRemote] APP mode: LB semantic scroll-up");
            XBRSendAppCommand(@"scrollUp", gCursor);
        }
        if (rbNew) {
            XBRLog("[FocusRemote] APP mode: RB semantic scroll-down");
            XBRSendAppCommand(@"scrollDown", gCursor);
        }
        // X = 回主屏：立即退出 App 模式并锁定 2 秒（防止转场期探测把模式翻回来）
        if (pressed & XBRBtnX) {
            XBR_TRY([gRemote goHome]);
            gInAppMode = NO;
            gCursorTouching = NO;
            gModeLockUntil = CFAbsoluteTimeGetCurrent() + 2.0;
            XBRCursorOverlayShow(NO);
            XBRLog("[FocusRemote] X -> leave APP mode immediately (locked 2s)");
            lastButtons = input.buttons;
            lastDpad = input.dpad;
            return;
        }
        // View = 光标回屏幕中心
        if (pressed & XBRBtnView) {
            XBRLog("[FocusRemote] APP mode: cursor recenter");
            gCursor.x = gScreenW / 2; gCursor.y = gScreenH / 2;
            XBRCursorOverlayMove();
        }
        // 摇杆 = 连续移动光标
        XBRMoveCursor(input.leftX, input.leftY);
        // 十字键 = 光标粗移（每按一次 40 点）
        if (input.dpad != lastDpad && input.dpad != XBRDirNeutral) {
            switch (input.dpad) {
                case 1: gCursor.y -= 40; break;  // up
                case 5: gCursor.y += 40; break;  // down
                case 7: gCursor.x -= 40; break;  // left
                case 3: gCursor.x += 40; break;  // right
                default: break;
            }
            if (gCursor.x < 0) gCursor.x = 0;
            if (gCursor.x > gScreenW) gCursor.x = gScreenW;
            if (gCursor.y < 0) gCursor.y = 0;
            if (gCursor.y > gScreenH) gCursor.y = gScreenH;
            XBRCursorOverlayMove();
            if (gCursorTouching) XBRSimulateTouch(0, gCursor);
        }
        lastButtons = input.buttons;
        lastDpad = input.dpad;
        return;
    }

    // ===== 主屏：原有焦点导航 =====
    // 动作冷却：翻页/Home 转场动画期间（约 0.5s）忽略所有按键动作，
    // 防止动画中途对正在回收的视图做枚举/高亮（SIGSEGV，@try 接不住）。
    if (gRemote.lastActionTime > 0 && CFAbsoluteTimeGetCurrent() - gRemote.lastActionTime < 0.5) {
        lastButtons = input.buttons;
        return;
    }
    if (pressed & XBRBtnA) {
        gRemote.lastActionTime = CFAbsoluteTimeGetCurrent();
        XBR_TRY([gRemote activate]);
    }
    if (pressed & XBRBtnX) {
        gRemote.lastActionTime = CFAbsoluteTimeGetCurrent();
        XBR_TRY([gRemote goHome]);
    }
    if (pressed & XBRBtnB) {
        XBR_TRY([gRemote homeButton]);
    }
    if (pressed & XBRBtnY) {
        XBR_TRY([gRemote openSpotlight]);
    }
    if (pressed & XBRBtnLB) {
        gRemote.lastActionTime = CFAbsoluteTimeGetCurrent();
        XBR_TRY([gRemote page:-1]);
    }
    if (pressed & XBRBtnRB) {
        gRemote.lastActionTime = CFAbsoluteTimeGetCurrent();
        XBR_TRY([gRemote page:1]);
    }
    if (pressed & XBRBtnView) {
        XBR_TRY([gRemote closeFolder]);
    }
    if (pressed & XBRBtnMenu) {
        XBR_TRY([gRemote lockScreen]);
    }

    // 摇杆方向：十字键优先，没按十字键时用左摇杆
    uint8_t stickDir = XBRDirectionFromStick(input.leftX, input.leftY);
    uint8_t effectiveDir = (input.dpad != XBRDirNeutral) ? input.dpad : stickDir;

    // 记录摇杆方向变化及前 12 次有效值，便于核对轴向/死区。
    if (stickLogBudget > 0 && (stickDir != lastStickDir || stickDir != XBRDirNeutral)) {
        XBRLog("[FocusRemote] stick lx=%d ly=%d -> dir=%d", (int)input.leftX, (int)input.leftY, (int)stickDir);
        stickLogBudget--;
    }
    lastStickDir = stickDir;

    uint64_t now = mach_absolute_time();
    if (effectiveDir != lastDpad && effectiveDir != XBRDirNeutral) {
        [gRemote moveDirection:effectiveDir];
        lastDpadTime = now;
    } else if (effectiveDir != XBRDirNeutral && now - lastDpadTime > repeatInterval) {
        [gRemote moveDirection:effectiveDir];
        lastDpadTime = now;
    }

    lastButtons = input.buttons;
    lastDpad = effectiveDir;
}

static void XBRInputReportCallback(void *context, IOReturn result, void *sender,
                                    IOHIDReportType type, uint32_t reportID,
                                    uint8_t *report, CFIndex reportLength) {
    if (result != 0 || type != 0) return;
    if (reportLength < 16 || report[0] != 0x01) return;
    if (!gRemoteEnabled) return;

    XBRInputState state;
    state.buttons = 0;
    // Xbox 蓝牙 BLE report 按键布局（与 USB/GIP 格式不同！）：
    // byte14: A=0x01 B=0x02 X=0x08 Y=0x10 LB=0x40 RB=0x80
    // byte15: View=0x04 Menu=0x08 (LS=0x20 RS=0x40)
    uint8_t b14 = report[14];
    uint8_t b15 = report[15];
    if (b14 & 0x01) state.buttons |= XBRBtnA;
    if (b14 & 0x02) state.buttons |= XBRBtnB;
    if (b14 & 0x08) state.buttons |= XBRBtnX;
    if (b14 & 0x10) state.buttons |= XBRBtnY;
    if (b14 & 0x40) state.buttons |= XBRBtnLB;
    if (b14 & 0x80) state.buttons |= XBRBtnRB;
    if (b15 & 0x04) state.buttons |= XBRBtnView;
    if (b15 & 0x08) state.buttons |= XBRBtnMenu;
    state.raw14 = b14;
    state.raw15 = b15;
    state.dpad = report[13] & 0x0F;
    // Xbox 蓝牙 HID 摇杆是无符号 0..65535，中位 32768；必须减 32768 转成有符号模拟量。
    // 直接强转 int16 会把中位 32768 读成 -32768，导致摇杆一直被当成推向左上。
    // 蓝牙 HID 约定：Y 上推接近 0（负），下推接近 65535（正）。
    int lx = (int)((uint16_t)report[1] | ((uint16_t)report[2] << 8)) - 32768;
    int ly = (int)((uint16_t)report[3] | ((uint16_t)report[4] << 8)) - 32768;
    if (lx > 32767) lx = 32767; if (lx < -32768) lx = -32768;
    if (ly > 32767) ly = 32767; if (ly < -32768) ly = -32768;
    state.leftX = (int16_t)lx;
    state.leftY = (int16_t)ly;

    if ([NSThread isMainThread]) {
        XBRHandleInput(state);
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            XBRHandleInput(state);
        });
    }
}


static uint8_t gReportBuffer[64];
static void *gMatchedDevice = NULL;
static CFTypeRef (*gDeviceGetProperty)(void *, CFStringRef) = NULL;
static int (*gDeviceOpen)(void *, uint32_t) = NULL;
static void (*gDeviceSchedule)(void *, CFRunLoopRef, CFStringRef) = NULL;
static void (*gDeviceRegisterReport)(void *, uint8_t *, long, void *, void *) = NULL;

static void XBRHandleMatchedDevice(void *device) {
    if (!device || !gDeviceGetProperty || !gDeviceOpen || !gDeviceSchedule || !gDeviceRegisterReport) return;

    int vendor = 0, product = 0;
    CFTypeRef vRef = gDeviceGetProperty(device, CFSTR("VendorID"));
    CFTypeRef pRef = gDeviceGetProperty(device, CFSTR("ProductID"));
    if (vRef && CFGetTypeID(vRef) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)vRef, kCFNumberIntType, &vendor);
    if (pRef && CFGetTypeID(pRef) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)pRef, kCFNumberIntType, &product);

    XBRLog("[FocusRemote] device seen vendor=0x%X product=0x%X", vendor, product);
    if (vendor != 0x045E) return;
    if (gMatchedDevice == device) return;

    XBRLog("[FocusRemote] Xbox HID connected product=0x%X", product);
    // App 内操作已改为 FocusTouch 语义调用，不再启动系统触摸监听/伪造引擎。
    gDeviceOpen(device, 0);
    gDeviceSchedule(device, CFRunLoopGetMain(), kCFRunLoopCommonModes);
    gDeviceRegisterReport(device, gReportBuffer, sizeof(gReportBuffer), (void *)XBRInputReportCallback, NULL);
    gMatchedDevice = device;
}

static void XBRDeviceMatchedCallback(void *context, IOReturn result, void *sender, void *device) {
    if (result != kIOReturnSuccess) return;
    XBRHandleMatchedDevice(device);
}

static void XBRLoadHID(void) {
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
    if (!ioKit) {
        XBRLog("[FocusRemote] IOKit dlopen failed");
        return;
    }

    void *(*managerCreate)(CFAllocatorRef, uint32_t) = (void *(*)(CFAllocatorRef, uint32_t))dlsym(ioKit, "IOHIDManagerCreate");
    void (*managerSetMatching)(void *, CFDictionaryRef) = (void (*)(void *, CFDictionaryRef))dlsym(ioKit, "IOHIDManagerSetDeviceMatching");
    void (*managerRegisterAdded)(void *, void *, void *) = (void (*)(void *, void *, void *))dlsym(ioKit, "IOHIDManagerRegisterDeviceMatchingCallback");
    void (*managerSchedule)(void *, CFRunLoopRef, CFStringRef) = (void (*)(void *, CFRunLoopRef, CFStringRef))dlsym(ioKit, "IOHIDManagerScheduleWithRunLoop");
    int (*managerOpen)(void *, uint32_t) = (int (*)(void *, uint32_t))dlsym(ioKit, "IOHIDManagerOpen");
    CFSetRef (*managerCopyDevices)(void *) = (CFSetRef (*)(void *))dlsym(ioKit, "IOHIDManagerCopyDevices");

    gDeviceOpen = (int (*)(void *, uint32_t))dlsym(ioKit, "IOHIDDeviceOpen");
    gDeviceSchedule = (void (*)(void *, CFRunLoopRef, CFStringRef))dlsym(ioKit, "IOHIDDeviceScheduleWithRunLoop");
    gDeviceRegisterReport = (void (*)(void *, uint8_t *, long, void *, void *))dlsym(ioKit, "IOHIDDeviceRegisterInputReportCallback");
    gDeviceGetProperty = (CFTypeRef (*)(void *, CFStringRef))dlsym(ioKit, "IOHIDDeviceGetProperty");

    if (!managerCreate || !managerSetMatching || !managerRegisterAdded || !managerSchedule ||
        !managerOpen || !gDeviceOpen || !gDeviceRegisterReport || !gDeviceGetProperty) {
        XBRLog("[FocusRemote] IOKit symbols missing");
        return;
    }

    void *manager = managerCreate(NULL, 0);
    if (!manager) return;

    CFMutableDictionaryRef matching = CFDictionaryCreateMutable(NULL, 0,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    int usagePage = 0x01;
    int usage = 0x05;
    CFNumberRef pageRef = CFNumberCreate(NULL, kCFNumberIntType, &usagePage);
    CFNumberRef usageRef = CFNumberCreate(NULL, kCFNumberIntType, &usage);
    CFDictionarySetValue(matching, CFSTR("DeviceUsagePage"), pageRef);
    CFDictionarySetValue(matching, CFSTR("DeviceUsage"), usageRef);
    managerSetMatching(manager, matching);
    CFRelease(pageRef);
    CFRelease(usageRef);
    CFRelease(matching);

    managerRegisterAdded(manager, (void *)XBRDeviceMatchedCallback, NULL);
    managerSchedule(manager, CFRunLoopGetMain(), kCFRunLoopCommonModes);
    managerOpen(manager, 0);

    CFSetRef devices = managerCopyDevices(manager);
    if (devices) {
        CFIndex count = CFSetGetCount(devices);
        void **list = (void **)calloc((size_t)count, sizeof(void *));
        if (list) {
            CFSetGetValues(devices, (const void **)list);
            for (CFIndex i = 0; i < count; i++) {
                XBRHandleMatchedDevice(list[i]);
            }
            free(list);
        }
        CFRelease(devices);
    }

    XBRLog("[FocusRemote] HID manager started");
}

__attribute__((constructor))
static void XBRInitialize(void) {
    @autoreleasepool {
        // plist 是第一道过滤；这里是第二道，防止过滤器异常时影响系统进程。
        NSString *bundle = [[NSBundle mainBundle] bundleIdentifier];
        if (![bundle isEqualToString:@"com.apple.springboard"]) return;
        XBRLog("[FocusRemote] init");
        XBRLoadCalib();
        gRemote = [[XBRFocusRemote alloc] init];
        gIPCStore = [[XBRIPCStore alloc] init];
        XBRLoadHID();
        XBRStartIPCReceiver();
    }
}
