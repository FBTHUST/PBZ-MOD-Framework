# PBZ MOD Framework · AI 工作入口

本文件适用于本目录。先读 [README](README.md) 和下表中与当前任务相关的一页，再查实际资产和调用者。用户决定何时打包、部署、提交或发布。

## 任务路由

| 任务 | 首查 | 要验证的行为 |
| --- | --- | --- |
| 角色 / 待机 | [扩展接入](Docs/Extensions.md)；ModActor、BP_CharacterProfile、BP_PBZ_CharacterIdleManager | 空包、登记、重复登记、切换、打断、恢复 |
| 武器 | BP_Weapon_Replace、BP_WeaponProfile、[身份桥](UE4SS/Mods/PBZWeaponIdentityBridge/Scripts/bridge_core.lua) | 同类武器、挂点、换装、恢复；不把外观当命中 |
| 语音 / 选曲 | [语音契约](Docs/Runtime.md)；BP_PBZ_VoiceProfile、[注册表](UE4SS/Mods/PBZAudioEventBridge/Scripts/Core/VoiceRegistry.lua) | 空索引不挂钩；登记、播放申请、回执、听感分别验证 |
| 管理器 / 公告 | [框架结构](Docs/Architecture.md)；BP_ModUIController、WBP_ModManagerRoot、WBP_ModNoticeCenter | 六页、模态返回、确认、关闭重开和独立存档 |
| 工具 / 相机 | [运行时](Docs/Runtime.md)；[工具入口](UE4SS/Mods/PBZAssist/Scripts/main.lua) | 只处理本机玩家；换图、演出、失败与取消都释放自有状态 |
| 天气与参考插件 | [天气交接](Plugins/AkashaEffects/README.md)、[骨架](Plugins/HuaShira/README.md) | 天气源与代理同主，丢源撤销自己的有效标记；参考包不进入游戏容器 |
| 打包 | [版本化打包](Docs/Packaging.md)；[DefaultGame.ini](Config/DefaultGame.ini) | 核对实际设置、输出目录与包头，不凭菜单名判定成功 |

## 本版接手要点

- 运行组件与 Lua 入口配套更新，参考 [运行时桥](Docs/Runtime.md#pbzruntimebridge)。开发用的飞刀规则、专属网格、材质与语音通知路径不可整份迁入；默认关闭各项，扩展只在自己的 Bindings 和规则卡提供绑定。新增路径要同步 .gitignore 的目录及文件白名单。历史验证范围见 [验证说明](Docs/Validation.md)。

- 先核对 [图鉴和公告](Docs/Architecture.md)。搜索只展示当前卡片实际使用的标签；空目录不能用来验自定义标签，武器启用状态在分类栏。三页配置按稳定 ID 关联，不带私人卡片和试听条数索引。
- 不要移植带发布内容的整份公告或搜索 DA。保留结构类型和蓝图绑定，重建中性数据；每条公告单独管理已读，整期弹窗、外部整包 build 各自独立。更换视觉素材时连同材质参数、双语回退和纹理导入元数据一起检查。
- UE4SS 切图（包括同图重载）使旧引用失效。LoadMap 时丢弃旧引用，延迟回调校验 epoch，不能在新世界还原旧对象。空语音索引应在注册地图钩子之前退出。复制、播放或检查更新必须取得相应后端回执。
- 上一轮已冷载并离屏验证三页搜索配置、关键词跨页隔离、六个菜单页和中英公告；Lua 使用离线模拟，不代表游戏实测。见 [验证边界](Docs/Validation.md)。

## 修改前后

1. 工程入口为 PBZFramework.uproject。确认 UE 5.7、磁盘包、父类和调用者，不依赖其他工程、个人盘符或外部 AI 工具。优先后台读取；不接管前台。
2. 外观、录音、表情与具体动画归扩展所有。依赖只允许从扩展指向框架。保留 /Game/Mods 的包名和公共函数签名。新增枚举值只追加；更改存档先考虑旧档。
3. 通过 UE 原生接口修改蓝图，禁止二进制替换。只保存目标包。编译后重新加载，核对默认值、硬软引用、函数引脚及动态路径。不要用空资产冒充依赖。
4. 在隔离位置做同输入基线与回归，不改生产存档。先测无扩展，再测一个自有扩展及移除。按 [验证说明](Docs/Validation.md) 分开报告冷载、运行、Cook、部署、实机。完成关键问题后同步更新本文件与对应功能页。
5. 文件按白名单纳入。不要提交本地审查目录、生成缓存、绝对路径、密钥、用户配置、音视频、专属资源、二进制工具或测试回执。不要执行强制添加。

## 插件维护

插件默认关闭。迁入网格时，用 UE 原生接口清理导入记录及工程外测试材质，冷载核对骨架、材质槽和包依赖；不要二进制改包。参考插件 11 个资产已冷载，不能据此判定实机天气或材质表现。只纳入 [PBZPackager](Plugins/PBZPackager/README.md) 当前菜单调用链和配对配置，不带个人路径的旧脚本、DLL 和缓存；脚本检查不代表编译或 Cook 成功。

## 本次脱敏形成的约束

私有卡片不仅会出现在目录里，也会藏在蓝图默认数组、图节点、公告和纹理导入记录。重建或迁移 UI 时同时检查 Interchange 导入数据及旧路径。天气走可选组件，待机表情走接口；未配置时不依赖外部父类。空包菜单与重复登记已离屏验证，不代表游戏兼容性。版本化入口使用相对引擎程序名，禁止复制个人引擎路径或捆绑外部工具。

UE 首开曾自动添加 Android 文件服务配置。Windows 发行工程已显式禁用该插件，复启后配置哈希不变。提交前必须检查冷启动后的配置差异；发现新令牌时停止，不得手工加入清单。
