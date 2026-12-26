-- Cosmetic rules only. Bind real DAs and mesh paths, never a global asset swap.
local function asset(p) return p..'.'..p:match('[^/]+$') end
local fx='/PBZVFXPack/VFX/BattleFX/'
local hero='/PBZCombatAsset/ActorData/Players/Hun/'
local w='ZiMingJian'
local z={
 target=w,
 weapon=asset(hero..'Weapon/ZiMingJian/BP_Weapon_Hun_ZiMingJian')..'_C',
 projectiles={},
 tree={},
}
local sword=asset(fx..'ZuoShang/NS_ZuoShang_WeaponEmitter_001C')
for _,role in ipairs({'Aim','Shoot'})do
 z.projectiles[asset(hero..'Bullets/BP_Hun_ZIMingJian_FlyingSword_'..role)..'_C']={asset=sword,role=role}
end
local f1='Hun_ZiMing_EXE_F_01_Montage'
local f2='Hun_ZiMing_EXE_F_02_Montage'
z.tree[sword]={role='Grip',anchor='source',socket='Root',motions={[f1]=true,[f2]=true}}
z.tree[asset(fx..'ZuoShang/NS_ZuoShang_PhantomSword_101')]={role='Left',anchor='body',socket='weapon_l',motions={[f2]=true}}
local burst=asset(fx..'Weapon/ZiMing/NS_Weapon_ZiMing_C_001')
local left=asset(fx..'ZuoShang/NS_ZuoShang_PhantomSword_101')
z.finishAsset=burst
z.finishEmitter='PE_Tip_GPU001_0'
z.tree[burst]={role='Array',anchor='tree',parent='SceneRoot',socket='None',motions={Hun_ZiMing_Unique_Skill_Montage=true}}
local function tip(emitter,idx,h,center)
 return {emitter=emitter,mesh=asset(fx..'ZuoShang/Assets/SM_FX_PhantomSword_'..idx),half=h,center=center}
end
z.renderers={
 [sword]={tip('PE_Tip_CPU_0','001',60.36739,16.65176)},
 [burst]={tip('PE_Tip_GPU001_0','001',60.36739,16.65176),tip('PE_Tip_GPU_0','001',60.36739,16.65176)},
 [left]={tip('Minimal009_5','002',43.605476,40.249664),tip('Minimal016_3','003',106.85997,63.547657)}
}
-- FXColor: linear RGB ratios, relative to the native HDR peak; false = fully native FX colors.
-- FXOverrides: independently set a group to {R,G,B}, false = native, omitted = inherit FXColor.
-- A46: Kick, Decal, Impact, Aura plus Body, Edge, Trail, CoreTrail, Slash, Ring, Glow, Spark, Mist, Refraction, Charge, Debris.
-- CoreTrail and Slash also inherit Trail unless given their own entry.
-- Weapon-attached layers use the verified source component.
local buff=asset(fx..'Weapon/ZiMing/NS_Weapon_ZiMing_SummonBuff_301')
local cuts={}
z.extra={[buff]={role='Charge',socket='BuJuEnhanceBuff',ownerWeapon=true}}
for i=1,3 do
 cuts[i]=asset(fx..'ZuoShang/NS_ZuoShang_BladeTrail_00'..i)
 z.extra[cuts[i]]={role='Slash'..i,socket='TrailStart2'}
end

-- A46. Explicit data only. The local action chain decides *whether* the effect belongs
-- to this cast. The selected target DA decides *which* object supplies its geometry.
z.stab=asset(fx..'ZuoShang/NS_ZuoShang_Stap_101')
z.wave=asset(fx..'ZuoShang/NS_ZuoShang_SwordEmitter_005')
z.coreTemplate=asset('/PBZVFXPack/VFX/A_Materials/Common/Clip_001/MI_FX_C1_Spark_009_T')
z.links,z.route,z.colors={},{},{}
local function linked(target,nativeClass,projectile,sys,label,emitter,shape,mat,half,center)
 local q={target=target:lower(),native=nativeClass:lower(),class=projectile,asset=sys,role=label,
  emitter=emitter,mesh=shape,material=mat,half=half,center=center,axis='Z',index=0}
 z.links[sys]=q;z.projectiles[projectile]=q
end
local jin=asset(hero..'ShaqiWeapon/JinGua/BP_ShaqiWeapon_JinGua')..'_C'
z.standbyClass=asset(hero..'Bullets/BP_ZiMingJian_FlyingHammer')..'_C'
linked('JinGua',jin,'/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer.BP_ZiMingJian_FlyingHammer_C','/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_WeaponEmitter_006.NS_ZuoShang_WeaponEmitter_006','DB.JinGua.Normal','PE_Tip_CPU_0','/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_003_Hammer.SM_FX_ZuoShang_Weapon_003_Hammer','/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_004.MI_FX_C2_ZuoShang_Weapon_004',152.99142,57.913944)
linked('JinGua',jin,'/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer_Enhanced.BP_ZiMingJian_FlyingHammer_Enhanced_C','/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_ZiMing_WeaponEmitter_101.NS_ZiMing_WeaponEmitter_101','DB.JinGua.Enhanced','PE_Tip_CPU_0','/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_003_Hammer.SM_FX_ZuoShang_Weapon_003_Hammer','/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_004.MI_FX_C2_ZuoShang_Weapon_004',152.99142,57.913944)

-- A material ID here is the FULL checked package + object, not a global find by leaf.
local catalog={}
local function addMaterial(i,p,fields)catalog[i]={path=asset(p),fields=fields} end
local function row(em,alias,slot,i,part,source,geo,attrs)
 return {em=em,alias=alias,slot=slot,mat=catalog[i],part=part,source=source,
         geometry=geo and geo[1],geometries=geo,bindings=attrs}
end
addMaterial(1,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_001_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(2,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_008_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(3,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Smoke_004_FT',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(4,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Smoke_003_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(5,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Debris_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(6,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(7,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Halo_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(8,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_003_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(9,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_002_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(10,'/PBZVFXPack/VFX/A_Materials/Common/Clip_001/MI_FX_C1_BlankWhite_001_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(11,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_004_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(12,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Muzzle_002_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(13,'/PBZVFXPack/VFX/A_Materials/Common/Clip_001/MI_FX_C1_Spark_002_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(14,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Dust_002_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(15,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Fire_003_T',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(16,'/PBZVFXPack/VFX/A_Materials/Common/Refraction_001/MI_FX_R1_Tile_001_O',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(17,'/PBZVFXPack/VFX/A_Materials/Common/Refraction_001/MI_FX_R1_Sphere_002_C',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(18,'/PBZVFXPack/VFX/BattleFX/HuaShan/Assets/MI_FX_B1_Airflow_103_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(19,'/PBZVFXPack/VFX/BattleFX/HuaShan/Assets/MI_FX_B1_Airflow_101_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(20,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_002_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(21,'/PBZVFXPack/VFX/BattleFX/HuaShan/Assets/MI_FX_B1_Trail_101_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(22,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Spark_002_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(23,'/PBZVFXPack/VFX/BattleFX/Vessel/Assets/MI_FX_B1_Trail_101_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(24,'/PBZVFXPack/VFX/BattleFX/LeiDang/Assets/MI_FX_R1_Twist_105_F',{'Color','Main_Color_1','Main_Color_2'})
addMaterial(25,'/PBZVFXPack/VFX/BattleFX/LeiDang/Assets/MI_FX_R1_Twist_106_F',{'Color','Main_Color_1','Main_Color_2'})
addMaterial(26,'/PBZVFXPack/VFX/A_Materials/Common/DecalUnlit_Blend_001/MI_FX_DB1_Fire_001_T',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(27,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_003_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(28,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Fire_002_T',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(29,'/PBZVFXPack/VFX/A_Materials/Common/AddMV_001/MI_FX_MVA1_Fire_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(30,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Fire_001_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(31,'/PBZVFXPack/VFX/BattleFX/WanJun/Asset/MI_FX_R1_WanJun_Ref__205_B',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(32,'/PBZVFXPack/VFX/A_Materials/Common/Clip_002/MI_FX_C2_Stone_001_B',{'ColorTint','EdgeColor','Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(33,'/PBZVFXPack/VFX/A_Materials/Common/Clip_002/MI_FX_C2_Mud_101_T',{'ColorTint','Main_Color'})
addMaterial(34,'/PBZVFXPack/VFX/A_Materials/Common/Blend_002/MI_FX_B2_Smoke_001_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(35,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Glow_006_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(36,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_007_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(37,'/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/Assets/MI_FX_B1_Noise_101_FMT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(38,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_BlankWhite_001_FT',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(39,'/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/Assets/MI_FX_A1_Noise_101_FMT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(40,'/PBZVFXPack/VFX/BattleFX/MuXiaoKui/Asset/MI_FX_MuXiaoKui_RefSphere_201',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(41,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_003b',{'Main_Color','ColorTint','Main_Color_1','Main_Color_2','EdgeColor'})
addMaterial(42,'/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/Assets/M_FX_ZiMing_Sword_003',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(43,'/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/Assets/MI_FX_R1_ZiMing_BladeTrail_002_CF',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(44,'/PBZVFXPack/VFX/A_Materials/Common/Blend_002/MI_FX_B2_Smoke_009_FT',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(45,'/PBZVFXPack/VFX/A_Materials/Common/Refraction_001/MI_FX_R1_Noise_002_B',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(46,'/PBZVFXPack/VFX/A_Materials/Common/Clip_001/MI_FX_C1_Spark_009_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(47,'/PBZVFXPack/VFX/BattleFX/ShaChiWeapon/LeiTingQiang/Asset/MI_FX_A1_Glow_010_Nd',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(48,'/PBZVFXPack/VFX/BattleFX/LeiDang/Assets/MI_FX_C2_Debris_102_B',{'Main_Color','ColorTint','Main_Color_1','Main_Color_2','EdgeColor'})
addMaterial(49,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_012_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(50,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_009_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(51,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Glow_003_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(52,'/PBZVFXPack/VFX/BattleFX/LeiDang/Assets/MI_FX_R1_LeiDang_Refraction_001_B',{'Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(53,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Flare_201_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(54,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_013_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(55,'/Game/PBZContent/VFX/SceneFX/Sequence/JianZhen/Assets/MI_FX_B1_Fire_201_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(56,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Smoke_002_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(57,'/PBZVFXPack/VFX/BattleFX/IllnessCrow/Assets/MI_FX_IIInessCrow_Air_101_T',{'Emissive'})
addMaterial(58,'/PBZVFXPack/VFX/A_Materials/Common/Refraction_001/MI_FX_R1_Tile_005_C',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(59,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_R1_ZuoShang_BladeTrail_002_CF',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(60,'/PBZVFXPack/VFX/BattleFX/GuiChai/Assets/MI_FX_BS1_SpearMan_001_L',{'Color_G','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(61,'/PBZVFXPack/VFX/A_Materials/Common/Refraction_001/MI_FX_R1_Noise_004_CF',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(62,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_008_FT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(63,'/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/Assets/MI_FX_C2_TieChiSan_401_B1',{'ColorTint','EdgeColor','Main_Color'})
addMaterial(64,'/PBZVFXPack/VFX/A_Materials/Common/Blade_001/MI_FX_BS1_Blade_002_B',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(65,'/PBZVFXPack/VFX/A_Materials/Common/Blade_001/MI_FX_BS1_Blade_005_R',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(66,'/PBZVFXPack/VFX/A_Materials/Common/Clip_001/MI_FX_C1_Spark_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(67,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_004',{'ColorTint','EdgeColor','Main_Color','Main_Color_0','Main_Color_1'})
addMaterial(68,'/PBZVFXPack/VFX/A_Materials/Common/Refraction_001/MI_FX_R1_Tile_004_F',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(69,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_009_FT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(70,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Fire_002_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(71,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Noise_201_FMT1',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(72,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_R1_ZuoShang_BladeTrail_001_CF',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(73,'/PBZVFXPack/VFX/BattleFX/HuaShan/Assets/MI_FX_BS1_Blade_103_B',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(74,'/PBZVFXPack/VFX/BattleFX/HuaShan/Assets/MI_FX_BS1_Blade_104_B',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(75,'/PBZVFXPack/VFX/BattleFX/HuaShan/Assets/MI_FX_BS1_Blade_102_B',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(76,'/PBZVFXPack/VFX/A_Materials/Common/Blade_001/MI_FX_BS1_Blade_003_L',{'Color_B','Color_G','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(77,'/PBZVFXPack/VFX/BattleFX/Vessel/Assets/MI_FX_R1_Twist_104_F',{'Color','Main_Color_1','Main_Color_2'})
addMaterial(78,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Noise_002_FMT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(79,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Glow_016_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(80,'/PBZVFXPack/VFX/A_Materials/Common/Clip_002/MI_FX_C2_Stone_201_B',{'ColorTint','Main_Color'})
addMaterial(81,'/PBZVFXPack/VFX/A_Materials/Template/Original/M_FX_Smoke_PerVertexLit',{'BaseColor','EmissiveColor','Main_Color_1'})
addMaterial(82,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoSHang_Mud_001_T',{'ColorTint','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(83,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_DL1_ZuoShang_001',{'Color','Color_0','EmissiveColor'})
addMaterial(84,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_BlankWhite_001_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(85,'/PBZVFXPack/VFX/A_Materials/Common/Blend_002/MI_FX_B2_Smoke_006_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(86,'/PBZVFXPack/VFX/BattleFX/WanJun/Asset/MI_FX_DL1_WanJun_Deacl_201_B',{'Color','Color_0'})
addMaterial(87,'/PBZVFXPack/VFX/BattleFX/WanJun/Asset/MI_FX_DL1_WanJun_Deacl_202_B',{'Color','Color_0'})
addMaterial(88,'/PBZVFXPack/VFX/A_Materials/Common/Clip_002/MI_FX_C2_Leaves_102_B',{'ColorTint','EdgeColor','Main_Color'})
addMaterial(89,'/PBZVFXPack/VFX/A_Materials/Common/Clip_002/MI_FX_C2_Stone_203_B',{'ColorTint','Main_Color'})
addMaterial(90,'/PBZVFXPack/VFX/BattleFX/Vessel/Assets/MI_FX_R1_Twist_103_F',{'Color','Main_Color_1','Main_Color_2'})
addMaterial(91,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Smoke_201_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(92,'/PBZVFXPack/VFX/BattleFX/HookMan/Assets/MI_FX_B1_HookMan_Smoke_101_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(93,'/PBZVFXPack/VFX/BattleFX/WanJun/Asset/MI_FX_B_WanJun_Smoke_201_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(94,'/PBZVFXPack/VFX/BattleFX/WanJun/Asset/MI_FX_B_WanJun_Smoke_202_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(95,'/PBZVFXPack/VFX/A_Materials/Common/Refraction_001/MI_FX_R1_Tile_003_F',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(96,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_B1_ZuoShang_Sword_002_FMT',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(97,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_B1_Trail_101',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(98,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/M_FX_ZuoShang_Sword_001',{'Color_0','Color_1','Color_2'})
addMaterial(99,'/PBZVFXPack/VFX/BattleFX/WanJun/Asset/MI_FX_R1_WanJun_Ref__205_B',{'Color'})
addMaterial(100,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Noise_101_FMT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(101,'/PBZVFXPack/VFX/BattleFX/FishMan/Assets/MI_FX_R1_Twist_102_F',{'Color','Main_Color_1','Main_Color_2'})
addMaterial(102,'/PBZVFXPack/VFX/BattleFX/BaiShan/Assets/MI_FX_BS1_BaiShan_Blade_103_L',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(103,'/PBZVFXPack/VFX/BattleFX/BaiShan/Assets/MI_FX_BS1_BaiShan_Blade_101_L',{'Color_B','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(104,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_B1_ZuoShang_Trail_103_T',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(105,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Smoke_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(106,'/PBZVFXPack/VFX/BattleFX/BaiShan/Assets/MI_FX_BS1_BaiShan_Blade_102_L',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(107,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Spark_003_F',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(108,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_B1_Airflow_101_FT',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(109,'/PBZVFXPack/VFX/A_Materials/Common/Clip_002/MI_FX_C2_Snow_001_B',{'ColorTint','EdgeColor','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(110,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_BS1_ZuoShang_Blade_107_L',{'Color_R','Color_G','Color_B'})
addMaterial(111,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_BS1_ZuoShang_Blade_001_L',{'Color_R','Color_G','Color_B'})
addMaterial(112,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_BS1_ZuoShang_Blade_109_L',{'Color_R','Color_G','Color_B'})
addMaterial(113,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Smoke_001_B',{'Main_Color_1'})
addMaterial(114,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_003',{'Main_Color','ColorTint','Main_Color_0','Main_Color_1','EdgeColor'})
addMaterial(115,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_001',{'ColorTint','EdgeColor','Main_Color','Main_Color_0','Main_Color_1'})
addMaterial(116,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_002',{'ColorTint','EdgeColor','Main_Color','Main_Color_0','Main_Color_1'})
addMaterial(117,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Trail_005_FT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(118,'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/MI_FX_C2_ZuoShang_Weapon_006',{'ColorTint','EdgeColor','Main_Color','Main_Color_0','Main_Color_1'})
addMaterial(119,'/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/Assets/MI_FX_C2_ZuoShang_Weapon_401',{'ColorTint','EdgeColor','FresnelColor','Main_Color','Main_Color_0','Main_Color_1'})
addMaterial(120,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Spark_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(121,'/PBZVFXPack/VFX/BattleFX/MengHua/Assets/MI_FX_C2_MengHua_Mud_003_T',{'ColorTint','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(122,'/PBZVFXPack/VFX/A_Materials/Common/AddMaster_001/MI_FX_A1_Debris_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(123,'/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/Asset/MI_FX_C2_ZuoShangLongTi_Copper_201',{'ColorTint','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(124,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Smoke_101_FT',{'Main_Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(125,'/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/Asset/MI_FX_R1_ZuoShang_BladeTrail_201_CF1',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(126,'/PBZVFXPack/VFX/BattleFX/MuXiaoKui/Asset/MI_FX_BS1_MuXiaoKui_Stab_201_B',{'Color_B','Color_G','Color_R','Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(127,'/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/Asset/MI_B1_ZuoShangLongTi_Energy_201_FT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(128,'/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/Asset/MI_B1_ZuoShangLongTi_Energy_202_FT',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(129,'/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/Asset/MI_FX_R1_ZuoShang_BladeTrail_201_CF2',{'Color','Main_Color_0','Main_Color_1','Main_Color_2'})
addMaterial(130,'/PBZVFXPack/VFX/BattleFX/MuXiaoKui/Asset/MI_FX_B1_Trail_101_FT',{'Main_Color','Main_Color_1','Main_Color_2'})
addMaterial(131,'/PBZVFXPack/VFX/A_Materials/Common/Blend_001/MI_FX_B1_Glow_001_B',{'Main_Color','Main_Color_1','Main_Color_2'})
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ArrowMan/NS_ArrowMan_ArrowNormal_001')
 z.route[sys]={role='NS_ArrowMan_ArrowNormal_001',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMIngJian_DBC_Dart.BP_ZiMIngJian_DBC_Dart_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('Tip_0','Tip','NiagaraMeshRendererProperties_0',1,'Aura','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Cone_007_Double.SM_FX_Cone_007_Double'}),
  row('Empty002_3','Empty002','NiagaraRibbonRendererProperties_0',2,'Trail','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Common/NS_WeaponChange_001')
 z.route[sys]={role='NS_WeaponChange_001',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={['weapon_r']=true}}
 z.colors[sys]={
  row('Empty001','Empty001','NiagaraMeshRendererProperties_0',3,'Mist','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Wave_002_Double.SM_FX_Wave_002_Double'}),
  row('Empty002_7','Empty002','NiagaraMeshRendererProperties_0',3,'Mist','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Wave_002_Double.SM_FX_Wave_002_Double'}),
  row('Empty','Empty','NiagaraSpriteRendererProperties_0',4,'Mist','direct'),
  row('Empty003_9','Empty003','NiagaraSpriteRendererProperties_0',4,'Mist','direct'),
  row('Empty004','Empty004','NiagaraSpriteRendererProperties_0',5,'Debris','direct'),
  row('Glow001_1','Glow001','NiagaraSpriteRendererProperties_4',6,'Glow','direct'),
  row('Glow002_11','Glow002','NiagaraSpriteRendererProperties_4',7,'Glow','direct'),
  row('Glow003_13','Glow003','NiagaraSpriteRendererProperties_4',8,'Glow','direct'),
  row('Star001_3','Star001','NiagaraSpriteRendererProperties_4',9,'Glow','direct'),
  row('Star_0','Star','NiagaraSpriteRendererProperties_4',9,'Glow','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/GuiChai/NS_GuiChaiBlack_Rifle_001_Bullet')
 z.route[sys]={role='NS_GuiChaiBlack_Rifle_001_Bullet',actors={['/HuaShira/Weapon/Monster/GuiChai/BP_Bullet_GuiChai_Black_Bullet_Common.BP_Bullet_GuiChai_Black_Bullet_Common_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('Empty','Empty','NiagaraMeshRendererProperties_0',10,'Aura','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Sphere_001_Front.SM_FX_Sphere_001_Front'}),
  row('Empty001_1','Empty001','NiagaraRibbonRendererProperties_0',11,'Trail','direct'),
  row('Empty002','Empty002','NiagaraRibbonRendererProperties_0',2,'Trail','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/GuiChai/NS_GuiChaiBlack_Rifle_004_MuzzleStrong')
 z.route[sys]={role='NS_GuiChaiBlack_Rifle_004_MuzzleStrong',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingGun.BP_ZiMingJian_FlyingGun_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingGun_HasDisapearSound.BP_ZiMingJian_FlyingGun_HasDisapearSound_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_MachineGun.BP_ZiMingJian_MachineGun_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('Empty','Empty','NiagaraSpriteRendererProperties_0',12,'Aura','direct'),
  row('Empty001','Empty001','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Empty002','Empty002','NiagaraSpriteRendererProperties_0',14,'Mist','direct'),
  row('Empty003_3','Empty003','NiagaraSpriteRendererProperties_0',12,'Aura','direct'),
  row('Empty004_3','Empty004','NiagaraSpriteRendererProperties_0',12,'Aura','direct'),
  row('Empty005_3','Empty005','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Empty006_1','Empty006','NiagaraSpriteRendererProperties_0',15,'Aura','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Hun/NS_Hun_AirAttack_001')
 z.route[sys]={role='NS_Hun_AirAttack_001',actors={},actions={['GAAction_WeaponParticleFrame_C']=true},sockets={}}
 z.colors[sys]={
  row('Empty001','Empty001','NiagaraMeshRendererProperties_0',16,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_011_Front.SM_FX_Ring_011_Front'}),
  row('Minimal','Minimal','NiagaraSpriteRendererProperties_0',17,'Refraction','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/LeiDang/NS_LeiDang_FistPower_101')
 z.route[sys]={role='NS_LeiDang_FistPower_101',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('Airflow001_2','Airflow001','NiagaraMeshRendererProperties_0',18,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_HalfSphere_101_Front.SM_FX_HalfSphere_101_Front'}),
  row('Airflow002_10','Airflow002','NiagaraMeshRendererProperties_0',19,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Cone_007_Double.SM_FX_Cone_007_Double'}),
  row('Airflow003_11','Airflow003','NiagaraMeshRendererProperties_0',20,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Front.SM_FX_Ring_008_Front'}),
  row('Airflow003_11','Airflow003','NiagaraMeshRendererProperties_1',21,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Back.SM_FX_Ring_008_Back'}),
  row('Airflow004_12','Airflow004','NiagaraMeshRendererProperties_0',20,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Front.SM_FX_Ring_008_Front'}),
  row('Airflow004_12','Airflow004','NiagaraMeshRendererProperties_1',21,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Back.SM_FX_Ring_008_Back'}),
  row('Airflow005_13','Airflow005','NiagaraMeshRendererProperties_0',22,'Spark','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_CrossQuad_002_Double.SM_FX_CrossQuad_002_Double'}),
  row('Empty006_2','Empty006','NiagaraMeshRendererProperties_0',23,'Aura','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_004_Double.SM_FX_Ring_004_Double'}),
  row('Twist001_4','Twist001','NiagaraMeshRendererProperties_0',24,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_004_Double.SM_FX_Ring_004_Double'}),
  row('Twist_2','Twist','NiagaraMeshRendererProperties_0',25,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Front.SM_FX_Ring_008_Front'}),
  row('Twist_2','Twist','NiagaraMeshRendererProperties_1',25,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Back.SM_FX_Ring_008_Back'}),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/MobMan/NS_MobMan_Firebomb_001')
 z.route[sys]={role='NS_MobMan_Firebomb_001',actors={},actions={},sockets={},particle=true}
 z.colors[sys]={
  row('NE_Template_Decal','NE_Template_Decal','NiagaraDecalRendererProperties_0',26,'Decal','direct'),
  row('Empty009_0','Empty009','NiagaraRibbonRendererProperties_0',27,'Trail','direct'),
  row('Empty','Empty','NiagaraSpriteRendererProperties_0',28,'Aura','direct'),
  row('Empty001','Empty001','NiagaraSpriteRendererProperties_0',29,'Aura','direct'),
  row('Empty002','Empty002','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Empty003','Empty003','NiagaraSpriteRendererProperties_0',30,'Aura','direct'),
  row('Empty004_1','Empty004','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Empty006_1','Empty006','NiagaraSpriteRendererProperties_0',28,'Aura','direct'),
  row('Empty007','Empty007','NiagaraSpriteRendererProperties_0',31,'Refraction','direct'),
  row('Empty008_5','Empty008','NiagaraSpriteRendererProperties_0',28,'Aura','direct'),
  row('Source_0','Source','NiagaraSpriteRendererProperties_0',30,'Aura','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ShaChiWeapon/BrutalAxe/NS_Hun_BrutalAxe_PullOut_Ground_101')
 z.route[sys]={role='NS_Hun_BrutalAxe_PullOut_Ground_101',actors={},actions={['GAAction_WeaponParticleFrame_C']=true},sockets={}}
 z.colors[sys]={
  row('Stone001_10','Stone001','NiagaraMeshRendererProperties_0',32,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Rock_001_Double.SM_FX_Rock_001_Double'}),
  row('Mud001_3','Mud001','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('Mud002_5','Mud002','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('Mud003_7','Mud003','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('Mud_0','Mud','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('Smoke001_2','Smoke001','NiagaraSpriteRendererProperties_0',34,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/NS_TrailKick_001')
 z.route[sys]={role='NS_TrailKick_001',actors={},actions={['GAAction_WeaponTrail_C']=true},sockets={['ball_l']=true,['ball_r']=true,['foot_l_socket']=true,['foot_r_socket']=true}}
 z.colors[sys]={
  row('Empty','Empty','NiagaraRibbonRendererProperties_0',35,'Kick','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/NS_TrailKick_002')
 z.route[sys]={role='NS_TrailKick_002',actors={},actions={['GAAction_WeaponTrail_C']=true},sockets={['ball_l']=true,['ball_r']=true,['foot_l_socket']=true,['foot_r_socket']=true}}
 z.colors[sys]={
  row('NE_Trail_sMOKE_15','NE_Trail_Smoke','NiagaraRibbonRendererProperties_0',36,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_Weapon_ZiMing_BladeBroken_101')
 z.route[sys]={role='NS_Weapon_ZiMing_BladeBroken_101',actors={},actions={},sockets={},particle=true}
 z.colors[sys]={
  row('NE_Ref_Debris002_0','NE_Ref_Debris002','NiagaraMeshRendererProperties_0',37,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_001_Front.SM_FX_Brick_001_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_002_Front.SM_FX_Brick_002_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_003_Front.SM_FX_Brick_003_Front'}),
  row('NE_Ref_Debris003_0','NE_Ref_Debris003','NiagaraMeshRendererProperties_0',37,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_001_Front.SM_FX_Brick_001_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_002_Front.SM_FX_Brick_002_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_003_Front.SM_FX_Brick_003_Front'}),
  row('NE_Ref_Debris004_0','NE_Ref_Debris004','NiagaraMeshRendererProperties_0',38,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_001_Front.SM_FX_Brick_001_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_002_Front.SM_FX_Brick_002_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_003_Front.SM_FX_Brick_003_Front'}),
  row('NE_Ref_Debris006_0','NE_Ref_Debris006','NiagaraMeshRendererProperties_0',37,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_001_Front.SM_FX_Brick_001_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_002_Front.SM_FX_Brick_002_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_003_Front.SM_FX_Brick_003_Front'}),
  row('Minimal001_0','Minimal001','NiagaraSpriteRendererProperties_0',39,'Aura','direct'),
  row('NE_Ref_1','NE_Ref','NiagaraSpriteRendererProperties_0',40,'Refraction','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_Weapon_ZiMing_C_001')
 z.route[sys]={role='Array',actors={},actions={},sockets={},dedicated=true}
 z.colors[sys]={
  row('Empty001','Empty001','NiagaraMeshRendererProperties_0',16,'Ring','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_011_Front.SM_FX_Ring_011_Front'}),
  row('PE_Tip_GPU001_0','PE_Tip_GPU001','NiagaraMeshRendererProperties_0',41,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_PhantomSword_001.SM_FX_PhantomSword_001'},{['FresnelColor']=true}),
  row('PE_Tip_GPU_0','PE_Tip_GPU','NiagaraMeshRendererProperties_0',41,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_PhantomSword_001.SM_FX_PhantomSword_001'}),
  row('Minimal001_0','Minimal001','NiagaraRibbonRendererProperties_0',42,'CoreTrail','direct'),
  row('Minimal002_0','Minimal002','NiagaraRibbonRendererProperties_0',43,'Trail','direct'),
  row('Minimal003_0','Minimal003','NiagaraRibbonRendererProperties_0',42,'CoreTrail','direct'),
  row('Minimal_0','Minimal','NiagaraRibbonRendererProperties_0',43,'Trail','direct'),
  row('Minimal004_0','Minimal004','NiagaraSpriteRendererProperties_0',17,'Refraction','direct'),
  row('Minimal005','Minimal005','NiagaraSpriteRendererProperties_0',44,'Mist','direct'),
  row('Minimal006_0','Minimal006','NiagaraSpriteRendererProperties_0',45,'Refraction','direct'),
  row('Minimal007_0','Minimal007','NiagaraSpriteRendererProperties_0',46,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_Weapon_ZiMing_SummonBuff_301')
 z.route[sys]={role='Charge',actors={},actions={},sockets={},dedicated=true}
 z.colors[sys]={
  row('Burst_0','Burst','NiagaraSpriteRendererProperties_0',47,'Charge','direct'),
  row('Debris_01_0','Debris_01','NiagaraSpriteRendererProperties_3',48,'Debris','direct'),
  row('Debris_02_0','Debris_02','NiagaraSpriteRendererProperties_3',48,'Debris','direct'),
  row('Empty002_0','Empty002','NiagaraSpriteRendererProperties_0',6,'Charge','direct'),
  row('Empty010_11','Empty010','NiagaraSpriteRendererProperties_0',49,'Charge','direct'),
  row('Empty_0','Empty','NiagaraSpriteRendererProperties_0',49,'Charge','direct'),
  row('Hand_Ref_8','Hand_Ref','NiagaraSpriteRendererProperties_0',17,'Refraction','direct'),
  row('Minimal003_2','Minimal003','NiagaraSpriteRendererProperties_0',7,'Ring','direct'),
  row('NE_Flare_0','NE_Flare','NiagaraSpriteRendererProperties_0',50,'Charge','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_ZhiMing_Exp_401')
 z.route[sys]={role='NS_ZhiMing_Exp_401',actors={},actions={},sockets={},particle=true}
 z.colors[sys]={
  row('NE_Shockwave_01_2','NE_Shockwave_01','NiagaraMeshRendererProperties_0',51,'Glow','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Quad_003_Double.SM_FX_Quad_003_Double'}),
  row('RefSphere_0','RefSphere','NiagaraMeshRendererProperties_0',52,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Sphere_001_Front.SM_FX_Sphere_001_Front'}),
  row('Energy_0','Energy','NiagaraSpriteRendererProperties_0',4,'Mist','direct'),
  row('Flare_0','Flare','NiagaraSpriteRendererProperties_0',53,'Glow','direct'),
  row('Minimal001_0','Minimal001','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal008_4','Minimal008','NiagaraSpriteRendererProperties_0',54,'Glow','direct'),
  row('NE_PinkEnergy001_0','NE_PinkEnergy001','NiagaraSpriteRendererProperties_0',55,'Aura','direct'),
  row('NE_Ref_1','NE_Ref','NiagaraSpriteRendererProperties_0',40,'Refraction','direct'),
  row('NE_Smoke_0','NE_Smoke','NiagaraSpriteRendererProperties_0',56,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_ZiMing_Bullet_401')
 z.route[sys]={role='NS_ZiMing_Bullet_401',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMIngJian_DBC_Dart.BP_ZiMIngJian_DBC_Dart_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('NE_Ref_Debris004_0','NE_Ref_Debris004','NiagaraMeshRendererProperties_0',38,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_001_Front.SM_FX_Brick_001_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_002_Front.SM_FX_Brick_002_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_003_Front.SM_FX_Brick_003_Front'}),
  row('NE_Shockwave_02_0','NE_Shockwave_02','NiagaraMeshRendererProperties_0',57,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Airflow_108.SM_FX_Airflow_108'}),
  row('NE_Shockwave_02_0','NE_Shockwave_02','NiagaraMeshRendererProperties_1',57,'Slash','direct',{'/PBZVFXPack/VFX/BattleFX/ShaChiWeapon/NiTouChe/Assets/SM_FX_Airflow_401.SM_FX_Airflow_401'}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_1','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',58,'Trail','direct'),
  row('NE_Template_BladeTrail002','NE_Template_BladeTrail002','NiagaraRibbonRendererProperties_0',59,'Trail','direct'),
  row('NE_Template_BladeTrail005_1','NE_Template_BladeTrail005','NiagaraRibbonRendererProperties_0',60,'Trail','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_ZiMing_TieChiSan_401')
 z.route[sys]={role='NS_ZiMing_TieChiSan_401',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_TieSan.BP_ZiMingJian_TieSan_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('Empty002_0','Empty002','NiagaraMeshRendererProperties_0',61,'Refraction','direct',{'/PBZVFXPack/VFX/BattleFX/Doll/Assets/SM_FX_FemaleDoll_Weapon_402.SM_FX_FemaleDoll_Weapon_402'}),
  row('Empty003_0','Empty003','NiagaraMeshRendererProperties_0',62,'Aura','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_201.SM_FX_Ring_201'}),
  row('Empty004_0','Empty004','NiagaraMeshRendererProperties_0',62,'Aura','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_201.SM_FX_Ring_201'}),
  row('Minimal','Minimal','NiagaraMeshRendererProperties_0',63,'Aura','direct',{'/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/Assets/SM_FX_TieChiSan_401.SM_FX_TieChiSan_401'}),
  row('Minimal001_0','Minimal001','NiagaraMeshRendererProperties_0',3,'Mist','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Front.SM_FX_Ring_008_Front'}),
  row('Minimal001_0','Minimal001','NiagaraMeshRendererProperties_1',3,'Mist','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Back.SM_FX_Ring_008_Back'}),
  row('Minimal002_0','Minimal002','NiagaraMeshRendererProperties_0',61,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Front.SM_FX_Ring_008_Front'}),
  row('Minimal002_0','Minimal002','NiagaraMeshRendererProperties_1',61,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Back.SM_FX_Ring_008_Back'}),
  row('NE_SlashOut_0','NE_SlashOut','NiagaraMeshRendererProperties_0',64,'Slash','direct',{'/PBZVFXPack/VFX/BattleFX/Doll/Assets/SM_FX_FemaleDoll_Weapon_402.SM_FX_FemaleDoll_Weapon_402'}),
  row('RefSphere_0','RefSphere','NiagaraMeshRendererProperties_0',52,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Sphere_001_Front.SM_FX_Sphere_001_Front'}),
  row('NE_AirTail_0','NE_AirTail','NiagaraRibbonRendererProperties_0',36,'Trail','direct'),
  row('Ref001_0','Ref001','NiagaraRibbonRendererProperties_0',65,'Trail','direct'),
  row('Fountain_5','Fountain','NiagaraSpriteRendererProperties_0',66,'Spark','direct'),
  row('NE_Sparks_0','NE_Sparks','NiagaraSpriteRendererProperties_0',66,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_ZiMing_TieChiSan_402')
 z.route[sys]={role='NS_ZiMing_TieChiSan_402',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_TieSan.BP_ZiMingJian_TieSan_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('NE_Ref_Debris004_0','NE_Ref_Debris004','NiagaraMeshRendererProperties_0',38,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_001_Front.SM_FX_Brick_001_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_002_Front.SM_FX_Brick_002_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_003_Front.SM_FX_Brick_003_Front'}),
  row('NiagaraEmitter_0','NE_Ref_Debris003','NiagaraMeshRendererProperties_0',37,'Aura','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_001_Front.SM_FX_Brick_001_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_002_Front.SM_FX_Brick_002_Front','/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Brick_003_Front.SM_FX_Brick_003_Front'}),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/Weapon/ZiMing/NS_ZiMing_WeaponEmitter_101')
 z.route[sys]={role='DB.JinGua.Enhanced',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer_Enhanced.BP_ZiMingJian_FlyingHammer_Enhanced_C']=true},actions={},sockets={},linked=true}
 z.colors[sys]={
  row('PE_Tip_CPU_0','PE_Tip_CPU','NiagaraMeshRendererProperties_0',67,'Body','mesh',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_003_Hammer.SM_FX_ZuoShang_Weapon_003_Hammer'},{['FresnelColor']=true}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_4','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('NE_Template_BladeTrail002_0','NE_Template_BladeTrail002','NiagaraRibbonRendererProperties_0',69,'Trail','direct'),
  row('Minimal002_0','Minimal002','NiagaraSpriteRendererProperties_0',70,'Aura','direct'),
  row('Minimal004_2','Minimal004','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal005_5','Minimal005','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',56,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_BladeTrail_001')
 z.route[sys]={role='Slash1',actors={},actions={},sockets={},dedicated=true}
 z.colors[sys]={
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Slash','direct'),
  row('NE_Template_BladeTrail001_1','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',58,'Slash','direct'),
  row('NE_Template_BladeTrail002','NE_Template_BladeTrail002','NiagaraRibbonRendererProperties_0',72,'Slash','direct'),
  row('NE_Template_BladeTrail003_6','NE_Template_BladeTrail003','NiagaraRibbonRendererProperties_0',2,'Slash','direct'),
  row('NE_Template_BladeTrail004_3','NE_Template_BladeTrail004','NiagaraRibbonRendererProperties_0',1,'Slash','direct'),
  row('NE_Template_BladeTrail005_1','NE_Template_BladeTrail005','NiagaraRibbonRendererProperties_0',60,'Slash','direct'),
  row('Trali001_0','Trali001','NiagaraRibbonRendererProperties_0',73,'Slash','direct'),
  row('Trali002_6','Trali002','NiagaraRibbonRendererProperties_0',74,'Slash','direct'),
  row('Trali_4','Trali','NiagaraRibbonRendererProperties_0',75,'Slash','direct'),
  row('Minimal','Minimal','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_BladeTrail_002')
 z.route[sys]={role='Slash2',actors={},actions={},sockets={},dedicated=true}
 z.colors[sys]={
  row('NE_Template_BladeTrail002','NE_Template_BladeTrail002','NiagaraRibbonRendererProperties_0',72,'Slash','direct'),
  row('NE_Template_BladeTrail004_3','NE_Template_BladeTrail004','NiagaraRibbonRendererProperties_0',1,'Slash','direct'),
  row('NE_Template_BladeTrail005_1','NE_Template_BladeTrail005','NiagaraRibbonRendererProperties_0',60,'Slash','direct'),
  row('Trali001_0','Trali001','NiagaraRibbonRendererProperties_0',73,'Slash','direct'),
  row('Trali002_6','Trali002','NiagaraRibbonRendererProperties_0',74,'Slash','direct'),
  row('Trali003_1','Trali003','NiagaraRibbonRendererProperties_0',76,'Slash','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_BladeTrail_003')
 z.route[sys]={role='Slash3',actors={},actions={['GAAction_WeaponTrail_C']=true},sockets={},dedicated=true}
 z.colors[sys]={
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Slash','direct'),
  row('NE_Template_BladeTrail001_1','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',58,'Slash','direct'),
  row('NE_Template_BladeTrail002','NE_Template_BladeTrail002','NiagaraRibbonRendererProperties_0',59,'Slash','direct'),
  row('NE_Template_BladeTrail003_6','NE_Template_BladeTrail003','NiagaraRibbonRendererProperties_0',2,'Slash','direct'),
  row('NE_Template_BladeTrail004_3','NE_Template_BladeTrail004','NiagaraRibbonRendererProperties_0',1,'Slash','direct'),
  row('NE_Template_BladeTrail005_1','NE_Template_BladeTrail005','NiagaraRibbonRendererProperties_0',60,'Slash','direct'),
  row('Trali001_0','Trali001','NiagaraRibbonRendererProperties_0',73,'Slash','direct'),
  row('Trali002_6','Trali002','NiagaraRibbonRendererProperties_0',64,'Slash','direct'),
  row('Trali_4','Trali','NiagaraRibbonRendererProperties_0',64,'Slash','direct'),
  row('Minimal','Minimal','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_CA01_PullOut_002')
 z.route[sys]={role='NS_ZuoShang_CA01_PullOut_002',actors={},actions={['GAA_EffectOnGroundTrace_C']=true,['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('Empty003_0','Empty003','NiagaraMeshRendererProperties_0',77,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Cylinder_001_Front.SM_FX_Cylinder_001_Front'}),
  row('Empty003_0','Empty003','NiagaraMeshRendererProperties_1',77,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Cylinder_001_Back.SM_FX_Cylinder_001_Back'}),
  row('Empty_0','Empty','NiagaraMeshRendererProperties_0',78,'Impact','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Cone_005_Front.SM_FX_Cone_005_Front'}),
  row('Empty_0','Empty','NiagaraMeshRendererProperties_1',78,'Impact','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Cone_005_Back.SM_FX_Cone_005_Back'}),
  row('Minimal001_0','Minimal001','NiagaraMeshRendererProperties_0',52,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Sphere_001_Front.SM_FX_Sphere_001_Front'}),
  row('Minimal004','Minimal004','NiagaraMeshRendererProperties_0',79,'Glow','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_CrossQuad_001_Double.SM_FX_CrossQuad_001_Double'}),
  row('NiagaraEmitter_4','NE_Rock_01','NiagaraMeshRendererProperties_0',80,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Rock_201_Double.SM_FX_Rock_201_Double'}),
  row('Minimal008_15','Minimal008','NiagaraRibbonRendererProperties_0',11,'Trail','direct'),
  row('Minimal002_1','Minimal002','NiagaraSpriteRendererProperties_0',30,'Impact','direct'),
  row('Minimal003','Minimal003','NiagaraSpriteRendererProperties_0',81,'Mist','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',71,'Impact','direct'),
  row('Mud_0','Mud','NiagaraSpriteRendererProperties_0',82,'Impact','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_GroundHit_001')
 z.route[sys]={role='NS_ZuoShang_GroundHit_001',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('NE_Template_Decal_0','NE_Template_Decal','NiagaraDecalRendererProperties_0',83,'Decal','direct',nil,{['DissolveVal']=true}),
  row('Minimal004','Minimal004','NiagaraMeshRendererProperties_0',79,'Glow','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_CrossQuad_001_Double.SM_FX_CrossQuad_001_Double'}),
  row('NE_Glow_8','NE_Glow','NiagaraMeshRendererProperties_0',84,'Glow','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Sphere_001_Front.SM_FX_Sphere_001_Front'}),
  row('NiagaraEmitter_4','NE_Rock_01','NiagaraMeshRendererProperties_0',80,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Rock_201_Double.SM_FX_Rock_201_Double'}),
  row('Minimal002_1','Minimal002','NiagaraSpriteRendererProperties_0',30,'Impact','direct'),
  row('Minimal013_1','Minimal013','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Mud001_0','Mud001','NiagaraSpriteRendererProperties_0',30,'Impact','direct'),
  row('Mud003_7','Mud003','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('Mud_0','Mud','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('NE_Smoke_Main_0','NE_Smoke_Main','NiagaraSpriteRendererProperties_1',85,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_GroundHit_102')
 z.route[sys]={role='NS_ZuoShang_GroundHit_102',actors={['/PBZCombatAsset/ActorData/Mobs/054_ZuoShang/Weapon/BP_Bullet_ZuoShang_FlyingHammer_Big.BP_Bullet_ZuoShang_FlyingHammer_Big_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer.BP_ZiMingJian_FlyingHammer_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer_Enhanced.BP_ZiMingJian_FlyingHammer_Enhanced_C']=true},actions={['GAA_EffectOnGroundTrace_C']=true},sockets={}}
 z.colors[sys]={
  row('NE_Decal_JinGua_01_2','NE_Decal_JinGua_01','NiagaraDecalRendererProperties_1',86,'Decal','direct',nil,{['DissolveVal']=true,['EmissiveColor']=true}),
  row('NE_Decal_JinGua_02_3','NE_Decal_JinGua_02','NiagaraDecalRendererProperties_1',87,'Decal','direct',nil,{['DissolveVal']=true,['EmissiveColor']=true}),
  row('Minimal','Minimal','NiagaraMeshRendererProperties_0',88,'Impact','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Leaves_101_Front.SM_FX_Leaves_101_Front'}),
  row('NiagaraEmitter_3','NE_Rock_01','NiagaraMeshRendererProperties_0',80,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Rock_201_Double.SM_FX_Rock_201_Double'}),
  row('NiagaraEmitter_4','NE_Rock_02','NiagaraMeshRendererProperties_0',89,'Debris','mesh',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Rock_203_Double.SM_FX_Rock_203_Double'}),
  row('Twist001_4','Twist001','NiagaraMeshRendererProperties_0',77,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_004_Double.SM_FX_Ring_004_Double'}),
  row('Twist_6','Twist','NiagaraMeshRendererProperties_0',90,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_004_Double.SM_FX_Ring_004_Double'}),
  row('Mud003_7','Mud003','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('NE_Dust_01_7','NE_Dust_01','NiagaraSpriteRendererProperties_1',70,'Mist','direct'),
  row('NE_Glow_8','NE_Glow','NiagaraSpriteRendererProperties_0',6,'Glow','direct'),
  row('NE_Mud_6','NE_Mud','NiagaraSpriteRendererProperties_0',33,'Impact','direct'),
  row('NE_Smoke_Direct_5','NE_Smoke_Direct','NiagaraSpriteRendererProperties_1',91,'Mist','direct'),
  row('NE_Smoke_Ground001_2','NE_Smoke_Ground001','NiagaraSpriteRendererProperties_0',92,'Mist','direct'),
  row('NE_Smoke_Ground_3','NE_Smoke_Ground','NiagaraSpriteRendererProperties_0',93,'Mist','direct'),
  row('NE_Smoke_Main_6','NE_Smoke_Main','NiagaraSpriteRendererProperties_1',94,'Mist','direct'),
  row('NiagaraEmitter_5','NE_Sparks_Burst','NiagaraSpriteRendererProperties_4',66,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_Hint_001')
 z.route[sys]={role='NS_ZuoShang_Hint_001',actors={['/PBZCombatAsset/ActorData/Mobs/054_ZuoShang/Weapon/BP_Bullet_ZuoShang_FlyingHammer_Big.BP_Bullet_ZuoShang_FlyingHammer_Big_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_Hun_ZIMingJian_FlyingSword_Aim.BP_Hun_ZIMingJian_FlyingSword_Aim_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMIngJian_DBC_Dart.BP_ZiMIngJian_DBC_Dart_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer.BP_ZiMingJian_FlyingHammer_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer_Enhanced.BP_ZiMingJian_FlyingHammer_Enhanced_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('Minimal001','Minimal001','NiagaraSpriteRendererProperties_0',53,'Glow','direct'),
  row('Minimal003_2','Minimal003','NiagaraSpriteRendererProperties_0',7,'Ring','direct'),
  row('Minimal004_3','Minimal004','NiagaraSpriteRendererProperties_0',79,'Glow','direct'),
  row('Minimal006_0','Minimal006','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal008_4','Minimal008','NiagaraSpriteRendererProperties_0',54,'Glow','direct'),
  row('Minimal_1','Minimal','NiagaraSpriteRendererProperties_0',6,'Glow','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_PhantomSwordHit_002')
 z.route[sys]={role='NS_ZuoShang_PhantomSwordHit_002',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_Hun_ZIMingJian_FlyingSword_Shoot.BP_Hun_ZIMingJian_FlyingSword_Shoot_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingGun.BP_ZiMingJian_FlyingGun_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingGun_HasDisapearSound.BP_ZiMingJian_FlyingGun_HasDisapearSound_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_MachineGun.BP_ZiMingJian_MachineGun_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('StoneBurst_Near001_7','StoneBurst_Near001','NiagaraMeshRendererProperties_0',95,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Rock_202_Double.SM_FX_Rock_202_Double'}),
  row('Minimal','Minimal','NiagaraSpriteRendererProperties_0',12,'Impact','direct'),
  row('Minimal001_4','Minimal001','NiagaraSpriteRendererProperties_0',50,'Glow','direct'),
  row('NiagaraEmitter_2','Minimal006','NiagaraSpriteRendererProperties_0',45,'Refraction','direct'),
  row('NiagaraEmitter_7','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_PhantomSwordHit_003')
 z.route[sys]={role='NS_ZuoShang_PhantomSwordHit_003',actors={['/PBZCombatAsset/ActorData/Mobs/054_ZuoShang/Weapon/BP_Bullet_ZuoShang_FlyingHammer_Big.BP_Bullet_ZuoShang_FlyingHammer_Big_C']=true,['/PBZCombatAsset/ActorData/Mobs/054_ZuoShang/Weapon/BP_Bullet_ZuoShang_FlyingSpear.BP_Bullet_ZuoShang_FlyingSpear_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('StoneBurst_Near001_7','StoneBurst_Near001','NiagaraMeshRendererProperties_0',95,'Debris','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Rock_202_Double.SM_FX_Rock_202_Double'}),
  row('Minimal','Minimal','NiagaraSpriteRendererProperties_0',12,'Impact','direct'),
  row('Minimal001_4','Minimal001','NiagaraSpriteRendererProperties_0',50,'Glow','direct'),
  row('NiagaraEmitter_2','Minimal006','NiagaraSpriteRendererProperties_0',45,'Refraction','direct'),
  row('NiagaraEmitter_7','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_PhantomSword_101')
 z.route[sys]={role='Left',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={['weapon_r']=true},left=true}
 z.colors[sys]={
  row('Minimal009_5','Minimal009','NiagaraMeshRendererProperties_0',96,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_PhantomSword_002.SM_FX_PhantomSword_002'},{['Tex_Color_Pow']=true}),
  row('Minimal011','Minimal011','NiagaraMeshRendererProperties_0',97,'Trail','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_BendPlane_101.SM_FX_BendPlane_101'}),
  row('Minimal016_3','Minimal016','NiagaraMeshRendererProperties_0',98,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_PhantomSword_003.SM_FX_PhantomSword_003'}),
  row('Minimal002_1','Minimal002','NiagaraSpriteRendererProperties_0',6,'Glow','direct'),
  row('Minimal003_3','Minimal003','NiagaraSpriteRendererProperties_0',71,'Glow','direct'),
  row('Minimal006','Minimal006','NiagaraSpriteRendererProperties_0',99,'Refraction','direct'),
  row('Minimal007_11','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal013_1','Minimal013','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal014_8','Minimal014','NiagaraSpriteRendererProperties_1',100,'Glow','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_PhantomSword_Blade_101')
 z.route[sys]={role='NS_ZuoShang_PhantomSword_Blade_101',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('Blade002_4','Blade002','NiagaraMeshRendererProperties_0',101,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade003_1','Blade003','NiagaraMeshRendererProperties_0',102,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade005_3','Blade005','NiagaraMeshRendererProperties_0',72,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade_0','Blade','NiagaraMeshRendererProperties_0',103,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Minimal','Minimal','NiagaraMeshRendererProperties_0',104,'Aura','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_008_Front.SM_FX_Ring_008_Front'}),
  row('Minimal001_1','Minimal001','NiagaraSpriteRendererProperties_1',105,'Mist','direct'),
  row('Minimal006_29','Minimal006','NiagaraSpriteRendererProperties_0',105,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_PhantomSword_Blade_102')
 z.route[sys]={role='NS_ZuoShang_PhantomSword_Blade_102',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('Blade001_2','Blade001','NiagaraMeshRendererProperties_0',106,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade002_4','Blade002','NiagaraMeshRendererProperties_0',101,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade003_1','Blade003','NiagaraMeshRendererProperties_0',102,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade007_1','Blade007','NiagaraMeshRendererProperties_0',102,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade_0','Blade','NiagaraMeshRendererProperties_0',103,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_Stap_101')
 z.route[sys]={role='A3Stab',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('Empty','Empty','NiagaraMeshRendererProperties_0',107,'Spark','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Quad_004_Double.SM_FX_Quad_004_Double'}),
  row('Empty001_3','Empty001','NiagaraMeshRendererProperties_0',107,'Spark','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Quad_004_Double.SM_FX_Quad_004_Double'}),
  row('Minimal','Minimal','NiagaraMeshRendererProperties_0',108,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Airflow_107.SM_FX_Airflow_107'}),
  row('NE_Airflow001_5','NE_Airflow001','NiagaraMeshRendererProperties_0',59,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Airflow_105.SM_FX_Airflow_105'}),
  row('NE_Airflow002_8','NE_Airflow002','NiagaraMeshRendererProperties_0',57,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Airflow_105.SM_FX_Airflow_105'}),
  row('NE_Airflow_1','NE_Airflow','NiagaraMeshRendererProperties_0',57,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Airflow_105.SM_FX_Airflow_105'}),
  row('NE_BlueEnergy002_10','NE_BlueEnergy002','NiagaraSpriteRendererProperties_0',55,'Slash','direct'),
  row('NE_BlueEnergy_2','NE_BlueEnergy','NiagaraSpriteRendererProperties_0',55,'Slash','direct'),
  row('Spark001_12','Spark001','NiagaraSpriteRendererProperties_1',109,'Spark','direct'),
  row('Spark_6','Spark','NiagaraSpriteRendererProperties_1',109,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_SwordEmitter_005')
 z.route[sys]={role='A5Wave',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={},particle=true}
 z.colors[sys]={
  row('Blade001_8','Blade001','NiagaraMeshRendererProperties_0',110,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_001_Double.SM_FX_Ring_001_Double'}),
  row('Blade002_6','Blade002','NiagaraMeshRendererProperties_0',111,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_002_Double.SM_FX_Ring_002_Double'}),
  row('Blade003_1','Blade003','NiagaraMeshRendererProperties_0',111,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_003_Double.SM_FX_Ring_003_Double'}),
  row('Blade004_16','Blade004','NiagaraMeshRendererProperties_0',112,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_002_Double.SM_FX_Ring_002_Double'}),
  row('Blade_1','Blade','NiagaraMeshRendererProperties_0',112,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Ring_002_Double.SM_FX_Ring_002_Double'}),
  row('Minimal009_5','Minimal009','NiagaraMeshRendererProperties_0',96,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_PhantomSword_002.SM_FX_PhantomSword_002'},{['Tex_Color_Pow']=true}),
  row('Minimal011','Minimal011','NiagaraMeshRendererProperties_0',97,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_BendPlane_101.SM_FX_BendPlane_101'}),
  row('Minimal016_3','Minimal016','NiagaraMeshRendererProperties_0',98,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_PhantomSword_003.SM_FX_PhantomSword_003'}),
  row('Minimal001_1','Minimal001','NiagaraSpriteRendererProperties_1',113,'Mist','direct'),
  row('Minimal002_1','Minimal002','NiagaraSpriteRendererProperties_0',6,'Glow','direct'),
  row('Minimal003_3','Minimal003','NiagaraSpriteRendererProperties_0',71,'Glow','direct'),
  row('Minimal004_4','Minimal004','NiagaraSpriteRendererProperties_1',13,'Spark','direct'),
  row('Minimal006','Minimal006','NiagaraSpriteRendererProperties_0',99,'Refraction','direct'),
  row('Minimal007_11','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal013_1','Minimal013','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal014_8','Minimal014','NiagaraSpriteRendererProperties_1',100,'Glow','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',113,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_WeaponEmitter_001C')
 z.route[sys]={role='Aim/Shoot/Grip',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_Hun_ZIMingJian_FlyingSword_Aim.BP_Hun_ZIMingJian_FlyingSword_Aim_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_Hun_ZIMingJian_FlyingSword_Shoot.BP_Hun_ZIMingJian_FlyingSword_Shoot_C']=true},actions={['GAAction_WeaponParticle_C']=true},sockets={['root']=true},dedicated=true}
 z.colors[sys]={
  row('PE_Tip_CPU_0','PE_Tip_CPU','NiagaraMeshRendererProperties_0',114,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_PhantomSword_001.SM_FX_PhantomSword_001'},{['FresnelColor']=true}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_4','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('Minimal004_2','Minimal004','NiagaraSpriteRendererProperties_0',71,'Glow','direct'),
  row('Minimal005_5','Minimal005','NiagaraSpriteRendererProperties_0',71,'Glow','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_WeaponEmitter_002')
 z.route[sys]={role='NS_ZuoShang_WeaponEmitter_002',actors={['/PBZCombatAsset/ActorData/Mobs/054_ZuoShang/Weapon/BP_Bullet_ZuoShang_FlyingSpear.BP_Bullet_ZuoShang_FlyingSpear_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('PE_Tip_CPU_0','PE_Tip_CPU','NiagaraMeshRendererProperties_0',115,'Body','mesh',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_001_Spear.SM_FX_ZuoShang_Weapon_001_Spear'},{['FresnelColor']=true}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_4','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('Minimal004_2','Minimal004','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal005_5','Minimal005','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',56,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_WeaponEmitter_003')
 z.route[sys]={role='NS_ZuoShang_WeaponEmitter_003',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingAxe.BP_ZiMingJian_FlyingAxe_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('PE_Tip_CPU_0','PE_Tip_CPU','NiagaraMeshRendererProperties_0',116,'Body','mesh',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_002_Axe.SM_FX_ZuoShang_Weapon_002_Axe'},{['FresnelColor']=true}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_4','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('NE_Template_BladeTrail002_1','NE_Template_BladeTrail002','NiagaraRibbonRendererProperties_0',117,'Trail','direct'),
  row('NE_Template_BladeTrail003_3','NE_Template_BladeTrail003','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('NE_Template_BladeTrail004_5','NE_Template_BladeTrail004','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('Empty','Empty','NiagaraSpriteRendererProperties_0',4,'Mist','direct'),
  row('Empty003_9','Empty003','NiagaraSpriteRendererProperties_0',4,'Mist','direct'),
  row('Minimal001','Minimal001','NiagaraSpriteRendererProperties_0',53,'Glow','direct'),
  row('Minimal002_1','Minimal002','NiagaraSpriteRendererProperties_0',6,'Glow','direct'),
  row('Minimal004_2','Minimal004','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal006_0','Minimal006','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal008_4','Minimal008','NiagaraSpriteRendererProperties_0',54,'Glow','direct'),
  row('Minimal010_5','Minimal010','NiagaraSpriteRendererProperties_0',7,'Ring','direct'),
  row('Minimal011_7','Minimal011','NiagaraSpriteRendererProperties_0',79,'Glow','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',56,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_WeaponEmitter_006')
 z.route[sys]={role='DB.JinGua.Normal',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingHammer.BP_ZiMingJian_FlyingHammer_C']=true},actions={},sockets={},linked=true}
 z.colors[sys]={
  row('PE_Tip_CPU_0','PE_Tip_CPU','NiagaraMeshRendererProperties_0',67,'Body','mesh',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_003_Hammer.SM_FX_ZuoShang_Weapon_003_Hammer'},{['FresnelColor']=true}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_4','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('Minimal004_2','Minimal004','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal005_5','Minimal005','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',56,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_WeaponEmitter_008')
 z.route[sys]={role='NS_ZuoShang_WeaponEmitter_008',actors={['/PBZCombatAsset/ActorData/Mobs/054_ZuoShang/Weapon/BP_Bullet_ZuoShang_FlyingHammer_Big.BP_Bullet_ZuoShang_FlyingHammer_Big_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('PE_Tip_CPU_0','PE_Tip_CPU','NiagaraMeshRendererProperties_0',67,'Body','mesh',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_003_Hammer.SM_FX_ZuoShang_Weapon_003_Hammer'},{['FresnelColor']=true}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_4','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('Minimal004_2','Minimal004','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal005_5','Minimal005','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal007_2','Minimal007','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',56,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShang_WeaponEmitter_009')
 z.route[sys]={role='NS_ZuoShang_WeaponEmitter_009',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingGun.BP_ZiMingJian_FlyingGun_C']=true,['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_FlyingGun_HasDisapearSound.BP_ZiMingJian_FlyingGun_HasDisapearSound_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('PE_Tip_CPU_0','PE_Tip_CPU','NiagaraMeshRendererProperties_0',118,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_Weapon_005_Gun.SM_FX_ZuoShang_Weapon_005_Gun'},{['FresnelColor']=true}),
  row('NE_Template_BladeTrail','NE_Template_BladeTrail','NiagaraRibbonRendererProperties_0',1,'Trail','direct'),
  row('NE_Template_BladeTrail001_4','NE_Template_BladeTrail001','NiagaraRibbonRendererProperties_0',68,'Trail','direct'),
  row('Minimal004_2','Minimal004','NiagaraSpriteRendererProperties_0',71,'Aura','direct'),
  row('Minimal_2','Minimal','NiagaraSpriteRendererProperties_0',56,'Mist','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang/NS_ZuoShuang_LeiHuang_GunFire_401')
 z.route[sys]={role='NS_ZuoShuang_LeiHuang_GunFire_401',actors={['/PBZCombatAsset/ActorData/Players/Hun/Bullets/BP_ZiMingJian_MachineGun.BP_ZiMingJian_MachineGun_C']=true},actions={},sockets={}}
 z.colors[sys]={
  row('Minimal','Minimal','NiagaraMeshRendererProperties_0',119,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_LeiHuang_404.SM_FX_ZuoShang_LeiHuang_404'}),
  row('Minimal','Minimal','NiagaraMeshRendererProperties_1',119,'Body','direct',{'/PBZVFXPack/VFX/BattleFX/ZuoShang/Assets/SM_FX_ZuoShang_LeiHuang_403.SM_FX_ZuoShang_LeiHuang_403'}),
  row('Minimal006_0','Minimal006','NiagaraMeshRendererProperties_0',52,'Refraction','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Sphere_001_Front.SM_FX_Sphere_001_Front'}),
  row('Empty_0','Empty','NiagaraSpriteRendererProperties_0',120,'Spark','direct'),
  row('Minimal001','Minimal001','NiagaraSpriteRendererProperties_0',30,'Aura','direct'),
  row('Minimal003_0','Minimal003','NiagaraSpriteRendererProperties_0',44,'Mist','direct'),
  row('Minimal004_0','Minimal004','NiagaraSpriteRendererProperties_0',70,'Aura','direct'),
  row('NE_CopperDetail_02_0','NE_CopperDetail_02','NiagaraSpriteRendererProperties_0',121,'Aura','direct'),
  row('NiagaraEmitter_11','Empty002','NiagaraSpriteRendererProperties_0',122,'Debris','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/NS_ZuoShangLongTi_GroundHit_201')
 z.route[sys]={role='NS_ZuoShangLongTi_GroundHit_201',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('NE_CopperDetail_02_0','NE_CopperDetail_02','NiagaraSpriteRendererProperties_0',123,'Impact','direct'),
  row('NE_Energy_1','NE_Energy','NiagaraSpriteRendererProperties_0',55,'Impact','direct'),
  row('NE_Ref_0','NE_Ref','NiagaraSpriteRendererProperties_0',40,'Refraction','direct'),
  row('NE_Smoke_001_0','NE_Smoke_001','NiagaraSpriteRendererProperties_1',124,'Mist','direct'),
  row('NE_Sparks_0','NE_Sparks','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/NS_ZuoShangLongTi_Stab_201')
 z.route[sys]={role='NS_ZuoShangLongTi_Stab_201',actors={},actions={['GAAction_WeaponParticleFrame_C']=true,['GAAction_WeaponParticle_C']=true},sockets={}}
 z.colors[sys]={
  row('NE_Stab_Highlight_0','NE_Stab_Highlight','NiagaraMeshRendererProperties_0',107,'Spark','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Quad_004_Double.SM_FX_Quad_004_Double'}),
  row('NE_Stab_Ref_0','NE_Stab_Ref','NiagaraMeshRendererProperties_0',125,'Slash','direct',{'/PBZVFXPack/VFX/A_Meshes/FX_SM_Common/SM_FX_Airflow_105.SM_FX_Airflow_105'}),
  row('NE_BlueEnergy002_10','NE_BlueEnergy002','NiagaraSpriteRendererProperties_0',55,'Aura','direct'),
  row('NE_Stab_Dark_1','NE_Stab_Dark','NiagaraSpriteRendererProperties_0',126,'Aura','direct'),
  row('NE_Stab_Glow_0','NE_Stab_Glow','NiagaraSpriteRendererProperties_0',6,'Glow','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/NS_ZuoShangLongTi_TP_201')
 z.route[sys]={role='NS_ZuoShangLongTi_TP_201',actors={},actions={['GAAction_WeaponParticleFrame_C']=true},sockets={}}
 z.colors[sys]={
  row('NE_Energy_01_0','NE_Energy_01','NiagaraMeshRendererProperties_0',127,'Aura','direct',{'/PBZVFXPack/VFX/BattleFX/WuXuan/Asset/SM_FX_Cylinder_WuXuan_401.SM_FX_Cylinder_WuXuan_401'}),
  row('NE_Energy_02_0','NE_Energy_02','NiagaraMeshRendererProperties_0',128,'Aura','direct',{'/PBZVFXPack/VFX/BattleFX/WuXuan/Asset/SM_FX_Cylinder_WuXuan_401.SM_FX_Cylinder_WuXuan_401'}),
  row('NE_Energy_03_0','NE_Energy_03','NiagaraMeshRendererProperties_0',129,'Slash','direct',{'/PBZVFXPack/VFX/BattleFX/WuXuan/Asset/SM_FX_Cylinder_WuXuan_401.SM_FX_Cylinder_WuXuan_401'}),
  row('NE_Smoke_0','NE_Smoke','NiagaraSpriteRendererProperties_1',124,'Mist','direct'),
  row('NE_Spark_0','NE_Spark','NiagaraSpriteRendererProperties_0',13,'Spark','direct'),
 }
end
do local sys=asset('/PBZVFXPack/VFX/BattleFX/ZuoShang_LongTi/NS_ZuoShangLongTi_Trail_201')
 z.route[sys]={role='NS_ZuoShangLongTi_Trail_201',actors={},actions={['GAAction_WeaponParticle_C']=true},sockets={['none']=true,['root']=true,['spine_05']=true}}
 z.colors[sys]={
  row('NE_Ribbon_0','NE_Ribbon','NiagaraRibbonRendererProperties_0',130,'Trail','direct'),
  row('NE_Spark_0','NE_Spark','NiagaraSpriteRendererProperties_0',131,'Spark','direct'),
 }
end
local cfg=...
local profiles={}
if cfg.sword.id then
 local id=cfg.sword.id
 assert(id~='' and id~='__linked' and cfg.sword.da and cfg.sword.mesh,'invalid sword binding')
 local size=cfg.sword.overrides
 assert(size and type(size.half)=='number' and size.half>0 and type(size.center)=='number','provide sword dimensions: half, center')
 profiles[id]={da=cfg.sword.da,mesh=cfg.sword.mesh,rule=z,overrides=cfg.sword.overrides or {FXColor=false}}
end
-- Internal descriptor used by A46 during startup.
-- Keep the extra descriptor out of profile iteration.
return setmetatable(profiles,{__index=function(_,key)
 if key=='__linked' then return {rule=z,overrides={FXColor=false}} end
end})
