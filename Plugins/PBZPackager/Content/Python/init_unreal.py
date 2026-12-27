import unreal as _pbz_ue
if "-run=" not in _pbz_ue.SystemLibrary.get_command_line().lower():
    import pbz_native_menu
    pbz_native_menu.register()
