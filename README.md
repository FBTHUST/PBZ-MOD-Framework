# PBZ MOD Framework

面向 UE 5.7 和 UE4SS 的角色、武器、语音与工具框架。这个仓库提供蓝图、菜单、配置类型和脚本，**不附带可直接安装的角色、武器外观、语音或音乐包**。开发参考网格和骨架见下方插件表。

## 框架功能

- 图鉴支持角色、武器、语音分开搜索，按标签或启用状态筛选。武器页保留原型分类；语音试听反馈依赖播放器回执。
- [动态公告与筛选配置](Docs/Architecture.md) 提供中英示例和空卡片表。默认不指向任何作者社区或发版站点。
- [运行时](Docs/Runtime.md) 包括切图时清理旧缓存、第一人称武器投影、轮盘与回溯，以及可选的整包更新和复制接口。接口不是播放器、更新服务器或原生插件。
- [接入扩展](Docs/Extensions.md) 说明如何自行登记卡片、动画与待机道具。发布前请查看 [已验证范围](Docs/Validation.md)。
- [运行时桥](Docs/Runtime.md#pbzruntimebridge) 提供飞刀、幻影和召唤武器的外观接口，默认关闭。配置自有资源后按需启用。

## 可选 UE 插件

三个插件默认关闭。查看框架蓝图不需要编译打包工具。

| 插件 | 用途 | 从这里开始 |
| --- | --- | --- |
| AkashaEffects | 天气组件的编译参考，不是游戏天气实现 | [天气交接：Pawn → Lua → 蓝图 → 材质](Plugins/AkashaEffects/README.md) |
| HuaShira | 魂的网格、分件与角色和武器骨架 | [资源与挂载路径](Plugins/HuaShira/README.md) |
| PBZPackager | Windows 版本化归档与材质兼容校验 | [编译与工具菜单](Plugins/PBZPackager/README.md) |

## 第一次打开

1. 使用 UE 5.7 打开 [PBZFramework.uproject](PBZFramework.uproject)。不需要原作者的工程、游戏安装或本地插件即可检查蓝图。默认打开引擎自带的 Entry 空关卡。
2. 在内容浏览器进入 `/Game/Mods/PBZCharacterTemplate`，从 `ModActor` 开始。磁盘上的 [Content/Mods](Content/Mods) 已按挂载路径排列，不要另套一层目录。
3. 想看菜单：在**自己可写的测试关卡**放置一个 ModActor，使用带本地玩家控制器和 Pawn 的 PIE。检查控制器是否创建；默认尝试主键盘 `/` 或小键盘除号。Entry 本身没有放置此 Actor，打开工程不会自动弹出菜单。若宿主不转发输入，查看 [离屏验证方法](Docs/Validation.md)。
4. 没有扩展时，角色、武器外观和语音目录应为空，原武器身份库仍在。先注册一个自己的 Profile，确认能恢复原版，再接入游戏。
5. 需要运行时桥接时再阅读 [UE4SS 接口](Docs/Runtime.md)。[UE4SS/Mods](UE4SS/Mods) 不参与 UE 工程编译；本项目没有预置自动启用或部署步骤。

## 按任务查阅

| 目的 | 从这里开始 |
| --- | --- |
| 让 AI 接手项目 | [AGENTS.md](AGENTS.md) |
| 查主入口、菜单、天气、渲染 | [框架结构](Docs/Architecture.md) |
| 新增角色、武器或待机道具 | [扩展接入](Docs/Extensions.md) |
| 语音包最小示例、工具与原生依赖 | [UE4SS 接口](Docs/Runtime.md) |
| 查看“PBZ 版本化打包”配置 | [Windows 归档](Docs/Packaging.md) |
| 查通过项与未验证边界 | [验证说明](Docs/Validation.md) |

这是开发工程，不是可直接覆盖游戏的成品。游戏宿主类、UE4SS、原生播放器和相机保存后端不随项目分发。请勿把整个工作目录打成压缩包发布。
