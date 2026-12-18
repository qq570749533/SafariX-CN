# SafariX-CN

对上游 `com.0xkuj.safarix` 1.9.9.1 的**显示层汉化 hook**（独立 dylib）。
设备：iPhone 14 Pro Max / iOS 16.5 / Dopamine 隐根 / libhooker roothide。

## 包元数据
- Package：`com.safarix.zh-hans`；名称：Safari X 简体中文；作者：一个人的冬季
- 架构：`iphoneos-arm64e` 单切片（新 ptrauth ABI）；压缩：xz（control.tar.xz / data.tar.xz）

## 定位
- 运行时 hook `UILabel setText:/setAttributedText:/drawRect:` 与 `UIViewController setTitle:`，白名单仅 `SFX*` / `SafariX*` 自有控制器与 Cell。
- **只换显示层英文**；字典 key、偏好键、图标名、配置持久化值保留英文，匹配 / 派发 / 回读不因翻译断裂。
- 本包**不含上游 SafariX 主插件本体**，需先安装上游原包；本仓库只编译自有汉化 hook。

## 工程结构
```
Sources/SafariX_CN.m      # hook 实现 + gMap 映射表（33 条）
SafariX_CN.plist          # MS 注入过滤：Preferences + mobilesafari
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
- 保守优化（覆盖与词条不变）：白名单判断纳入视图自身（修 Cell 漏判）；查表前先去首尾空白再补匹配；类名前缀判断按 Class 轻量缓存，减少 responder 遍历里的字符串分配。

## 编译限制
- 本机 clang-11 为旧 ABI，链接报 `incompatible arm64e ABI compiler`，编不出可靠的新 ptrauth arm64e 二进制。
- 可装机成品由 macOS CI（Xcode / 新版 clang）重编；本地只做静态核对。
