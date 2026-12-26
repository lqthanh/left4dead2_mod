/*
 * Deployable Ammo Pack - Config Patch
 *
 * Runtime patch for "Deployable Ammo Pack" by Rectus (MIT License, (c) 2017 Rectus).
 * Does NOT override custom_ammo_pack.nut. Instead it finds every entity whose
 * script scope was created from custom_ammo_pack.nut and replaces its DropAmmo()
 * function with the configurable version below.
 *
 * Settings file: left4dead2/ems/cwb/ammo_cfg/setting.cfg
 * (created with default values if it does not exist, read on every map load).
 * Runs on the server/host only.
 */

::AmmoCfg <-
{
	VERSION = "1.0"
	CFG_PATH = "cwb/ammo_cfg/setting.cfg"     // relative to left4dead2/ems/
	PATCHER_NAME = "ammo_cfg_patcher"
	THINK_INTERVAL = 0.5        // seconds between scans of weapon_melee entities
	FULL_SCAN_EVERY = 10        // every N thinks, also scan all entities (fallback)

	// Settings, in the order they are written to setting.cfg.
	// type: "bool", "int" or "float". min / max (numbers only): values outside are clamped.
	// The "min: n; max: n;" part of the comment in setting.cfg is generated from min / max.
	SCHEMA =
	[
		{ key = "give_pistol", type = "bool", def = true,
			desc = "true = original (get a pistol after deploying the pack if sv_infinite_ammo is off), false = no pistol" },
		{ key = "ammo_pile_chance", type = "int", def = 100, min = 0, max = 100,
			desc = "percent chance to drop an ammo pile, 0 = never, 100 = always" },
		{ key = "ammo_explosive_chance", type = "int", def = 0, min = 0, max = 100,
			desc = "percent chance to drop an explosive ammo pack" },
		{ key = "ammo_incendiary_chance", type = "int", def = 0, min = 0, max = 100,
			desc = "percent chance to drop an incendiary ammo pack" },
		{ key = "laser_sight_chance", type = "int", def = 0, min = 0, max = 100,
			desc = "percent chance to drop a laser sight box" }
	]

	settings = {}
	thinkCount = 0

	// Entity tables (positions are filled in when spawning).
	AMMO_PILE =       { classname = "weapon_ammo_spawn",       targetname = "ammo",            spawnflags = 2 }
	LASER_SIGHT =     { classname = "upgrade_laser_sight",     targetname = "laser_sight",     spawnflags = 2 }
	AMMO_EXPLOSIVE =  { classname = "upgrade_ammo_explosive",  targetname = "ammo_explosive",  spawnflags = 2 }
	AMMO_INCENDIARY = { classname = "upgrade_ammo_incendiary", targetname = "ammo_incendiary", spawnflags = 2 }

	// Offsets from the drop point (same layout as the edited version of the mod).
	OFFSET_AMMO_PILE =       Vector(-20, 0, 0)
	OFFSET_LASER_SIGHT =     Vector(20, 0, 0)
	OFFSET_AMMO_EXPLOSIVE =  Vector(0, 20, 0)
	OFFSET_AMMO_INCENDIARY = Vector(0, -20, 0)
}


function AmmoCfg::Log(msg)
{
	printl("[ammo_cfg] " + msg)
}


// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

function AmmoCfg::ToBool(val, def)
{
	switch (typeof val)
	{
		case "bool":    return val
		case "integer": return val != 0
		case "float":   return val != 0.0
	}
	return def
}

function AmmoCfg::ToNumber(val, def, isInt, min, max)
{
	local t = typeof val
	if (t == "bool") { return val ? max : min }   // chances: true = 100, false = 0
	if (t != "integer" && t != "float") { return def }
	val = isInt ? val.tointeger() : val.tofloat()
	if (val < min) { return min }
	if (val > max) { return max }
	return val
}

// Value as it is written in setting.cfg (floats always with a decimal point).
function AmmoCfg::FormatValue(item, val)
{
	if (item.type == "float")
	{
		local str = val.tostring()
		return (str.find(".") == null && str.find("e") == null) ? str + ".0" : str
	}
	return val.tostring()
}

function AmmoCfg::BuildDefaultCfgText()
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

function AmmoCfg::LoadSettings()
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
}

function AmmoCfg::Roll(chance)
{
	if (chance <= 0) { return false }
	if (chance >= 100) { return true }
	return RandomInt(1, 100) <= chance
}


// ---------------------------------------------------------------------------
// Spawning
// ---------------------------------------------------------------------------

function AmmoCfg::Precache()
{
	foreach (tbl in [AMMO_PILE, LASER_SIGHT, AMMO_EXPLOSIVE, AMMO_INCENDIARY])
	{
		local t = clone tbl
		t.origin <- Vector(0, 0, 0)
		t.angles <- Vector(0, 0, 0)
		PrecacheEntityFromTable(t)
	}
}

function AmmoCfg::SpawnItem(tbl, origin, angles)
{
	local t = clone tbl
	t.origin <- origin
	t.angles <- angles

	// Same spawn helper as the original mod; fall back to the native function.
	if ("g_ModeScript" in getroottable())
	{
		try { return ::g_ModeScript.CreateSingleSimpleEntityFromTable(t) } catch (err) {}
	}
	return SpawnEntityFromTable(t.classname, t)
}

function AmmoCfg::SpawnDrops(player)
{
	local s = settings
	local origin = player.GetOrigin()
	local angles = player.GetAngles()

	// Drop point 16 units in front of the player (same as the original mod).
	local yaw = angles.Yaw() * PI / 180.0
	local pitch = -angles.Pitch() * PI / 180.0
	local spawnPos = origin + Vector(16 * cos(yaw) * cos(pitch), 16 * sin(yaw) * cos(pitch), 16 * sin(pitch))

	if (Roll(s.ammo_pile_chance))       { SpawnItem(AMMO_PILE,       spawnPos + OFFSET_AMMO_PILE,       angles) }
	if (Roll(s.laser_sight_chance))     { SpawnItem(LASER_SIGHT,     spawnPos + OFFSET_LASER_SIGHT,     angles) }
	if (Roll(s.ammo_explosive_chance))  { SpawnItem(AMMO_EXPLOSIVE,  spawnPos + OFFSET_AMMO_EXPLOSIVE,  angles) }
	if (Roll(s.ammo_incendiary_chance)) { SpawnItem(AMMO_INCENDIARY, spawnPos + OFFSET_AMMO_INCENDIARY, angles) }
}


// ---------------------------------------------------------------------------
// Replacement for DropAmmo() in custom_ammo_pack.nut.
// Bound to the weapon's script scope, so placing / currentPlayer / self
// refer to that weapon's variables, exactly like the original function.
// ---------------------------------------------------------------------------

AmmoCfg.DropAmmo <- function()
{
	if (!placing) { return }
	placing = false
	if (!currentPlayer) { return }

	local infAmmoCvar = Convars.GetFloat("sv_infinite_ammo")
	if (!infAmmoCvar) { infAmmoCvar = 0 }

	StopSoundOn("Player.AmmoPackUse", currentPlayer)
	EmitSoundOnClient("Player.AwardUpgrade", currentPlayer)

	::AmmoCfg.SpawnDrops(currentPlayer)

	if (!infAmmoCvar)
	{
		if (::AmmoCfg.settings.give_pistol)
		{
			currentPlayer.GiveItem("pistol")
		}
		self.Kill()
	}
}


// ---------------------------------------------------------------------------
// Patching
// ---------------------------------------------------------------------------

// A scope created from custom_ammo_pack.nut has these members.
function AmmoCfg::IsAmmoPackScope(scope)
{
	return scope != null
		&& ("DropAmmo" in scope)
		&& ("AMMO_PILE" in scope)
		&& ("placing" in scope)
		&& ("currentPlayer" in scope)
}

function AmmoCfg::TryPatch(ent)
{
	if (ent == null || !ent.IsValid()) { return }
	local scope = ent.GetScriptScope()
	if (!IsAmmoPackScope(scope)) { return }

	// Re-patch if something (e.g. a re-run of the original script) replaced it.
	if (("__ammocfg_fn" in scope) && scope.DropAmmo == scope.__ammocfg_fn) { return }

	local fn = DropAmmo.bindenv(scope)
	scope.DropAmmo <- fn
	scope.__ammocfg_fn <- fn
	Log("Patched ammo pack " + ent)
}

function AmmoCfg::Scan()
{
	thinkCount++

	local ent = null
	while (ent = Entities.FindByClassname(ent, "weapon_melee"))
	{
		TryPatch(ent)
	}

	// Fallback in case the script is attached to another entity class.
	if (thinkCount % FULL_SCAN_EVERY == 0)
	{
		for (local e = Entities.First(); e != null; e = Entities.Next(e))
		{
			TryPatch(e)
		}
	}
}

function AmmoCfg::StartPatcher()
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
		::AmmoCfg.Scan()
		return ::AmmoCfg.THINK_INTERVAL
	}
	AddThinkToEnt(ent, "PatcherThink")
	Log("Patcher started (v" + VERSION + ")")
}


// ---------------------------------------------------------------------------
// Init
// ---------------------------------------------------------------------------

AmmoCfg.LoadSettings()
AmmoCfg.Precache()

::AmmoCfgEvents <-
{
	function OnGameEvent_round_start(params)
	{
		::AmmoCfg.StartPatcher()
	}
}
__CollectGameEventCallbacks(::AmmoCfgEvents)

// Also try right away (round_start may already have fired on this map).
try { AmmoCfg.StartPatcher() } catch (err) { AmmoCfg.Log("Deferred patcher start: " + err) }
