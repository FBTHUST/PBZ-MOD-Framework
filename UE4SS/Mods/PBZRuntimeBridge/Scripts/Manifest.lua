-- Stable IDs; this is a release allowlist, not the player's settings.
-- Dagger first: a clone's cosmetic blades must exist before the hand fit.
return {
 protocol=1, intervalMs=20,
 features={
  {id='DaggerFlight',enabled=false,every=1,entry='Features/Weapons/DaggerFlight/Module.lua',
   member='PBZProjectileManager',blueprint='BP_PBZ_ProjectileManager'},
  {id='PhantomBody',enabled=false,every=1,entry='Features/Characters/PhantomBody/Module.lua',
   member='PBZPhantomManager',blueprint='BP_PBZ_PhantomManager',legacy='PBZPhantomBody'},
  {id='SummonVisuals',enabled=false,every=2,entry='Features/Weapons/SummonVisuals/Module.lua',
   member='PBZSummonManager',blueprint='BP_PBZ_SummonManager',legacy='PBZSummonVisuals'}
 }
}
