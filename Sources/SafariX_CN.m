// SafariX_CN v2 —— 定向显示层汉化（仅 SafariX 自有控制器/Cell，不做全局汉化）
// 纯 C / objc runtime，无分类、无 substrate。
// 只在显示层把英文按钮名映射为中文；字典 key、偏好键、图标名、配置持久化值仍保留英文，
// 匹配/派发/回读不因翻译断裂。
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

static NSDictionary *gMap = nil;

static NSString *Zh(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return s;
    NSString *t = gMap[s];
    return t ? t : s;
}

// 定向白名单：仅 SafariX 自有类（SFX* / SafariX* 前缀）的控制器与 Cell 生效
static BOOL WhitelistedResponder(id r) {
    if (!r) return NO;
    NSString *cn = NSStringFromClass([r class]);
    return [cn hasPrefix:@"SFX"] || [cn hasPrefix:@"SafariX"];
}

static id NextResponder(id o) {
    return ((id (*)(id, SEL))objc_msgSend)(o, @selector(nextResponder));
}

static BOOL InWhitelist(id view) {
    id r = NextResponder(view);
    while (r) {
        if (WhitelistedResponder(r)) return YES;
        r = NextResponder(r);
    }
    return NO;
}

static IMP orig_setText = NULL;
static IMP orig_setAttr = NULL;
static IMP orig_drawRect = NULL;
static IMP orig_setTitle = NULL;

// 控制器导航标题（setTitle:），白名单按控制器类名前缀，不沿 responder 链
static void zh_setTitle(id self, SEL _cmd, NSString *t) {
    if (!WhitelistedResponder(self)) {
        ((void (*)(id, SEL, NSString *))orig_setTitle)(self, _cmd, t);
        return;
    }
    ((void (*)(id, SEL, NSString *))orig_setTitle)(self, _cmd, Zh(t));
}

static void zh_setText(id self, SEL _cmd, NSString *t) {
    if (!InWhitelist(self)) {
        ((void (*)(id, SEL, NSString *))orig_setText)(self, _cmd, t);
        return;
    }
    ((void (*)(id, SEL, NSString *))orig_setText)(self, _cmd, Zh(t));
}

static void zh_setAttr(id self, SEL _cmd, NSAttributedString *t) {
    if (!InWhitelist(self)) {
        ((void (*)(id, SEL, NSAttributedString *))orig_setAttr)(self, _cmd, t);
        return;
    }
    if (t.length) {
        NSString *o = t.string;
        NSString *n = Zh(o);
        if (![n isEqualToString:o]) {
            NSMutableAttributedString *m = [t mutableCopy];
            [m replaceCharactersInRange:NSMakeRange(0, m.length) withString:n];
            ((void (*)(id, SEL, NSAttributedString *))orig_setAttr)(self, _cmd, m);
            return;
        }
    }
    ((void (*)(id, SEL, NSAttributedString *))orig_setAttr)(self, _cmd, t);
}

static void zh_drawRect(id self, SEL _cmd, CGRect rect) {
    if (InWhitelist(self)) {
        NSString *cur = ((NSString * (*)(id, SEL))objc_msgSend)(self, @selector(text));
        if (cur.length) {
            NSString *zh = Zh(cur);
            if (![zh isEqualToString:cur]) {
                ((void (*)(id, SEL, NSString *))objc_msgSend)(self, @selector(setText:), zh);
            }
        }
    }
    ((void (*)(id, SEL, CGRect))orig_drawRect)(self, _cmd, rect);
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
        @"Clear History": @"清除历史记录",
        @"History": @"历史记录",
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
        @"Set Cookie": @"设置Cookie",
        @"Clear History And Data": @"清除历史和数据",
        @"Clear History Only": @"仅清除历史",
        @"Extensions": @"扩展",
        @"Reader": @"阅读器",
        @"Run JS": @"运行JS",
        @"Inject JavaScript": @"注入JS",
        @"Close All Other Tabs": @"关闭其他所有标签页",
    } retain];

    Class lbl = objc_getClass("UILabel");
    if (lbl) {
        Method m1 = class_getInstanceMethod(lbl, @selector(setText:));
        Method m2 = class_getInstanceMethod(lbl, @selector(setAttributedText:));
        Method m3 = class_getInstanceMethod(lbl, @selector(drawRect:));
        if (m1) orig_setText = method_setImplementation(m1, (IMP)zh_setText);
        if (m2) orig_setAttr  = method_setImplementation(m2, (IMP)zh_setAttr);
        if (m3) orig_drawRect = method_setImplementation(m3, (IMP)zh_drawRect);
    }

    // 控制器导航标题（setTitle:），覆盖 UILabel 链路未拦截的大标题
    Class vc = objc_getClass("UIViewController");
    if (vc) {
        Method mt = class_getInstanceMethod(vc, @selector(setTitle:));
        if (mt) orig_setTitle = method_setImplementation(mt, (IMP)zh_setTitle);
    }
}
