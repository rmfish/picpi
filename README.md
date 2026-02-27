# PicPi / Picπ (macOS)

一个常驻在 macOS 菜单栏的小工具，用来上传图片到阿里云 OSS，并生成 CDN 地址。

## 功能

- 菜单栏常驻，一键选择图片上传
- 拖拽图片到菜单弹窗即可上传
- 支持从剪贴板直接上传图片
- 上传成功后自动生成 CDN 链接并复制到剪贴板
- 支持 OSS AK/SK 方式签名上传
- 支持可选 STS Token
- 内置上传历史（最近 200 条）
- 支持复制 `URL / Markdown / HTML` 三种链接格式
- 支持从历史中删除 OSS 文件，并在记录中标记“已删除”
- 启用阿里云参数后，支持复制常用裁切/压缩链接（`x-oss-process`）
- 历史记录左侧缩略图支持阿里云裁切参数（更快加载）
- 历史记录标签展示关键元数据（格式 / 尺寸 / 文件大小）
- 点击历史缩略图可在应用内预览（优先使用 CDN 处理后的预览链接）
- 配置统一保存到本地配置文件（`~/Library/Application Support/PicPi/config.json`）

## 运行环境

- macOS 13+
- Xcode 15+（或 Swift 5.10+）

## 本地运行

```bash
swift run PicPi
```

## 打包为 App

```bash
scripts/package_app.sh
```

产物路径：

- `dist/PicPi.app`

可选参数：

- `scripts/package_app.sh --open`：打包后在 Finder 打开
- `scripts/package_app.sh --no-sign`：跳过签名
- `scripts/package_app.sh --sign-identity "Developer ID Application: Your Name (TEAMID)"`：使用开发者证书签名

## 配置说明

在设置中填写：

- `OSS Endpoint`：例如 `oss-cn-hangzhou.aliyuncs.com`
- `Bucket`：你的 OSS bucket 名称
- `AccessKey ID`
- `AccessKey Secret`
- `STS Token`：可选
- `CDN 域名`：例如 `https://cdn.example.com`
- `对象前缀`：例如 `images`，最终对象路径会形如 `images/2026/02/27/xxxx.png`
- `默认复制格式`：`URL / Markdown / HTML`
- `上传成功后自动复制`：开启后按默认格式自动写入剪贴板
- `启用阿里云 CDN 图片参数`：开启后可在历史记录里一键复制裁切/压缩后的阿里云链接
- `开机自动运行`：建议在打包后的 `.app` 中启用（`swift run` 调试模式可能受限）

## 注意

- 当前实现会给对象写入 `public-read` ACL，适用于公共图床场景。
- 如果你希望更安全，建议后续改为服务端签发临时上传凭证（STS）或预签名 URL。
