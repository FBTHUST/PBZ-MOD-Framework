# 框架结构

[首页](../README.md) · [扩展协议](Extensions.md) · [运行时](Runtime.md)

以下 UE 相对路径以 `/Game/Mods/PBZCharacterTemplate` 为根。核心类型在 [Core](../Content/Mods/PBZCharacterTemplate/Core)。

## 谁负责什么

- `ModActor` 是主入口。主实例通过 EnsureModUIController 建立菜单控制器。过场 Worker 不应重复建菜单或扫描目录。
- `Core/BP/UI/BP_ModUIController` 负责目录、选择、存档与菜单生命周期。刷新入口区分首次缓存和主动重扫。不要用一次性空数组覆盖手动登记。
- `Core/UI/Widgets/WBP_ModManagerRoot` 负责呈现。WBP_ModEntry 渲染条目，WBP_ModKeyGlyph 绘制键位，BP_ModUIModalInput 管输入。检查 Esc 时要从模态输入代理验证，不能只测试关闭菜单函数。
- `Core/BP/UI/Persistence/BP_PBZ_ModSettingsSave` 是设置存档类。新功能对旧档应提供可恢复的缺省值。不要改变既有键码含义。
- 角色切换、过场、待机和武器代理分别管理自己的对象。执行退出路径时只恢复自身修改的标志和组件。

## 武器与渲染

武器外观的部件由 FWeaponReplacementPart 描述，附加显示层使用 FWeaponVisualLayer。副手握持由 BFL_PBZ_OffhandGrip 与 BP_WeaponSocketAdapter 协作，不能把武器外观当作命中逻辑。专属网格判断不预填成品资源。设置页的渲染参数与设置存档、BP_EFCharacterLighting、BPC_AdditionalRenderLayers 配套迁移；材质与角色资源由扩展提供。

## 图鉴与搜索

[Core/UI/Search](../Content/Mods/PBZCharacterTemplate/Core/UI/Search) 的 DA_ArchiveFilters_Characters、Weapons、Voice 分别绑定根控件的 FindCharactersDA、FindWeaponsDA、FindVoiceDA。默认 Groups 提供来源分组和 custom 标签，Cards 为空，故未出现自定义筛选项是正常的。

1. 给自有卡片设置稳定 EntryId。角色使用 CharacterId，武器外观使用 ModId，语音使用 VoiceId。原角色、恢复原声在各自页用 @original。
2. 在对应 DA 的 Cards 追加一行。例如 CardId = ExampleExtension，Tags = [custom]，Aliases = 示例 Demo。标签用 Groups → Options 中的 TagId；中英显示名分开写，不占用 @ 开头的内部标记。搜索别名来自 Aliases，不是标签显示名。
3. 有卡使用后才显示对应标签。组内多选取并集，组间与关键词、启用状态和武器分类取交集。三页分别保留关键词，关闭重开清空，不写存档。角色和语音使用浮层状态项；武器使用分类栏。浏览焦点不等于启用状态。
4. 角色、武器、语音分别按 6、8、5 列布局。武器角标按原型分类。专属角标图改为几何图案。VoiceClipIndex 默认空，添加语音时按实际录音刷新，不要直接把池长度当作条数。

## 动态公告

[Core/UI/Notice](../Content/Mods/PBZCharacterTemplate/Core/UI/Notice) 下三个 DA_ModNotice_* 分别负责发布须知、更新、关于。每页一条中英示例。使用 UseEntries → Entries → ContentBlocks 配置正文、图片与链接。新增时分配全局唯一且不复用的 EntryId，检查两种语言的标题、横幅和段落。海报、外链和联系方式由发布者自行配置；默认不带宣传图。横幅羽化参数见 MI_Notice_1220。

- MarkNew 和 Revision 控制单条 NEW。Updates 的 NoticeVersion 控制整期弹窗；关闭不等于确认。二者都不是整包版本。
- 外链留空时不要伪造下载地址。需要复制时用 Link 类型，URL 填 copy: 加可公开的短文本，不用标题承载。原生依赖与失败行为见 [运行时](Runtime.md)。

通用图标留在 Core/UI 与 PBZ_UI；相机焦点材质见 [UI_Material](../Content/Mods/UI_Material)。工具轮盘还读取 UE4SS 侧的 PNG，改变图标时需同步核对两个消费者。

## 可选渲染输入

`Core/BP/Render` 下提供 MPC_FrameworkRender 和 MPC_FrameworkLocalLights，前者包含头部基向量、角色根和天气参数，后者含 8 个局部灯槽。它们是参数契约，不含角色着色器。由扩展材质自行读取。

| 接收对象 | 可选输入 |
| --- | --- |
| ModActor | CharacterPostProcessMaterial |
| BP_EFEnvironmentProbe | ProbeBlendMaterial、ProbeIntegrateMaterial |
| BPC_AdditionalRenderLayers | SectionMaskMaterial |
| BP_WeaponReplacementInstance | IdleBurstMesh |
| BP_Weapon_Replace | SequenceVariantId |

不给这些输入就不能期待对应专属视觉效果。不要把某张卡的外观回填为公共默认值。

天气读取流程：宿主本机 Pawn → [Weather.lua](../UE4SS/Mods/PBZAssist/Scripts/Utility/Weather.lua) → 同主 BP_PBZWeatherSource → BPF_ModKit.TryReadPBZCharacterWeather。扩展也可以自己提供该组件并负责 Initialized、Raining、Wet、Snow。桥接不抢占已有组件，丢失来源时只撤销自己写入的有效状态。[天气交接入口](../Plugins/AkashaEffects/README.md)列出了对应类、诊断函数和材质参数。仓库内的 AkashaEffects 只供编辑器编译参考，不是运行时天气源。
