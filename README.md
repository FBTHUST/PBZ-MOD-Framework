# PBZ MOD Framework

**简体中文**　·　[English](README.en.md)　｜　[扩展指南](Docs/Extensions.md)　·　[参与开发](CONTRIBUTING.md)　·　[问题列表](https://github.com/FBTHUST/PBZ-MOD-Framework/issues)　·　[提交记录](https://github.com/FBTHUST/PBZ-MOD-Framework/commits/main/)

面向《影之刃零》（Phantom Blade Zero）MOD 作者和技术美术的 **Unreal Engine 5.7 + UE4SS 开发框架**。用自己的模型、动画或语音做扩展时，可以复用同一套菜单、搜索、选择与恢复逻辑，不必为每个内容包再做一套管理器。

> **想安装成品？** 请到 [PBZ ModCenter](https://github.com/FBTHUST/PBZ-ModCenter) 查看版本和下载渠道。本仓库是开发工程，不要把源码直接解压到游戏目录。

## 从一个角色扩展开始

**只看蓝图**：用 UE 5.7 打开 [PBZFramework.uproject](PBZFramework.uproject)，从 `/Game/Mods/PBZCharacterTemplate/ModActor` 开始。无需安装游戏、UE4SS 或编译可选插件。[Content/Mods](Content/Mods) 已对应 `/Game/Mods`，不要再套一层目录。

**试用菜单**：默认的 Entry 是空关卡。请在自己可写的测试关卡放置一个 [ModActor](Content/Mods/PBZCharacterTemplate/ModActor.uasset)，用带本地玩家控制器和 Pawn 的 PIE 运行。尝试主键盘 `/` 或小键盘除号；如果宿主不转发按键，按[验证指南](Docs/Validation.md)检查控制器和 `OpenMenu`。

1. 在自己的目录（如 `/Game/MyExtension`）用 [BP_CharacterProfile](Content/Mods/PBZCharacterTemplate/Core/Char_Profile/BP_CharacterProfile.uasset) 创建 Data Asset。设置唯一的 `CharacterId`、启用 `ProfileEnabled`，绑定网格、动画类和图标。
2. 调用 `ModActor.RegisterCharacterProfiles(Profiles)`。已打开菜单时，用 `RescanDataAssetCatalog` 刷新。通过 `GetAvailableProfiles` 检查目录，同一个对象登记两次应只出现一条。
3. 依次检查 `SelectCharacter`、`GetCharacterSelection`、`UseOriginalCharacter`。能看到条目说明登记成功，切换和恢复还要用真实资源验证。

没有扩展时，角色、武器外观和语音目录为空是正常的。仓库里的 61 项原武器识别数据用于匹配装备，不是 61 件武器模型。

## 按任务找入口

| 想做什么 | 从哪里开始 | 需要注意 |
| --- | --- | --- |
| 添加待机、表情与道具 | [角色扩展](Docs/Extensions.md) | 扩展提供动画和挂点，框架负责切换与回收 |
| 替换武器外观 | [武器卡](Content/Mods/PBZCharacterTemplate/Core/Weapon_Profile/BP_WeaponProfile.uasset) · [身份桥](UE4SS/Mods/PBZWeaponIdentityBridge/Scripts/main.lua) | `ModId` 标识外观，`TargetWeaponId` 指向原型；不改原武器伤害 |
| 接入语音包 | [最小路由示例](Docs/Runtime.md) · [语音索引](UE4SS/Mods/PBZAudioEventBridge/Scripts/VoicePacks/index.lua) | 空索引不启动播放；示例不含录音或播放器 |
| 调整菜单和中英公告 | [框架结构](Docs/Architecture.md) · [菜单控制器](Content/Mods/PBZCharacterTemplate/Core/BP/UI/BP_ModUIController.uasset) | 搜索、选中、启用和实际显示是不同状态 |
| 扩展相机、回溯和工具轮盘 | [PBZAssist](UE4SS/Mods/PBZAssist/Scripts/main.lua) | 拍照保存需要额外后端；切图后不能沿用旧对象 |
| 接入飞刀、幻影和召唤外观 | [绑定表](UE4SS/Mods/PBZRuntimeBridge/Scripts/Bindings.lua) · [模块开关](UE4SS/Mods/PBZRuntimeBridge/Scripts/Manifest.lua) | 默认关闭，先填自有资源路径，再按需启用 |

蓝图负责登记和显示；[UE4SS 脚本](UE4SS/Mods)负责与游戏宿主交互，不参与 UE 工程编译。接入前请核对[运行时约定](Docs/Runtime.md)。仓库不附游戏、UE4SS、原生播放器或照片保存后端。

## 可选 UE 插件

三个插件默认关闭。使用普通 [Windows 版本化归档](Docs/Packaging.md) 不需要启用 PBZPackager。

| 插件 | 用途 |
| --- | --- |
| [AkashaEffects](Plugins/AkashaEffects/README.md) | 天气组件编译参考，说明 Pawn → Lua → 蓝图代理 → 材质参数的交接 |
| [HuaShira](Plugins/HuaShira/README.md) | 魂的参考网格、分件与角色及武器骨架，不是可安装的外观包 |
| [PBZPackager](Plugins/PBZPackager/README.md) | Win64 编辑器源码插件，提供版本化归档和内联着色器检查，要求 UE 5.7.4 CL 51494982 |

归档前禁用两个参考插件，并核对容器清单，避免覆盖游戏同名资源。编辑器冷载、离屏菜单测试、Cook 和游戏实测分别记录，详见[验证范围](Docs/Validation.md)。

## 使用案例与反馈

[PBZ 整包](https://github.com/FBTHUST/PBZ-ModCenter)展示了角色切换、武器外观、语音搭配与拍照模式如何组合使用。整包下载渠道：[新手盒子](https://www.wclbox.com/games/212/modSearchItem/1328087) · [玩家动力](https://www.wanjiadongli.com/mods/358857) · [Nexus Mods](https://www.nexusmods.com/phantombladezero/mods/2100)。

[报告问题](https://github.com/FBTHUST/PBZ-MOD-Framework/issues/new)时请附版本、最小复现步骤和脱敏日志。如果你用框架制作了扩展，欢迎分享公开链接、用到的接口和兼容性反馈。维护约定见 [AGENTS.md](AGENTS.md)。

## 许可证

[清单中的自有源码](THIRD_PARTY_NOTICES.md)采用 [MPL 2.0](LICENSE)。可收费分发；分发修改版时须按 MPL 向接收者提供受许可部分的对应源码。独立且不含受许可代码的扩展可以闭源。蓝图、游戏资产和第三方内容不在本次授权范围内。
