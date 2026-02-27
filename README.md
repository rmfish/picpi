# PicPi / Picπ

PicPi 是一个 macOS 菜单栏图片上传工具：上传到阿里云 OSS，立即得到 CDN 链接。

## 背景故事

这个项目的起点很直接：  
我想要一个能放在菜单栏、拖图即传、复制即用的图片工具。  

于是我做了一个实验：**用大约半小时，让 AI 端到端写完一个可运行版本**。  
从界面、上传签名、历史记录、删除、预览到打包脚本，全部由 AI 生成并迭代完成。

现在它作为一个开源项目继续演进，欢迎一起把它做得更好。

## 核心功能

- 菜单栏常驻，支持点击选择图片上传
- 支持拖拽上传、剪贴板上传
- 上传成功后自动复制链接（`URL / Markdown / HTML`）
- 上传历史记录（含缩略图、格式/尺寸/大小标签）
- 支持从 OSS 删除文件，并在历史中标记“已删除”
- 支持阿里云 `x-oss-process` 常用裁切/压缩参数
- 应用内图片预览（可使用 CDN 处理后的预览链接）
- 设置本地持久化到 `~/Library/Application Support/PicPi/config.json`

## 架构（开源友好）

```text
Sources/OSSMenuBar
├── Models/                 # 配置、上传记录、图片参数模型
├── Services/               # 配置存储、上传/删除、开机自启、历史存储
├── ViewModels/             # 状态管理与业务编排（MenuBarViewModel）
├── Views/                  # 菜单弹窗、设置页、预览页
├── StatusBarController.swift # NSStatusItem + NSPopover 宿主
└── OSSMenuBarApp.swift     # App 入口
```

设计原则：

- 单一职责：Model / Service / ViewModel / View 分层明确
- 可替换：OSS 上传能力集中在 `OSSUploader`，后续可扩展到 S3 / COS
- 可自动化：脚本与工作流清晰，便于 CI、Release、AI 自动修复接入

## 本地开发

环境要求：

- macOS 13+
- Xcode 15+ 或 Swift 5.10+

运行：

```bash
swift run PicPi
```

打包：

```bash
./scripts/package_app.sh
```

可选参数：

- `--open`：打包完成后在 Finder 打开
- `--no-sign`：跳过签名
- `--sign-identity "<Developer ID>"`：使用证书签名

产物：

- `dist/PicPi.app`

## CI（自动化构建）

工作流：`.github/workflows/ci.yml`

触发条件：

- push 到 `main`
- 任意 Pull Request

执行内容：

- `swift build -c debug`
- `swift build -c release`
- `./scripts/package_app.sh --no-sign`
- 上传 `PicPi.app` 作为构建产物

## Release（自动化发布）

工作流：`.github/workflows/release.yml`

触发条件：

- push tag：`v*`（如 `v1.0.0`）
- 手动触发 `workflow_dispatch`

执行内容：

- 自动打包 `PicPi.app`
- 生成 zip 附件
- 自动创建 GitHub Release 并上传产物

## AI Issue 自动理解与自动 PR（MR）

工作流：`.github/workflows/ai-issue-autofix.yml`

能力说明：

1. Issue 打开/编辑后，AI 自动读取内容并判断是否值得自动修复  
2. 若判断“可自动修复”，AI 会尝试生成最小改动补丁  
3. 自动执行构建校验  
4. 校验通过后自动创建 PR（MR）并回写 Issue 评论  
5. 校验失败或不确定时，自动放弃并说明原因

对应脚本：

- `.github/scripts/ai_issue_router.py`：Issue triage（是否修复）
- `.github/scripts/ai_issue_autofix.py`：补丁生成与落地

需要仓库 Secret：

- `OPENAI_API_KEY`

## 配置说明

设置页需要填写：

- `OSS Endpoint`（示例：`oss-cn-hangzhou.aliyuncs.com`）
- `Bucket`
- `AccessKey ID`
- `AccessKey Secret`
- `STS Token`（可选）
- `CDN 域名`（示例：`https://cdn.example.com`）
- `对象前缀`（示例：`images`）

## 贡献

欢迎提交 Issue / PR。建议流程：

1. 用 Issue 描述需求或缺陷
2. 由 AI 流程先自动尝试修复
3. 人工 Review PR（MR）
4. 合并后由 Release 工作流自动发布

## 免责声明

- 当前默认上传为 `public-read`，适合图床场景
- 生产环境建议使用更严格的权限策略（例如 STS / 预签名 URL）
