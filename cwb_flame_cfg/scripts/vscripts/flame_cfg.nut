/*
 * Makeshift Flamethrower - Config Patch
 *
 * Runtime patch for "Makeshift Flamethrower" by Rectus (MIT License, (c) 2016 Rectus).
 * Does NOT override any file of the original mod. Instead:
 *   1. In the Custom Weapon Base (g_WeaponController.weaponTypes) the flamethrower's
 *      script is changed to "flame_cfg_weapon", a wrapper that loads the original
 *      custom_flamethrower.nut and then calls FlameCfg.ApplyToWeaponScope(), so
 *      every new flamethrower has the settings from the start.
 *   2. Fallback: flamethrowers that already exist are patched in their script scope.
 *   3. refill_on_not_empty: a gas can use target is placed on partly used
 *      flamethrowers that lie on the ground.
 *
 * Settings file: left4dead2/ems/cwb/flame_cfg/setting.cfg
 * (created with default values if it does not exist, read on every map load).
 * Runs on the server/host only.
 */

::FlameCfg <-
{
	VERSION = "1.0"
	CFG_PATH = "cwb/flame_cfg/setting.cfg"    // relative to left4dead2/ems/
	PATCHER_NAME = "flame_cfg_patcher"
	THINK_INTERVAL = 0.5                      // seconds between scans

	ORIGINAL_SCRIPT = "custom_flamethrower"
	WEAPON_SCRIPT = "flame_cfg_weapon"
	NO_REFILL_SCRIPT = "flame_cfg_norefill"

	FULL_FUEL = 100.0                         // full tank in custom_flamethrower.nut, see ApplyToWeaponScope()
	DEBRIS_MODEL = "models/weapons/melee/w_flamethrower_debris.mdl"
	SETTLE_DISTANCE = 1.0                     // moved less than this between scans = lies still
	REFILL_MAX_MOVE = 16.0                    // weapon moved farther than this = refill target is removed
	ZOMBIE_TANK = 8
	DMG_BURN = 8
	RENDER_NONE = 10                          // rendermode: invisible

	// Settings, in the order they are written to setting.cfg.
	// type: "bool", "int" or "float". min / max (numbers only): values outside are clamped.
	// The "min: n; max: n;" part of the comment in setting.cfg is generated from min / max.
	SCHEMA =
	[
		{ key = "damage", type = "float", def = 2.0, min = 0.0, max = 100.0,
			desc = "damage of one flame ray; 5 rays are fired 10 times per second and add up: 2.0 = 20 to 300 damage/s depending on how many rays hit" },
		{ key = "damage_common", type = "float", def = 1.0, min = 0.0, max = 100.0,
			desc = "damage multiplier vs common infected (direct flame damage only, burning afterwards is done by the game)" },
		{ key = "damage_special", type = "float", def = 1.0, min = 0.0, max = 100.0,
			desc = "damage multiplier vs special infected (except Tank)" },
		{ key = "damage_tank", type = "float", def = 1.0, min = 0.0, max = 100.0,
			desc = "damage multiplier vs Tank" },
		{ key = "damage_witch", type = "float", def = 1.0, min = 0.0, max = 100.0,
			desc = "damage multiplier vs Witch" },
		{ key = "damage_survivor", type = "float", def = 1.0, min = 0.0, max = 100.0,
			desc = "damage multiplier vs survivors (also x friendly fire factor of the difficulty), 0.1 = 10% of the original damage, 0 = flame rays never hurt teammates" },
		{ key = "fuel", type = "int", def = 100, min = 0, max = 10000,
			desc = "fuel of a full tank: 100 = original, about 33 seconds of firing; 200 = twice as long; 0 = never runs out" },
		{ key = "empty_glow_range", type = "int", def = 128, min = 0, max = 4096,
			desc = "distance (units) at which the red glow of an empty flamethrower is visible, 0 = no glow" },
		{ key = "refill_allow", type = "bool", def = true,
			desc = "true = original (an empty flamethrower can be refilled with a gas can), false = no refilling at all" },
		{ key = "refill_on_not_empty", type = "bool", def = false,
			desc = "true = a partly used flamethrower lying on the ground can also be refilled: hold attack with a gas can (uses the whole can; needs refill_allow = true)" }
	]

	settings = {}
	refills = []       // { weapon, target, prop, origin } of refill_on_not_empty
	refillCount = 0    // for unique entity names
}


function FlameCfg::Log(msg)
{
	printl("[flame_cfg] " + msg)
}


// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

function FlameCfg::ToBool(val, def)
{
	switch (typeof val)
	{
		case "bool":    return val
		case "integer": return val != 0
		case "float":   return val != 0.0
	}
	return def
}

function FlameCfg::ToNumber(val, def, isInt, min, max)
{
	local t = typeof val
	if (t != "integer" && t != "float") { return def }
	val = isInt ? val.tointeger() : val.tofloat()
	if (val < min) { return min }
	if (val > max) { return max }
	return val
}

// Value as it is written in setting.cfg (floats always with a decimal point).
function FlameCfg::FormatValue(item, val)
{
	if (item.type == "float")
	{
		local str = val.tostring()
		return (str.find(".") == null && str.find("e") == null) ? str + ".0" : str
	}
	return val.tostring()
}

function FlameCfg::BuildDefaultCfgText()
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

function FlameCfg::LoadSettings()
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

	if (s.refill_on_not_empty && !s.refill_allow)
	{
		Log("WARNING: refill_on_not_empty has no effect because refill_allow = false")
	}
}


// ---------------------------------------------------------------------------
// Damage multipliers
// ---------------------------------------------------------------------------

// Multiplier for an entity hit by the flames. Everything that is not infected or
// a survivor (props, doors...) keeps the original damage.
function FlameCfg::GetDamageMultiplier(ent)
{
	switch (ent.GetClassname())
	{
		case "infected": return settings.damage_common
		case "witch":    return settings.damage_witch
		case "player":
			if (ent.IsSurvivor()) { return settings.damage_survivor }
			return ent.GetZombieType() == ZOMBIE_TANK ? settings.damage_tank : settings.damage_special
	}
	return 1.0
}

function FlameCfg::HasDamageMultiplier()
{
	local s = settings
	return s.damage_common != 1.0 || s.damage_special != 1.0
		|| s.damage_tank != 1.0 || s.damage_witch != 1.0 || s.damage_survivor != 1.0
}

// Returns the whole points of damage to deal now and keeps the rest for the next hit,
// so 0.1 damage per hit becomes 1 damage every 10 hits.
// Keyed by entity index: the table stays small, and a leftover is always below 1.
function FlameCfg::TakeWholeDamage(fractions, ent, damage)
{
	local index = ent.GetEntityIndex()
	if (index in fractions) { damage += fractions[index] }
	local whole = floor(damage + 0.0001)
	fractions[index] <- damage - whole
	return whole
}

// Replacement for ProjectFlames() in custom_flamethrower.nut, used only when a
// damage multiplier is not 1.0. Copy of the original with the multiplier added.
// The damage is applied after every ray, so it adds up like in the original.
// Bound to the weapon's script scope.
FlameCfg.ProjectFlames <- function(origin)
{
	local ffFactor = GetFriendlyFireFactor()

	local traceAngles =
	[
		QAngle(0, 0, 0),
		QAngle(10, 0, 0),
		QAngle(-5, 0, 0),
		QAngle(0, -10, 0),
		QAngle(0, 10, 0)
	]
	local longestTrace = -1.0
	local entDamage = {}

	foreach (angles in traceAngles)
	{
		local direction = angles + currentPlayer.EyeAngles()
		local traceParams =
		{
			start = origin
			end = origin + VectorFromQAngle(direction, MAX_FLAME_EXTENT)
			ignore = currentPlayer
		}

		if (TraceLine(traceParams))
		{
			local length = MAX_FLAME_EXTENT * traceParams.fraction
			if (g_WeaponController.weaponDebug)
			{
				DebugDrawLine(origin, origin + VectorFromQAngle(direction, length), 255, 0, 0, false, 0.11)
			}
			if (length > longestTrace) { longestTrace = length }

			if (("enthit" in traceParams) && traceParams.enthit && traceParams.enthit.GetEntityIndex() > 0)
			{
				local ent = traceParams.enthit
				if (!(ent in entDamage)) { entDamage[ent] <- 0 }

				local rayDamage = TICK_DAMAGE
				if (ent.GetClassname() == "player" && ent.IsSurvivor()) { rayDamage *= ffFactor }
				entDamage[ent] += rayDamage
			}
		}

		foreach (entity, damage in entDamage)
		{
			if (!entity.IsValid()) { continue }
			if (damage > 0 && damage < 1) { damage = 1 }   // minimum of the original

			// The multiplier comes after the minimum, otherwise small values have no effect.
			local multiplier = ::FlameCfg.GetDamageMultiplier(entity)
			if (multiplier != 1.0)
			{
				damage = ::FlameCfg.TakeWholeDamage(__flamecfg_fractions, entity, damage * multiplier)
				if (damage < 1) { continue }
			}

			entity.TakeDamage(damage, ::FlameCfg.DMG_BURN, currentPlayer)
		}
	}

	return longestTrace < 0 ? 1 : longestTrace / MAX_FLAME_EXTENT
}


// ---------------------------------------------------------------------------
// Weapon
// ---------------------------------------------------------------------------

// A scope created from custom_flamethrower.nut has these members.
function FlameCfg::IsFlamethrowerScope(scope)
{
	return scope != null
		&& ("ProjectFlames" in scope)
		&& ("FUEL_RATE" in scope)
		&& ("fuel" in scope)
		&& ("flamethrower_refill" in scope)
}

// Called by flame_cfg_weapon.nut right after the original script is loaded.
function FlameCfg::ApplyToWeaponScope(scope)
{
	if (!IsFlamethrowerScope(scope)) { return }
	local s = settings

	scope.TICK_DAMAGE = s.damage

	// The weapon always counts from 100 to 0, because its fuel gauge and the low fuel hint
	// depend on that range. A bigger tank is therefore a lower FUEL_RATE (used per 0.1 s).
	scope.FUEL_RATE = s.fuel > 0 ? scope.FUEL_RATE * FULL_FUEL / s.fuel : 0.0

	// For the game a glowrange of 0 means unlimited, so the glow itself is turned off.
	scope.flamethrower_empty.glowrange = s.empty_glow_range
	if (s.empty_glow_range <= 0) { scope.flamethrower_empty.glowstate = 0 }

	if (!s.refill_allow) { scope.flamethrower_refill.vscripts = NO_REFILL_SCRIPT }

	if (HasDamageMultiplier())
	{
		scope.__flamecfg_fractions <- {}
		scope.ProjectFlames <- ProjectFlames.bindenv(scope)
	}

	scope.__flamecfg <- true
}


// ---------------------------------------------------------------------------
// refill_on_not_empty
// ---------------------------------------------------------------------------

function FlameCfg::IsCarried(weapon)
{
	if (weapon.GetMoveParent() != null) { return true }

	local player = null
	while (player = Entities.FindByClassname(player, "player"))
	{
		if (!player.IsSurvivor()) { continue }
		local inv = {}
		GetInvTable(player, inv)
		if (("slot1" in inv) && inv.slot1 == weapon) { return true }
	}
	return false
}

function FlameCfg::KillEntity(ent)
{
	if (ent != null && ent.IsValid()) { DoEntFire("!self", "Kill", "", 0, ent, ent) }
}

function FlameCfg::HasRefill(weapon)
{
	foreach (r in refills)
	{
		if (r.weapon == weapon) { return true }
	}
	return false
}

// Same entities as the original uses for an empty flamethrower: a prop as the "nozzle"
// and a point_prop_use_target for gas cans. The prop is invisible, because the
// weapon itself is lying there.
function FlameCfg::AddRefill(weapon)
{
	local id = ++refillCount
	local propName = "flame_cfg_nozzle_" + id
	local origin = weapon.GetOrigin()

	local prop = SpawnEntityFromTable("prop_dynamic_override",
	{
		targetname = propName
		model = DEBRIS_MODEL
		origin = origin
		angles = weapon.GetAngles().ToKVString()
		solid = 0
		rendermode = RENDER_NONE
		disableshadows = 1
	})
	if (prop == null) { Log("ERROR: could not create refill prop"); return }

	local target = SpawnEntityFromTable("point_prop_use_target",
	{
		targetname = "flame_cfg_refill_" + id
		nozzle = propName
		spawnflags = 1   // usable by gas can
		origin = origin
	})
	if (target == null)
	{
		Log("ERROR: could not create refill target")
		KillEntity(prop)
		return
	}

	target.ValidateScriptScope()
	target.GetScriptScope().FlameCfgFilled <- function() { ::FlameCfg.OnRefilled(self) }
	target.ConnectOutput("OnUseFinished", "FlameCfgFilled")
	DoEntFire("!self", "Activate", "", 0.1, target, target)

	refills.append({ weapon = weapon, target = target, prop = prop, origin = origin })
}

function FlameCfg::RemoveRefill(index)
{
	local r = refills.remove(index)
	KillEntity(r.target)
	KillEntity(r.prop)
}

// A player has finished pouring a gas can into the flamethrower.
function FlameCfg::OnRefilled(target)
{
	for (local i = refills.len() - 1; i >= 0; i--)
	{
		local r = refills[i]
		if (r.target != target) { continue }

		if (r.weapon.IsValid())
		{
			local scope = r.weapon.GetScriptScope()
			scope.fuel = FULL_FUEL
			scope.fuelHintShown = false
			Log("Refilled " + r.weapon)
		}
		RemoveRefill(i)
	}
}

// Removes the refill targets of flamethrowers that were picked up, moved or removed.
function FlameCfg::CleanRefills()
{
	for (local i = refills.len() - 1; i >= 0; i--)
	{
		local r = refills[i]
		if (!r.weapon.IsValid() || !r.target.IsValid() || !r.prop.IsValid()
			|| IsCarried(r.weapon)
			|| (r.weapon.GetOrigin() - r.origin).Length() > REFILL_MAX_MOVE)
		{
			RemoveRefill(i)
		}
	}
}

function FlameCfg::UpdateRefill(weapon)
{
	local scope = weapon.GetScriptScope()
	if (!IsFlamethrowerScope(scope)) { return }
	if (scope.fuel <= 0 || scope.fuel >= FULL_FUEL || HasRefill(weapon)) { return }

	if (IsCarried(weapon))
	{
		scope.__flamecfg_pos <- null
		return
	}

	// Wait until the dropped weapon lies still.
	local pos = weapon.GetOrigin()
	local last = ("__flamecfg_pos" in scope) ? scope.__flamecfg_pos : null
	scope.__flamecfg_pos <- pos
	if (last != null && (pos - last).Length() < SETTLE_DISTANCE) { AddRefill(weapon) }
}


// ---------------------------------------------------------------------------
// Patching
// ---------------------------------------------------------------------------

// Makes the Custom Weapon Base load the wrapper for new flamethrowers.
function FlameCfg::PatchWeaponBase()
{
	if (!("g_WeaponController" in getroottable())) { return }
	if (!("weaponTypes" in ::g_WeaponController)) { return }

	local types = ::g_WeaponController.weaponTypes
	local model = null
	foreach (viewModel, scriptName in types)
	{
		if (scriptName == ORIGINAL_SCRIPT) { model = viewModel }
	}

	if (model != null)
	{
		types[model] = WEAPON_SCRIPT
		Log("Patched weapon base: " + model)
	}
}

function FlameCfg::TryPatchWeapon(ent)
{
	if (ent == null || !ent.IsValid()) { return }
	local scope = ent.GetScriptScope()
	if (!IsFlamethrowerScope(scope)) { return }
	if ("__flamecfg" in scope) { return }

	ApplyToWeaponScope(scope)
	Log("Patched existing flamethrower " + ent)
}

function FlameCfg::Scan()
{
	PatchWeaponBase()

	local canRefill = settings.refill_allow && settings.refill_on_not_empty
	if (canRefill) { CleanRefills() }

	local ent = null
	while (ent = Entities.FindByClassname(ent, "weapon_melee"))
	{
		TryPatchWeapon(ent)
		if (canRefill) { UpdateRefill(ent) }
	}
}

function FlameCfg::StartPatcher()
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
		::FlameCfg.Scan()
		return ::FlameCfg.THINK_INTERVAL
	}
	AddThinkToEnt(ent, "PatcherThink")
	Log("Patcher started (v" + VERSION + ")")
}


// ---------------------------------------------------------------------------
// Init
// ---------------------------------------------------------------------------

FlameCfg.LoadSettings()

::FlameCfgEvents <-
{
	function OnGameEvent_round_start(params)
	{
		::FlameCfg.StartPatcher()
	}
}
__CollectGameEventCallbacks(::FlameCfgEvents)

// Also try right away (round_start may already have fired on this map).
try { FlameCfg.StartPatcher() } catch (err) { FlameCfg.Log("Deferred patcher start: " + err) }
