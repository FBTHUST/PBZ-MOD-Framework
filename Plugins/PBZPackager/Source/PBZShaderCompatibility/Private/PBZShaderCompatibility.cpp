#include "CoreMinimal.h"
#include "Modules/ModuleManager.h"
#include "Dom/JsonObject.h"
#include "Interfaces/IPluginManager.h"
#include "Misc/CommandLine.h"
#include "Misc/DelayedAutoRegister.h"
#include "Misc/EngineVersion.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "ShaderParameterMetadata.h"

DEFINE_LOG_CATEGORY_STATIC(LogPBZShaderCompatibility, Log, All);

namespace PBZShaderCompatibility
{
using FMetadata = FShaderParametersMetadata;
using FMetadataNode = TLinkedList<FMetadata*>;

// Deliberately process-lifetime storage. Registry entries outlive editor module
// shutdown and original typed metadata still owns its original linked-list node.
// Never destroy the original metadata or copy game layouts onto CPU structures.
struct FStorage
{
    TArray<TUniquePtr<FString>> Strings;
    TArray<FMetadata*> Metadata;
    bool bActive = false;

    const TCHAR* Keep(const FString& Value)
    {
        TUniquePtr<FString>& String = Strings.Add_GetRef(MakeUnique<FString>(Value));
        return **String;
    }
};

static FStorage& Storage()
{
    static FStorage* Instance = new FStorage;
    return *Instance;
}

static void Fail(const FString& Message)
{
    UE_LOG(LogPBZShaderCompatibility, Fatal, TEXT("PBZ_SHADER_COMPAT refused: %s"), *Message);
}

static uint32 Integer(const TSharedPtr<FJsonObject>& Object, const TCHAR* Name)
{
    double Number = 0;
    if (!Object.IsValid() || !Object->TryGetNumberField(Name, Number)
        || !FMath::IsFinite(Number) || Number < 0 || Number > MAX_uint32
        || Number != static_cast<double>(static_cast<uint32>(Number)))
    {
        Fail(FString::Printf(TEXT("Invalid unsigned integer field '%s'."), Name));
    }
    return static_cast<uint32>(Number);
}

static FString String(const TSharedPtr<FJsonObject>& Object, const TCHAR* Name, bool bAllowEmpty = false)
{
    FString Value;
    if (!Object.IsValid() || !Object->TryGetStringField(Name, Value) || (!bAllowEmpty && Value.IsEmpty()))
    {
        Fail(FString::Printf(TEXT("Missing string field '%s'."), Name));
    }
    return Value;
}

static uint32 Hash(const TSharedPtr<FJsonObject>& Object, const TCHAR* Name)
{
    FString Value;
    if (!Object->TryGetStringField(Name, Value))
    {
        return Integer(Object, Name);
    }
    Value.RemoveFromStart(TEXT("0x"), ESearchCase::IgnoreCase);
    if (Value.IsEmpty() || Value.Len() > 8)
    {
        Fail(FString::Printf(TEXT("Invalid hexadecimal hash '%s'."), Name));
    }
    uint32 Result = 0;
    for (TCHAR Character : Value)
    {
        uint32 Digit = 0;
        if (Character >= '0' && Character <= '9') Digit = Character - '0';
        else if (Character >= 'a' && Character <= 'f') Digit = Character - 'a' + 10;
        else if (Character >= 'A' && Character <= 'F') Digit = Character - 'A' + 10;
        else { Fail(FString::Printf(TEXT("Invalid hexadecimal hash '%s'."), Name)); }
        Result = (Result << 4) | Digit;
    }
    return Result;
}

static void ValidateResources(const FMetadata& Metadata, const TSharedPtr<FJsonObject>& Buffer, const TCHAR* Field)
{
    const TArray<TSharedPtr<FJsonValue>>* Expected = nullptr;
    if (!Buffer->TryGetArrayField(Field, Expected)) Fail(TEXT("Missing resource verification array: ") + FString(Field));
    const auto& Actual = Metadata.GetLayout().Resources;
    if (Expected->Num() != Actual.Num())
    {
        Fail(FString::Printf(TEXT("Resource count mismatch %s/%s: actual %d expected %d."),
            Metadata.GetShaderVariableName(), Field, Actual.Num(), Expected->Num()));
    }
    for (int32 Index = 0; Index < Actual.Num(); ++Index)
    {
        const TSharedPtr<FJsonObject> Entry = (*Expected)[Index]->AsObject();
        if (Integer(Entry, TEXT("index")) != static_cast<uint32>(Index)
            || Integer(Entry, TEXT("offset")) != Actual[Index].MemberOffset
            || Integer(Entry, TEXT("type")) != static_cast<uint32>(Actual[Index].MemberType))
        {
            Fail(FString::Printf(TEXT("Resource entry mismatch %s/%s at index %d."),
                Metadata.GetShaderVariableName(), Field, Index));
        }
    }
}

static TArray<FMetadata::FMember> Members(const TSharedPtr<FJsonObject>& Object, const FString& Prefix, uint32 Depth = 0)
{
    if (Depth > 24) Fail(TEXT("Nested metadata exceeds depth limit."));
    const TArray<TSharedPtr<FJsonValue>>* Values = nullptr;
    if (!Object->TryGetArrayField(TEXT("members"), Values)) Fail(Prefix + TEXT(": missing members array."));
    const uint32 OwnerSize = Integer(Object, TEXT("size"));
    TArray<FMetadata::FMember> Result;
    TSet<FString> Names;
    uint32 PreviousOffset = 0;
    for (const TSharedPtr<FJsonValue>& Value : *Values)
    {
        const TSharedPtr<FJsonObject> Member = Value->AsObject();
        const FString Name = String(Member, TEXT("name"));
        if (Names.Contains(Name)) Fail(Prefix + TEXT(": duplicate member ") + Name);
        Names.Add(Name);
        const uint32 Offset = Integer(Member, TEXT("offset"));
        const uint32 Type = Integer(Member, TEXT("type"));
        const uint32 Precision = Integer(Member, TEXT("precision"));
        const uint32 Rows = Integer(Member, TEXT("rows"));
        const uint32 Cols = Integer(Member, TEXT("cols"));
        const uint32 Elements = Integer(Member, TEXT("elements"));
        if (Offset >= OwnerSize || (Result.Num() > 0 && Offset < PreviousOffset)
            || Type <= UBMT_BOOL || Type >= EUniformBufferBaseType_Num
            || Precision > EShaderPrecisionModifier::Invalid)
        {
            Fail(Prefix + TEXT(": invalid or unsorted member ") + Name);
        }
        PreviousOffset = Offset;
        const FMetadata* Nested = nullptr;
        if (Type == UBMT_NESTED_STRUCT || Type == UBMT_INCLUDED_STRUCT)
        {
            const TSharedPtr<FJsonObject>* Child = nullptr;
            if (!Member->TryGetObjectField(TEXT("struct"), Child)) Fail(Prefix + TEXT(": missing nested struct ") + Name);
            const uint32 ChildSize = Integer(*Child, TEXT("size"));
            if (ChildSize > OwnerSize - Offset || Elements != 0) Fail(Prefix + TEXT(": unsupported nested extent/array ") + Name);
            const FString ChildName = Prefix + TEXT("_") + Name;
            const TArray<FMetadata::FMember> ChildMembers = Members(*Child, ChildName, Depth + 1);
            Nested = new FMetadata(FMetadata::EUseCase::ShaderParameterStruct, EUniformBufferBindingFlags::Shader,
                Storage().Keep(ChildName), Storage().Keep(ChildName), nullptr, nullptr,
                "PBZShaderCompatibilityProfile", 1, ChildSize, ChildMembers, true);
            Storage().Metadata.Add(const_cast<FMetadata*>(Nested));
        }
        else if (Type == UBMT_RDG_UNIFORM_BUFFER || Type == UBMT_REFERENCED_STRUCT)
        {
            Fail(Prefix + TEXT(": referenced metadata requires an explicit implementation: ") + Name);
        }
        Result.Emplace(Storage().Keep(Name), Storage().Keep(String(Member, TEXT("shader_type"), true)), 1, Offset,
            static_cast<EUniformBufferBaseType>(Type), static_cast<EShaderPrecisionModifier::Type>(Precision),
            Rows, Cols, Elements, Nested);
    }
    return Result;
}

struct FReplacement
{
    FMetadataNode* Node = nullptr;
    FMetadata* Original = nullptr;
    FMetadata* Proxy = nullptr;
    uint32 SourceSize = 0;
    uint32 SourceHash = 0;
};

static void Activate()
{
    if (Storage().bActive) Fail(TEXT("Activation requested twice."));
    if (!IsRunningCommandlet() || !FParse::Param(FCommandLine::Get(), TEXT("nullrhi")))
    {
        Fail(TEXT("Only explicit -nullrhi commandlets may enable compatibility proxies."));
    }
    FString ProfilePath;
    if (!FParse::Value(FCommandLine::Get(), TEXT("PBZShaderCompatibilityProfile="), ProfilePath))
    {
        TSharedPtr<IPlugin> Plugin = IPluginManager::Get().FindPlugin(TEXT("PBZShaderCompatibility"));
        if (!Plugin.IsValid()) Plugin = IPluginManager::Get().FindPlugin(TEXT("PBZPackager"));
        if (!Plugin.IsValid()) Fail(TEXT("Plugin descriptor not found."));
        ProfilePath = FPaths::Combine(Plugin->GetBaseDir(), TEXT("Resources/profile.json"));
    }
    ProfilePath = FPaths::ConvertRelativePathToFull(ProfilePath);
    FString Text;
    if (!FFileHelper::LoadFileToString(Text, *ProfilePath)) Fail(TEXT("Cannot read profile: ") + ProfilePath);
    TSharedPtr<FJsonObject> Profile;
    if (!FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Profile) || !Profile.IsValid()) Fail(TEXT("Invalid profile JSON."));
    const FEngineVersion& Version = FEngineVersion::Current();
    const FString ActualVersion = FString::Printf(TEXT("%u.%u.%u"), Version.GetMajor(), Version.GetMinor(), Version.GetPatch());
    if (Integer(Profile, TEXT("format")) != 1 || String(Profile, TEXT("engine_version")) != ActualVersion
        || Integer(Profile, TEXT("engine_changelist")) != Version.GetChangelist())
    {
        Fail(FString::Printf(TEXT("Profile/engine version mismatch: actual %s CL %u."), *ActualVersion, Version.GetChangelist()));
    }
    const TArray<TSharedPtr<FJsonValue>>* Buffers = nullptr;
    if (!Profile->TryGetArrayField(TEXT("buffers"), Buffers) || Buffers->IsEmpty()) Fail(TEXT("Profile buffers are empty."));

    TMap<FString, FMetadataNode*> Nodes;
    for (FMetadataNode* Node = FMetadata::GetStructList(); Node; Node = Node->Next())
    {
        FMetadata* Original = **Node;
        if (!Original || !Original->IsLayoutInitialized() || !Original->IsUniformBufferDeclarationInitialized())
        {
            Fail(TEXT("Uniform metadata was not initialized before PreRHIInit."));
        }
        const FString Name(Original->GetShaderVariableName());
        if (Nodes.Contains(Name)) Fail(TEXT("Duplicate registered buffer: ") + Name);
        Nodes.Add(Name, Node);
    }

    TArray<FReplacement> Replacements;
    TSet<FString> RequestedNames;
    for (const TSharedPtr<FJsonValue>& BufferValue : *Buffers)
    {
        const TSharedPtr<FJsonObject> Buffer = BufferValue->AsObject();
        const FString Name = String(Buffer, TEXT("name"));
        if (RequestedNames.Contains(Name)) Fail(TEXT("Duplicate buffer in profile: ") + Name);
        RequestedNames.Add(Name);
        FMetadataNode** Found = Nodes.Find(Name);
        if (!Found) Fail(TEXT("Expected source buffer was not registered: ") + Name);
        FMetadataNode* Node = *Found;
        FMetadata* Original = **Node;
        const uint32 SourceHash = Hash(Buffer, TEXT("ue_hash"));
        const uint32 SourceSize = Integer(Buffer, TEXT("ue_size"));
        if (Original->GetLayout().GetHash() != SourceHash || Original->GetSize() != SourceSize)
        {
            Fail(FString::Printf(TEXT("Source mismatch %s: hash %08x/%08x size %u/%u."), *Name,
                Original->GetLayout().GetHash(), SourceHash, Original->GetSize(), SourceSize));
        }
        ValidateResources(*Original, Buffer, TEXT("ue_resources"));
        const FString Cpp = String(Buffer, TEXT("cpp"));
        const TArray<FMetadata::FMember> NewMembers = Members(Buffer, Cpp);
        FMetadata* Proxy = new FMetadata(FMetadata::EUseCase::UniformBuffer, Original->GetBindingFlags(),
            Storage().Keep(Original->GetLayout().Name), Storage().Keep(Cpp), Storage().Keep(Name),
            Original->GetStaticSlotName() ? Storage().Keep(Original->GetStaticSlotName()) : nullptr,
            "PBZShaderCompatibilityProfile", 1, Integer(Buffer, TEXT("size")), NewMembers, true, nullptr,
            Original->GetUsageFlags());
        Storage().Metadata.Add(Proxy);
        const uint32 ExpectedHash = Hash(Buffer, TEXT("expected_hash"));
        if (Proxy->GetLayout().GetHash() != ExpectedHash)
        {
            Fail(FString::Printf(TEXT("Proxy hash mismatch %s: generated %08x expected %08x."),
                *Name, Proxy->GetLayout().GetHash(), ExpectedHash));
        }
        ValidateResources(*Proxy, Buffer, TEXT("expected_resources"));
        Replacements.Add({Node, Original, Proxy, SourceSize, SourceHash});
    }

    // All proxies are validated before any compiler-facing registry is replaced.
    for (const FReplacement& Replacement : Replacements)
    {
        **Replacement.Node = Replacement.Proxy;
        FMetadata::GetNameStructMap().Add(Replacement.Proxy->GetShaderVariableHashedName(), Replacement.Proxy);
        FMetadata::GetStringStructMap().Add(Replacement.Proxy->GetShaderVariableName(), Replacement.Proxy);
        if (Replacement.Original->GetSize() != Replacement.SourceSize
            || Replacement.Original->GetLayout().GetHash() != Replacement.SourceHash)
        {
            Fail(TEXT("Typed source metadata unexpectedly changed."));
        }
        UE_LOG(LogPBZShaderCompatibility, Display,
            TEXT("PBZ_SHADER_COMPAT buffer=%s source_hash=%08x target_hash=%08x source_size=%u target_size=%u resources=%d typed_original_preserved=true"),
            Replacement.Proxy->GetShaderVariableName(), Replacement.SourceHash, Replacement.Proxy->GetLayout().GetHash(),
            Replacement.SourceSize, Replacement.Proxy->GetSize(), Replacement.Proxy->GetLayout().Resources.Num());
    }
    Storage().bActive = true;
    UE_LOG(LogPBZShaderCompatibility, Display, TEXT("PBZ_SHADER_COMPAT active=true buffers=%d registered=%d profile=%s game_sha256=%s"),
        Replacements.Num(), Nodes.Num(), *ProfilePath, *String(Profile, TEXT("game_sha256")));
}
}

class FPBZShaderCompatibilityModule final : public IModuleInterface
{
public:
    virtual void StartupModule() override
    {
        if (!FParse::Param(FCommandLine::Get(), TEXT("PBZShaderCompatibility"))) return;
        if (!IsRunningCommandlet() || !FParse::Param(FCommandLine::Get(), TEXT("nullrhi")))
        {
            PBZShaderCompatibility::Fail(TEXT("-PBZShaderCompatibility requires a commandlet and -nullrhi."));
        }
        FDelayedAutoRegisterHelper(EDelayedRegisterRunPhase::PreRHIInit, [] { PBZShaderCompatibility::Activate(); });
    }
};

IMPLEMENT_MODULE(FPBZShaderCompatibilityModule, PBZShaderCompatibility)
