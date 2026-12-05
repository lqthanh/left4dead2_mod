/*
 * Deployable Ammo Pack - Config Patch
 *
 * Runtime patch for "Deployable Ammo Pack" by Rectus (MIT License, (c) 2017 Rectus).
 * Does NOT override custom_ammo_pack.nut. Instead it finds every entity whose
 * script scope was created from custom_ammo_pack.nut and replaces its DropAmmo()
 * function with the configurable version below.
 *
 * Settings file: left4dead2/ems/cwb/custom_ammo_pack_cfg/setting.cfg
 * (created with default values if it does not exist, read on every map load).
 * Runs on the server/host only.
 */

::CAPCfg <-
{
	VERSION = "1.0"
	CFG_PATH = "cwb/custom_ammo_pack_cfg/setting.cfg"   // relative to left4dead2/ems/
	PATCHER_NAME = "custom_ammo_pack_cfg_patcher"
	THINK_INTERVAL = 0.5        // seconds between scans of weapon_melee entities
	FULL_SCAN_EVERY = 10        // every N thinks, also scan all entities (fallback)

	DEFAULT_CFG_TEXT = @"{
	give_pistol = true // give pistol after use (only when sv_infinite_ammo is off)
	ammo_pile_chance = 100 // percent chance for spawn, 0=off, 100=on
	ammo_explosive_chance = 0
	ammo_incendiary_chance = 0
	laser_sight_chance = 0
}
"

	DEFAULTS =
	{
		give_pistol = true
		ammo_pile_chance = 100
		ammo_explosive_chance = 0
		ammo_incendiary_chance = 0
		laser_sight_chance = 0
	}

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


function CAPCfg::Log(msg)
{
	printl("[custom_ammo_pack_cfg] " + msg)
}


// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

function CAPCfg::ToBool(val, def)
{
	switch (typeof val)
	{
		case "bool":    return val
		case "integer": return val != 0
		case "float":   return val != 0.0
	}
	return def
}

function CAPCfg::ToChance(val, def)
{
	local t = typeof val
	if (t == "bool") { return val ? 100 : 0 }
	if (t != "integer" && t != "float") { return def }
	val = val.tointeger()
	if (val < 0) { return 0 }
	if (val > 100) { return 100 }
	return val
}

function CAPCfg::LoadSettings()
{
	local s = clone DEFAULTS
	local text = FileToString(CFG_PATH)

	if (text == null || text == "")
	{
		StringToFile(CFG_PATH, DEFAULT_CFG_TEXT)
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
			s.give_pistol = ToBool(("give_pistol" in parsed) ? parsed.give_pistol : null, DEFAULTS.give_pistol)
			foreach (key in ["ammo_pile_chance", "ammo_explosive_chance", "ammo_incendiary_chance", "laser_sight_chance"])
			{
				s[key] = ToChance((key in parsed) ? parsed[key] : null, DEFAULTS[key])
			}
		}
		else if (parsed != null)
		{
			Log("ERROR: ems/" + CFG_PATH + " must contain a { ... } table -> using defaults")
		}
	}

	settings = s
	Log("Settings: give_pistol=" + s.give_pistol
		+ " ammo_pile=" + s.ammo_pile_chance + "%"
		+ " explosive=" + s.ammo_explosive_chance + "%"
		+ " incendiary=" + s.ammo_incendiary_chance + "%"
		+ " laser=" + s.laser_sight_chance + "%")
}

function CAPCfg::Roll(chance)
{
	if (chance <= 0) { return false }
	if (chance >= 100) { return true }
	return RandomInt(1, 100) <= chance
}


// ---------------------------------------------------------------------------
// Spawning
// ---------------------------------------------------------------------------

function CAPCfg::Precache()
{
	foreach (tbl in [AMMO_PILE, LASER_SIGHT, AMMO_EXPLOSIVE, AMMO_INCENDIARY])
	{
		local t = clone tbl
		t.origin <- Vector(0, 0, 0)
		t.angles <- Vector(0, 0, 0)
		PrecacheEntityFromTable(t)
	}
}

function CAPCfg::SpawnItem(tbl, origin, angles)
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

function CAPCfg::SpawnDrops(player)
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

CAPCfg.DropAmmo <- function()
{
	if (!placing) { return }
	placing = false
	if (!currentPlayer) { return }

	local infAmmoCvar = Convars.GetFloat("sv_infinite_ammo")
	if (!infAmmoCvar) { infAmmoCvar = 0 }

	StopSoundOn("Player.AmmoPackUse", currentPlayer)
	EmitSoundOnClient("Player.AwardUpgrade", currentPlayer)

	::CAPCfg.SpawnDrops(currentPlayer)

	if (!infAmmoCvar)
	{
		if (::CAPCfg.settings.give_pistol)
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
function CAPCfg::IsAmmoPackScope(scope)
{
	return scope != null
		&& ("DropAmmo" in scope)
		&& ("AMMO_PILE" in scope)
		&& ("placing" in scope)
		&& ("currentPlayer" in scope)
}

function CAPCfg::TryPatch(ent)
{
	if (ent == null || !ent.IsValid()) { return }
	local scope = ent.GetScriptScope()
	if (!IsAmmoPackScope(scope)) { return }

	// Re-patch if something (e.g. a re-run of the original script) replaced it.
	if (("__capcfg_fn" in scope) && scope.DropAmmo == scope.__capcfg_fn) { return }

	local fn = DropAmmo.bindenv(scope)
	scope.DropAmmo <- fn
	scope.__capcfg_fn <- fn
	Log("Patched ammo pack " + ent)
}

function CAPCfg::Scan()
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

function CAPCfg::StartPatcher()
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
		::CAPCfg.Scan()
		return ::CAPCfg.THINK_INTERVAL
	}
	AddThinkToEnt(ent, "PatcherThink")
	Log("Patcher started (v" + VERSION + ")")
}


// ---------------------------------------------------------------------------
// Init
// ---------------------------------------------------------------------------

CAPCfg.LoadSettings()
CAPCfg.Precache()

::CAPCfgEvents <-
{
	function OnGameEvent_round_start(params)
	{
		::CAPCfg.StartPatcher()
	}
}
__CollectGameEventCallbacks(::CAPCfgEvents)

// Also try right away (round_start may already have fired on this map).
try { CAPCfg.StartPatcher() } catch (err) { CAPCfg.Log("Deferred patcher start: " + err) }
