# PBZ MOD Framework

[简体中文](README.md)　·　**English**　｜　[Contributing](CONTRIBUTING.md)　·　[Issues](https://github.com/FBTHUST/PBZ-MOD-Framework/issues)　·　[Commit history](https://github.com/FBTHUST/PBZ-MOD-Framework/commits/main/)

**Build Phantom Blade Zero mods with Unreal Engine 5.7 and UE4SS.** The framework gives mod authors and technical artists a shared in-game menu, searchable catalogs and a way to switch back to the original character or weapon. Your extension supplies the assets and profiles. You don't need to build a separate manager for each content pack.

> **Looking for the playable mod?** Visit [PBZ ModCenter](https://github.com/FBTHUST/PBZ-ModCenter) for versions and download links. This repository is a development project. Do not extract it into the game directory.

## Try a character extension

**Explore the Blueprints.** Open [PBZFramework.uproject](PBZFramework.uproject) in UE 5.7 and navigate to `/Game/Mods/PBZCharacterTemplate/ModActor`. The [Content/Mods](Content/Mods) directory already maps to `/Game/Mods`. You don't need a game installation, UE4SS or a build of the optional plugins to inspect the Blueprints.

**Open the menu.** The default Entry level is empty. Place one [ModActor](Content/Mods/PBZCharacterTemplate/ModActor.uasset) in a writable test level and start Play In Editor with a local controller and Pawn. Try `/` or numpad divide. If the host doesn't forward the input, check the menu controller and call `OpenMenu` in your test setup.

1. In your own namespace, such as `/Game/MyExtension`, create a Data Asset of type [BP_CharacterProfile](Content/Mods/PBZCharacterTemplate/Core/Char_Profile/BP_CharacterProfile.uasset). Choose a unique `CharacterId`, set `ProfileEnabled` to true and assign your mesh, animation class and icon.
2. Call `ModActor.RegisterCharacterProfiles(Profiles)`. If the menu is already open, refresh with `RescanDataAssetCatalog`. Inspect `GetAvailableProfiles`: registering the same object twice should give you one entry.
3. Check `SelectCharacter`, inspect `GetCharacterSelection`, then restore the original with `UseOriginalCharacter`. A visible entry proves registration, not that the mesh or animations work.

Empty character, weapon skin and voice catalogs are expected before registration. The 61 original weapon records identify equipment; they are not weapon models.

## Find the right entry point

| Task | Start here | What to check |
| --- | --- | --- |
| Add idle animations, facial expressions or props | [Extension guide](Docs/Extensions.md) | Verify attachment points, interruptions and cleanup on character changes. |
| Replace a weapon's appearance | [Weapon profile](Content/Mods/PBZCharacterTemplate/Core/Weapon_Profile/BP_WeaponProfile.uasset) · [Identity bridge](UE4SS/Mods/PBZWeaponIdentityBridge/Scripts/main.lua) | `ModId` identifies the skin. `TargetWeaponId` identifies the original weapon. Keep damage logic separate. |
| Route a voice event | [Minimal example](Docs/Runtime.md) · [Voice index](UE4SS/Mods/PBZAudioEventBridge/Scripts/VoicePacks/index.lua) | The empty index exits before playback. The example includes neither recordings nor a player. |
| Customize menus or bilingual notices | [Architecture](Docs/Architecture.md) · [Menu controller](Content/Mods/PBZCharacterTemplate/Core/BP/UI/BP_ModUIController.uasset) | Search, selection, activation and visible changes are separate states. |
| Extend the camera, rewind or tool wheel | [PBZAssist](UE4SS/Mods/PBZAssist/Scripts/main.lua) | Photo saving requires a backend. Discard stale references after map changes. |
| Add projectile, phantom or summon visuals | [Bindings](UE4SS/Mods/PBZRuntimeBridge/Scripts/Bindings.lua) · [Feature switches](UE4SS/Mods/PBZRuntimeBridge/Scripts/Manifest.lua) | Bind your assets first, then enable only the features you use. |

Blueprints manage registration and presentation. The [UE4SS scripts](UE4SS/Mods) interact with the game and are not compiled into the UE project. The host game, UE4SS, native audio player and photo-saving backend are separate dependencies. The detailed guides under [Docs](Docs) are in Chinese.

## Optional UE plugins

All three plugins are disabled by default. The standard [Windows versioned archive](Docs/Packaging.md) does not require PBZPackager.

| Plugin | Purpose |
| --- | --- |
| [AkashaEffects](Plugins/AkashaEffects/README.md) | Compile-time weather reference. Follow data from the Pawn through Lua and the Blueprint proxy to material parameters. |
| [HuaShira](Plugins/HuaShira/README.md) | Reference meshes, character parts and skeletons for alignment, not an installable skin. |
| [PBZPackager](Plugins/PBZPackager/README.md) | Win64 editor plugin source for versioned archives and inline shader checks. Requires UE 5.7.4 CL 51494982. |

Disable both reference plugins before packaging and inspect the container list for conflicting game assets. [Validation notes](Docs/Validation.md) distinguish historical editor and headless tests from cooking, deployment and in-game behavior.

## Example and feedback

The [PBZ mod package](https://github.com/FBTHUST/PBZ-ModCenter) combines character switching, weapon skins, voice packs and photo mode. Find the playable package on [ModBox](https://www.wclbox.com/games/212/modSearchItem/1328087), [PlayerPower](https://www.wanjiadongli.com/mods/358857) or [Nexus Mods](https://www.nexusmods.com/phantombladezero/mods/2100).

[Report an issue](https://github.com/FBTHUST/PBZ-MOD-Framework/issues/new) with versions, a minimal reproduction and sanitized logs. If you build an extension, we'd also like to hear which interfaces you used and what compatibility problems you encountered. See [Contributing](CONTRIBUTING.md) for examples.

## License

[Listed framework source files](THIRD_PARTY_NOTICES.md) are licensed under [MPL 2.0](LICENSE). You may charge for distribution. When distributing a modified version, make the corresponding covered source available to recipients under the MPL. Independent extensions containing no covered code may remain proprietary. This grant excludes Blueprints, game assets and third-party content.
