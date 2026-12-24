# 归类插件（xx简化归类）

基于上游 `xiaohuoche1/JBPrefsOrganizer2` 的 2.0.9 源码（`Organizer/`）改造：

- 包 ID `com.xx.simpleorganizer`，作者 `xx`，名称 `xx简化归类`，版本 `2.1.2`。
- 自己的仓库：`https://github.com/xvklove/xx-simple-organizer`（设置页「版本」行跳转到其 Releases，并注明源码基于 `xiaohuoche1/JBPrefsOrganizer2`）。
- 移除了「赞助一下」「加入 QQ 群」菜单项。
- 设置根页：无线局域网行右侧显示网络名，网络名下方用一半字号显示 `WiFi5 · 信道48`；通用行右侧显示储存空间已用 / 总计（小字并贴近右侧箭头）。
- 无线局域网页：每个网络名下方用名称一半字号显示 WiFi 代际与信道；当前网络信号图标下方有小二维码按钮，点击弹出可直接扫码连接的二维码。
- 插件设置页（xx简化归类）新增「通用显示空间使用情况」「无线局域网显示 WiFi 与信道」两个开关，默认开启；插件/应用归类行下方的说明文字已隐藏。页面采用深色霓虹风格与多行自适应布局，说明文字完整显示。

## 构建

Luros 外部构建脚本为 `luros/build.sh`，已在 `luros-project.json` 的 `external` 中声明。直接调用 `luros_project_build` 即可：

- 用已准备的 clang / SDK 直接编译 `Organizer/Sources/*.m`（纯 Objective-C，不使用 Logos）和 `Organizer/Sources/JBOOrder.c`；
- 链接 `Support/lib/libsubstrate-<bootstrap>.tbd`、`Organizer/Frameworks/Preferences.framework/Preferences.tbd`，以及 UIKit / Foundation / CoreFoundation / CoreGraphics / QuartzCore / CoreImage / PhotosUI / UniformTypeIdentifiers / ImageIO；
- 生成并签名 `JBOOrganizer.dylib`（thin arm64e for roothide；arm64+arm64e fat for rootless）和 `usr/bin/jbowifihelper`（用 `Organizer/JBOWiFiHelper.entitlements` 签名）；
- 包布局：`/Library/MobileSubstrate/DynamicLibraries/JBOOrganizer.{dylib,plist}`、`/Library/Application Support/JBOOrganizer/*.png`、`/Library/PreferenceLoader/Preferences/JBOOrganizer.plist`、`/usr/bin/jbowifihelper`。

图标由 `tools/make_icons.py` 生成到 `Organizer/layout/Library/Application Support/JBOOrganizer/`。

## 运行与验证

- 安装用 `luros_package_install`；设置 App（Preferences）重启后生效：`icli app kill --force com.apple.Preferences`，再重新打开设置。
- 设置根页 → 无线局域网行右侧应显示 `WiFi5 · 信道48  网络名`，通用行右侧应显示 `已用 xx GB / 共 xx GB`。
- 无线局域网页 → 各网络名称下方小字显示 WiFi 代际 / 信道；当前网络信号图标下方的小二维码按钮点击后弹出二维码浮窗。
- 插件设置页：插件归类列表右上角「更多操作」→「归类开关…」，或插件归类列表中的 `xx简化归类` 项。
- 开关状态保存在 `/var/mobile/Library/Application Support/com.xx.simpleorganizer.v2/Controls.plist`；WiFi 密码缓存由 `jbowifihelper dump` 写到 `/var/mobile/Library/Application Support/com.xx.simpleorganizer/wifi_passwords.plist`。
