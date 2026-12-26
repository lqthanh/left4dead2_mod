// Makeshift Flamethrower - Config Patch
// Wrapper for the weapon script. The patch points the Custom Weapon Base to this
// file. It loads the original custom_flamethrower.nut into this weapon's scope
// unchanged, then applies the settings from ems/cwb/flame_cfg/setting.cfg.

IncludeScript("custom_flamethrower", this)

if ("FlameCfg" in getroottable())
{
	::FlameCfg.ApplyToWeaponScope(this)
}
