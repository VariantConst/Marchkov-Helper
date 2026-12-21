# 发布 Android 版本

Android 的应用标识为 `com.variantconst.marchkov_helper`。新 APK 必须沿用历史
Release 的签名证书，否则 Android 会拒绝覆盖升级。

## 签名要求

当前正式签名证书的 SHA-256 指纹为：

```text
7CE270503976BA420800C44C3E7DC8A8D7B305FBA8C515074ED0EBC9D79F4AA6
```

该指纹是公钥证书的摘要，只能验证签名，不能生成签名。构建正式 APK 仍需要
包含对应私钥的 keystore。证书、APK 或上面的指纹都无法还原私钥。

私钥和密码不得提交到 Git。构建前通过本机环境变量提供：

```text
MARCHKOV_KEYSTORE_PATH
MARCHKOV_KEYSTORE_PASSWORD
MARCHKOV_KEY_ALIAS
MARCHKOV_KEY_PASSWORD
```

如果缺少任一变量，Gradle 会拒绝生成 Release，避免误用 Debug 证书发布。

## GitHub Actions

`Android CI` 会在 PR 和 `main` 更新时运行测试、静态分析并生成短期 Debug APK，
不接触正式签名材料。

`Android Release` 只在推送 `vX.Y.Z` 标签或手动触发时运行。正式签名材料应配置
在名为 `release` 的 GitHub Environment 中，并建议由仓库所有者设置 required
reviewer。需要以下四个加密 Secret：

```text
MARCHKOV_KEYSTORE_BASE64
MARCHKOV_KEYSTORE_PASSWORD
MARCHKOV_KEY_ALIAS
MARCHKOV_KEY_PASSWORD
```

其中 `MARCHKOV_KEYSTORE_BASE64` 是原 keystore 文件的 Base64 内容，不是证书
指纹。工作流会将其临时解码到 Runner，先检查 keystore 证书，再构建 APK，并对
最终 APK 再检查一次相同指纹。任何 Secret 缺失或指纹不匹配都会阻止 Release。

Android 从 3.1.9 起读取 GitHub 最新正式 Release。发布后需确认
`/repos/VariantConst/Marchkov-Helper/releases/latest` 返回本次标签，且包含
已上传的 `marchkov-helper-vX.Y.Z.apk`。旧版所用的官网接口由站点独立维护。

## 发布检查

1. 运行 `flutter test` 和 `flutter analyze`。
2. 使用对应版本的 Flutter 执行 `flutter build apk --release`。
3. 用 Android SDK 的 `apksigner verify --print-certs` 检查 APK。
4. 确认证书 SHA-256 与上面的历史指纹完全一致。
5. 确认 APK 中的 `versionName`、`versionCode` 和 Git 标签一致。
6. 创建 `vX.Y.Z` 标签和 GitHub Release，再上传验证过的 APK。

如果历史私钥已经丢失，只能更换应用标识并作为新应用发布；不能从已有 APK
或证书指纹恢复私钥。

# 发布 iOS 版本

正式发布前，在同一个提交中更新 `pubspec.yaml` 的版本和构建号，并用简体中文写好
`ci/ios/whats-new/<版本号>.txt`，例如 `ci/ios/whats-new/3.2.1.txt`。
版本和构建号均应递增。更新统计、加密、发行地区或审核登录方式时，同步核实 Apple 的申报和审核信息。

将提交合入 main，按上文推送正式版本标签。Android Release 成功创建带 APK 的正式 Release 后，
iOS App Store 会从 main 启动，确认标签指向本仓库 main 历史上的同一提交。
它会测试、归档、签名并上传，等待 Apple 处理构建，再填写更新说明、选择构建、
提交审核并设置为通过后自动发布。普通推送和 PR 不触发上架。
发布使用 GitHub 的 `xcode-27` 构建机、Xcode 27.2、Flutter 3.50.3 和单独的 ci/ios/pubspec.lock。
归档后检查主程序是否调用 Duo 折痕和侧边导航接口，避免旧版 SDK 跳过原生适配。Android 沿用原有依赖锁。
升级 Flutter 依赖时用相应版本的 SDK 同步两份锁文件。

## App Store 截图与预览

推送正式标签前，先核对乘车、预约、历史和设置页面，更新界面有变化的截图。
为 iPhone Duo 单独准备合拢后的侧边导航、展开后的分栏界面和半折布局，并检查预览视频。
使用离线示例账号、虚构行程和无效测试码。用模拟器显示器原始分辨率截图，
校验像素尺寸、方向和透明通道，避免自动化测试附件取整导致内屏图片少一个像素。
规格见 Apple 的[截图要求](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
和[预览视频要求](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications/)。

3.3.0（8）的简体中文素材在 `ci/ios/media/3.3.0/`，分为 iPhone、iPad 各 4 张和
Duo 7 张、1 段外屏视频。受保护的 App Store media 工作流默认执行只读检查。
准备素材与将素材关联到产品页是两个步骤。Apple 在本次等待审核期间允许上传到素材库，
但拒绝修改产品页。需要换图时，在提交审核前完成关联和回读，核对设备分组、顺序和视频状态。
后续版本要复核构建号、上一版的素材和每组数量，当前脚本的写入范围只覆盖 3.3.0（8）。
不要在常规发版中自动撤回审核。

## 验证和重试

- GitHub Actions 中手动选择 iOS App Store，在 main 运行默认 check 可验证签名和 Apple 只读访问。不会上传或提交审核。
- 发布中断时选择 publish，输入已发布的正式标签。缺失更新说明可先在 main 补齐。
  已上传的同版本同构建号会复用，已送审的同一构建会跳过。
- 审核队列中有其他项目、法国重新开放、Apple 要求新协议或有新合规要求时，先处理对应事项。
  发布脚本延续 3.2.0 的加密声明，前提是加密用途和实现仍然一致。
- app-store 环境只允许 main 分支。ASC_KEY_ID、ASC_ISSUER_ID、ASC_PRIVATE_KEY
  用于 App Store Connect，IOS_P12、IOS_P12_PASSWORD、IOS_PROFILE 用于离线签名。
  证书包和描述文件存为 Base64，Apple 私钥使用原始 PEM。凭据不得提交或打印到日志。
- 证书和描述文件需在 2027 年 12 月 14 日前续期。更换描述文件时同步更新
  ci/ios/ExportOptions.plist 中的名称，然后运行 check。
