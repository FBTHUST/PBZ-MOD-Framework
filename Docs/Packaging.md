# Windows · PBZ 版本化打包

配置在 [Config/DefaultGame.ini](../Config/DefaultGame.ini) 的 ProjectCustomBuilds。它是 UE 自带的自定义构建项，不要求额外安装打包插件或独立工具。

## 先选择入口

- 只需版本化归档：用下方工程自带项。需要材质兼容和内联 Shader 检查时，另看 [PBZPackager](../Plugins/PBZPackager/README.md)，两者不是同一个入口。
- 本工程开启全量 Cook。打包前禁用 [AkashaEffects](../Plugins/AkashaEffects/README.md) 和 [HuaShira](../Plugins/HuaShira/README.md)，检查运行资产没有指向参考包的硬依赖。清单或容器中若出现这两个插件的内容，停止交付，不能用占位资源覆盖原游戏。

## 如何使用

1. 使用 UE 5.7 打开 [PBZFramework.uproject](../PBZFramework.uproject)。在项目设置的 Packaging → Custom Builds 核对 **PBZ 版本化打包**。这是 Windows 专用项。
2. 在真正构建前审查已保存的工程内容、依赖和分块。bCookAll=True，这是完整归档，不是只打包所选文件夹。项目启用了分块能力，未为用户指定具体 Chunk ID。
3. 获得构建许可后，在平台菜单选择对应的 Windows 自定义构建，按提示选择**工程外**空归档目录。不要选择游戏、源码或仓库目录。输出不自动安装。
4. 构建后检查实际 UAT 参数、Cook 结果、容器清单和包头版本。确认未带入开发资产、原游戏资源或其他工程内容，再单独评估哪些容器适合交付。不得整体覆盖游戏的 global 或基础容器。

## 本项目的参数

```text
-platform={Platform} -clientconfig=Shipping -build -cook -stage -package -pak -iostore -compressed -manifests -VersionCookedContent -unrealexe=UnrealEditor-Cmd.exe -archive -archivedirectory={BrowseForDir}
```

这是自定义构建参数模板，不是可独立执行的命令。保留 UE 的两个占位符；UnrealEditor-Cmd.exe 由当前引擎的 Windows 自动化工具解析，不要写入开发机路径。VersionCookedContent 与关闭共享材质代码是不同设置。不要额外传入无版本化选项。

已通过 UE 实际设置对象读回名称、参数和开关。**本次没有运行 Build、Cook 或打包**，也没有验证游戏材质兼容性。UE4SS 脚本与原生后端不由这一项自动交付。

## 配置卫生

Windows 工程显式禁用 AndroidFileServer，避免编辑器启动时写入本机服务配置。首次打开或升级引擎后请比较配置差异，不能提交自动生成的凭据。重新冷启动已核对本项目配置未变化。
