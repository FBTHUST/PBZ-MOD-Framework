# PBZ Packager · 材质兼容归档

这是可选的 **Win64 编辑器源码插件**。普通版本化归档用 [工程自带入口](../../Docs/Packaging.md)，不需要启用此插件。

## 启用工具菜单

1. 使用 **UE 5.7.4，CL 51494982** 和匹配的 C++ 工具链，为编辑器编译 PBZShaderCompatibility 模块。仓库不附 DLL。在纯蓝图工程中需要先准备可编译插件的宿主或匹配的预编译模块。
2. 启用 Python Editor Script Plugin 和 PBZ Packager，重启编辑器。保存修改后打开 **工具 → PBZ 版本化打包（材质兼容）**。找不到入口时检查 [菜单注册](Content/Python/pbz_native_menu.py) 和编辑器模块是否已加载。
3. 核对 Windows Shipping、生成 Chunk、IoStore 开启、ZenStore 和共享材质着色器代码关闭。仅当 `Content/PBZ_ChunkManager/` 下有直接存放的配置资产时，需要另备 PBZChunkManager；本仓库不附该插件。
4. 选择工程外的空目录，不要同时运行其他 Cook。首次运行会在项目所在盘根目录建立 `PBZShaderCache`，需要可用的引擎 Python、Tk、Windows PowerShell、robocopy、目录联接支持和足够空间。

## 入口与结果

[build.py](Scripts/Native/build.py) 通过 [准备脚本](Scripts/Prepare_PBZ_ShaderEngine.ps1) 隔离着色器目录，调用 RunUAT 执行版本化完整归档，不是单个 MOD 的一键安装。使用匹配的 [编译配置](Resources/profile.json) 与 [参考表](Resources/reference-buffers.json)，不要单独替换其中一个。游戏更新后须重新核对配置。

[内联检查](Scripts/Native/verify_inline.py) 面向工程 Content 的导出，不代表所有插件或引擎着色器都已验证。在 `Saved/PBZPackagerBuilds/<任务>/` 查看分步日志、`shader-layout/shader-validation.json` 和 `result.json`。只使用成功归档的 Windows 目录；不要发布 .pending 或直接覆盖游戏基础容器。
