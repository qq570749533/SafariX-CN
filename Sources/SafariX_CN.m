// SafariX_CN —— 定向显示层汉化（仅 SafariX 三控制器链路，不做全局汉化）
// 纯 C / objc runtime，无分类、无 substrate。
// 只在显示层把英文按钮名映射为中文；字典 key、偏好键、图标名、配置持久化值仍保留英文，
// 匹配/派发/回读不因翻译断裂。
//
// 挂钩面：UILabel 的 setText:/setAttributedText:/didMoveToWindow: 与 UIViewController
// 的 setTitle: 走全局挂钩，入口经进程级闸门 + 三控制器精确匹配硬短路，非白名单控制器原样转发。
// 白名单判定用类指针缓存 + 锁，纯 C 字符串比较，不分配 NSSet/NSString 集合。
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import <string.h>

static NSDictionary *gMap = nil;

// 文本命中判定前置：绝大多数标签文案不在 29 条表内，先精确查表，未命中直接转发，
// 零 VC 树 / responder 链遍历。命中返回译文，未命中返回 nil（与原文指针区分）。
// 首尾带空白时才补一次裁剪匹配，避免每条文案都分配裁剪串。
static NSString *ZhHit(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || s.length == 0) return nil;
    NSString *hit = gMap[s];
    if (hit) return hit;
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    if (![ws characterIsMember:[s characterAtIndex:0]] &&
        ![ws characterIsMember:[s characterAtIndex:s.length - 1]]) return nil;
    NSString *t = [s stringByTrimmingCharactersInSet:ws];
    if (t.length && ![t isEqualToString:s]) return gMap[t];
    return nil;
}

static NSString *Zh(NSString *s) {
    return ZhHit(s) ?: s;
}

// 仅放行「底部按钮」配置链路控制器：底部按钮列表、多功能按钮列表、按钮详情/配色。
// 其它 SafariX 页面（主要功能/定制颜色/脚本注入/域名策略/根列表/域视图/Toast）一律不碰。
// 白名单用纯 C 字符串表比较：非 ARC 下不分配任何 NSSet/NSString 集合，避免 autorelease
// pool 排空后集合悬垂访问导致 SIGBUS。
static const char *const kAllowedControllers[] = {
    "SFXButtonsListController",
    "SFXMLTButtonsListController",
    "SFXButtonDetailController",
};
#define kAllowedCount (sizeof(kAllowedControllers) / sizeof(kAllowedControllers[0]))

// 以 Class 指针为键的小表缓存，命中不分配字符串；表内读写同一把锁，跨线程安全。
#define kClassCacheCap 512
static Class sClsKeys[kClassCacheCap];
static BOOL sClsVals[kClassCacheCap];
static size_t sClsCount = 0;
static os_unfair_lock sClsLock = OS_UNFAIR_LOCK_INIT;

static void zh_setTitle(id self, SEL _cmd, NSString *t);

static BOOL WhitelistedClass(Class cls) {
    if (!cls) return NO;
    os_unfair_lock_lock(&sClsLock);
    for (size_t i = 0; i < sClsCount; i++) {
        if (sClsKeys[i] == cls) {
            BOOL v = sClsVals[i];
            os_unfair_lock_unlock(&sClsLock);
            return v;
        }
    }
    os_unfair_lock_unlock(&sClsLock);

    // 未命中：锁外取类名（class_getName 返回静态 C 串，零分配，不会悬垂）
    const char *name = class_getName(cls);
    BOOL ok = NO;
    if (name && *name) {
        for (size_t i = 0; i < kAllowedCount; i++) {
            if (strcmp(name, kAllowedControllers[i]) == 0) { ok = YES; break; }
        }
    }

    os_unfair_lock_lock(&sClsLock);
    // 双检：并发下同一类可能已被别的线程写入
    for (size_t i = 0; i < sClsCount; i++) {
        if (sClsKeys[i] == cls) {
            ok = sClsVals[i];
            os_unfair_lock_unlock(&sClsLock);
            return ok;
        }
    }
    if (sClsCount < kClassCacheCap) {
        sClsKeys[sClsCount] = cls;
        sClsVals[sClsCount] = ok;
        sClsCount++;
    }
    os_unfair_lock_unlock(&sClsLock);
    return ok;
}

static id NextResponder(id o) {
    return ((id (*)(id, SEL))objc_msgSend)(o, @selector(nextResponder));
}

// 进程级闸门：当前可见窗口层级内是否存在任一白名单类（SafariX 控制器/Cell）。
// 结果 0.1s 内复用；整页都不是白名单时，InWhitelist 直接短路，不再沿每个视图的 responder 链遍历。
static BOOL gHasWhitelistedCached = NO;
static BOOL gHasWhitelistedValid = NO;
static CFAbsoluteTime gHasWhitelistedAt = 0;

// 单次闸门遍历的节点预算：插件分类这类多层 VC / 视图树很大，主线程全量遍历会整页卡住；
// 预算耗尽即停止并按未命中处理，标题 / 行文字的定向翻译不依赖这次遍历兜底。
#define kTreeBudget 160

// seen 用栈上指针小数组（容量=预算），不再每窗分配 NSMutableSet。
static BOOL HasWhitelistedInTree(UIViewController *vc, UIViewController **seen,
                                 int *seenCount, int *budget) {
    if (!vc || !budget || *budget <= 0) return NO;
    (*budget)--;
    for (int i = 0; i < *seenCount; i++) if (seen[i] == vc) return NO;
    if (*seenCount < kTreeBudget) seen[(*seenCount)++] = vc;
    if (WhitelistedClass([vc class])) return YES;
    if ([vc isViewLoaded]) {
        UIView *root = vc.view;
        if (root && WhitelistedClass([root class])) return YES;
        if (root) {
            for (UIView *sv in root.subviews) {
                if (WhitelistedClass([sv class])) return YES;
            }
        }
    }
    if ([vc respondsToSelector:@selector(presentedViewController)] &&
        HasWhitelistedInTree(vc.presentedViewController, seen, seenCount, budget)) return YES;
    if ([vc respondsToSelector:@selector(childViewControllers)])
        for (id c in vc.childViewControllers)
            if (HasWhitelistedInTree(c, seen, seenCount, budget)) return YES;
    // viewControllers 仅导航/标签控制器实现；基类指针上用 objc_msgSend 发送，避开编译期选择器校验。
    if ([vc respondsToSelector:@selector(viewControllers)]) {
        NSArray *vcs = ((NSArray * (*)(id, SEL))objc_msgSend)(vc, @selector(viewControllers));
        for (id c in vcs)
            if (HasWhitelistedInTree(c, seen, seenCount, budget)) return YES;
    }
    return NO;
}

static BOOL CurrentWindowHasWhitelisted(void) {
    // 正负结果都缓存 0.1s：非白名单页面（设置绝大多数页面）滚动时不再每条
    // setText: 都重扫 VC 树。只在主线程调用（入口已守卫），缓存无需加锁。
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (gHasWhitelistedValid && now - gHasWhitelistedAt < 0.1) return gHasWhitelistedCached;
    BOOL found = NO;
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        int budget = kTreeBudget;
        UIViewController *seen[kTreeBudget];
        int seenCount = 0;
        for (UIWindow *w in app.windows) {
            if (HasWhitelistedInTree(w.rootViewController, seen, &seenCount, &budget)) { found = YES; break; }
        }
    } @catch (NSException *e) { found = NO; }
    gHasWhitelistedCached = found;
    gHasWhitelistedValid = YES;
    gHasWhitelistedAt = now;
    return found;
}

// 视图自身也纳入判断：先查自身类是否命中白名单，再从 nextResponder 上链，避免起点漏掉自身。
// 链长加上限，避免异常 responder 环把主线程卡死。
static BOOL InWhitelist(id view) {
    // 闸门：当前可见层级里没有任何白名单类，直接放行原文，不走 responder 链。
    if (!CurrentWindowHasWhitelisted()) return NO;
    id r = view;
    int depth = 0;
    while (r && depth++ < 48) {
        if (WhitelistedClass([r class])) return YES;
        r = NextResponder(r);
    }
    return NO;
}

// 重入闸：hook 内写回文案时会再次走 setText:，不拦住就会自激。
static _Thread_local int sHookDepth = 0;

static IMP orig_setText = NULL;
static IMP orig_setAttr = NULL;
static IMP orig_setTitle = NULL;
static IMP orig_didMoveToWindow = NULL;

// 控制器导航标题（setTitle:），白名单按控制器类名精确匹配，不沿 responder 链
static void zh_setTitle(id self, SEL _cmd, NSString *t) {
    if (sHookDepth || !WhitelistedClass([self class])) {
        ((void (*)(id, SEL, NSString *))orig_setTitle)(self, _cmd, t);
        return;
    }
    NSString *n = Zh(t);
    if (!n || n == t || [n isEqualToString:t]) {
        ((void (*)(id, SEL, NSString *))orig_setTitle)(self, _cmd, t);
        return;
    }
    sHookDepth++;
    ((void (*)(id, SEL, NSString *))orig_setTitle)(self, _cmd, n);
    sHookDepth--;
}

static void zh_setText(id self, SEL _cmd, NSString *t) {
    // 非主线程直接转发：闸门要读 app.windows 遍历 VC 树，UIKit 非线程安全。
    // 文本未命中词表也直接转发，零遍历。
    NSString *n = (sHookDepth || ![NSThread isMainThread]) ? nil : ZhHit(t);
    if (!n || !InWhitelist(self)) {
        ((void (*)(id, SEL, NSString *))orig_setText)(self, _cmd, t);
        return;
    }
    sHookDepth++;
    ((void (*)(id, SEL, NSString *))orig_setText)(self, _cmd, n);
    sHookDepth--;
}

// 属性串里带附件（NSTextAttachment 图标/徽标）时整串不碰：替换正文会把附件一起抹掉，
// 表现就是该行空白。
static BOOL HasAttachment(NSAttributedString *t) {
    __block BOOL found = NO;
    [t enumerateAttribute:NSAttachmentAttributeName
                  inRange:NSMakeRange(0, t.length)
                  options:0
               usingBlock:^(id value, NSRange range, BOOL *stop) {
        if (value) { found = YES; *stop = YES; }
    }];
    return found;
}

static void zh_setAttr(id self, SEL _cmd, NSAttributedString *t) {
    NSString *n = nil;
    if (!sHookDepth && [NSThread isMainThread] &&
        [t isKindOfClass:[NSAttributedString class]] && t.length) {
        n = ZhHit(t.string);
    }
    if (!n || !InWhitelist(self) || HasAttachment(t)) {
        ((void (*)(id, SEL, NSAttributedString *))orig_setAttr)(self, _cmd, t);
        return;
    }
    NSMutableAttributedString *m = [t mutableCopy];
    [m replaceCharactersInRange:NSMakeRange(0, m.length) withString:n];
    sHookDepth++;
    ((void (*)(id, SEL, NSAttributedString *))orig_setAttr)(self, _cmd, m);
    sHookDepth--;
}

// 兜底一次：文案在视图还没进层级时设进去的（那时 responder 链上还没有白名单祖先），
// 挂到 window 之后补翻一次。只写一次，值不变就不写，不做任何每帧触发的事情。
// 注意：必须限定在 UILabel 上——UILabel 未自带 didMoveToWindow，若直接改继承来的 Method
// 会落到 UIView，届时白名单里的 Cell（非 UILabel）会因为不响应 text 而崩。
static Class gUILabelClass = Nil;

static void zh_didMoveToWindow(id self, SEL _cmd) {
    if (!sHookDepth && [NSThread isMainThread] && gUILabelClass &&
        [self isKindOfClass:gUILabelClass]) {
        NSString *cur = ((NSString * (*)(id, SEL))objc_msgSend)(self, @selector(text));
        if ([cur isKindOfClass:[NSString class]] && cur.length) {
            NSString *zh = ZhHit(cur);
            if (zh && InWhitelist(self)) {
                sHookDepth++;
                ((void (*)(id, SEL, NSString *))objc_msgSend)(self, @selector(setText:), zh);
                sHookDepth--;
            }
        }
    }
    ((void (*)(id, SEL))orig_didMoveToWindow)(self, _cmd);
}

__attribute__((constructor))
static void SafariX_CN_Init(void) {
    gMap = [@{
        @"Tabs": @"标签页",
        @"Bookmarks": @"书签",
        @"Share": @"分享",
        @"Forward": @"前进",
        @"Back": @"后退",
        @"Multifunctional Button": @"多功能按钮",
        @"Downloads": @"下载",
        @"Close Tab": @"关闭标签页",
        @"Close All Tabs": @"关闭所有标签页",
        @"Close All Duplicated Tabs": @"关闭所有重复的标签页",
        @"Add To Reading List": @"添加到阅读列表",
        @"Add To Bookmarks": @"添加到书签",
        @"Show Tab Group Picker": @"显示标签页组选取器",
        @"Show History": @"显示历史记录",
        @"Search": @"搜索",
        @"Request Desktop/Mobile Site": @"请求桌面/移动网站",
        @"Private/Regular Mode": @"无痕/常规模式",
        @"Previous Tab Group": @"上一个标签页组",
        @"Paste And Search": @"粘贴并搜索",
        @"Next Tab Group": @"下一个标签页组",
        @"New Tab": @"新标签页",
        @"Refresh": @"刷新",
        @"Inject Cookies": @"注入Cookies",
        @"Clear History And Data": @"清除历史和数据",
        @"Clear History Only": @"仅清除历史",
        @"Extensions": @"扩展",
        @"Reader": @"阅读器",
        @"Inject JavaScript": @"注入JS",
        @"Close All Other Tabs": @"关闭其他所有标签页",
    } retain];

    Class lbl = objc_getClass("UILabel");
    if (lbl) {
        gUILabelClass = lbl;
        Method m1 = class_getInstanceMethod(lbl, @selector(setText:));
        Method m2 = class_getInstanceMethod(lbl, @selector(setAttributedText:));
        if (m1) orig_setText = method_setImplementation(m1, (IMP)zh_setText);
        if (m2) orig_setAttr  = method_setImplementation(m2, (IMP)zh_setAttr);

        // didMoveToWindow 由 UIView 提供，UILabel 自己没实现。
        // 直接 method_setImplementation 会改到 UIView 全体实现 → 给 UILabel 单加一层 override。
        Method m4 = class_getInstanceMethod(lbl, @selector(didMoveToWindow));
        if (m4) {
            IMP inherited = class_getMethodImplementation(class_getSuperclass(lbl), @selector(didMoveToWindow));
            if (method_getImplementation(m4) == inherited) {
                orig_didMoveToWindow = inherited;
                if (!class_addMethod(lbl, @selector(didMoveToWindow),
                                     (IMP)zh_didMoveToWindow, method_getTypeEncoding(m4))) {
                    orig_didMoveToWindow = method_setImplementation(m4, (IMP)zh_didMoveToWindow);
                }
            } else {
                orig_didMoveToWindow = method_setImplementation(m4, (IMP)zh_didMoveToWindow);
            }
        }
    }

    // 标题钩子挂到 UIViewController：控制器在视图加载 / 推入导航前就会设标题，局部惰性挂载
    // 会错过这次设置时机导致标题漏翻。入口仍由 WhitelistedClass 精确白名单短路，非白名单
    // 控制器原样转发 orig，不做翻译。
    Class vc = objc_getClass("UIViewController");
    if (vc) {
        Method mt = class_getInstanceMethod(vc, @selector(setTitle:));
        if (mt) orig_setTitle = method_setImplementation(mt, (IMP)zh_setTitle);
    }
}
