# 参与开发 · Contributing

[中文首页](README.md) · [English overview](README.en.md) · [Issues](https://github.com/FBTHUST/PBZ-MOD-Framework/issues) · [Pull requests](https://github.com/FBTHUST/PBZ-MOD-Framework/pulls)

欢迎用中文或英文反馈。先搜索已有问题。遇到整包下载或安装问题，请先核对 [ModCenter](https://github.com/FBTHUST/PBZ-ModCenter) 的版本与渠道；如果能在框架里复现，请说明最早失败的步骤。

Reports in English or Chinese are welcome. Search existing issues first. For download or installation problems, check the package version on [ModCenter](https://github.com/FBTHUST/PBZ-ModCenter). If you can reproduce the problem in the framework, identify the first failing step.

## 报告问题 · Report a bug

[新建 Issue / Open an issue](https://github.com/FBTHUST/PBZ-MOD-Framework/issues/new) — 复制以下字段，未涉及的项目填 N/A。Copy the fields below and use N/A where appropriate.

```text
版本 / Commit or tag:
环境 / OS, UE version + CL, UE4SS and game build:
阶段 / Editor, PIE, Cook or in-game:
模块 / Module and enabled plugins:
最小复现 / Minimal steps:
预期 / Expected:
实际 / Actual:
仅在加载扩展时出现？ / Only with an extension loaded?
脱敏日志 / Sanitized log excerpt:
```

**示例 / Example:** 角色卡登记两次后出现重复条目，先说明是同一对象登记两次，还是两个对象共用一个 CharacterId。附上 `GetAvailableProfiles` 的结果，区分目录重复和菜单重复绘制。

For duplicate character cards, distinguish registering one object twice from registering two objects with the same CharacterId. Include the result of `GetAvailableProfiles` to distinguish a catalog problem from duplicate UI rendering.

## 提交改动 · Propose a change

- **范围 / Scope** — 一个 PR 聚焦一项改动。说明原行为、修改原因和兼容性。涉及蓝图二进制时列出资产路径、函数名和引脚变化。

  Keep each PR focused. Describe the previous behavior, the reason for the change and compatibility implications. For Blueprint binaries, list changed asset paths, functions and pins.
- **验证 / Verification** — 按[验证说明](Docs/Validation.md)列出实际检查和未验证项。扩展登记可对比空目录、单个扩展、重复登记与恢复原版。不要用正式存档测试。

  State what you tested and what remains unverified. For registration, check an empty catalog, one extension, repeated registration and restoration. Use a test save, not a production save.
- **文件 / Files** — 核对实际暂存文件。仅按需补充精确白名单，不强制添加文件。不要提交个人路径、凭据、存档、缓存、构建输出或无权分发的素材。

  Review the staged files. Add exact allowlist entries only when needed. Do not force-add files or submit personal paths, credentials, saves, caches, build outputs or assets you cannot redistribute.

## 分享扩展 · Share an extension

欢迎提供项目链接、框架提交号、使用的接口和验证环境。无需上传模型、游戏文件或录音。

Share a public project link, the framework commit, the interfaces used and the environment you tested. No model, game file or recording is needed.
