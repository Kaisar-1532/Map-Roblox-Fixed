-- Panjang realistis perkiraan tiap spesies, cm; 1 stud = 28 cm.
local Size = {}
local lengths = {
	Sardine = {15, 30}, Perch = {18, 45}, Clownfish = {8, 15},
	Lionfish = {20, 38}, Swordfish = {150, 300}, GoldenArowana = {45, 90},
	-- Monsters: diskalakan akurat mengikuti rentang berat (lb) tiap spesies.
	ReefClownfin = {38, 72},       -- 0.4 - 2.2 lb   (~1.4 - 2.6 studs)
	EmeraldBass = {55, 105},       -- 1.2 - 6.5 lb   (~2.0 - 3.8 studs)
	RoyalLanternKoi = {68, 125},   -- 2.0 - 9.8 lb   (~2.4 - 4.5 studs)
	ArmoredPuffer = {65, 118},     -- 3.1 - 11.4 lb  (~2.3 - 4.2 studs)
	CrystalPrismTrout = {88, 155}, -- 5.5 - 19 lb    (~3.1 - 5.5 studs)
	MagmaSawshark = {185, 310},    -- 28 - 95 lb     (~6.6 - 11.1 studs)
	DeepSeaAnglerfish = {200, 330},-- 45 - 140 lb    (~7.1 - 11.8 studs)
	VoidLeviathan = {310, 480},    -- 100 - 280 lb   (~11.1 - 17.1 studs)
}
function Size.centimeters(name, weight, minWeight, maxWeight)
	local range = lengths[name]
	if not range then return nil end
	local lo, hi = math.max(0.001, minWeight), math.max(0.001, maxWeight)
	local w = math.clamp(weight, lo, hi)
	local a, b = lo ^ (1 / 3), hi ^ (1 / 3)
	local fraction = if b > a then (w ^ (1 / 3) - a) / (b - a) else 0.5
	return range[1] + (range[2] - range[1]) * fraction
end
function Size.studs(name, weight, minWeight, maxWeight)
	local cm = Size.centimeters(name, weight, minWeight, maxWeight)
	return if cm then cm / 28 else nil
end
return Size
