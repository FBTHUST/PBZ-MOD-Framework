using UnrealBuildTool;

public class PBZShaderCompatibility : ModuleRules
{
    public PBZShaderCompatibility(ReadOnlyTargetRules Target) : base(Target)
    {
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PrivateDependencyModuleNames.AddRange(new string[]
        {
            "Core", "CoreUObject", "RenderCore", "RHI", "Json", "Projects"
        });
    }
}
