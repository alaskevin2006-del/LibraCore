# 读者端接口联调说明

| 功能 | 方法与路径 | 当前状态 |
| --- | --- | --- |
| 小栖 AI 对话 | `POST /api/v1/ai/chat` | 前端已按建议契约发送请求，后端待实现 |
| 登录后修改密码 | `POST /api/v1/me/password` | 前后端已实现，成功必须返回 204 |
| 修改读者昵称 | `PATCH /api/v1/me` | 前后端已实现，成功返回更新后的账户 |

三个请求均使用以下请求头。服务端从令牌识别当前用户，客户端无需传用户 ID。

```http
Authorization: Bearer <access_token>
Content-Type: application/json
```

令牌缺失或失效返回 401。现有账户接口的完整响应结构见 [backend-v1.yaml](backend-v1.yaml)。

## 1. 小栖 AI 对话（建议首版契约）

`POST /api/v1/ai/chat` 接收单次提问，返回完整的纯文本回复。首版不传历史消息，界面上的聊天记录仅供展示。

```json
{"message":"想读中国现代文学，从哪本书开始？"}
```

`message` 必填，字符串，去掉首尾空白后建议限制为 1～2000 个字符。模型调用和密钥管理放在服务端。未查询馆藏时，回复不能声称某书在馆或可借。

成功返回 `200 OK`，前端将非空字符串 `data.reply` 显示在助手气泡中。

```json
{"data":{"reply":"可以从鲁迅的《朝花夕拾》读起。每篇都不长，适合分次阅读。"}}
```

建议沿用项目错误结构。空消息或超长返回 422，频率过高返回 429，模型不可用返回 503，等待超时返回 504。示例为 503 响应。

```json
{"code":"AI_UNAVAILABLE","message":"小栖暂时无法回复，请稍后再试。"}
```

[AiAssistant.qml](../client/qml/reader/AiAssistant.qml) 在请求期间禁用重复发送，按请求 ID 匹配响应，失败后允许重试。客户端当前传输超时为 15 秒。

## 2. 登录后修改密码

`POST /api/v1/me/password` 要求用户知道当前密码。忘记密码后的身份验证和找回流程需要另行设计。

```json
{"current_password":"OldExample123!","new_password":"NewExample456!"}
```

两个字段均为必填字符串。当前密码 1～256 个字符，新密码 8～256 个字符，不能全为空白或与旧密码相同。确认密码只在客户端核对。

- 成功返回 `204 No Content`，响应体为空。所有设备的会话随即失效，包括当前会话。客户端返回登录页。
- 旧密码错误返回 `403`，错误码为 `PASSWORD_MISMATCH`，前端清空当前密码框。
- 新旧密码相同返回 `422 VALIDATION_FAILED`。请求过于频繁返回 `429`。

联调验收时确认旧令牌无法再访问个人资料，使用新密码可以重新登录。

## 3. 修改读者昵称

`PATCH /api/v1/me` 仅提交要修改的字段，登录名保持不变。

```json
{"display_name":"小栖读者"}
```

昵称使用字符串，前端去掉首尾空白后校验 1～100 个字符。空白或超长昵称应返回 `422`。成功返回 `200 OK` 和更新后的账户。以下仅展示前端依赖的字段。

```json
{"data":{"display_name":"小栖读者"}}
```

前端读取 `data.display_name` 更新导航栏。联调时再请求 `GET /api/v1/me`，确认昵称已保存且其他资料未变。

两个账户操作共用 [ChangePasswordPage.qml](../client/qml/reader/ChangePasswordPage.qml)，后端处理逻辑见 [IdentityService.cpp](../server/backend/IdentityService.cpp) 中的 `changePassword` 和 `updateMe`。
