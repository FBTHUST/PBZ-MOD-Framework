-- Extension-owned data only; full /Game/.../Object.Object paths, not package names.
-- No defaults: absent bindings leave the corresponding custom visual unregistered.
return {
 projectile={}, -- id, da, mesh, material; also set FlightRule on the UE component
 sword={},      -- id, da, mesh, optional overrides
 hammer={},     -- id, mesh
 sectionMask=nil, -- optional material object path
}
