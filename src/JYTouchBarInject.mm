/*
 * 剪映 Touch Bar：库乐队式「缩扁多轨色条」总览
 * - 不显示素材画面 / 不截剪映 UI
 * - 按元素类型用剪映风格默认色画多条扁轨
 * - 拖拽只键盘 seek，不触发 Shift+Z（不改用户缩放）
 */

#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#include <fcntl.h>
#include <string.h>
#include <sys/file.h>
#include <unistd.h>
#include <string>
#include <vector>

static NSString * const kLogPrefix = @"[JYTouchBar]";
static NSTouchBar *gMainBar = nil;
static id gProvider = nil;

#pragma mark - Keys

static NSString *JYCharForKeyCode(CGKeyCode keyCode, BOOL shift) {
    // 给 Qt 补 characters，避免空字符事件被忽略/误解析
    static NSDictionary *plain; static NSDictionary *shifted; static dispatch_once_t once;
    dispatch_once(&once, ^{
        plain = @{
            @(kVK_ANSI_A):@"a",@(kVK_ANSI_B):@"b",@(kVK_ANSI_C):@"c",@(kVK_ANSI_D):@"d",
            @(kVK_ANSI_E):@"e",@(kVK_ANSI_F):@"f",@(kVK_ANSI_G):@"g",@(kVK_ANSI_H):@"h",
            @(kVK_ANSI_I):@"i",@(kVK_ANSI_J):@"j",@(kVK_ANSI_K):@"k",@(kVK_ANSI_L):@"l",
            @(kVK_ANSI_M):@"m",@(kVK_ANSI_N):@"n",@(kVK_ANSI_O):@"o",@(kVK_ANSI_P):@"p",
            @(kVK_ANSI_Q):@"q",@(kVK_ANSI_R):@"r",@(kVK_ANSI_S):@"s",@(kVK_ANSI_T):@"t",
            @(kVK_ANSI_U):@"u",@(kVK_ANSI_V):@"v",@(kVK_ANSI_W):@"w",@(kVK_ANSI_X):@"x",
            @(kVK_ANSI_Y):@"y",@(kVK_ANSI_Z):@"z",
            @(kVK_Space):@" ",@(kVK_ANSI_Equal):@"=",@(kVK_ANSI_Minus):@"-",
        };
        shifted = @{
            @(kVK_ANSI_A):@"A",@(kVK_ANSI_B):@"B",@(kVK_ANSI_C):@"C",@(kVK_ANSI_D):@"D",
            @(kVK_ANSI_E):@"E",@(kVK_ANSI_F):@"F",@(kVK_ANSI_G):@"G",@(kVK_ANSI_H):@"H",
            @(kVK_ANSI_I):@"I",@(kVK_ANSI_J):@"J",@(kVK_ANSI_K):@"K",@(kVK_ANSI_L):@"L",
            @(kVK_ANSI_M):@"M",@(kVK_ANSI_N):@"N",@(kVK_ANSI_O):@"O",@(kVK_ANSI_P):@"P",
            @(kVK_ANSI_Q):@"Q",@(kVK_ANSI_R):@"R",@(kVK_ANSI_S):@"S",@(kVK_ANSI_T):@"T",
            @(kVK_ANSI_U):@"U",@(kVK_ANSI_V):@"V",@(kVK_ANSI_W):@"W",@(kVK_ANSI_X):@"X",
            @(kVK_ANSI_Y):@"Y",@(kVK_ANSI_Z):@"Z",@(kVK_ANSI_Equal):@"+",
        };
    });
    NSString *s = (shift ? shifted : plain)[@(keyCode)];
    return s ?: @"";
}

static void JYPostKeyCode(CGKeyCode keyCode, BOOL cmd, BOOL shift, BOOL option, BOOL ctrl) {
    NSEventModifierFlags mods = 0;
    CGEventFlags cgFlags = 0;
    if (cmd)    { mods |= NSEventModifierFlagCommand; cgFlags |= kCGEventFlagMaskCommand; }
    if (shift)  { mods |= NSEventModifierFlagShift;   cgFlags |= kCGEventFlagMaskShift; }
    if (option) { mods |= NSEventModifierFlagOption;  cgFlags |= kCGEventFlagMaskAlternate; }
    if (ctrl)   { mods |= NSEventModifierFlagControl; cgFlags |= kCGEventFlagMaskControl; }

    NSString *chars = JYCharForKeyCode(keyCode, shift);
    NSString *ignore = JYCharForKeyCode(keyCode, NO);
    NSEvent *down = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods
                                    timestamp:0 windowNumber:0 context:nil characters:chars
                   charactersIgnoringModifiers:ignore isARepeat:NO keyCode:keyCode];
    NSEvent *up = [NSEvent keyEventWithType:NSEventTypeKeyUp location:NSZeroPoint modifierFlags:mods
                                  timestamp:0 windowNumber:0 context:nil characters:chars
                 charactersIgnoringModifiers:ignore isARepeat:NO keyCode:keyCode];
    [NSApp sendEvent:down];
    [NSApp sendEvent:up];

    // 双通道：部分 Qt 窗口对 NSEvent 不敏感，补一条 CGEvent
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStatePrivate);
    if (src) {
        CGEventRef cDown = CGEventCreateKeyboardEvent(src, keyCode, true);
        CGEventRef cUp = CGEventCreateKeyboardEvent(src, keyCode, false);
        if (cDown && cUp) {
            CGEventSetFlags(cDown, cgFlags);
            CGEventSetFlags(cUp, cgFlags);
            CGEventPost(kCGSessionEventTap, cDown);
            CGEventPost(kCGSessionEventTap, cUp);
        }
        if (cDown) CFRelease(cDown);
        if (cUp) CFRelease(cUp);
        CFRelease(src);
    }
}

static CGKeyCode JYKeyNamed(NSString *name) {
    static NSDictionary *map; static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 注意：缺省键会落到 0=A，以前 Ctrl+C/V 因此变成全选
        map = @{
            @"Space":@(kVK_Space),@"Left":@(kVK_LeftArrow),@"Right":@(kVK_RightArrow),
            @"Up":@(kVK_UpArrow),@"Down":@(kVK_DownArrow),@"Home":@(kVK_Home),@"End":@(kVK_End),
            @"Backspace":@(kVK_Delete),@"Del":@(kVK_ForwardDelete),@"Escape":@(kVK_Escape),
            @"Return":@(kVK_Return),@"Tab":@(kVK_Tab),
            @"A":@(kVK_ANSI_A),@"B":@(kVK_ANSI_B),@"C":@(kVK_ANSI_C),@"D":@(kVK_ANSI_D),
            @"E":@(kVK_ANSI_E),@"F":@(kVK_ANSI_F),@"G":@(kVK_ANSI_G),@"H":@(kVK_ANSI_H),
            @"I":@(kVK_ANSI_I),@"J":@(kVK_ANSI_J),@"K":@(kVK_ANSI_K),@"L":@(kVK_ANSI_L),
            @"M":@(kVK_ANSI_M),@"N":@(kVK_ANSI_N),@"O":@(kVK_ANSI_O),@"P":@(kVK_ANSI_P),
            @"Q":@(kVK_ANSI_Q),@"R":@(kVK_ANSI_R),@"S":@(kVK_ANSI_S),@"T":@(kVK_ANSI_T),
            @"U":@(kVK_ANSI_U),@"V":@(kVK_ANSI_V),@"W":@(kVK_ANSI_W),@"X":@(kVK_ANSI_X),
            @"Y":@(kVK_ANSI_Y),@"Z":@(kVK_ANSI_Z),
            @"=":@(kVK_ANSI_Equal),@"-":@(kVK_ANSI_Minus),
        };
    });
    NSNumber *n = map[name];
    if (!n) {
        NSLog(@"%@ unknown key '%@' (refusing to post keyCode 0/A)", kLogPrefix, name);
        return (CGKeyCode)0xFFFF;
    }
    return (CGKeyCode)n.unsignedShortValue;
}

static void JYPostChord(NSString *chord) {
    BOOL cmd=NO,shift=NO,option=NO,ctrl=NO;
    NSArray *parts=[chord componentsSeparatedByString:@"+"];
    NSString *key=parts.lastObject;
    for (NSUInteger i=0;i+1<parts.count;i++) {
        NSString *m=parts[i];
        // 剪映 keymap 里 Ctrl = macOS ⌘
        if ([m isEqualToString:@"Ctrl"]) cmd=YES;
        else if ([m isEqualToString:@"Shift"]) shift=YES;
        else if ([m isEqualToString:@"Alt"]) option=YES;
        else if ([m isEqualToString:@"Meta"]) ctrl=YES; // macOS Control
    }
    CGKeyCode kc = JYKeyNamed(key);
    if (kc == (CGKeyCode)0xFFFF) return;
    JYPostKeyCode(kc, cmd, shift, option, ctrl);
}

#pragma mark - Draft paths / decrypt

static NSDictionary *JYRootActiveDraft(void) {
    NSString *path=[NSHomeDirectory() stringByAppendingPathComponent:
                    @"Movies/JianyingPro/User Data/Projects/com.lveditor.draft/root_meta_info.json"];
    NSData *data=[NSData dataWithContentsOfFile:path];
    if (!data) return nil;
    NSDictionary *root=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    NSArray *all=root[@"all_draft_store"];
    if (![all isKindOfClass:[NSArray class]] || !all.count) return nil;
    NSDictionary *best=all[0]; long long bestMod=0;
    for (NSDictionary *d in all) {
        long long m=[d[@"tm_draft_modified"] longLongValue];
        if (m>=bestMod){bestMod=m;best=d;}
    }
    return best;
}

static double JYMetaDurationSec(void) {
    double us=[JYRootActiveDraft()[@"tm_duration"] doubleValue];
    return us>0 ? us/1e6 : 1.0;
}

static NSString *JYActiveDraftFolder(void) {
    NSDictionary *d = JYRootActiveDraft();
    NSString *folder = d[@"draft_fold_path"];
    return folder.length ? folder : nil;
}

static NSString *JYActiveDraftInfoPath(void) {
    NSString *folder = JYActiveDraftFolder();
    if (!folder.length) return nil;
    // 优先活动时间线
    NSString *layoutPath = [folder stringByAppendingPathComponent:@"timeline_layout.json"];
    NSData *layoutData = [NSData dataWithContentsOfFile:layoutPath];
    if (layoutData) {
        NSDictionary *layout = [NSJSONSerialization JSONObjectWithData:layoutData options:0 error:nil];
        NSString *active = layout[@"activeTimeline"];
        if (active.length) {
            NSString *p = [[folder stringByAppendingPathComponent:@"Timelines"]
                           stringByAppendingPathComponent:
                           [active stringByAppendingPathComponent:@"draft_info.json"]];
            if ([[NSFileManager defaultManager] fileExistsAtPath:p]) return p;
        }
    }
    return [folder stringByAppendingPathComponent:@"draft_info.json"];
}

/// 扫描本进程已打开 FD 的真实路径（比磁盘上残留的 `.locked` 文件准）
static BOOL JYHasOpenPathContaining(const char *needle) {
    if (!needle || !needle[0]) return NO;
    for (int fd = 0; fd < 4096; fd++) {
        char path[4096];
        if (fcntl(fd, F_GETPATH, path) == -1) continue;
        if (strstr(path, needle) != NULL) return YES;
    }
    return NO;
}

/// 是否真正打开了草稿编辑器（首页走系统默认 Touch Bar）
/// 注意：编辑器里 loginWnd-locked 也可能仍被持有，不能靠它一票否决。
static BOOL JYIsDraftOpen(void) {
    // 1) 本进程正打开草稿目录下的 .locked → 一定在编辑器
    if (JYHasOpenPathContaining("/com.lveditor.draft/") &&
        JYHasOpenPathContaining(".locked")) {
        // 排除误伤：路径需同时像草稿锁，而不是别的 lock
        for (int fd = 0; fd < 4096; fd++) {
            char path[4096];
            if (fcntl(fd, F_GETPATH, path) == -1) continue;
            if (strstr(path, "/com.lveditor.draft/") && strstr(path, "/.locked"))
                return YES;
        }
    }

    // 2) 打开了 draft_info / Timelines
    if (JYHasOpenPathContaining("/com.lveditor.draft/") &&
        (JYHasOpenPathContaining("draft_info.json") ||
         JYHasOpenPathContaining("/Timelines/"))) {
        return YES;
    }

    // 3) flock：剪映正持有草稿锁
    NSString *folder = JYActiveDraftFolder();
    if (folder.length) {
        NSString *lock = [folder stringByAppendingPathComponent:@".locked"];
        int fd = open(lock.fileSystemRepresentation, O_RDONLY);
        if (fd >= 0) {
            BOOL busy = (flock(fd, LOCK_EX | LOCK_NB) == -1);
            if (!busy) flock(fd, LOCK_UN);
            close(fd);
            if (busy) return YES;
        }
    }

    // 4) 仅有登录/首页锁、没有草稿信号 → 系统默认
    return NO;
}

/// 进程内调用 lvve::EncryptUtils
/// Apple ARM64：非平凡 C++ 返回值走 x8，调用点用「返回 std::string」的函数指针即可
static NSData *JYDecryptDraftFile(NSString *path) {
    if (!path.length) return nil;
    NSData *cipher = [NSData dataWithContentsOfFile:path];
    if (!cipher.length) return nil;
    if (((const char *)cipher.bytes)[0] == '{') return cipher;

    using EnableFn = void (*)(void *, bool);
    using DecryptFn = std::string (*)(void *, const std::string &, const std::string &, bool &);

    EnableFn enable = (EnableFn)dlsym(RTLD_DEFAULT, "_ZN4lvve12EncryptUtils6enableEb");
    DecryptFn decrypt = (DecryptFn)dlsym(RTLD_DEFAULT,
        "_ZN4lvve12EncryptUtils7decryptERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_Rb");
    if (!enable || !decrypt) {
        NSLog(@"%@ decrypt symbols missing enable=%p decrypt=%p", kLogPrefix, (void *)enable, (void *)decrypt);
        return nil;
    }

    try {
        enable(nullptr, true);
        std::string in((const char *)cipher.bytes, cipher.length);
        bool ok = false;
        std::string out = decrypt(nullptr, in, std::string("{}"), ok);
        if (out.empty() || out[0] != '{') {
            ok = false;
            out = decrypt(nullptr, in, std::string(""), ok);
        }
        if (out.empty() || out[0] != '{') {
            NSLog(@"%@ decrypt miss ok=%d size=%zu", kLogPrefix, ok, out.size());
            return nil;
        }
        NSLog(@"%@ decrypt ok size=%zu", kLogPrefix, out.size());
        return [NSData dataWithBytes:out.data() length:out.size()];
    } catch (...) {
        NSLog(@"%@ decrypt threw", kLogPrefix);
        return nil;
    }
}

#pragma mark - Segment model

typedef NS_ENUM(NSInteger, JYLaneKind) {
    JYLaneVideo = 0,
    JYLaneAudio,
    JYLaneText,
    JYLaneSticker,
    JYLaneEffect,
    JYLaneFilter,
    JYLaneTransition,
    JYLaneAdjust,
    JYLaneOther,
};

@interface JYSeg : NSObject
@property (nonatomic, assign) JYLaneKind kind;
@property (nonatomic, assign) double start;    // sec
@property (nonatomic, assign) double duration; // sec
@property (nonatomic, assign) NSInteger laneIndex; // 同类型多轨时的行
@property (nonatomic, assign) BOOL pip; // 画中画 / 副轨
@end
@implementation JYSeg
@end

static JYLaneKind JYKindFromTrackType(NSString *type) {
    type = type.lowercaseString ?: @"";
    if ([type containsString:@"video"]) return JYLaneVideo;
    if ([type containsString:@"audio"]) return JYLaneAudio;
    if ([type containsString:@"text"]) return JYLaneText;
    if ([type containsString:@"sticker"]) return JYLaneSticker;
    if ([type containsString:@"effect"]) return JYLaneEffect;
    if ([type containsString:@"filter"]) return JYLaneFilter;
    if ([type containsString:@"transition"]) return JYLaneTransition;
    if ([type containsString:@"adjust"]) return JYLaneAdjust;
    return JYLaneOther;
}

/// 剪映时间线常见默认色；同色系多轨用明度区分（库乐队扁轨感）
static NSColor *JYColorForSeg(JYSeg *seg) {
    CGFloat r=0.5,g=0.5,b=0.5;
    switch (seg.kind) {
        case JYLaneVideo:      r=0.29; g=0.56; b=0.89; break; // 蓝
        case JYLaneAudio:      r=0.25; g=0.72; b=0.47; break; // 绿
        case JYLaneText:       r=0.72; g=0.48; b=0.28; break; // 棕
        case JYLaneSticker:    r=0.90; g=0.40; b=0.62; break; // 粉
        case JYLaneEffect:     r=0.62; g=0.42; b=0.90; break; // 紫
        case JYLaneFilter:     r=0.45; g=0.70; b=0.85; break;
        case JYLaneTransition: r=0.30; g=0.78; b=0.78; break;
        case JYLaneAdjust:     r=0.85; g=0.70; b=0.28; break;
        default: break;
    }
    if (seg.pip || seg.laneIndex > 0) {
        // 副轨略亮/偏青，便于叠在一起辨认
        r = MIN(1.0, r + 0.08 + seg.laneIndex * 0.02);
        g = MIN(1.0, g + 0.06 + seg.laneIndex * 0.015);
        b = MIN(1.0, b + 0.04);
    }
    return [NSColor colorWithCalibratedRed:r green:g blue:b alpha:1];
}

static NSArray<JYSeg *> *JYParseSegments(NSDictionary *draft, double *outDuration) {
    NSMutableArray<JYSeg *> *segs = [NSMutableArray array];
    double maxEnd = 0;
    NSNumber *durUs = draft[@"duration"];
    if (durUs) maxEnd = durUs.doubleValue / 1e6;

    NSArray *tracks = draft[@"tracks"];
    if (![tracks isKindOfClass:[NSArray class]]) {
        if (outDuration) *outDuration = MAX(maxEnd, JYMetaDurationSec());
        return segs;
    }

    // 同 kind 多轨：按出现顺序分配 laneIndex
    NSMutableDictionary<NSNumber *, NSNumber *> *kindCount = [NSMutableDictionary dictionary];

    for (NSDictionary *track in tracks) {
        if (![track isKindOfClass:[NSDictionary class]]) continue;
        JYLaneKind kind = JYKindFromTrackType([track[@"type"] description]);
        NSInteger idx = [kindCount[@(kind)] integerValue];
        kindCount[@(kind)] = @(idx + 1);
        // flag!=0 常见于画中画/副视频轨
        BOOL pip = track[@"flag"] != nil && [track[@"flag"] integerValue] != 0;

        NSArray *segments = track[@"segments"];
        if (![segments isKindOfClass:[NSArray class]]) continue;
        for (NSDictionary *s in segments) {
            NSDictionary *tr = s[@"target_timerange"];
            if (![tr isKindOfClass:[NSDictionary class]]) continue;
            // start 可缺省，表示从 0
            double start = tr[@"start"] ? [tr[@"start"] doubleValue] / 1e6 : 0;
            double dur = [tr[@"duration"] doubleValue] / 1e6;
            if (dur <= 0) continue;
            JYSeg *seg = [JYSeg new];
            seg.kind = kind;
            seg.start = start;
            seg.duration = dur;
            seg.laneIndex = idx;
            seg.pip = pip;
            [segs addObject:seg];
            maxEnd = MAX(maxEnd, start + dur);
        }
    }
    if (outDuration) *outDuration = MAX(maxEnd, JYMetaDurationSec());
    return segs;
}

#pragma mark - GarageBand-style bar

@interface JYBandBar : NSView
@property (nonatomic, strong) NSArray<JYSeg *> *segments;
@property (nonatomic, assign) double durationSec;
@property (nonatomic, assign) CGFloat playhead;
@property (nonatomic, assign) CGFloat lastRatio;
@property (nonatomic, assign) BOOL dragging;
@property (nonatomic, assign) long long builtMod;
@property (nonatomic, strong) NSString *draftPath;
@end

@implementation JYBandBar

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _playhead = 0;
        _lastRatio = 0;
        _durationSec = JYMetaDurationSec();
        _segments = @[];
        self.wantsLayer = YES;
        self.layer.cornerRadius = 5;
        self.layer.masksToBounds = YES;

        NSPanGestureRecognizer *pan = [[NSPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)];
        [self addGestureRecognizer:pan];
        NSClickGestureRecognizer *click = [[NSClickGestureRecognizer alloc] initWithTarget:self action:@selector(onClick:)];
        [self addGestureRecognizer:click];

        __weak JYBandBar *weakSelf = self;
        [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(__unused NSTimer *t) {
            [weakSelf reloadIfNeeded];
        }];
        // 等剪映把 libvideoeditor / 密钥初始化完再解密
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [weakSelf reloadIfNeeded];
        });
    }
    return self;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)e { (void)e; return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }

- (void)reloadIfNeeded {
    if (self.dragging) return;
    NSDictionary *meta = JYRootActiveDraft();
    long long mod = [meta[@"tm_draft_modified"] longLongValue];
    NSString *path = JYActiveDraftInfoPath();
    if (mod == self.builtMod && self.segments.count > 0 && [path isEqualToString:self.draftPath]) return;

    NSData *plain = JYDecryptDraftFile(path);
    if (!plain) {
        // 解密失败：至少按总时长留一条视频色带占位
        self.durationSec = JYMetaDurationSec();
        JYSeg *placeholder = [JYSeg new];
        placeholder.kind = JYLaneVideo;
        placeholder.start = 0;
        placeholder.duration = self.durationSec;
        placeholder.laneIndex = 0;
        self.segments = @[placeholder];
        self.builtMod = mod;
        self.draftPath = path;
        [self setNeedsDisplay:YES];
        NSLog(@"%@ using placeholder lane (decrypt miss)", kLogPrefix);
        return;
    }

    NSDictionary *draft = [NSJSONSerialization JSONObjectWithData:plain options:0 error:nil];
    double dur = 0;
    NSArray *segs = JYParseSegments(draft, &dur);
    self.segments = segs;
    self.durationSec = dur > 0 ? dur : JYMetaDurationSec();
    self.builtMod = mod;
    self.draftPath = path;
    [self setNeedsDisplay:YES];
    NSLog(@"%@ lanes ready segs=%lu dur=%.2f", kLogPrefix, (unsigned long)segs.count, self.durationSec);

    // Movies 目录剪映可写，便于排查
    NSString *cache = [NSHomeDirectory() stringByAppendingPathComponent:
                       @"Movies/JianyingPro/User Data/jy_touchbar_draft.json"];
    [plain writeToFile:cache atomically:YES];
}

- (CGFloat)ratioAt:(NSPoint)p {
    if (self.bounds.size.width < 1) return 0;
    return MAX(0, MIN(1, p.x / self.bounds.size.width));
}

- (void)onClick:(NSClickGestureRecognizer *)g {
    [self scrubTo:[self ratioAt:[g locationInView:self]] absolute:YES];
}

- (void)onPan:(NSPanGestureRecognizer *)g {
    CGFloat r = [self ratioAt:[g locationInView:self]];
    self.playhead = r;
    [self setNeedsDisplay:YES];
    if (g.state == NSGestureRecognizerStateBegan) {
        self.dragging = YES;
        [self scrubTo:r absolute:YES];
    } else if (g.state == NSGestureRecognizerStateChanged) {
        [self scrubTo:r absolute:NO];
    } else {
        [self scrubTo:r absolute:NO];
        self.dragging = NO;
    }
}

- (void)scrubTo:(CGFloat)ratio absolute:(BOOL)absolute {
    ratio = MAX(0, MIN(1, ratio));
    self.playhead = ratio;
    [self setNeedsDisplay:YES];

    double dur = self.durationSec > 0 ? self.durationSec : 1.0;
    double totalFrames = MAX(1.0, dur * 30.0);

    if (absolute) {
        JYPostChord(@"Home");
        int target = (int)llround(ratio * totalFrames);
        int large = MIN(target / 10, 800);
        for (int i = 0; i < large; i++) JYPostChord(@"Shift+Right");
        int remain = MAX(0, MIN(target - large * 10, 40));
        for (int i = 0; i < remain; i++) JYPostChord(@"Right");
        self.lastRatio = ratio;
        return;
    }

    static CFAbsoluteTime last = 0;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - last < 0.028) return;
    last = now;

    int delta = (int)llround((ratio - self.lastRatio) * totalFrames);
    if (delta == 0) return;
    if (abs(delta) >= 10) {
        int large = MIN(abs(delta) / 10, 30);
        for (int i = 0; i < large; i++)
            JYPostChord(delta > 0 ? @"Shift+Right" : @"Shift+Left");
        self.lastRatio += (delta > 0 ? 1 : -1) * (large * 10.0) / totalFrames;
    } else {
        int steps = MIN(abs(delta), 6);
        for (int i = 0; i < steps; i++)
            JYPostChord(delta > 0 ? @"Right" : @"Left");
        self.lastRatio += (delta > 0 ? 1 : -1) * steps / totalFrames;
    }
    self.lastRatio = MAX(0, MIN(1, self.lastRatio));
}

- (void)drawRect:(NSRect)dirty {
    (void)dirty;
    NSRect b = self.bounds;
    [[NSColor colorWithCalibratedRed:0.08 green:0.08 blue:0.09 alpha:1] setFill];
    NSRectFill(b);

    double dur = self.durationSec > 0 ? self.durationSec : 1.0;

    // 统计需要的扁轨行数：每种 kind 的 max(laneIndex)+1，按固定顺序堆叠
    JYLaneKind order[] = {
        JYLaneVideo, JYLaneAudio, JYLaneText, JYLaneSticker,
        JYLaneEffect, JYLaneFilter, JYLaneTransition, JYLaneAdjust, JYLaneOther
    };
    NSInteger laneRows[9] = {0};
    for (JYSeg *s in self.segments) {
        NSInteger k = (NSInteger)s.kind;
        if (k >= 0 && k < 9) laneRows[k] = MAX(laneRows[k], s.laneIndex + 1);
    }
    NSInteger totalRows = 0;
    for (int i = 0; i < 9; i++) totalRows += MAX(laneRows[i], 0);
    if (totalRows == 0) totalRows = 1;

    CGFloat padY = 2.0;
    CGFloat gap = 1.0;
    CGFloat usable = b.size.height - padY * 2 - gap * MAX(0, totalRows - 1);
    CGFloat rowH = MAX(2.0, usable / totalRows);

    // 行起点映射
    CGFloat rowY[64];
    NSInteger rowKind[64];
    NSInteger rowLane[64];
    NSInteger nRows = 0;
    CGFloat y = NSMaxY(b) - padY;
    for (int oi = 0; oi < 9; oi++) {
        JYLaneKind kind = order[oi];
        NSInteger rows = laneRows[kind];
        if (rows <= 0 && self.segments.count == 0 && kind == JYLaneVideo) rows = 1;
        for (NSInteger li = 0; li < rows && nRows < 64; li++) {
            y -= rowH;
            rowY[nRows] = y;
            rowKind[nRows] = kind;
            rowLane[nRows] = li;
            nRows++;
            y -= gap;
        }
    }

    for (JYSeg *s in self.segments) {
        NSInteger ri = -1;
        for (NSInteger i = 0; i < nRows; i++) {
            if (rowKind[i] == (NSInteger)s.kind && rowLane[i] == s.laneIndex) {
                ri = i;
                break;
            }
        }
        if (ri < 0) continue;
        CGFloat x0 = (s.start / dur) * b.size.width;
        CGFloat w = MAX(2.0, (s.duration / dur) * b.size.width);
        NSRect r = NSMakeRect(x0, rowY[ri], w, rowH);
        NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, 0.3, 0.2)
                                                          xRadius:1.2 yRadius:1.2];
        [JYColorForSeg(s) setFill];
        [p fill];
    }

    // 播放头
    CGFloat px = self.playhead * b.size.width;
    [[NSColor colorWithCalibratedRed:1 green:0.92 blue:0.25 alpha:1] setFill];
    NSRectFill(NSMakeRect(px - 0.75, 0, 1.5, b.size.height));
}

@end

#pragma mark - Provider

@interface JYTouchBarProvider : NSObject <NSTouchBarDelegate>
@property (nonatomic, strong) JYBandBar *bar;
@property (nonatomic, strong) NSPopoverTouchBarItem *morePopover;
@property (nonatomic, assign) BOOL customBarActive;
@end

@implementation JYTouchBarProvider

- (NSArray<NSTouchBarItemIdentifier> *)compactIds {
    // HIG：主内容在左，少量图标在右，展开用 Popover（勿手搓整条替换）
    return @[
        @"jy.bar",
        @"jy.icon.copy",
        @"jy.icon.paste",
        @"jy.icon.prevFrame",
        @"jy.icon.nextFrame",
        @"jy.more",
    ];
}

- (NSArray<NSTouchBarItemIdentifier> *)popoverIds {
    // Popover 覆盖主条（官方展开模型），带文字；系统自动提供关闭按钮
    return @[
        @"jy.play", @"jy.blade", @"jy.undo", @"jy.redo", @"jy.delete",
        @"jy.copy", @"jy.paste",
        @"jy.prevCut", @"jy.nextCut", @"jy.prevFrame", @"jy.nextFrame",
        @"jy.cutLeft", @"jy.cutRight", @"jy.markIn", @"jy.markOut", @"jy.mark",
        @"jy.j", @"jy.k", @"jy.l", @"jy.snap", @"jy.select", @"jy.toolBlade", @"jy.refresh",
    ];
}

- (NSTouchBar *)makeMainBar {
    NSTouchBar *bar = [[NSTouchBar alloc] init];
    bar.delegate = self;
    bar.customizationIdentifier = @"com.uuidmbp.jy.touchbar.bands";
    bar.defaultItemIdentifiers = [self compactIds];
    return bar;
}

- (NSTouchBar *)makePopoverBar {
    NSTouchBar *bar = [[NSTouchBar alloc] init];
    bar.delegate = self;
    bar.defaultItemIdentifiers = [self popoverIds];
    return bar;
}

- (void)setTouchBarPresentationAppOnly:(BOOL)appOnly {
    // 编辑器：仅应用控制（我们的条）；首页：带 Control Strip 的系统默认
    static int last = -1;
    int want = appOnly ? 1 : 0;
    if (last == want) return;
    last = want;
    NSString *mode = appOnly ? @"app" : @"appWithControlStrip";
    NSTask *t = [[NSTask alloc] init];
    t.launchPath = @"/usr/bin/defaults";
    t.arguments = @[@"write", @"com.apple.touchbar.agent", @"PresentationModeGlobal", @"-string", mode];
    t.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    t.standardError = [NSFileHandle fileHandleWithNullDevice];
    @try { [t launch]; [t waitUntilExit]; } @catch (__unused NSException *e) {}
    NSTask *k = [[NSTask alloc] init];
    k.launchPath = @"/usr/bin/killall";
    k.arguments = @[@"ControlStrip"];
    k.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    k.standardError = [NSFileHandle fileHandleWithNullDevice];
    @try { [k launch]; } @catch (__unused NSException *e) {}
}

- (void)clearBar {
    gMainBar = nil;
    NSApp.touchBar = nil;
    for (NSWindow *w in NSApp.windows) {
        if (w.touchBar != nil) w.touchBar = nil;
    }
    self.customBarActive = NO;
    [self setTouchBarPresentationAppOnly:NO];
}

- (void)applyBar {
    // 未打开草稿 → 系统默认 Touch Bar；打开草稿 → 自定义条
    if (!JYIsDraftOpen()) {
        if (self.customBarActive || NSApp.touchBar != nil) {
            NSLog(@"%@ home/login → system Touch Bar", kLogPrefix);
            [self clearBar];
        } else {
            [self setTouchBarPresentationAppOnly:NO];
        }
        return;
    }
    if (self.customBarActive && gMainBar != nil && NSApp.touchBar == gMainBar) {
        for (NSWindow *w in NSApp.windows)
            if (w.frame.size.width > 500 && w.touchBar != gMainBar) w.touchBar = gMainBar;
        return;
    }
    NSLog(@"%@ draft open → custom Touch Bar", kLogPrefix);
    [self setTouchBarPresentationAppOnly:YES];
    gMainBar = [self makeMainBar];
    NSApp.touchBar = gMainBar;
    for (NSWindow *w in NSApp.windows)
        if (w.frame.size.width > 500) w.touchBar = gMainBar;
    self.customBarActive = YES;
}

/// HIG：Touch Bar 图标用 template（黑墨 → 系统渲成浅色），自绘保证对比度，不用 Unicode 字符
- (NSImage *)tbIconStyle:(NSInteger)style {
    const CGFloat S = 24.0;
    NSImage *img = [NSImage imageWithSize:NSMakeSize(S, S) flipped:NO drawingHandler:^BOOL(NSRect dst) {
        (void)dst;
        [[NSColor blackColor] setStroke];
        [[NSColor blackColor] setFill];
        NSBezierPath *stroke = [NSBezierPath bezierPath];
        stroke.lineWidth = 1.6;
        stroke.lineCapStyle = NSLineCapStyleRound;
        stroke.lineJoinStyle = NSLineJoinStyleRound;

        switch (style) {
            case 1: { // copy — 两叠圆角矩形（doc.on.doc 感）
                NSBezierPath *back = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(8.2, 3.8, 10.2, 12.2)
                                                                     xRadius:1.8 yRadius:1.8];
                back.lineWidth = 1.55;
                [back stroke];
                NSBezierPath *front = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(4.5, 7.2, 10.2, 12.2)
                                                                      xRadius:1.8 yRadius:1.8];
                front.lineWidth = 1.55;
                [front stroke];
                break;
            }
            case 2: { // paste — 剪贴板
                NSBezierPath *board = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(6, 2.5, 12, 16)
                                                                      xRadius:2 yRadius:2];
                board.lineWidth = 1.6;
                [board stroke];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(8.5, 16.5, 7, 3.2) xRadius:1 yRadius:1] fill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(8.5, 8.0, 7, 1.4) xRadius:0.6 yRadius:0.6] fill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(8.5, 11.0, 7, 1.4) xRadius:0.6 yRadius:0.6] fill];
                break;
            }
            case 3: { // prev frame — 实心三角
                [stroke moveToPoint:NSMakePoint(15.5, 5.0)];
                [stroke lineToPoint:NSMakePoint(7.5, 12.0)];
                [stroke lineToPoint:NSMakePoint(15.5, 19.0)];
                [stroke closePath];
                [stroke fill];
                break;
            }
            case 4: { // next frame
                [stroke moveToPoint:NSMakePoint(8.5, 5.0)];
                [stroke lineToPoint:NSMakePoint(16.5, 12.0)];
                [stroke lineToPoint:NSMakePoint(8.5, 19.0)];
                [stroke closePath];
                [stroke fill];
                break;
            }
            default: { // more — 三点（Popover 折叠态）
                for (CGFloat x = 7.0; x <= 17.0; x += 5.0) {
                    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x - 1.35, 12.0 - 1.35, 2.7, 2.7)] fill];
                }
                break;
            }
        }
        return YES;
    }];
    [img setTemplate:YES];
    return img;
}

- (NSCustomTouchBarItem *)iconItem:(NSString *)identifier
                             style:(NSInteger)style
                             chord:(NSString *)chord {
    NSCustomTouchBarItem *item = [[NSCustomTouchBarItem alloc] initWithIdentifier:identifier];
    NSImage *img = [self tbIconStyle:style];
    NSButton *btn = [NSButton buttonWithImage:img target:self action:@selector(onBtn:)];
    btn.bordered = YES;
    btn.imagePosition = NSImageOnly;
    btn.imageScaling = NSImageScaleNone;
    objc_setAssociatedObject(btn, "chord", chord, OBJC_ASSOCIATION_COPY_NONATOMIC);
    item.view = btn;
    return item;
}

- (nullable NSTouchBarItem *)touchBar:(NSTouchBar *)touchBar
                makeItemForIdentifier:(NSTouchBarItemIdentifier)identifier {
    (void)touchBar;

    if ([identifier isEqualToString:@"jy.bar"]) {
        NSCustomTouchBarItem *item = [[NSCustomTouchBarItem alloc] initWithIdentifier:identifier];
        if (!self.bar) self.bar = [[JYBandBar alloc] initWithFrame:NSMakeRect(0, 0, 560, 30)];
        self.bar.translatesAutoresizingMaskIntoConstraints = NO;
        [self.bar.widthAnchor constraintEqualToConstant:560].active = YES;
        [self.bar.heightAnchor constraintEqualToConstant:30].active = YES;
        item.view = self.bar;
        return item;
    }

    // —— 紧凑区：HIG 图标按钮（无字）——
    if ([identifier isEqualToString:@"jy.icon.copy"])
        return [self iconItem:identifier style:1 chord:@"Ctrl+C"];
    if ([identifier isEqualToString:@"jy.icon.paste"])
        return [self iconItem:identifier style:2 chord:@"Ctrl+V"];
    if ([identifier isEqualToString:@"jy.icon.prevFrame"])
        return [self iconItem:identifier style:3 chord:@"Left"];
    if ([identifier isEqualToString:@"jy.icon.nextFrame"])
        return [self iconItem:identifier style:4 chord:@"Right"];

    // —— 官方展开：NSPopoverTouchBarItem（覆盖主条，系统关闭钮）——
    if ([identifier isEqualToString:@"jy.more"]) {
        if (!self.morePopover) {
            NSPopoverTouchBarItem *pop =
                [[NSPopoverTouchBarItem alloc] initWithIdentifier:identifier];
            pop.collapsedRepresentationImage = [self tbIconStyle:0];
            pop.collapsedRepresentationLabel = @"";
            pop.showsCloseButton = YES;
            pop.popoverTouchBar = [self makePopoverBar];
            self.morePopover = pop;
        }
        return self.morePopover;
    }

    // —— Popover 内：带文字的动作 ——
    NSDictionary *buttons = @{
        @"jy.play":@[@"播放",@"Space"], @"jy.blade":@[@"切割",@"Ctrl+B"],
        @"jy.undo":@[@"撤销",@"Ctrl+Z"], @"jy.redo":@[@"重做",@"Ctrl+Shift+Z"],
        @"jy.delete":@[@"删除",@"Backspace"],
        @"jy.copy":@[@"复制",@"Ctrl+C"], @"jy.paste":@[@"粘贴",@"Ctrl+V"],
        @"jy.prevCut":@[@"上切点",@"Up"], @"jy.nextCut":@[@"下切点",@"Down"],
        @"jy.prevFrame":@[@"上一帧",@"Left"], @"jy.nextFrame":@[@"下一帧",@"Right"],
        @"jy.cutLeft":@[@"裁左",@"Q"], @"jy.cutRight":@[@"裁右",@"W"],
        @"jy.markIn":@[@"入点",@"I"], @"jy.markOut":@[@"出点",@"O"],
        @"jy.mark":@[@"标记",@"M"], @"jy.j":@[@"倒放",@"J"], @"jy.k":@[@"暂停",@"K"], @"jy.l":@[@"正放",@"L"],
        @"jy.snap":@[@"吸附",@"N"], @"jy.select":@[@"选择",@"A"], @"jy.toolBlade":@[@"刀片",@"B"],
        @"jy.refresh":@[@"刷新轨",@"__refresh__"],
    };
    NSArray *spec = buttons[identifier];
    if (!spec) return nil;
    NSCustomTouchBarItem *item = [[NSCustomTouchBarItem alloc] initWithIdentifier:identifier];
    NSButton *btn = [NSButton buttonWithTitle:spec[0] target:self action:@selector(onBtn:)];
    btn.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    objc_setAssociatedObject(btn, "chord", spec[1], OBJC_ASSOCIATION_COPY_NONATOMIC);
    if ([identifier isEqualToString:@"jy.blade"] || [identifier isEqualToString:@"jy.toolBlade"])
        btn.bezelColor = NSColor.systemOrangeColor;
    else if ([identifier isEqualToString:@"jy.delete"]) btn.bezelColor = NSColor.systemRedColor;
    else if ([identifier isEqualToString:@"jy.play"]) btn.bezelColor = NSColor.systemBlueColor;
    item.view = btn;
    return item;
}

- (void)onBtn:(NSButton *)sender {
    NSString *chord = objc_getAssociatedObject(sender, "chord");
    if ([chord isEqualToString:@"__refresh__"]) {
        self.bar.builtMod = -1;
        [self.bar reloadIfNeeded];
        return;
    }
    if (chord) {
        NSLog(@"%@ chord %@", kLogPrefix, chord);
        JYPostChord(chord);
    }
}

@end

#pragma mark - Attach

static void JYAttach(void) {
    if (!NSApp) return;
    if (!gProvider) gProvider = [[JYTouchBarProvider alloc] init];
    [(JYTouchBarProvider *)gProvider applyBar];
}

__attribute__((constructor))
static void JYInit(void) {
    NSLog(@"%@ garageband-style color lanes pid %d", kLogPrefix, getpid());
    dispatch_async(dispatch_get_main_queue(), ^{
        void (^a)(NSNotification *) = ^(__unused NSNotification *n){ JYAttach(); };
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:NSWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:a];
        [nc addObserverForName:NSWindowDidBecomeMainNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:a];
        for (int i=0;i<40;i++)
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(i*0.4*NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ JYAttach(); });
        // 轮询草稿开关（.locked 出现/消失）
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(__unused NSTimer *t) {
            JYAttach();
        }];
    });
}
