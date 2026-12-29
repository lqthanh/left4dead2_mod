/*
 * Homemade Sentry Turret - Config Patch
 *
 * Runtime patch for "Homemade Sentry Turret" by Rectus (MIT License, (c) 2019 Rectus).
 * Does NOT override any file of the original mod. Instead:
 *   1. In every sentry weapon (scope from custom_sentry.nut) it sets
 *      SENTRY_GUN.vscripts = "sentry_cfg_turret", a wrapper that loads the original
 *      sentry_turret.nut and makes it spawn its use target with "sentry_cfg_use".
 *   2. sentry_cfg_use.nut loads the original sentry_turret_use.nut and then calls
 *      SentryCfg.ApplyToUseScope(), so the settings are in place before the
 *      entity finishes spawning.
 *   3. Fallback: use targets that already exist (placed before the patch ran) are
 *      patched directly in their script scope.
 *
 * Settings file: left4dead2/ems/cwb/sentry_cfg/setting.cfg
 * (created with default values if it does not exist, read on every map load).
 * Runs on the server/host only.
 */

::SentryCfg <-
{
	VERSION = "1.0"
	CFG_PATH = "cwb/sentry_cfg/setting.cfg"   // relative to left4dead2/ems/
	PATCHER_NAME = "sentry_cfg_patcher"
	THINK_INTERVAL = 0.5                      // seconds between scans
	FIRE_INTERVAL_TOLERANCE = 0.005           // seconds, used by fix_high_tick

	TURRET_SCRIPT = "sentry_cfg_turret"
	USE_SCRIPT = "sentry_cfg_use"

	// fire_sound_custom = true: played instead of the sound of the original turret script.
	// New sounds need an entry in sound/sound.cache (build_sound_cache.ps1 creates it).
	ORIGINAL_FIRE_SOUND = "SMG.Fire"
	// One gunshot each, relative to sound/. The files are identical copies, used in turn: the
	// same ambient sound does not start again on an entity while it is still playing.
	FIRE_SOUNDS = ["sentry_cfg/smg_fire_1.wav", "sentry_cfg/smg_fire_2.wav", "sentry_cfg/smg_fire_3.wav"]
	FIRE_SOUND_VOLUME = 1.0                   // 0.0 - 1.0
	FIRE_SOUND_LEVEL = 80                     // dB, how far it carries; 80 = same as SMG.Fire

	// pickup_thirdperson = false: the pick-up is cancelled when the player
	// releases USE, is incapacitated or moves farther than this from the turret.
	FP_CHECK_INTERVAL = 0.1
	FP_MAX_DISTANCE = 150
	IN_USE = 32

	// Settings, in the order they are written to setting.cfg.
	// type: "bool", "int" or "float". min / max (numbers only): values outside are clamped.
	// The "min: n; max: n;" part of the comment in setting.cfg is generated from min / max.
	SCHEMA =
	[
		{ key = "pickup_thirdperson", type = "bool", def = true,
			desc = "true = original (third person view + use progress bar), false = stay in first person (progress shown on the turret panel)" },
		{ key = "pickup_hold_time", type = "float", def = 0.3, min = 0.1, max = 2.0,
			desc = "seconds: tap USE shorter than this = rearm, hold longer = start picking up" },
		{ key = "pickup_duration", type = "float", def = 2.0, min = 0.1, max = 10.0,
			desc = "seconds to keep holding USE after pickup_hold_time until the turret is picked up" },
		{ key = "place_hold_time", type = "float", def = 0.2, min = 0.0, max = 2.0,
			desc = "seconds to hold attack before the placement preview appears" },
		{ key = "place_distance", type = "int", def = 128, min = 64, max = 512,
			desc = "max distance (units) from the player to the placement point" },
		{ key = "give_pistol", type = "bool", def = true,
			desc = "true = original (get a pistol when placing if sv_infinite_ammo is off, pistol removed when picking up), false = never touch the pistol" },
		{ key = "progressbar_info", type = "bool", def = true,
			desc = "true = original (turret panel bar shows ammo), false = bar shows HP" },
		{ key = "ammo", type = "int", def = 500, min = 1, max = 10000,
			desc = "turret max ammo" },
		{ key = "ammo_text", type = "bool", def = false,
			desc = "true = show ammo on the turret panel, e.g. Ammo: 250/500(50%)" },
		// min 0.01: Rearm() divides by it.
		{ key = "ammo_rearm_cost", type = "float", def = 0.34, min = 0.01, max = 1.0,
			desc = "fraction of the player's max reserve ammo needed to refill an empty turret (0.34 = 34%)" },
		{ key = "damage", type = "int", def = 20, min = 0, max = 1000,
			desc = "damage per bullet" },
		{ key = "damage_common", type = "float", def = 0.7, min = 0.0, max = 10.0,
			desc = "damage multiplier vs common infected" },
		{ key = "damage_special", type = "float", def = 1.5, min = 0.0, max = 10.0,
			desc = "damage multiplier vs special infected (except Tank)" },
		{ key = "damage_tank", type = "float", def = 1.5, min = 0.0, max = 10.0,
			desc = "damage multiplier vs Tank" },
		{ key = "damage_witch", type = "float", def = 1.4, min = 0.0, max = 10.0,
			desc = "damage multiplier vs Witch" },
		{ key = "damage_survivor", type = "float", def = 0.3, min = 0.0, max = 10.0,
			desc = "damage multiplier vs survivors (also x friendly fire factor of the difficulty: 0 on Easy/Normal)" },
		// min 0.05 = THINK_INTERVAL of sentry_turret.nut: the turret cannot fire faster.
		{ key = "fire_interval", type = "float", def = 0.05, min = 0.05, max = 2.0,
			desc = "seconds between shots (0.05 = 20 shots/s, the fastest possible); rounded up to a multiple of 0.05" },
		{ key = "fire_range", type = "int", def = 500, min = 64, max = 2000,
			desc = "range (units) in which the turret finds and tracks targets" },
		{ key = "fire_distance", type = "int", def = 768, min = 64, max = 4096,
			desc = "max distance (units) a bullet travels; keep it >= fire_range" },
		{ key = "fire_spread", type = "float", def = 15.0, min = 0.0, max = 45.0,
			desc = "max bullet spread (degrees), 0 = every shot is perfectly accurate" },
		// min 1: TraceShot() takes a modulo by it.
		{ key = "fire_perfect_interval", type = "int", def = 12, min = 1, max = 100,
			desc = "every Nth shot is perfectly accurate (no spread), 1 = every shot" },
		{ key = "fire_recoil", type = "float", def = 1.0, min = 0.0, max = 5.0,
			desc = "recoil multiplier: each shot shakes and bumps the turret base, 1.0 = original, 0 = no recoil (turret stays in place)" },
		{ key = "fire_sound_custom", type = "bool", def = false,
			desc = "false = original (SMG sound of the game, changes with SMG sound mods), true = own sound of this addon (players without this addon hear no gunshots)" },
		{ key = "fix_high_tick", type = "bool", def = false,
			desc = "false = original, true = fixes uneven firing (and stuttering fire sound) on servers with a high tick rate, e.g. 100; the turret then fires faster there: about 18-20 instead of 10-12 shots/s with fire_interval = 0.05" },
		{ key = "track_rate", type = "int", def = 150, min = 10, max = 1000,
			desc = "how fast the turret turns toward its target (degrees/s)" },
		{ key = "scan_rotate", type = "bool", def = true,
			desc = "true = original (turret rotates to scan while it has no target), false = it stays still" },
		{ key = "scan_rotate_rate", type = "int", def = 45, min = 1, max = 360,
			desc = "how fast the turret rotates while scanning (degrees/s)" },
		{ key = "hp", type = "int", def = 200, min = 1, max = 10000,
			desc = "turret health" },
		{ key = "hp_text", type = "bool", def = false,
			desc = "true = show HP on the turret panel, e.g. HP: 150/200(75%)" },
		{ key = "aggro_distance", type = "int", def = 64, min = 0, max = 512,
			desc = "common infected / special infected bots closer than this (units) are ordered to attack the turret, 0 = off" }
	]

	settings = {}
}


function SentryCfg::Log(msg)
{
	printl("[sentry_cfg] " + msg)
}


// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

function SentryCfg::ToBool(val, def)
{
	switch (typeof val)
	{
		case "bool":    return val
		case "integer": return val != 0
		case "float":   return val != 0.0
	}
	return def
}

function SentryCfg::ToNumber(val, def, isInt, min, max)
{
	local t = typeof val
	if (t != "integer" && t != "float") { return def }
	val = isInt ? val.tointeger() : val.tofloat()
	if (val < min) { return min }
	if (val > max) { return max }
	return val
}

// Value as it is written in setting.cfg (floats always with a decimal point).
function SentryCfg::FormatValue(item, val)
{
	if (item.type == "float")
	{
		local str = val.tostring()
		return (str.find(".") == null && str.find("e") == null) ? str + ".0" : str
	}
	return val.tostring()
}

function SentryCfg::BuildDefaultCfgText()
{
	local text = "{\n"
	foreach (item in SCHEMA)
	{
		local limits = ("min" in item)
			? "min: " + FormatValue(item, item.min) + "; max: " + FormatValue(item, item.max) + "; "
			: ""
		text += "\t" + item.key + " = " + FormatValue(item, item.def) + " // " + limits + item.desc + "\n"
	}
	return text + "}\n"
}

function SentryCfg::LoadSettings()
{
	local s = {}
	foreach (item in SCHEMA) { s[item.key] <- item.def }

	local text = FileToString(CFG_PATH)

	if (text == null || text == "")
	{
		StringToFile(CFG_PATH, BuildDefaultCfgText())
		Log("Settings file not found, created default: ems/" + CFG_PATH)
	}
	else
	{
		local parsed = null
		try
		{
			// The file is a Squirrel table literal (// comments are allowed).
			parsed = compilestring("return " + text)()
		}
		catch (err)
		{
			Log("ERROR parsing ems/" + CFG_PATH + ": " + err + " -> using defaults")
		}

		if (typeof parsed == "table")
		{
			foreach (item in SCHEMA)
			{
				local val = (item.key in parsed) ? parsed[item.key] : null
				s[item.key] = (item.type == "bool")
					? ToBool(val, item.def)
					: ToNumber(val, item.def, item.type == "int", item.min, item.max)
			}
		}
		else if (parsed != null)
		{
			Log("ERROR: ems/" + CFG_PATH + " must contain a { ... } table -> using defaults")
		}
	}

	settings = s

	local line = "Settings:"
	foreach (item in SCHEMA) { line += " " + item.key + "=" + FormatValue(item, s[item.key]) }
	Log(line)

	if (s.fire_range > s.fire_distance)
	{
		Log("WARNING: fire_range (" + s.fire_range + ") > fire_distance (" + s.fire_distance
			+ "): the turret will shoot at targets its bullets cannot reach")
	}
}


// ---------------------------------------------------------------------------
// Replacement for OnUseStart() in sentry_turret_use.nut, used when
// pickup_thirdperson = false.
// Same flow as the original: tap USE = rearm, hold USE longer than
// USETIME_BEFORE_BAR (pickup_hold_time) = start picking up. But instead of
// returning true (which starts the engine's use action: third person view +
// use progress bar), it keeps returning false, so the player stays in first person.
// SentryCfgFPCheck() then tracks the hold, shows the progress on the turret's
// panel and picks the turret up after another USE_TIME (pickup_duration) seconds.
// Bound to the use target's script scope, so every name below refers to that
// entity's variables and functions, exactly like the original function.
// ---------------------------------------------------------------------------

SentryCfg.OnUseStartFP <- function()
{
	if (!turretEnt || !turretEnt.IsValid())
	{
		self.Kill()
		return
	}

	if (!enabled) { return false }

	// Already picking up: SentryCfgFPCheck() handles the rest.
	if (isUsed) { return false }

	if (timeUseStart == 0)
	{
		timeUseStart = Time()
		prop = GetUseProp()
		usingPlayer = GetUsingPlayer()

		DoEntFire("!self", "CallScriptFunction", "ResetUse", USETIME_BEFORE_BAR, self, self)

		return false
	}
	else if (Time() < USETIME_BEFORE_BAR + timeUseStart)
	{
		return false
	}

	// Held long enough: start picking up (isUsed = true also stops ResetUse from rearming).
	self.SetProgressBarText("Recovering...")
	self.SetProgressBarSubText("")
	isUsed = true

	prop = GetUseProp()
	usingPlayer = GetUsingPlayer()
	self.SetProgressBarCurrentProgress(0.0)
	__sentrycfg_pickStart <- Time()

	EmitSoundOn("Player.AmmoPackUse", prop)
	SentryCfgFPCheck()

	// false = do not start the engine use action (no third person view).
	return false
}

// Runs every FP_CHECK_INTERVAL seconds while picking up in first person.
SentryCfg.FPCheck <- function()
{
	if (!isUsed) { return }

	if (!turretEnt || !turretEnt.IsValid())
	{
		self.Kill()
		return
	}

	local cfg = ::SentryCfg
	local cancel = !usingPlayer || !usingPlayer.IsValid()
		|| (usingPlayer.GetButtonMask() & cfg.IN_USE) == 0
		|| usingPlayer.IsIncapacitated()
		|| usingPlayer.IsDead()
		|| (prop && prop.IsValid() && (usingPlayer.GetOrigin() - prop.GetOrigin()).Length() > cfg.FP_MAX_DISTANCE)

	if (cancel)
	{
		// Same clean-up as the original when the player lets go of USE during the use action.
		OnUseStop(0)
		timeUseStart = 0
		return
	}

	local elapsed = Time() - __sentrycfg_pickStart
	if (elapsed >= USE_TIME)
	{
		if (prop && prop.IsValid()) { StopSoundOn("Player.AmmoPackUse", prop) }
		OnUseFinished()
		return
	}

	// Shows the pick-up progress on the panel that appears when looking at the turret.
	self.SetProgressBarCurrentProgress(elapsed)
	DoEntFire("!self", "CallScriptFunction", "SentryCfgFPCheck", cfg.FP_CHECK_INTERVAL, self, self)
}


// ---------------------------------------------------------------------------
// give_pistol = false: replacements for PlaceSentry() in custom_sentry.nut and
// OnUseFinished() in sentry_turret_use.nut. Copies of the original functions
// with only the pistol lines removed. Bound to the weapon / use target scope.
// ---------------------------------------------------------------------------

// Original: gives a pistol after placing (when sv_infinite_ammo is off).
SentryCfg.PlaceSentryNoPistol <- function()
{
	if (!placing) { return }
	placing = false
	if (!currentPlayer) { return }

	local infAmmoCvar = Convars.GetFloat("sv_infinite_ammo") > 0

	EmitSoundOnClient("Player.PickupWeapon", currentPlayer)

	SENTRY_PROP.origin = placePoint + PLACE_OFFSET
	SENTRY_PROP.angles = currentPlayer.GetAngles()
	SENTRY_GUN.origin = placePoint + PLACE_OFFSET
	SENTRY_GUN.angles = currentPlayer.GetAngles()
	local sentryBase = g_ModeScript.CreateSingleSimpleEntityFromTable(SENTRY_PROP)
	sentryBase.SetHealth(200)

	SENTRY_GUN.parentname = sentryBase.GetName()
	local sentry = g_ModeScript.CreateSingleSimpleEntityFromTable(SENTRY_GUN)

	if (sentry.ValidateScriptScope())
	{
		sentry.GetScriptScope().Initialize(currentPlayer, weaponController, ammoFrac)
	}

	if (!infAmmoCvar)
	{
		// No pistol given: the secondary slot is left empty.
		self.Kill()
	}
}

// Original: removes the player's pistol before giving the sentry back.
// Here the pistol is kept; GiveItem("sentry") then drops it like any other
// secondary weapon. Also safe when the secondary slot is empty (no pistol was given).
SentryCfg.OnUseFinishedNoPistol <- function()
{
	EmitSoundOnClient("Player.PickupWeapon", usingPlayer)
	self.StopUse()
	self.CanShowBuildPanel(false)

	local ammoLeft = turretEnt.GetScriptScope().GetAmmoFraction()

	local equippedWep = GetPlayerSecondaryWeapon(usingPlayer)
	local equippedClass = (equippedWep && equippedWep.IsValid()) ? equippedWep.GetClassname() : ""

	if (Convars.GetFloat("sv_infinite_ammo") <= 0 || equippedClass != "weapon_melee")
	{
		usingPlayer.GiveItem("sentry")

		local newSentry = GetPlayerSecondaryWeapon(usingPlayer)

		if (newSentry)
		{
			newSentry.ValidateScriptScope()
			newSentry.GetScriptScope().ammoFrac = ammoLeft
		}
	}

	if (turretEnt) { turretEnt.Kill() }
	if (prop) { prop.Kill() }
	self.Kill()
}


// ---------------------------------------------------------------------------
// Turret panel display (progressbar_info, ammo_text, hp_text).
// Replacements for Think() and OnUseStop() in sentry_turret_use.nut and a wrapper
// for its Initialize(). They do the same as the originals, but the idle panel
// (shown when looking at the turret) is drawn by SentryCfgUpdatePanel().
// Bound to the use target's script scope.
// ---------------------------------------------------------------------------

// Returns { ammo, ammoFrac, hp, hpFrac } of the turret this use target belongs to.
function SentryCfg::GetTurretStats(turret)
{
	local s = settings
	local stats = { ammo = 0, ammoFrac = 0.0, hp = 0, hpFrac = 0.0 }
	if (!turret || !turret.IsValid()) { return stats }

	local scope = turret.GetScriptScope()
	stats.ammoFrac = scope.GetAmmoFraction()
	stats.ammo = (("Gun" in scope) && ("ammoLeft" in scope.Gun))
		? scope.Gun.ammoLeft.tointeger()
		: (stats.ammoFrac * s.ammo).tointeger()

	local baseEnt = turret.GetMoveParent()
	if (baseEnt && baseEnt.IsValid())
	{
		stats.hp = baseEnt.GetHealth()
		if (stats.hp < 0) { stats.hp = 0 }
		stats.hpFrac = stats.hp.tofloat() / s.hp.tofloat()
		if (stats.hpFrac > 1.0) { stats.hpFrac = 1.0 }
	}
	return stats
}

// Sub text + bar of the idle panel. Called only while not picking up.
SentryCfg.UpdatePanel <- function()
{
	local cfg = ::SentryCfg
	local s = cfg.settings
	local st = cfg.GetTurretStats(turretEnt)
	ammoLeftFrac = st.ammoFrac

	local ammoStr = format("Ammo: %d/%d(%d%%)", st.ammo, s.ammo, (st.ammoFrac * 100).tointeger())
	local hpStr = format("HP: %d/%d(%d%%)", st.hp, s.hp, (st.hpFrac * 100).tointeger())

	// The stat shown by the bar always comes first, so the sub text also labels the bar.
	local parts = []
	if (s.progressbar_info)
	{
		if (s.ammo_text) { parts.append(ammoStr) }
		if (s.hp_text)   { parts.append(hpStr) }
	}
	else
	{
		if (s.hp_text)   { parts.append(hpStr) }
		if (s.ammo_text) { parts.append(ammoStr) }
	}

	local sub = ""
	if (parts.len() == 0)
	{
		sub = s.progressbar_info ? "Ammo left" : "HP left"   // original label: "Ammo left"
	}
	else
	{
		sub = parts[0]
		for (local i = 1; i < parts.len(); i++) { sub += " | " + parts[i] }
	}

	self.SetProgressBarSubText(sub)
	self.SetProgressBarCurrentProgress((s.progressbar_info ? st.ammoFrac : st.hpFrac) * USE_TIME)
}

SentryCfg.InitializeDisplay <- function(turret)
{
	__sentrycfg_origInit(turret)
	SentryCfgUpdatePanel()
}

SentryCfg.ThinkDisplay <- function()
{
	if (!turretEnt || !turretEnt.IsValid())
	{
		self.Kill()
		return
	}

	ammoLeftFrac = turretEnt.GetScriptScope().GetAmmoFraction()
	if (!isUsed) { SentryCfgUpdatePanel() }
	return 0.2
}

SentryCfg.OnUseStopDisplay <- function(timeUsed)
{
	isUsed = false
	StopSoundOn("Player.AmmoPackUse", prop)
	self.SetProgressBarText("Use to rearm. Hold to pick up")
	if (turretEnt && turretEnt.IsValid()) { SentryCfgUpdatePanel() }
}

// True when the display settings differ from the original mod.
function SentryCfg::IsCustomDisplay()
{
	local s = settings
	return s.ammo_text || s.hp_text || !s.progressbar_info
}


// ---------------------------------------------------------------------------
// Turret: ammo, damage, fire, recoil, track/scan, hp, aggro
// ---------------------------------------------------------------------------

// Wraps Initialize() of sentry_turret.nut: the original sets the HP in
// PlaceSentry() right before calling it, so the HP is overridden afterwards.
SentryCfg.TurretInitialize <- function(player, controller, ammoFrac)
{
	__sentrycfg_origInit(player, controller, ammoFrac)

	if (turretBase && turretBase.IsValid())
	{
		try { turretBase.SetMaxHealth(::SentryCfg.settings.hp) } catch (err) {}
		turretBase.SetHealth(::SentryCfg.settings.hp)
	}
}

// Replacement for FireWeapon() in sentry_turret.nut, used when fire_recoil != 1.0.
// Same as the original, with the recoil impulses on the turret base scaled by fire_recoil.
// Bound to the turret's script scope.
SentryCfg.TurretFireWeapon <- function()
{
	local muzzlePos = MathUtils.TransformPosLocalToWorld(MUZZLE_OFFSET, self)
	local hasAmmo = Gun.FireWeapon(muzzlePos, self.GetAngles())

	if (!hasAmmo) { return false }

	local recoil = ::SentryCfg.settings.fire_recoil
	if (recoil > 0 && turretBase && turretBase.IsValid())
	{
		local magnitude = RandomFloat(-100, 700) * recoil
		local worldImpulseAxis = RotateOrientation(self.GetAngles(), QAngle(0, -76, 0)).ToQuat()
		local angImpulseAxis = MathUtils.QuaternionMultiply(worldImpulseAxis,
			turretBase.GetAngles().ToQuat().Invert()).ToQAngle().Forward()

		turretBase.ApplyLocalAngularVelocityImpulse(angImpulseAxis * magnitude)
		turretBase.ApplyAbsVelocityImpulse((Vector(0, 0, 25) + self.GetAngles().Forward() * 8) * recoil)
	}
	return true
}

// Used as EmitSoundOn() inside Gun (sentry_turret_weapon.nut) when fire_sound_custom = true.
// Gun.FireWeapon() calls it on every shot. EmitSoundOn() plays a .wav file without distance
// falloff (only sounds from the game's sound scripts have one), so EmitAmbientSoundOn() is
// used, which takes the sound level. The random pitch is the same as for SMG.Fire.
// Bound to the turret's Gun table.
SentryCfg.GunEmitSoundOn <- function(sound, ent)
{
	local cfg = ::SentryCfg
	if (sound != cfg.ORIGINAL_FIRE_SOUND)
	{
		::EmitSoundOn(sound, ent)
		return
	}

	__sentrycfg_soundIndex = (__sentrycfg_soundIndex + 1) % cfg.FIRE_SOUNDS.len()
	::EmitAmbientSoundOn(cfg.FIRE_SOUNDS[__sentrycfg_soundIndex], cfg.FIRE_SOUND_VOLUME, cfg.FIRE_SOUND_LEVEL, RandomInt(97, 103), ent)
}

// Called by sentry_cfg_turret.nut right after the original sentry_turret.nut is loaded.
function SentryCfg::ApplyToTurretScope(scope)
{
	local s = settings

	// Gun = sentry_turret_weapon.nut. Gun.Initialize() sets ammoLeft = AMMO_MAX * ammoFrac,
	// so setting AMMO_MAX here is enough; Rearm() scales with it too.
	if (("Gun" in scope) && ("AMMO_MAX" in scope.Gun))
	{
		local gun = scope.Gun
		gun.AMMO_MAX = s.ammo
		gun.ammoLeft = s.ammo

		// Rearm(): refilling from empty costs REARM_AMMO_USE_FRAC of the player's max reserve.
		gun.REARM_AMMO_USE_FRAC = s.ammo_rearm_cost

		// TraceShot(): damage = SHOT_DAMAGE * <target multiplier>
		// (survivors: also * friendly fire factor of the difficulty).
		gun.SHOT_DAMAGE = s.damage
		gun.COMMON_DAMAGE_MULTIPLIER = s.damage_common
		gun.SI_DAMAGE_MULTIPLIER = s.damage_special
		gun.TANK_DAMAGE_MULTIPLIER = s.damage_tank
		gun.WITCH_DAMAGE_MULTIPLIER = s.damage_witch
		gun.SURVIVOR_DAMAGE_MULTIPLIER = s.damage_survivor

		// TraceShot(): bullet length, spread, and every Nth shot without spread.
		gun.SHOT_DISTANCE = s.fire_distance
		gun.SHOT_SPREAD_RADIUS = s.fire_spread
		gun.PERFECT_SHOT_INTERVAL = s.fire_perfect_interval

		// FireWeapon(): the sound name is written inside the function. The name EmitSoundOn
		// is looked up in Gun first, so only the calls made by Gun are redirected.
		if (s.fire_sound_custom)
		{
			gun.__sentrycfg_soundIndex <- 0
			gun.EmitSoundOn <- GunEmitSoundOn.bindenv(gun)
		}
	}

	// Think(): fires when Time() > lastFireTime + FIRE_INTERVAL. Think runs every
	// THINK_INTERVAL (0.05 s), so the real interval is rounded up to a multiple of it.
	// fix_high_tick: at high tick rates (e.g. 100) Think often runs exactly FIRE_INTERVAL
	// after the last shot, which is not ">", so the turret skips a turn and fires unevenly.
	// A slightly lower value lets it fire on that turn.
	if ("FIRE_INTERVAL" in scope)
	{
		scope.FIRE_INTERVAL = s.fix_high_tick ? s.fire_interval - FIRE_INTERVAL_TOLERANCE : s.fire_interval
	}

	// TRACK_RANGE: finding targets, keeping a target, and the target weights.
	if ("TRACK_RANGE" in scope) { scope.TRACK_RANGE = s.fire_range }

	// TrackTarget(): turns at most TRACK_RATE_H * TRACK_INTERVAL degrees per step (0.1 s).
	if ("TRACK_RATE_H" in scope) { scope.TRACK_RATE_H = s.track_rate }

	// Think() SCANNING: rotates SCAN_ROTATE_RATE degrees/s when SCAN_ROTATE is true.
	if ("SCAN_ROTATE" in scope) { scope.SCAN_ROTATE = s.scan_rotate }
	if ("SCAN_ROTATE_RATE" in scope) { scope.SCAN_ROTATE_RATE = s.scan_rotate_rate }

	// AggroEnemiesInRange() (every 1 s while tracking/firing): infected within
	// INFECTED_AGGRO_DISTANCE are ordered to attack the turret.
	if ("INFECTED_AGGRO_DISTANCE" in scope) { scope.INFECTED_AGGRO_DISTANCE = s.aggro_distance }

	// FireWeapon(): the recoil values are written inside the function, so it is replaced
	// (only when changed; with 1.0 the original function runs).
	if (s.fire_recoil != 1.0 && ("FireWeapon" in scope))
	{
		scope.FireWeapon <- TurretFireWeapon.bindenv(scope)
	}

	if ("Initialize" in scope)
	{
		scope.__sentrycfg_origInit <- scope.Initialize
		scope.Initialize <- TurretInitialize.bindenv(scope)
	}

	if ("SENTRY_USE_TARGET" in scope)
	{
		scope.SENTRY_USE_TARGET.vscripts = USE_SCRIPT
	}
}


function SentryCfg::Precache()
{
	if (!settings.fire_sound_custom) { return }
	foreach (sound in FIRE_SOUNDS)
	{
		try { PrecacheSound(sound) } catch (err) { Log("ERROR: could not precache " + sound + ": " + err) }
	}
}


// ---------------------------------------------------------------------------
// Patching
// ---------------------------------------------------------------------------

// A scope created from sentry_turret_use.nut has these members.
function SentryCfg::IsUseScope(scope)
{
	return scope != null
		&& ("OnUseStart" in scope)
		&& ("OnUseFinished" in scope)
		&& ("USE_TIME" in scope)
		&& ("USETIME_BEFORE_BAR" in scope)
		&& ("turretEnt" in scope)
}

// A scope created from custom_sentry.nut has these members.
function SentryCfg::IsSentryWeaponScope(scope)
{
	return scope != null
		&& ("PlaceSentry" in scope)
		&& ("SENTRY_GUN" in scope)
		&& (typeof scope.SENTRY_GUN == "table")
		&& ("vscripts" in scope.SENTRY_GUN)
}

// Applies the settings to a use target scope.
// refresh = true when the use target is already initialized (fallback patch),
// so the progress bar is re-scaled to the new USE_TIME.
function SentryCfg::ApplyToUseScope(scope, refresh)
{
	local s = settings

	// USE_TIME (pickup_duration) is the pick-up time after the hold time, in both modes.
	// It is the progress bar length in both modes. The idle panel shows ammo as
	// ammoLeftFrac * USE_TIME of USE_TIME, so changing it does not change the ammo display.
	scope.USE_TIME = s.pickup_duration

	// USETIME_BEFORE_BAR: tap shorter than this = rearm, hold longer = pick up.
	scope.USETIME_BEFORE_BAR = s.pickup_hold_time

	if (!s.pickup_thirdperson)
	{
		scope.__sentrycfg_pickStart <- 0
		scope.OnUseStart <- OnUseStartFP.bindenv(scope)
		scope.SentryCfgFPCheck <- FPCheck.bindenv(scope)
	}

	if (!s.give_pistol)
	{
		scope.OnUseFinished <- OnUseFinishedNoPistol.bindenv(scope)
	}

	if (IsCustomDisplay())
	{
		scope.SentryCfgUpdatePanel <- UpdatePanel.bindenv(scope)
		scope.Think <- ThinkDisplay.bindenv(scope)
		scope.OnUseStop <- OnUseStopDisplay.bindenv(scope)
		if (!("__sentrycfg_origInit" in scope))
		{
			scope.__sentrycfg_origInit <- scope.Initialize
			scope.Initialize <- InitializeDisplay.bindenv(scope)
		}
	}

	scope.__sentrycfg <- true

	if (refresh && scope.enabled && !scope.isUsed && ("self" in scope) && scope.self && scope.self.IsValid())
	{
		scope.self.SetProgressBarFinishTime(scope.USE_TIME)
		if (IsCustomDisplay()) { scope.SentryCfgUpdatePanel() }
		else { scope.self.SetProgressBarCurrentProgress(scope.ammoLeftFrac * scope.USE_TIME) }
	}
}

function SentryCfg::TryPatchWeapon(ent)
{
	if (ent == null || !ent.IsValid()) { return }
	local scope = ent.GetScriptScope()
	if (!IsSentryWeaponScope(scope)) { return }

	local patched = false

	if (scope.SENTRY_GUN.vscripts != TURRET_SCRIPT)
	{
		scope.SENTRY_GUN.vscripts = TURRET_SCRIPT
		patched = true
	}

	// OnFireTick(): hold attack PLACE_HOLD_DELAY seconds before the placement preview.
	// TracePlacePoint(): placement point at most TRACE_MAX_DISTANCE units away.
	if (("PLACE_HOLD_DELAY" in scope) && scope.PLACE_HOLD_DELAY != settings.place_hold_time)
	{
		scope.PLACE_HOLD_DELAY = settings.place_hold_time
		patched = true
	}
	if (("TRACE_MAX_DISTANCE" in scope) && scope.TRACE_MAX_DISTANCE != settings.place_distance)
	{
		scope.TRACE_MAX_DISTANCE = settings.place_distance
		patched = true
	}

	// Re-patch if something (e.g. a re-run of the original script) replaced it.
	if (!settings.give_pistol && !(("__sentrycfg_place" in scope) && scope.PlaceSentry == scope.__sentrycfg_place))
	{
		local fn = PlaceSentryNoPistol.bindenv(scope)
		scope.PlaceSentry <- fn
		scope.__sentrycfg_place <- fn
		patched = true
	}

	if (patched) { Log("Patched sentry weapon " + ent) }
}

function SentryCfg::TryPatchUseTarget(ent)
{
	if (ent == null || !ent.IsValid()) { return }
	local scope = ent.GetScriptScope()
	if (!IsUseScope(scope)) { return }
	if ("__sentrycfg" in scope) { return }

	ApplyToUseScope(scope, true)
	Log("Patched existing sentry use target " + ent)
}

function SentryCfg::Scan()
{
	local ent = null
	while (ent = Entities.FindByClassname(ent, "weapon_melee"))
	{
		TryPatchWeapon(ent)
	}

	ent = null
	while (ent = Entities.FindByClassname(ent, "point_script_use_target"))
	{
		TryPatchUseTarget(ent)
	}
}

function SentryCfg::StartPatcher()
{
	if (Entities.FindByName(null, PATCHER_NAME) != null) { return }

	local ent = SpawnEntityFromTable("info_target", { targetname = PATCHER_NAME, origin = Vector(0, 0, 0) })
	if (ent == null)
	{
		Log("ERROR: could not create patcher entity")
		return
	}
	ent.ValidateScriptScope()
	ent.GetScriptScope().PatcherThink <- function()
	{
		::SentryCfg.Scan()
		return ::SentryCfg.THINK_INTERVAL
	}
	AddThinkToEnt(ent, "PatcherThink")
	Log("Patcher started (v" + VERSION + ")")
}


// ---------------------------------------------------------------------------
// Init
// ---------------------------------------------------------------------------

SentryCfg.LoadSettings()
SentryCfg.Precache()

::SentryCfgEvents <-
{
	function OnGameEvent_round_start(params)
	{
		::SentryCfg.StartPatcher()
	}
}
__CollectGameEventCallbacks(::SentryCfgEvents)

// Also try right away (round_start may already have fired on this map).
try { SentryCfg.StartPatcher() } catch (err) { SentryCfg.Log("Deferred patcher start: " + err) }
