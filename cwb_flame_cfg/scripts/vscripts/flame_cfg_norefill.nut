// Makeshift Flamethrower - Config Patch
// refill_allow = false: used instead of flamethrower_refill.nut. The original weapon
// script still spawns the refill target and calls SetProp(), so this only removes it.
// The empty flamethrower stays on the ground, without the "use a gas can" hint.

function SetProp(_prop)
{
	DoEntFire("!self", "Kill", "", 0, self, self)
}
