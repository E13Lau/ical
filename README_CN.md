# ical-scripts

[English](README.md)

**一个 AI Agent Skill，让你的编程助手完全掌控 macOS 日历和提醒事项。**

放进 [Cursor](https://cursor.com) 或 [opencode](https://opencode.ai)，然后用自然语言管理日程——不用切窗口，不用手动敲命令。

## 为什么做这个

AI 编程助手能写代码、跑测试、查文档——但碰不了你的日历。当你正在专注写代码，想看看明天有什么会、给 code review 加个提醒、或者把站会改个时间，你得离开编辑器去操作。

**ical-scripts** 填上了这个缺口。它是两个零依赖的 Swift 脚本，直接调用 macOS EventKit，打包成 Agent Skill 后，你的 AI 助手会自动发现并调用它们。

## 能做什么

| 领域 | 操作 |
|------|------|
| **日历事件** | 查询（按天或日期范围）、新建、修改、删除、搜索 |
| **提醒事项** | 查询（未完成 / 已完成 / 全部）、新建、标记完成、删除、搜索 |

更多能力：
- 灵活的日期输入：`today`、`tomorrow`、`+3d`、`-1w`、`2026-03-15 09:30`
- 丰富的事件字段：地点、备注、URL、提醒、全天事件
- 提醒优先级（0–9）和截止日期
- 人类可读输出用于展示，`--json` 用于程序解析

## 使用场景

- **"这周有什么日程？"** — Agent 执行 `list --from today --to +7d`，帮你总结本周安排。
- **"提醒我周五前 review 那个 PR"** — 自动创建一个带正确截止日期和优先级的提醒。
- **"把下午2点的会改到3点"** — 先搜索到对应事件，再更新开始/结束时间。
- **"把明天的事件都清掉"** — 列出明天所有事件，逐个删除（会跟你确认）。
- **"搜一下跟部署相关的提醒"** — 按关键字搜索提醒事项。

你只管说，Agent 负责选脚本、拼命令、传参数。

## 安装

### 环境要求

- **macOS 14.0+**（Sonoma 或更高版本）
- **Swift 5.9+**（Xcode 15+ 自带）
- **Cursor** 或 **opencode**（或任何支持 Skill 描述文件的 AI Agent）

### 安装方式

```bash
git clone https://github.com/<you>/ical-scripts.git
```

**Cursor 用户** — 将 Skill 复制（或软链接）到你的项目中：

```bash
mkdir -p /path/to/your-project/skills/ical
cp -r ical-scripts/skills/ical/* /path/to/your-project/skills/ical/
```

**opencode 用户** — 复制到 `.opencode/skills/`：

```bash
mkdir -p /path/to/your-project/.opencode/skills/ical
cp -r ical-scripts/skills/ical/* /path/to/your-project/.opencode/skills/ical/
```

### 授权

首次运行时，macOS 会弹出日历和提醒事项的权限请求。在以下位置授权：

**系统设置 → 隐私与安全性 → 日历 / 提醒事项**

这是一次性操作。脚本通过官方 EventKit API 读写数据——不会导出数据，也不会发送到任何地方。

## 工作原理

```
你（自然语言）→ AI Agent → 读取 SKILL.md → 执行 Swift 脚本 → EventKit → macOS 日历/提醒事项
```

1. AI Agent 读取 `SKILL.md`，了解可用的命令和语法。
2. 将你的自然语言请求翻译成正确的 `swift` 调用。
3. Swift 脚本直接调用 EventKit——没有中间服务器，不需要 API Key，不发网络请求。
4. 结果以结构化 JSON（供 Agent 解析）或人类可读文本（供展示）返回。

## 优势

- **零依赖** — 纯 Swift 脚本，只用系统框架。不需要 `brew install`，不需要 `npm`，不需要 Python 虚拟环境。
- **原生集成** — 读写的数据和 Apple 日历、提醒事项 App 完全一致。修改通过 iCloud 自动同步。
- **隐私优先** — 一切在本地运行。你的日历数据不会离开你的电脑。
- **即装即用** — 不需要编译。`swift script.swift` 直接运行。
- **为 Agent 而生** — `SKILL.md` 描述文件告诉 AI Agent 所有可用操作、完整语法和示例。`--json` 标志提供结构化输出，Agent 可以可靠地解析。

## 限制

- **仅限 macOS** — 依赖 EventKit 框架，无法在 Linux 或 Windows 上运行。
- **不支持重复事件批量操作** — `update` 和 `delete` 只作用于单条，不影响整个重复系列。
- **仅文本搜索** — 搜索基于标题和备注的文本匹配，不支持正则或模糊搜索。
- **单用户** — 操作本地用户的日历，不支持多用户或团队日历。
- **需要系统授权** — macOS 必须授予日历/提醒事项访问权限，脚本无法绕过系统隐私控制。

## 项目结构

```
skills/ical/
├── SKILL.md                      # Skill 描述文件（Agent 读取这个）
└── scripts/
    ├── ical-calendar.swift       # 日历事件操作
    └── ical-reminder.swift       # 提醒事项操作
```

完整的 CLI 参考（所有子命令、选项、日期格式、输出结构）在 [`SKILL.md`](skills/ical/SKILL.md) 中。

## 许可证

[MIT](LICENSE)
