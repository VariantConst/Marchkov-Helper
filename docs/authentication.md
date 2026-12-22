# IAAA 与 WProc 认证流程

Marchkov Helper 使用北京大学 IAAA 完成身份认证，再用一次性令牌在
WProc 建立预约会话。IAAA 在 2025 年 12 月更新了网页登录流程，客户端
必须保留同一登录会话、使用服务器公钥加密密码，并处理短信、邮件或 OTP
二次认证。

## Android 排查和验收记录（2026-12-13）

- [x] 核对上游最新标签。当前基线为 `v3.1.7`（`7ddc6ba`），与上游一致。
  `v3.1.6` 至 `v3.1.7` 的认证服务相同。相比 `v2.3.5`，CAS 登录后的目标
  从 `/v2/reserve/` 改为 `/v2/site/index`，并增加了二次验证处理。
- [x] 对照 WProc 无痕登录。网页与原生入口一致，网页无二次验证并成功进入首页。
  HAR 只含 XHR，三组初始化请求分属三个页面，提交登录的页面只获取了一次公钥。
  网页提交的 `keyVersion` 与公开公钥接口的 `version` 一致，原生旧版漏传该字段。
- [x] MuMu 测试包在补传版本后仍有一次账号校验失败，先收到 `E07`，继续提交后
  又收到 `E01`。核对账号后，IAAA 登录成功，CAS 返回 302 后到达 200，
  班车列表接口返回业务码 0，凭据保存成功。未单独验证漏传版本是否足以触发拒绝。
- [x] 候选版收到 `E07` 时停止登录并提示核对账号，单元测试覆盖这一分支。
- [x] 当时在 Android 上通过外部浏览器打开官方预约网页，最终到达 WProc 的
  `hallView?id=1`。该次验收只核对了页面落点。
- [x] 检查密码存储及迁移，见[本地数据](local-storage.md)。保留系统安全存储。
- [ ] 评估会话 Cookie 加密、过期和退出清理，验证升级后旧会话的处理。
- [x] 将账号和密码标记为同一组自动填充字段，成功登录后才提交保存提示。
- [ ] 在启用了 Android 自动填充服务的设备上验证账号与密码分别填入、
  失败时不提示保存、成功后可再次填充。另行验证网站凭据与正式签名应用的关联。

## 登录页的班车预约链接

“在浏览器打开北大班车预约”使用系统浏览器直接打开
[WProc 班车预约大厅](https://wproc.pku.edu.cn/v2/reserve/hallView?id=1)。
浏览器使用自己的登录会话，应用不传递账号、密码、Cookie 或令牌。

## 登录接口

| 顺序 | 方法 | 接口 | 用途 |
| --- | --- | --- | --- |
| 1 | `GET` | `https://iaaa.pku.edu.cn/iaaa/oauth.jsp` | 建立 IAAA 会话并取得 `JSESSIONID` |
| 2 | `GET` | `/iaaa/isShowCode.do` | 检查是否需要图形验证码 |
| 3 | `GET` | `/iaaa/getPublicKey.do` | 同时获取 RSA 公钥和版本 `version` |
| 4 | `GET` | `/iaaa/isMobileAuthen.do` | 查询账号当前是否需要 SMS、邮件或 OTP |
| 5 | `GET` | `/iaaa/sendSMSCode.do` | 用户确认后发送短信或邮件验证码 |
| 6 | `POST` | `/iaaa/oauthlogin.do` | 提交 RSA 密文、同一公钥的 `keyVersion` 和可选验证码 |
| 7 | `GET` | `https://wproc.pku.edu.cn/site/login/cas-login` | 用 IAAA 返回的 `token` 建立 WProc 会话 |
| 8 | `GET` | `/site/reservation/list-page` | 验证 WProc 会话并读取班车数据 |

第 1 至 6 步必须携带同一个 IAAA Cookie。第 6 步只有在响应中的
`success` 为 `true` 且 `token` 是非空字符串时才算成功。IAAA 失败时也会
返回 HTTP 200，因此不能只检查状态码。

校外网络更容易触发二次认证。客户端应先调用 `isMobileAuthen.do`，根据
`authenMode` 显示 SMS 或 OTP 输入框，而不是直接提交空验证码。

## 班车接口

登录后的请求均使用 WProc Cookie：

| 方法 | 接口 | 用途 |
| --- | --- | --- |
| `GET` | `/site/reservation/list-page` | 查询日期和路线下的班车 |
| `POST` | `/site/reservation/launch` | 创建预约 |
| `GET` | `/site/reservation/my-list-time` | 查询当前或历史预约 |
| `GET` | `/site/reservation/get-sign-qrcode` | 获取预约或临时乘车码 |
| `POST` | `/site/reservation/single-time-cancel` | 取消预约 |

WProc 业务失败通常同样返回 HTTP 200。客户端还需要检查 JSON 字段 `e`；
它可能是数字 `0` 或字符串 `"0"`。`e` 为 `"10042"` 表示会话未登录或
已经失效。

## 改密与会话恢复

应用无法直接获知用户在 ITS 修改了密码。iOS 和 Android 在启动或回到前台时
按日刷新登录。班车接口明确返回 `e=10042`（数字或字符串）时，即使当天已刷新，
也会尝试用已保存的凭据重新登录一次。并发请求共用同一次登录。

- 登录成功后，只重试一次原查询。创建和取消预约均不自动重发。
- 已保存的账号或密码被 IAAA 拒绝时，清除本机会话和个人缓存，关闭乘车码、
  弹窗和详情页，提示用户使用最新的 ITS 密码登录。公共时刻表和设备偏好保留。
- WProc 已确认失效且需要二次认证时，回登录页让用户完成验证。
  仅后台检查要求验证码、网络故障、普通预约失败均不会触发自动退出。

离线回归可运行 `flutter test test/auth_session_test.dart test/wproc_session_test.dart`。

## 安全约束

- 不记录密码、IAAA `token`、Cookie 或完整认证响应。
- 密码使用系统安全存储；升级时会迁移并删除旧版明文偏好设置。
- Android 禁止备份应用内部认证数据，Web 端不持久化密码。
- IAAA/WProc 认证请求只允许 HTTPS 且限制在对应的 PKU 主机。
- RSA 使用服务器当前返回的公钥和 PKCS#1 v1.5 填充，与 IAAA 网页保持一致。
- 验证码只保留在当前登录流程的内存中。
- 不绕过 IAAA 二次认证；客户端只复现官方网页公开的认证步骤。
