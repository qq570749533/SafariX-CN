# SafariX-CN

对上游 `com.0xkuj.safarix` 1.9.9.1 的**显示层汉化 hook**（独立 dylib）。
设备：iPhone 14 Pro Max / iOS 16.5 / Dopamine 隐根 / libhooker roothide。

## 包元数据
- Package：`com.safarix.zh-hans`；名称：Safari X 简体中文；作者：一个人的冬季
- 架构：`iphoneos-arm64e` 单切片（新 ptrauth ABI）；压缩：xz（control.tar.xz / data.tar.xz）

## 定位
- 运行时 hook `UILabel setText:/setAttributedText:/didMoveToWindow:` 与 `UIViewController setTitle:`，白名单仅精确匹配三个控制器：`SFXButtonsListController`（底部按钮）、`SFXMLTButtonsListController`（多功能按钮）、`SFXButtonDetailController`（按钮详情）；其余 SafariX 页面与系统页一律不碰。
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
- v1.0-3（钩子复核后的收口）：
  - 复核发现 `didMoveToWindow` 由 `UIView` 提供、`UILabel` 自身未实现，直接 `method_setImplementation` 会改到 **UIView 全体**；而白名单里含 `SFXColorPickerCell` / `SFXCustomTextViewCell` 这类非 UILabel 视图，走到 `[self text]` 会 unrecognized selector 崩溃。现改为给 `UILabel` 单独 `class_addMethod` 加 override，并在入口用 `isKindOfClass:UILabel` 硬限定。
  - 其余三处 hook（`UILabel setText:` / `setAttributedText:` / `UIViewController setTitle:`）均为类自身实现，`method_setImplementation` 语义正确，保持不动。
  - 复核结论：设置页全部界面类都是 `SFX*`（RootList / ButtonsList / MLTButtonsList / Features / ButtonDetail / Colors / JSInjection / BlockDomains / ColorPickerCell / CustomTextViewCell / SafariXDomainViewController），确实落在白名单前缀内，所以「空白」不能用"没命中"排除，只能靠"钩子不写坏数据"来保证。
- v3（修「偶尔进插件列表空白」）：
  - 去掉 `drawRect:` 里的写回。在绘制中改文案会重新置 `needsDisplay`，形成重绘自激；绘制被取消时该行就整行不画，表现为列表空白。
  - 兜底改为 `didMoveToWindow` 一次性补翻（只写一次，值不变不写）。
  - 加线程内重入闸，hook 内的写回不再自激。
  - 带 `NSTextAttachment`（图标/徽标）的属性串整串跳过，避免替换正文把附件抹掉后显示为空。
  - 白名单判定改为 Class 指针小表缓存 + `os_unfair_lock`，替代多线程下无保护的 `NSMutableDictionary`。
  - responder 链遍历加上限，防异常链卡主线程。
- 保守优化（覆盖与词条不变）：白名单判断纳入视图自身（修 Cell 漏判）；查表前先去首尾空白再补匹配；类名前缀判断按 Class 轻量缓存，减少 responder 遍历里的字符串分配。

## 编译限制
- 本机 clang-11 为旧 ABI，链接报 `incompatible arm64e ABI compiler`，编不出可靠的新 ptrauth arm64e 二进制。
- 可装机成品由 macOS CI（Xcode / 新版 clang）重编；本地只做静态核对。
