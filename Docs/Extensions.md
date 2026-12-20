# 接入第一个扩展

[框架结构](Architecture.md) · [语音](Runtime.md) · [验证](Validation.md)

在独立扩展命名空间（例如 `/Game/MyExtension`）存放自己的资源。不要复制 ModActor，不要把包路径写死在公共蓝图里。下面提到的 Profile 是类型，实际扩展需创建该类型的 Data Asset 实例。

## 角色

1. 从 `Core/Char_Profile/BP_CharacterProfile` 建立卡片。设置唯一 CharacterId，核对 ProfileEnabled。绑定自己的 Mesh、动画类和 IconTexture。比例由实际模型确定；不要按参考人物推断骨骼、插槽或尺寸。
2. 优先用 `ModActor.RegisterCharacterProfiles(Profiles)` 显式登记，或用 `Core/BP/Characters/BP_CharacterProfileModule` 对接共享宿主。已有菜单时通过 RescanDataAssetCatalog 触发重扫。按对象重复登记与两个对象共用同一 ID 是不同测试。
3. 先看 GetAvailableProfiles，再测 SelectCharacter、GetCharacterSelection 和 UseOriginalCharacter。空卡只能验证登记，不代表能驱动角色。

## 待机与表情

以 `Core/Char_Profile/Idle/BP_CharacterIdleProfile` 配置本角色的动作。若动画实例需要待机表情，给自己的 AnimBP 实现 `Core/BP/Characters/BPI_PBZIdleFace`，接收 BindNativeIdleFace 的 IdleMontage。没有实现时不应要求继承某个角色的动画类。

道具绑定在 BP_PBZ_CharacterIdleManager 的 Framework 分类。用同组的三个字符串输入 Clip、Mesh、Anim，运行时写入管理器实例；不要把私人默认路径保存回框架。Clip 是触发动作完整对象路径，Mesh 和 Anim 是道具的完整对象路径，不是 Windows 文件名。

| 通道 | 编号范围 | 第一组 |
| --- | --- | --- |
| 特殊道具 | 01 | Prop0_01_Clip / Prop0_01_Mesh / Prop0_01_Anim |
| 附件一 | 01–28 | Prop1_01_Clip / Prop1_01_Mesh / Prop1_01_Anim |
| 附件二 | 01–17 | Prop2_01_Clip / Prop2_01_Mesh / Prop2_01_Anim |
| 附件三 | 01–06 | Prop3_01_Clip / Prop3_01_Mesh / Prop3_01_Anim |

示例路径形式：`/Game/MyExtension/Idle/AS_Test.AS_Test`。每一组同时填三个字段；未用组保持空。不同通道允许响应同一动作。原分支的可见时段、挂点和同步逻辑仍需按道具核实，不能只看动作时长。测试播放、打断、换人和回收。

## 武器

使用 `Core/Weapon_Profile/BP_WeaponProfile` 创建外观。ModId 标识扩展条目，TargetWeaponId 标识被替换的原型。用 BP_Weapon_Replace.RegisterWeaponCatalog 对接目录，核对选择、切换、复原和过场代理。验证每个部件的手持与背部插槽。

`Core/Weapon_Profile/Originals` 保留 61 项**原游戏识别数据**，不是 61 件武器模型。共用类别和插槽时不能猜 ID；精确模式由 [武器身份桥](../UE4SS/Mods/PBZWeaponIdentityBridge/Scripts/main.lua) 提供身份快照。新外观不要改写原游戏的装备或伤害。
