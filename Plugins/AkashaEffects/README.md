# 天气交接 · AkashaEffects

**只想接入雨、湿、雪？从 [Weather.lua](../../UE4SS/Mods/PBZAssist/Scripts/Utility/Weather.lua) 和 [BP_PBZWeatherSource](../../Content/Mods/PBZCharacterTemplate/Core/BP/Render/BP_PBZWeatherSource.uasset) 开始，不必启用本插件。**

本目录只有 [CharacterWeatherComponent](Content/UltraDynamicSkyExtends/CharacterWeatherComponent.uasset) 的编译参考蓝图。它不是天气系统，不能模拟天气，也不能覆盖游戏的同名包。只有编辑依赖该类型的蓝图时才需要启用它。归档前禁用，并检查容器中没有 `/AkashaEffects/` 对应资源。

## 交接顺序

1. **找宿主。** [PBZAssist/main.lua](../../UE4SS/Mods/PBZAssist/Scripts/main.lua) 创建并调用 `pollWeather`。桥只读单机、本地控制、有权限的玩家 Pawn，要求总开关开启。原始类路径是 `/AkashaEffects/UltraDynamicSkyExtends/CharacterWeatherComponent.CharacterWeatherComponent_C`。来源必须已初始化且属于同一 Pawn。
2. **交给框架。** Weather.lua 将三个有限数值写到该 Pawn 的 `/Game/Mods/PBZCharacterTemplate/Core/BP/Render/BP_PBZWeatherSource`。写入前先置 `Initialized=false`，全部写完再置 true。这里传原始数值，不要提前归一化。
3. **读取和显示。** [ModActor](../../Content/Mods/PBZCharacterTemplate/ModActor.uasset) 的 `RefreshEFWeatherBridge` 对应 [BPF_ModKit](../../Content/Mods/PBZCharacterTemplate/Core/BP/Func/BPF_ModKit.uasset) 的 `UpdateEFWeatherFromPawn`。从 `TryReadPBZCharacterWeather` 排查读取，随后看 `NormalizeEFWeather` 和 `WriteEFWeather`。材质读取 [MPC_FrameworkRender](../../Content/Mods/PBZCharacterTemplate/Core/BP/Render/MPC_FrameworkRender.uasset)。

| 代理字段 | 原始值 → 归一值 | 材质参数 |
| --- | --- | --- |
| `Raining` | `RawRain` → `Rain01` | `Weather_RainAmount` |
| `Wet` | `RawWet` → `Wet01` | `Weather_Wetness` |
| `Snow` | `RawSnow` → `Snow01` | `Weather_SnowAmount` |

## 接自己的天气源

在 Lua 接管前，为本机 Pawn 提供唯一的 BP_PBZWeatherSource，按上面的顺序写入；失效时将自己的 Initialized 置为 false。桥发现已有组件会让出写入权，不会替扩展更新。换图或换 Pawn 时重新取得对象，不沿用旧引用。不要向游戏的原始组件回写，也不要再增加一个 MPC 写入者。

排查时先调用 `ModActor.GetEFWeatherDiagnostics`：源无效，查同主、总开关和 Initialized；原始值对而归一值不对，查 Gain；归一值正确但看不出变化，查材质是否读取同一个 MPC。浸水和水面高度不是这三个输入能提供的数据。
