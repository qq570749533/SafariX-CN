# Safari X 简体中文

Safari X 简体中文：SafariX 设置界面显示层汉化（thin arm64e / RootHide）

## 基本信息

- 包名：`com.safarix.zh-hans`
- 当前版本：`1.0-14`
- 架构：`iphoneos-arm64e`
- 依赖：`mobilesubstrate, firmware (>= 15.0)`
- 构建：GitHub Actions，Intel 免 brew（macos-15-intel）

## 详细说明

对上游 `com.0xkuj.safarix` 1.9.9.1 的**显示层汉化 hook**（独立 dylib）。
设备：iPhone 14 Pro Max / iOS 16.5 / Dopamine 隐根 / libhooker roothide。

## 包元数据
- Package：`com.safarix.zh-hans`；名称：Safari X 简体中文；作者：一个人的冬季
- 架构：`iphoneos-arm64e` 单切片（新 ptrauth ABI）；压缩：xz（control.tar.xz / data.tar.xz）

## 定位
- 白名单仅精确匹配三个控制器：`SFXButtonsListController`（底部按钮）、`SFXMLTButtonsListController`（多功能按钮）、`SFXButtonDetailController`（按钮详情）；其余 SafariX 页面与系统页一律不碰。
- 挂钩面：`UILabel` 的 `setText:/setAttributedText:/didMoveToWindow:` 与 `UIViewController` 的 `setTitle:` 走全局挂钩，入口经进程级闸门 + 三控制器精确匹配硬短路，非白名单控制器 / 视图原样转发 orig。
- **只换显示层英文**；字典 key、偏好键、图标名、配置持久化值保留英文，匹配 / 派发 / 回读不因翻译断裂。
- 本包**不含上游 SafariX 主插件本体**，需先安装上游原包；本仓库只编译自有汉化 hook。

## 工程结构
```
Sources/SafariX_CN.m      # hook 实现 + gMap 映射表（29 条）
SafariX_CN.plist          # MS 注入过滤：仅 com.apple.Preferences（设置面板；浏览器文案由主插件处理）
Makefile                  # theos tweak 工程
control                   # 包元数据
.github/workflows/build.yml # macOS CI：theos + iPhoneOS16.5.sdk + make package
```

## 本地编译（需 macOS / Xcode 或完整 theos 工具链）
```bash
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide THEOS_PLATFORM_DEB_COMPRESSION_TYPE=xz
```
产物在 `./packages/`。

## 为什么不直改二进制
按钮字符串一身四职（字典 key / 派发键 / 持久化值 / 显示标题）。静态直改中文会断匹配，并在 `initWithObjects:forKeys:count:` 崩 `objects[1] nil`。因此走显示层映射，键与值分离。

## 禁改清单（改了会断匹配 / 崩）
- 偏好 / 字典键：`isXxx`、`enabledButtons`、`enabledMLTButtons`、`label`、`imageName`、`domain/expirationDate/name/path/secure/value/isHTTPOnly/httpOnly/true`、各类 Color 键、`blackListDomains/whiteListDomains`。
- SF Symbol 图标名；类名 / 选择子 / 通知名 / URL / 字体 / 协议前缀。

## 变更记录
- 1.0-12（修复标题漏翻 + 插件列表卡顿）：
  - 修复 1.0-11 标题漏翻：局部惰性挂载会错过控制器设标题的时机——标题在视图加载 / 推入导航前就已设置，钩子后挂上去拦不到那次 `setTitle:`，多功能按钮标题保持英文。恢复 `setTitle:` 全局挂 `UIViewController`（与 1.0-9 已验证基线一致），入口仍由 `WhitelistedClass` 精确白名单短路，非白名单控制器原样转发 orig。
  - 闸门遍历减负：整棵 VC / 视图树遍历加 160 节点预算上限，插件分类这类多层大树不再被全量遍历长时间阻塞主线程；预算耗尽即按未命中处理，不影响三控制器链路的定向翻译。
  - 复核无探针 / 日志 / 文件写残留；词表仍固定 29 条。
- 1.0-11（修复多功能按钮页卡住 + 首帧减负）：
  - 修复 1.0-10 回归：`AttachTitleHook` 原用 `method_setImplementation` 作用于 `class_getInstanceMethod` 返回的继承父类 Method，第二次挂载时共享 `orig_setTitle` 被覆盖成钩子自身，转发进入递归、主线程卡住（多功能按钮控制器恰好中招，其它页正常）。改为 `class_replaceMethod` 在子类自身方法列表建独立条目，不碰父类 Method；`orig` 只初始化一次（子类自带实现用它，否则回退父类继承实现）。
  - 去掉 constructor 阶段的全量 `objc_copyClassList` 扫描预挂：PreferenceBundle 控制器类此时尚未注册，扫描纯属空跑并冷填缓存，是首帧进页滑动卡一下的来源之一；标题钩子改为完全惰性，首次在页面见到目标类时由白名单命中后补挂。
  - 复核无探针 / 日志 / 文件写残留；词表仍固定 29 条。
- 1.0-10（挂钩面收窄）：
  - `setTitle:` 不再替换全局 `UIViewController`，改为惰性装到三控制器类自身（constructor 阶段已加载的直接挂，未加载的首次见到时补挂，幂等）；其它控制器类方法完全不被触碰。
  - `UILabel` 三个挂钩保留（拦截列表行文字的唯一入口），入口闸门 + 白名单短路不变。
  - 复核清理：类扫描循环计数类型对齐 `unsigned int`；无探针 / 日志 / 文件写残留。
- 1.0-9（作用域收窄）：
  - 白名单由 `SFX*` / `SafariX*` 前缀兜底改为三控制器**精确类名匹配**；判定用纯 C `strcmp`，不分配 NSSet / NSString 集合，避免非 ARC 下集合悬垂访问。
  - 词表固定 29 条，删除 4 条兜底词（Clear History / History / Set Cookie / Run JS）。
- 稳定性防护（沿用）：
  - `didMoveToWindow` 由 `UIView` 提供、`UILabel` 自身未实现，给 `UILabel` 单独 `class_addMethod` 加 override，入口 `isKindOfClass:UILabel` 硬限定，避免非 UILabel 视图走 `text` 崩溃。
  - 带 `NSTextAttachment`（图标/徽标）的属性串整串跳过，避免替换正文把附件抹掉导致空白；线程内重入闸防 hook 写回自激；进程级闸门 0.1s 缓存，非白名单页直接短路；Class 指针小表缓存 + `os_unfair_lock`；responder 链遍历 48 层上限防环。

## 编译限制
- 本机 clang-11 为旧 ABI，链接报 `incompatible arm64e ABI compiler`，编不出可靠的新 ptrauth arm64e 二进制。
- 可装机成品由 macOS CI（Xcode / 新版 clang）重编；本地只做静态核对。
