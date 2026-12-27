"""UE main-thread menu; build and directory dialog run outside the editor."""
from pathlib import Path
import unreal as ue
import subprocess

def path(x):
    return Path(ue.Paths.convert_relative_path_to_full(x))

def launch():
    if ue.EditorLoadingAndSavingUtils.get_dirty_content_packages() or ue.EditorLoadingAndSavingUtils.get_dirty_map_packages():
        ue.EditorDialog.show_message("PBZ", "请先保存修改，再开始打包。", ue.AppMsgType.OK)
        return
    engine=path(ue.Paths.engine_dir())
    project=path(ue.Paths.get_project_file_path())
    worker=Path(__file__).resolve().parents[2]/"Scripts/Native/build.py"
    python=engine/"Binaries/ThirdParty/Python3/Win64/pythonw.exe"
    try:
        if not worker.is_file() or not project.is_file():
            raise RuntimeError("找不到工程或插件脚本")
        subprocess.Popen([str(python),"-I","-B","-X","utf8",str(worker),str(project),str(engine)],
                         cwd=str(project.parent),creationflags=subprocess.CREATE_NO_WINDOW)
        ue.log("PBZ: 独立打包窗口已启动，请勿同时运行其他 Cook。")
    except Exception as exc:
        ue.EditorDialog.show_message("PBZ",str(exc),ue.AppMsgType.OK)

def register():
    menus=ue.ToolMenus.get()
    if not menus:
        return
    menu=menus.extend_menu("LevelEditor.MainMenu.Tools")
    entry=ue.ToolMenuEntry(name="PBZNativeShipping",type=ue.MultiBlockType.MENU_ENTRY)
    entry.set_label("PBZ 版本化打包（材质兼容）")
    entry.set_tool_tip("Windows Shipping · 全部原生 Chunk · 校验通过后归档，不部署")
    entry.set_string_command(ue.ToolMenuStringCommandType.PYTHON,"","import pbz_native_menu; pbz_native_menu.launch()")
    menu.add_menu_entry("PBZPackager",entry)
    menus.refresh_all_widgets()
