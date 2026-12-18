<p align="center"><img src="Documents/Site/icon.png" width="128" alt=""></p>

# Apelin

## 在设备上编写、构建、安装

Apelin 是一款运行在 iPhone 和 iPad 上的 IDE，支持 iOS 与 iPadOS 16 及更高版本的越狱环境。它的智能体可以直接在设备上编写、构建、安装和调试 tweak、应用、命令行工具与偏好设置面板，无需 Mac。它同时支持 Rootless 和 RootHide 引导环境。

![预览](Documents/screenshots.jpg)

## 功能

- 同时针对 iPhone 和 iPad 设计
- 可在设备上安装 Apple Command Line Tools，为 C、C++ 和 Objective-C 提供编译支持，也可选择 Swift；无需 Xcode 或 Apple ID
- 下载并校验 iPhoneOS SDK，也可以从文件导入 SDK
- 提供 tweak、应用、命令行工具和偏好设置面板模板，也可以创建保留项目自有构建脚本的空工作区
- 通过 Irisin 构建、签名、打包和安装，然后重新加载系统并检查 tweak 是否成功加载
- 内置可以编辑项目、构建和安装项目以及读取日志和崩溃报告的智能体；支持登录 GitHub Copilot、Claude、ChatGPT、OpenRouter 等服务，也支持使用 API 密钥
- 可以选择智能体的自主操作权限：Strict 模式会在执行项目编辑之外的操作前询问；开启 Full 后，每条 root 命令也不再单独询问
- 内置代码编辑器和 Git，并支持使用 GitHub 登录
- 将软件包发布到自己的 GitHub Pages 软件源，并生成任何人都可以扫描后在 Irisin 中添加的软件源卡片
- 查看实时日志，使用自己的构建结果解析崩溃报告，并截取屏幕截图
- 将工具链、SDK 或项目打包成单个文件，迁移到另一台设备
- 支持 13 种语言
- 采用 MIT 许可证开源

## 安装

请从 **[Aby7557/Apelin Releases](https://github.com/Aby7557/Apelin/releases/latest)** 下载本 fork。它在上游更新的基础上保留了可选择的 OpenAI Chat Completions / Responses API 支持。上游仓库及其软件包源由上游项目独立维护；上游源提供的软件包不包含本 fork 的修改。

### 下载哪个包？

- **RootHide：**主程序选择 `wiki.qaq.apelin_<版本>_iphoneos-arm64e.deb`。
- **Rootless：**主程序选择 `wiki.qaq.apelin_<版本>_iphoneos-arm64.deb`。
- `dev.*` 提供不同项目的开发模板，`agent-tools.*` 提供汇编／反汇编工具；请根据依赖和实际需要选择匹配架构的包，不要混装两种架构。
- `dSYMs` 是调试符号，`Templates` 是模板归档，`Source code` 是源码，都不是主程序安装包。GitHub 还会自动显示两个源码下载项。
- 安装前请根据 `SHA256SUMS` 检查下载文件。如果包管理器提示依赖缺失，请安装匹配架构的所需依赖；不要通过忽略依赖强行安装。

| 引导环境 | 软件包架构 |
| --- | --- |
| RootHide | `iphoneos-arm64e` |
| Rootless（`/var/jb`） | `iphoneos-arm64` |

Apelin 需要 [Irisin](https://github.com/Lakr233/Irisin) 4.7.3 或更高版本来安装构建的软件包，并需要 A12 或更新的芯片来运行编译器。能够运行 Swift 的 iOS 版本和处理器取决于工具链版本，具体请参阅[兼容性说明](Documents/Compatibility.md)。

开发扩展提供项目模板，默认随 Apelin 一起提供；即使移除某个扩展，Apelin 仍可正常工作。tweak 模板依赖注入框架，但 Apelin 本身不包含该框架。

| 扩展 | 提供内容 |
| --- | --- |
| `wiki.qaq.apelin.dev.app` | Objective-C 或 Swift UIKit 应用 |
| `wiki.qaq.apelin.dev.tweak` | Tweaks |
| `wiki.qaq.apelin.dev.cli` | 使用 C 或 Objective-C 编写的命令行工具 |
| `wiki.qaq.apelin.dev.preferences` | 偏好设置面板 |
| `wiki.qaq.apelin.agent-tools.disassembler` | 为智能体提供基于 Capstone 的反汇编器 |
| `wiki.qaq.apelin.agent-tools.assembler` | 为智能体提供基于 Keystone 的汇编器（GPL-2.0；其源码随每个版本一同发布） |

## 在 Apelin 中打开

仓库的 README 可以添加一个在 Apelin 中打开的按钮。点击后，Apelin 会在获得确认后将仓库导入为新项目：

```markdown
[![在 Apelin 中打开](https://owngoal-dev.github.io/Apelin/open/badge.svg)](https://owngoal-dev.github.io/Apelin/open/?url=https%3A%2F%2Fgithub.com%2Fowner%2Frepo)
```

`url` 是仓库的 HTTPS 地址，并经过 URL 编码。如需检出默认分支之外的分支，可以添加 `&branch=<名称>`。链接不携带任何其他内容：没有命令、没有给智能体的消息，也没有凭据。Apelin 会显示地址、分支和新项目名称，只有在你确认后才会导入。仓库中的任何内容都不会自动运行，也不会发送给智能体。私有仓库需要登录：在「设置 ▸ Git」中为 github.com 使用 GitHub 登录。未安装 Apelin 时，该页面会说明安装方法，并允许复制仓库地址。

## 报告问题

请在「设置」中选择「报告问题」，或[在 GitHub 上提交 Issue](https://github.com/Aby7557/Apelin/issues/new)。提交前请先搜索现有 Issue，避免重复。

如果 Apelin 崩溃，或者构建或安装失败，请附上「设置 ▸ 日志」中的日志。日志可能包含项目名称、路径和仓库地址，分享前请先检查并清理敏感内容。

## 隐私

智能体和 Git 凭据仅保存在本机钥匙串中，不会同步。Apelin 不收集遥测数据：你的对话只会发送给你登录使用的模型服务商。

## 从源码构建

请使用最新版本的 Xcode 打开 `Apelin.xcodeproj`。构建软件包：

```sh
make harness      # 在 Mac 上运行测试
make check        # 运行项目、打包、本地化字符串和无障碍检查
make deb-all      # 构建 RootHide 和 Rootless 软件包
make install DEVICE_HOST=<地址> FLAVOR=roothide
```

你需要通过常用包管理器安装 `dpkg`、`ldid`、`zstd` 和 `swiftformat`。项目不提供 Simulator 构建。贡献者说明请参阅 [AGENTS.md](AGENTS.md)。

## 致谢

Apple Command Line Tools 和 iPhoneOS SDK 仍归 Apple 所有，并受 Apple 条款约束。Apelin 不随软件分发这些组件。SDK 仓库 [owngoal-dev/iOS-SDKs](https://github.com/owngoal-dev/iOS-SDKs) fork 自 [xybp888/iOS-SDKs](https://github.com/xybp888/iOS-SDKs)。

第三方组件继续遵循各自的许可证。相关声明位于 [Licenses/](Licenses/) 目录，以及应用内「设置 ▸ 开源许可证」页面。

## 赞助

[LookInside](https://lookinside-app.com/) 可以让你在 Mac 上检查正在运行的 iOS 或 macOS 应用界面。

---

版权所有 © 2026 OwnGoal Studio。根据 [MIT 许可证](LICENSE) 发布。
