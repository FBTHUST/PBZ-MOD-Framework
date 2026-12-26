# UE4SS 与语音桥

[首页](../README.md) · [扩展接入](Extensions.md)

每个脚本模块保持 `UE4SS/Mods/<模块>/Scripts/main.lua` 的相对布局。这里没有 UE4SS 发行版、全局 mods.txt、自动启用标志或本地播放器。不要覆盖他人的运行目录。先确认宿主游戏版本、UE4SS API、UEHelpers 和本机控制器，再逐个启用。UE 资产登记与脚本启用互不替代。

| 模块 | 工作范围 |
| --- | --- |
| [PBZAssist](../UE4SS/Mods/PBZAssist/Scripts/main.lua) | 本机辅助、工具轮盘、相机、回溯、媒体面板与天气 |
| [PBZWeaponIdentityBridge](../UE4SS/Mods/PBZWeaponIdentityBridge/Scripts/main.lua) | 读取宿主身份，校验持有者和插槽，再提交 SetWeaponIdentitySnapshot |
| [PBZAudioEventBridge](../UE4SS/Mods/PBZAudioEventBridge/Scripts/main.lua) | 校验明确登记的语音包，选择角色语音，处理事件及播放请求 |
| [PBZRuntimeBridge](../UE4SS/Mods/PBZRuntimeBridge/Scripts/main.lua) | 同一游戏线程调度器管理飞刀、幻影和召唤物；默认不注册回调。 |

## PBZRuntimeBridge

在 [Bindings.lua](../UE4SS/Mods/PBZRuntimeBridge/Scripts/Bindings.lua) 填写自有资源的完整对象路径，再在 [Manifest.lua](../UE4SS/Mods/PBZRuntimeBridge/Scripts/Manifest.lua) 中仅将需要的功能设为 `enabled=true`。UE 端的 [RuntimeBridge](../Content/Mods/PBZCharacterTemplate/Core/BP/RuntimeBridge) 组件与脚本通过协议版本和成员名配对。不要同时运行旧版独立脚本。

| 功能 ID | 宿主成员 | 扩展配置 |
| --- | --- | --- |
| DaggerFlight | PBZProjectileManager | projectile 的 id、da、mesh、material。自建 BP_PBZ_ProjectileRule 实例并绑定 FlightRule，ModKey 与 id 一致，TargetKey 对应原武器。 |
| PhantomBody | PBZPhantomManager | 复用已选角色的网格和动画类，分身独立供姿。sectionMask 可选；手持代理识别沿用 projectile.mesh。 |
| SummonVisuals | PBZSummonManager | sword 提供 id、da、mesh 和 overrides（按自有网格提供 half、center 等尺寸），hammer 提供 id、mesh。不要直接复用别的外观尺寸。 |

更换世界时丢弃旧引用。组件就绪数不代表某一次外观操作已生效。无扩展时保留空表；原版类和事件路径仅用于宿主识别。

## 语音最小契约

默认 [VoicePacks/index.lua](../UE4SS/Mods/PBZAudioEventBridge/Scripts/VoicePacks/index.lua) 为空，入口在加载 UEHelpers、启动播放器及注册事件之前退出。实际包应在自己的安装副本中登记。索引只加载可信、已审核的 Lua 数据表，不要将来源不明的脚本当配置执行。

下面四个返回值分别保存为四个文件，是一个**不含音频的路由示例**。基准目录为 `PBZAudioEventBridge/Scripts/`。

```lua
-- VoicePacks/index.lua
return {version=2, enabled={"Demo"}, adapter="Demo"}
```
```lua
-- VoicePacks/Demo/profile.lua
return {id="Demo", cueRoot="/Game/Demo/", cuePrefix="SC_", wavePrefix="SW_"}
```
```lua
-- VoicePacks/Demo/routes.lua
return {Attack="/Game/Demo/SC_Attack.SC_Attack"}
```
```lua
-- VoicePacks/Demo/manifest.lua
return {["/Game/Demo/SC_Attack.SC_Attack"]={{key="Attack01",seconds=0.5}}}
```

在 UE 端另建 BP_PBZ_VoiceProfile 实例，保证 VoiceId 与 Demo 一致，按自己的资源填写音池。adapter 必须在 enabled 中。额外待机语音、特效索引默认空；接入通知时由适配器提供 idleNotify 完整函数路径。不能由示例推断播放器或语音资产已经就绪。

先检查 [VoiceRegistry.lua](../UE4SS/Mods/PBZAudioEventBridge/Scripts/Core/VoiceRegistry.lua) 的校验，再检查 [Resolve.lua](../UE4SS/Mods/PBZAudioEventBridge/Scripts/Core/Resolve.lua)。本例中 Attack 解析为 Attack01；未知身份或缺失路由返回 nil。诊断时分开查看目录登记、玩家归属、触发、播放请求、设备回执和听感。

## 切图与身份

三个入口独立监听 LoadMap。切图前暂停并丢弃旧对象，切图后重新获取；同图重载也算新世界。延迟执行时核对 Life.epoch。天气、相机、第一人称武器投影和回溯只管理自身引用；回溯可通过 isIdleWeaponPath 适配自有道具路径。不要在新世界恢复已经销毁的组件。

武器身份桥分别读取主武器和杀气武器。快照丢失后重新验证；非空快照需要稳定观测，空快照立即恢复。原武器标识和宿主类名只用于识别，并不包含原游戏模型。用切换主武器、收刀、切图和重挂对照验收，不将脚本离线检查当作实机通过。

## 公告复制和整包更新

- [NoticeCopy](../UE4SS/Mods/PBZAssist/Scripts/NoticeCopy.lua) 由 MediaPanel 调用。需要 PBZNoticeCopy.dll；未安装时不可把复制请求当作已复制。
- [UpdateBridge](../UE4SS/Mods/PBZAssist/Scripts/UpdateBridge.lua) 通过本地文件与兼容播放器交换状态和请求；[UpdatePanel](../UE4SS/Mods/PBZAssist/Scripts/UpdatePanel.lua) 负责显示。未接入时无有效状态。脚本本身不下载整包，不附带发布者的清单、下载地址或自动更新服务。
- 整包按 build 比较，和公告、框架修订号无关。先准备本地版本并验证下载渠道，获发布授权后再更新自己的远端清单。发布框架源码不会替玩家开启更新提醒。

## 可选后端

- 外播、选曲依赖相容的外部播放器；PBZVoiceBootstrap.dll 与 PBZHurtScope.dll 不随仓库分发。没有后端时请保留空语音索引。默认曲名为 DefaultTrack，不附音乐。
- 摄影保存依赖 PBZFilm11.dll。未提供后端时，快门在处理旧照片之前退出。相机、轮盘和 LUT 是独立模块；InkView 是色阶预览，不是游戏截图。
- 原生后端不是 UE 工程打开和菜单审查的前置条件。不要把任意同名二进制文件放进脚本目录。
