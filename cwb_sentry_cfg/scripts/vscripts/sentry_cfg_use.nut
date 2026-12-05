// Homemade Sentry Turret - Config Patch
// Wrapper for the turret's use target (point_script_use_target). Loads the
// original sentry_turret_use.nut into this entity's scope unchanged, then applies
// the settings from ems/cwb/sentry_cfg/setting.cfg before the entity finishes spawning.

IncludeScript("sentry_turret_use", this)

if ("SentryCfg" in getroottable())
{
	::SentryCfg.ApplyToUseScope(this, false)
}
