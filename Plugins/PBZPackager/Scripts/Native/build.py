"""PBZ full archive, UE 5.7.4. No deployment, no asset edits."""
import json, os, re, subprocess, sys, time, traceback, uuid, msvcrt
from pathlib import Path
HERE=Path(__file__).resolve().parent
PLUGIN=HERE.parents[1]

def read(p):
    return json.loads(p.read_text(encoding="utf-8-sig"))
def write(p,obj):
    p.write_text(json.dumps(obj,ensure_ascii=False,indent=2),encoding="utf8")
def require(ok,msg):
    if not ok: raise RuntimeError(msg)
def managed_chunks(project):
    return any((project.parent/"Content/PBZ_ChunkManager").glob("*.uasset"))

def command(project,engine,shadow,job,pending):
    engine_ini="-ini:Engine:[/Script/Engine.RendererSettings]:r.Substrate=False"
    if managed_chunks(project):
        require((project.parent/"Plugins/PBZChunkManager/PBZChunkManager.uplugin").is_file(),"缺少 PBZChunkManager 插件")
        engine_ini+=",[/Script/Engine.Engine]:AssetManagerClassName=/Script/PBZChunkManager.PBZCookAssetManager"
    opts=" ".join(("-EnablePlugins=PBZPackager","-PBZShaderCompatibility","-nullrhi",
        engine_ini,
        "-ini:Game:[/Script/UnrealEd.ProjectPackagingSettings]:bUseIoStore=True,bUseZenStore=False,bShareMaterialShaderCode=False"))
    return [str(engine/"Build/BatchFiles/RunUAT.bat"),"BuildCookRun",f"-project={project}",
        "-platform=Win64","-clientconfig=Shipping","-build","-skipbuildeditor","-nocompileeditor",
        "-cook","-stage","-package","-pak","-iostore","-compressed","-manifests",
        "-VersionCookedContent",f"-unrealexe={shadow}/Binaries/Win64/UnrealEditor-Cmd.exe",
        "-AdditionalCookerOptions="+opts,"-stagingdirectory="+str(job/"Stage"),
        "-archive","-archivedirectory="+str(pending),"-nop4","-utf8output","-unattended"]
def check_log(log):
    require(re.search(r'PBZ_SHADER_COMPAT active=true buffers=22\b',log),"未确认 22 个兼容缓冲区")
    require(re.search(r'IsUnversioned=false|IsCookFlagSet\(ECookInitializationFlags::Unversioned\) = False',log,re.I),"未确认版本化 Cook")
    require(not re.search('Failed to compile Material|Default Material will be used|PBZ_SHADER_COMPAT refused|IsUnversioned=true',log,re.I),"材质回退或 Cook 配置异常")
def chunks(paks,metadata):
    expected={p.stem.lower() for p in (metadata/"ChunkManifest").glob("pakchunk*.txt")
              if re.fullmatch(r"pakchunk\d+",p.stem,re.I) and p.read_bytes().strip()}
    names={p.stem for p in paks.glob("pakchunk*-Windows.*") if p.suffix in (".pak",".utoc",".ucas")}
    require(expected and expected<={n.lower().split("-")[0] for n in names},"Chunk 清单不完整: "+str(expected))
    for name in names:
        for ext in (".pak",".utoc",".ucas"):
            f=paks/(name+ext)
            require(f.is_file() and f.stat().st_size>0,"缺少容器："+str(f))
    return sorted(names)
def build(project,engine,dest,job,status):
    def run(args,label):
        status(label)
        file=job/(label+".log")
        with file.open("wb") as out:
            code=subprocess.call([str(x) for x in args],stdout=out,stderr=subprocess.STDOUT,
                cwd=project.parent,creationflags=subprocess.CREATE_NO_WINDOW,stdin=subprocess.DEVNULL)
        require(code==0,f"{label} 退出码 {code}，详见 {file}")
        return file.read_text(encoding="utf8",errors="replace")
    v=read(engine/"Build/Build.version")
    require([v[x] for x in ("MajorVersion","MinorVersion","PatchVersion","Changelist")]==[5,7,4,51494982],"引擎与兼容配置不匹配")
    for path in (project,engine,dest):
        require(not re.search(r'[&|<>^%!\r\n"]',str(path)),"请使用不含命令行特殊字符的路径")
    for forbidden in (engine,project.parent/"Content",project.parent/"Plugins",project.parent/"Saved",project.parent/"Intermediate"):
        require(not dest.is_relative_to(forbidden.resolve()),"不能输出到引擎或工程扫描、缓存目录")
    final=dest/job.name
    pending=dest/(job.name+".pending")
    pending.mkdir()
    prep=HERE.parent/"Prepare_PBZ_ShaderEngine.ps1"
    text=run(["powershell.exe","-NoProfile","-NonInteractive","-ExecutionPolicy","RemoteSigned","-File",prep,
              "-EngineRoot",engine,"-ProjectRoot",project.parent],"01-prepare")
    shadow=Path(text.strip().splitlines()[-1].strip())
    require(shadow.is_absolute() and (shadow/"Binaries/Win64/UnrealEditor-Cmd.exe").is_file()
            and (shadow/"Shaders").resolve()!=(engine/"Shaders").resolve(),"隔离 Shader 环境无效")
    args=command(project,engine,shadow,job,pending)
    write(job/"command.json",args)
    started=time.time()-3
    log=run(args,"02-UAT")
    check_log(log)
    if managed_chunks(project):
        require(re.search(r"PBZ_CHUNK_MANAGER assignments=[1-9][0-9]*",log) and "PBZ chunk rule conflict" not in log,"目录分包规则未生效或冲突，停止交付")
    cooked=project.parent/"Saved/Cooked/Windows"
    meta=cooked/project.stem/"Metadata"
    require((meta/"DevelopmentAssetRegistry.bin").stat().st_mtime>=started,"Cook 元数据不是本轮生成")
    require(not next(cooked.rglob("*.ushaderbytecode"),None),"检测到未覆盖的共享 Shader 库")
    content=cooked/project.stem/"Content"
    exports=sorted(p.relative_to(cooked).as_posix() for p in content.rglob("*.uexp"))
    require(exports,"没有项目 Cook 导出文件")
    listing=job/"exports.json"
    write(listing,exports)
    output=job/"shader-layout"
    run([engine/"Binaries/ThirdParty/Python3/Win64/python.exe","-I","-X","utf8",HERE/"verify_inline.py",
         "--profile",PLUGIN/"Resources/profile.json","--engine-root",engine,"--cooked-root",cooked,
         "--project-name",project.stem,"--asset-list",listing,"--output-dir",output],"03-shader")
    report=read(output/"shader-validation.json")
    require(report["success"] and report["exports"]==len(exports) and report["shaders"]>0 and not report["errors"],"Shader 校验未通过")
    paks=pending/"Windows"/project.stem/"Content/Paks"
    names=chunks(paks,meta)
    pak=engine/"Binaries/Win64/UnrealPak.exe"
    for name in names:
        csv=job/(name+".csv")
        run([pak,paks/(name+".pak"),"-Test","-unattended"],"04-test-"+name)
        run([pak,"-ListContainer="+str(paks/(name+".utoc")),"-Csv="+str(csv),"-unattended"],"05-list-"+name)
        require(csv.is_file() and len(csv.read_bytes().splitlines())>1,"IoStore 目录为空："+name)
    pending.rename(final)
    write(job/"result.json",dict(archive=str(final/"Windows"),chunks=names,exports=len(exports),shaders=report["shaders"]))
    return final/"Windows"

def main():
    import tkinter as tk
    from tkinter import filedialog,messagebox
    from concurrent.futures import ThreadPoolExecutor
    root=tk.Tk()
    root.withdraw()
    project,engine=map(lambda x:Path(x).resolve(),sys.argv[1:])
    title="PBZ 版本化打包（材质兼容）"
    target=filedialog.askdirectory(title="选择归档父目录（请勿与其他 Cook 同时运行）",mustexist=True,parent=root)
    if not target:return
    home=project.parent/"Saved/PBZPackagerBuilds"
    home.mkdir(parents=True,exist_ok=True)
    with (home/"native.lock").open("a+b") as lock:
        try:msvcrt.locking(lock.fileno(),msvcrt.LK_NBLCK,1)
        except OSError:
            messagebox.showerror(title,"已有 PBZ 原生打包任务正在运行。"); return
        job=home/(time.strftime("PBZ_%Y%m%d_%H%M%S_")+uuid.uuid4().hex[:6])
        job.mkdir()
        root.title(title)
        state=["准备中"]
        label=tk.Label(root,padx=20,pady=20)
        label.pack()
        root.protocol("WM_DELETE_WINDOW",lambda:root.iconify())
        root.deiconify()
        with ThreadPoolExecutor(1) as pool:
            task=pool.submit(build,project,engine,Path(target).resolve(),job,state.append)
            def poll():
                label.config(text=state[-1]+"\n日志："+str(job))
                if not task.done():
                    root.after(500,poll);return
                try: result=task.result()
                except Exception as exc:
                    (job/"failure.txt").write_text(traceback.format_exc(),encoding="utf8")
                    messagebox.showerror(title,str(exc)+"\n日志："+str(job)+"\n请勿使用 .pending 目录")
                else:messagebox.showinfo(title,"校验完成，未部署游戏：\n"+str(result))
                root.destroy()
            poll()
            root.mainloop()
if __name__=="__main__":main()
