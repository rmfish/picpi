import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: MenuBarViewModel
    var onSaveSuccess: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    private func save() {
        if viewModel.saveSettings() {
            if let onSaveSuccess {
                onSaveSuccess()
            } else {
                dismiss()
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("OSS / CDN 配置")
                    .font(.title2)
                    .fontWeight(.semibold)
                Spacer()
                Button("保存", action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    LabeledContent("OSS Endpoint") {
                        TextField("", text: $viewModel.config.endpoint, prompt: Text("例如 oss-cn-hangzhou.aliyuncs.com"))
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("Bucket") {
                        TextField("", text: $viewModel.config.bucket, prompt: Text("例如 my-bucket"))
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("AccessKey ID") {
                        TextField("", text: $viewModel.config.accessKeyId, prompt: Text("请输入 AccessKey ID"))
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("AccessKey Secret") {
                        SecureField("", text: $viewModel.accessKeySecret, prompt: Text("请输入 AccessKey Secret"))
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("STS Token") {
                        TextField("", text: $viewModel.config.securityToken, prompt: Text("可选"))
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("CDN 域名") {
                        TextField("", text: $viewModel.config.cdnBaseURL, prompt: Text("例如 https://cdn.example.com"))
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("对象前缀") {
                        TextField("", text: $viewModel.config.objectPrefix, prompt: Text("默认 uploads"))
                            .textFieldStyle(.roundedBorder)
                    }
                    Picker("默认复制格式", selection: $viewModel.config.defaultLinkFormat) {
                        ForEach(LinkFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Toggle("上传成功后自动复制", isOn: $viewModel.config.autoCopyAfterUpload)
                    Toggle("启用阿里云 CDN 图片参数", isOn: $viewModel.config.enableAliyunImageParams)
                    Toggle("开机自动运行", isOn: $viewModel.config.launchAtLogin)

                    Text("可参考 iPic / PicList 的工作流：上传后直接复制可用链接")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text("提示：开机自动运行建议在打包后的 .app 中使用")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Text(viewModel.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
