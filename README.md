<p align="center">
  <a href="https://shuttle.variantconst.com/"><img src="docs/mark.svg" width="96" height="96" alt="马池口班车助手官网"></a>
</p>

<h1 align="center">Marchkov Helper</h1>

<p align="center">
  北京大学新燕园校区的非官方班车助手<br>
  查班次、预约座位、出示乘车码，回看这一年的出行记录。
</p>

<p align="center">
  <a href="https://shuttle.variantconst.com/download/android"><strong>下载 Android APK</strong></a> ·
  <a href="https://apps.apple.com/cn/app/id6560109356"><strong>在 App Store 下载</strong></a> ·
  <a href="https://github.com/VariantConst/Marchkov-Helper/releases/latest">GitHub 正式版</a> ·
  <a href="https://shuttle.variantconst.com/">官网</a>
</p>

<p align="center">
  <img src="ci/ios/media/3.3.0/iphone/01-schedule.png" width="31%" alt="预约页按日期和方向列出班次，已预约的时间以红色标记">
  <img src="ci/ios/media/3.3.0/iphone/02-ticket.png" width="31%" alt="乘车页显示发车时间、起终点和乘车码">
  <img src="ci/ios/media/3.3.0/iphone/03-history.png" width="31%" alt="深色模式下的年度总结，展示预约次数、常坐班次和每月分布">
</p>

## 第一次乘车

1. **登录**　使用北大统一认证（IAAA）账号登录，按提示完成身份验证。
2. **选班次**　在「预约」选好日期和方向。长按发车时间查看沿途站点和剩余名额，轻点时间预约。行程有变时，点按已约班次并确认取消。
3. **出示乘车码**　发车前后 30 分钟内，打开「乘车」核对时间和起终点，上车时出示二维码。

打开「设置 → 预约历史」，可以按日期查找已约班次，在热力图上查看预约频率，也可以分享年度总结。

## iPhone Duo 与 iPad

iPhone Duo 合拢时，「乘车」「预约」「设置」在外屏右侧纵向排列。展开后，左侧选日期和始发站，右侧看班次。半折时，乘车码和行程信息分居折痕两侧。

<p align="center">
  <img src="ci/ios/media/3.3.0/duo/02-ticket.png" width="30%" alt="iPhone Duo 合拢外屏，乘车码右侧是纵向导航栏">
  <img src="ci/ios/media/3.3.0/duo/01-spread.png" width="62%" alt="iPhone Duo 展开内屏，左侧为日期和始发站筛选，右侧为班次列表">
</p>

[下载 Duo 外屏演示（MP4，约 25 秒）](https://raw.githubusercontent.com/VariantConst/Marchkov-Helper/main/ci/ios/media/3.3.0/duo/preview.mp4) · [查看半折乘车码](ci/ios/media/3.3.0/duo/05-upright.png) · [浏览全部截图](ci/ios/media/3.3.0/)

<details>
<summary>查看 iPad 上的班车预约和年度总结</summary>

<p align="center">
  <img src="ci/ios/media/3.3.0/ipad/01-schedule.png" width="47%" alt="iPad 班车预约，按始发站筛选各方向班次">
  <img src="ci/ios/media/3.3.0/ipad/03-history.png" width="47%" alt="iPad 深色模式，年度总结与常约班次、签到统计并排显示">
</p>

</details>

以上为 3.3.0 版在模拟器上的截图和录屏。行程为示例，二维码无法用于乘车。

## 常用设置

- **乘车码亮度**　在「设置 → 乘车设置 → 二维码亮度」选择「手动」，乘车页右上角就会出现亮度按钮。点按可在系统亮度和预设乘车亮度之间切换。选择「自动」可分别设置白天和夜间亮度。
- **自动预约**　在「乘车设置」中开启「自动预约班车」。乘车页加载后，若首个班次可预约，应用会自动提交预约。请及时取消不再需要的座位。
- **乘车码样式**　在「乘车设置」开启「仿官方页面」后，点按乘车码即可切换显示样式。此选项默认关闭。
- **外观**　在「设置 → 主题设置」选择浅色、深色或跟随系统。有[七种主题色](ci/ios/media/3.3.0/iphone/04-theme.png)可选，默认为红色。

## 登录与反馈

若提示账号或密码错误，请确认使用的是北大统一认证账号，并检查密码大小写。若提示无法连接北大统一认证（IAAA）或北大办事大厅（WProc），请尝试连接校园网，或暂时关闭 VPN 或代理后重试。

通过 [GitHub Issues](https://github.com/VariantConst/Marchkov-Helper/issues) 或 [邮件](mailto:shuttle@variantconst.com) 反馈问题时，请附上设备型号、系统版本、应用版本和复现步骤。请勿提供密码、验证码或乘车码，截图前请遮住姓名和学工号。

## 开发与维护

Android 和 iOS 自 2.0.0 起共用 Flutter 代码。开发和排障可参考 [IAAA 与 WProc 认证流程](docs/authentication.md)、[本地数据与存储](docs/local-storage.md) 和 [Android 与 iOS 发布指南](docs/releasing.md)。

旧版独立客户端已停止维护，代码保留在 [Android](https://github.com/VariantConst/Marchkov-Helper/tree/android-legacy)、[iOS](https://github.com/VariantConst/Marchkov-Helper/tree/ios-legacy) 和 [Web](https://github.com/VariantConst/Marchkov-Helper/tree/web-legacy) 分支。
