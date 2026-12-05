// Homemade Sentry Turret - Config Patch
// Wrapper for the turret entity (sentry_gun). The patch points SENTRY_GUN.vscripts
// in custom_sentry.nut to this file. It loads the original sentry_turret.nut into
// this entity's scope unchanged, then applies the settings (ammo, hp) and makes the
// turret spawn its use target with sentry_cfg_use.nut instead of sentry_turret_use.nut.

IncludeScript("sentry_turret", this)

if ("SentryCfg" in getroottable())
{
	::SentryCfg.ApplyToTurretScope(this)
}
