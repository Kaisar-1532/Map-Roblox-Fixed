-- Sistem pancing LX Fishing + Toko Pancing (Pak Joran) + ikan sebagai item + auto fishing
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

local LX = RS:WaitForChild("LX_Fishing")
local Fishing = require(LX:WaitForChild("API"))
local Settings = require(LX:WaitForChild("Settings"))
local Catalog = require(LX:WaitForChild("Internal"):WaitForChild("Catalog"))
local FishSize = require(RS:WaitForChild("LXFishSize"))

-- Model ikan Monsters: LX Fishing hanya mencari di LX_Fishing/Fish, jadi Catalog.spawn dilengkapi
-- dengan MonsterModels (model GLB di FishAssets, atau model sederhana kalau belum diimpor).
local monsterModule = RS:WaitForChild("MonsterModels", 10)
if monsterModule then
	local okMM, MonsterModels = pcall(require, monsterModule)
	if okMM then
		local aslinya = Catalog.spawn
		Catalog.spawn = function(name, mutation)
			local model = aslinya(name, mutation)
			if model then return model end
			return MonsterModels.spawn(name)
		end
	else
		warn("[Toko] MonsterModels gagal dimuat: " .. tostring(MonsterModels))
	end
else
	warn("[Toko] ReplicatedStorage/MonsterModels tidak ditemukan; ikan Monsters tampil tanpa model.")
end
local Database = require(SSS:WaitForChild("DatabaseModule"))

-- ===== Harga (bisa diubah) =====
local HARGA_ROD = {
	Driftwood = 0, Ember = 500, Frost = 1200, Bloom = 2500, Venom = 4500,
	Gale = 7000, Storm = 11000, Midas = 18000, Comet = 27000, Abyss = 40000,
}
local HARGA_IKAN = { Common = 8, Uncommon = 20, Rare = 50, Epic = 120, Legendary = 350, Mythic = 900, Secret = 2500, Monsters = 6000 }

-- Tier Monsters: ikan dari Fish Pack. Model 3D diambil dari ReplicatedStorage/FishAssets
-- (lihat README_IMPORT_MONSTERS.txt untuk langkah import GLB di Roblox Studio).
local MONSTER_FISH = {
	{ name = "DeepSeaAnglerfish", label = "Abyssal Dread Angler", min = 45, max = 140, rarity = "Monsters", asset = "Fish_DeepSeaAnglerfish" },
	{ name = "ReefClownfin", label = "Bloodreef Horror", min = 0.4, max = 2.2, rarity = "Monsters", asset = "Fish_ReefClownfin" },
	{ name = "EmeraldBass", label = "Violet Maw Bass", min = 1.2, max = 6.5, rarity = "Monsters", asset = "Fish_EmeraldBass" },
	{ name = "RoyalLanternKoi", label = "Dread Lantern Koi", min = 2, max = 9.8, rarity = "Monsters", asset = "Fish_RoyalLanternKoi" },
	{ name = "ArmoredPuffer", label = "Abyssal Thorn Puffer", min = 3.1, max = 11.4, rarity = "Monsters", asset = "Fish_ArmoredPuffer" },
	{ name = "CrystalPrismTrout", label = "Void Prism Predator", min = 5.5, max = 19, rarity = "Monsters", asset = "Fish_CrystalPrismTrout" },
	{ name = "MagmaSawshark", label = "Crimson Ruin Sawshark", min = 28, max = 95, rarity = "Monsters", asset = "Fish_MagmaSawshark" },
	{ name = "VoidLeviathan", label = "The Void Leviathan", min = 100, max = 280, rarity = "Monsters", asset = "Fish_VoidLeviathan" },
}

-- Dua kolam pancing: laut untuk ikan besar, danau untuk ikan kecil.
-- LX Fishing memilih ikan berdasarkan atribut Pool pada part bertag LX_FishingZone.
local function getAverageWeight(fish)
	local minWeight = tonumber(fish.min) or 0
	local maxWeight = tonumber(fish.max) or minWeight
	return (minWeight + maxWeight) / 2
end

local seaPool, lakePool = {}, {}
local function addFishToPool(fish)
	if type(fish) ~= "table" or type(fish.name) ~= "string" then return end
	if getAverageWeight(fish) <= 20 then
		table.insert(lakePool, fish.name)
	else
		table.insert(seaPool, fish.name)
	end
end

if type(Settings.fish) == "table" then
	for _, fish in ipairs(Settings.fish) do addFishToPool(fish) end
	for _, monster in ipairs(MONSTER_FISH) do
		local found
		for _, existing in ipairs(Settings.fish) do
			if type(existing) == "table" and existing.name == monster.name then found = existing; break end
		end
		if not found then found = {}; table.insert(Settings.fish, found) end
		found.name = monster.name
		found.label = monster.label
		found.rarity = "Monsters"
		found.min = monster.min
		found.max = monster.max
		-- Monsters tetap langka, tetapi peluangnya tidak nol.
		found.chance = 0.002
		found.asset = monster.asset
		addFishToPool(found)
	end
end

-- FIX LUCK: Monsters harus ikut urutan rarity (setelah Secret). Sebelumnya tidak terdaftar,
-- sehingga rank-nya 1 dan luck^(rank-1) = 1: berapa pun luck-nya, peluang Monsters tidak naik.
if not table.find(Catalog.RARITIES, "Monsters") then
	table.insert(Catalog.RARITIES, "Monsters")
end
Settings.rarity.Monsters = Settings.rarity.Monsters or { weight = 0.002, seconds = 18, power = 1.7 }

-- Settings.pools dipakai langsung oleh LX_Fishing saat cast masuk zona.
Settings.pools = Settings.pools or {}
local function uniqueNames(names)
	local result, seen = {}, {}
	for _, name in ipairs(names) do if not seen[name] then seen[name] = true; table.insert(result, name) end end
	return result
end
Settings.pools.Laut = uniqueNames(seaPool)
Settings.pools.Danau = uniqueNames(lakePool)

local MAKS_TAS = 150 -- lebih dari ini, ikan langsung dijual otomatis

-- ===== Remote =====
local folder = Instance.new("Folder")
folder.Name = "LX_Toko"
folder.Parent = RS
local aksi = Instance.new("RemoteFunction")
aksi.Name = "Aksi"
aksi.Parent = folder
local buka = Instance.new("RemoteEvent")
buka.Name = "BukaToko"
buka.Parent = folder
local kabar = Instance.new("RemoteEvent")
kabar.Name = "Kabar"
kabar.Parent = folder

-- ===== Data =====
local store = DataStoreService:GetDataStore("LXTokoIkan_v1")
local data: { [Player]: any } = {}

local function muat(p)
	local ok, d = pcall(function() return store:GetAsync("u" .. p.UserId) end)
	if not ok or type(d) ~= "table" then d = {} end
	d.rods = type(d.rods) == "table" and d.rods or {}
	d.ikan = type(d.ikan) == "table" and d.ikan or {}
	d.tercatat = type(d.tercatat) == "table" and d.tercatat or {}
	d.rods.Driftwood = true
	return d
end
local function simpan(p)
	local d = data[p]
	if d then pcall(function() store:SetAsync("u" .. p.UserId, d) end) end
end

local function koin(p)
	local akun = Database.Get(p.UserId)
	return akun and tonumber(akun.coins) or 0
end
local function ubahKoin(p, n)
	if not Database.AddCoins(p.UserId, n) then return false end
	if _G.DanauPushState then pcall(_G.DanauPushState, p) else Database.SyncAttributes(p) end
	return true
end

local infoIkan = {}
for _, f in ipairs(Settings.fish or {}) do
	if type(f) == "table" and type(f.name) == "string" then infoIkan[f.name] = f end
end
for _, monster in ipairs(MONSTER_FISH) do
	if not infoIkan[monster.name] then
		infoIkan[monster.name] = { name = monster.name, label = monster.label, rarity = "Monsters", min = monster.min, max = monster.max }
	end
end

local function nilaiIkan(e)
	local f = infoIkan[e.f] or {}
	local lo, hi = f.min or 1, f.max or (f.min or 1) * 3
	local frac = hi > lo and math.clamp((e.w - lo) / (hi - lo), 0, 1) or 0.5
	local n = (HARGA_IKAN[e.r] or 8) * (0.6 + 0.9 * frac)
	if e.m then n *= 2 end
	return math.max(1, math.floor(n))
end

-- ===== Ikan jadi item yang bisa dipegang =====
local function buatTool(e)
	local tool = Instance.new("Tool")
	tool.Name = e.l
	tool.CanBeDropped = false
	tool.ToolTip = string.format("%s · %.1f lb · %d Koin", e.r, e.w, nilaiIkan(e))
	tool:SetAttribute("IkanId", e.id)
	tool:SetAttribute("Rarity", e.r)
	tool:SetAttribute("Berat", e.w)
	if e.r == "Monsters" then
		tool:SetAttribute("IsMonsterFish", true)
	end
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 0.4, 0.4)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Parent = tool
	tool.Grip = CFrame.new(0, -0.15, 0)
	local tinggiIkan = 0.5

	local model = Catalog.spawn(e.f, e.m)
	if model then
		for _, d in model:GetDescendants() do
			if d:IsA("LuaSourceContainer") then d:Destroy() end
		end
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
			end
		end
		local f = infoIkan[e.f] or {}
		local lo, hi = f.min or 1, f.max or 3
		local size = model:GetExtentsSize()
		local panjang = math.max(size.X, size.Y, size.Z)
		local target = FishSize.studs(e.f, e.w, lo, hi)
		-- Skalakan ukuran akurat mengikuti spesies & berat ikan (LXFishSize), tanpa paksa 14-20 stud.
		if target and panjang > 0 then
			model:ScaleTo(model:GetScale() * math.clamp(target, 0.45, 22) / panjang)
		elseif e.r == "Monsters" and panjang > 0 then
			local monsterScale = math.clamp(2.2 + ((e.w - lo) / math.max(hi - lo, 1)) * 7, 2.2, 14)
			model:ScaleTo(model:GetScale() * monsterScale / panjang)
		end
		local box, scaled = model:GetBoundingBox()
		tinggiIkan = scaled.Y
		local length = math.max(scaled.X, scaled.Y, scaled.Z)
		local kategori = if length >= 6.0 then "Besar" elseif length >= 2.8 then "Sedang" else "Kecil"
		tool:SetAttribute("UkuranKategori", kategori)
		tool:SetAttribute("PeganganDuaTangan", kategori ~= "Kecil")
		local cm = FishSize.centimeters(e.f, e.w, lo, hi)
		if cm then
			tool:SetAttribute("PanjangCm", cm)
			tool.ToolTip ..= string.format(" · %.0f cm", cm)
		end

		local fishRoot = model:FindFirstChild("Root")
		if not (fishRoot and fishRoot:IsA("BasePart")) then
			fishRoot = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		end
		if fishRoot and fishRoot:IsA("BasePart") then
			model.PrimaryPart = fishRoot
			-- Posisi awal horizontal di depan tangan; dihaluskan & dianimasikan oleh LocalScript_animasiIkan lewat Motor6D FishHold.
			local rotDefault = if e.r == "Monsters" then CFrame.Angles(0, math.rad(90), 0) else CFrame.new()
			local support = handle.CFrame * CFrame.new(0, scaled.Y * 0.45 + 0.12, -0.35) * rotDefault
			model:PivotTo(support * box:ToObjectSpace(model:GetPivot()))
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d ~= fishRoot then
					local w = Instance.new("WeldConstraint")
					w.Part0, w.Part1 = fishRoot, d
					w.Parent = d
				end
			end
			local hold = Instance.new("Motor6D")
			hold.Name = "FishHold"
			hold.Part0 = handle
			hold.Part1 = fishRoot
			hold.C0 = handle.CFrame:ToObjectSpace(fishRoot.CFrame)
			hold.C1 = CFrame.identity
			hold.Parent = handle
		end
		model.Parent = tool
	end

	-- papan nama di atas ikan saat dipegang
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(180, 44)
	bb.StudsOffset = Vector3.new(0, math.clamp(tinggiIkan * 0.85 + 1.0, 1.8, 5.2), 0)
	bb.MaxDistance = 40
	bb.Adornee = handle
	bb.Parent = handle
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = e.r == "Monsters" and Color3.fromRGB(180, 35, 85) or Color3.new(1, 1, 1)
	t.TextStrokeColor3 = e.r == "Monsters" and Color3.fromRGB(35, 0, 35) or Color3.new(0, 0, 0)
	t.TextStrokeTransparency = e.r == "Monsters" and 0.05 or 0.3
	t.Text = string.format("%s\n%.1f lb · %s", e.l, e.w, e.r)
	t.Parent = bb
	return tool
end

-- Tool ikan darurat kalau model ikannya gagal dibuat, supaya ikan tetap masuk tas
local function buatToolAman(e)
	local ok, tool = pcall(buatTool, e)
	if ok and tool then return tool end
	warn("[Toko] gagal membuat tool ikan " .. tostring(e.l) .. ": " .. tostring(tool))
	local t = Instance.new("Tool")
	t.Name = e.l
	t.CanBeDropped = false
	t.RequiresHandle = false
	t.ToolTip = string.format("%s · %.1f lb · %d Koin", e.r, e.w, nilaiIkan(e))
	t:SetAttribute("IkanId", e.id)
	t:SetAttribute("Rarity", e.r)
	t:SetAttribute("Berat", e.w)
	return t
end

-- Samakan isi tas dengan data: tambahkan tool untuk ikan yang belum punya tool.
-- Aman dipanggil berulang (tidak membuat dobel) dan memberi jeda supaya ratusan ikan tidak membuat server macet.
local sedangSinkron: { [Player]: boolean } = {}
local function isiTas(p)
	if sedangSinkron[p] then return end
	local d = data[p]
	local bp = p:FindFirstChild("Backpack")
	if not d or not bp then return end
	sedangSinkron[p] = true
	local ada = {}
	for _, wadah in { bp, p.Character } do
		if wadah then
			for _, c in wadah:GetChildren() do
				local id = c:IsA("Tool") and c:GetAttribute("IkanId")
				if id then ada[id] = true end
			end
		end
	end
	local dibuat = 0
	for _, e in table.clone(d.ikan) do
		if not ada[e.id] then
			local bpSekarang = p:FindFirstChild("Backpack")
			if not bpSekarang or data[p] ~= d then break end
			if not table.find(d.ikan, e) then continue end -- sudah terjual selagi menunggu
			buatToolAman(e).Parent = bpSekarang
			dibuat += 1
			if dibuat % 8 == 0 then task.wait() end
		end
	end
	sedangSinkron[p] = nil
end

local function hapusTool(p, id)
	for _, wadah in { p:FindFirstChild("Backpack"), p.Character } do
		if wadah then
			for _, c in wadah:GetChildren() do
				if c:IsA("Tool") and c:GetAttribute("IkanId") == id then c:Destroy() end
			end
		end
	end
end

local function beriRod(p)
	local d = data[p]
	if not d then return end
	for rod in d.rods do
		if HARGA_ROD[rod] then pcall(Fishing.give, p, rod) end
	end
end

Players.PlayerAdded:Connect(function(p)
	data[p] = muat(p)
	p:SetAttribute("LX_Auto", false)
	beriRod(p)
	p.CharacterAdded:Connect(function()
		p:WaitForChild("Backpack", 10)
		task.wait(0.5)
		isiTas(p)
	end)
	if p.Character then task.spawn(isiTas, p) end
end)
for _, p in Players:GetPlayers() do
	if not data[p] then
		data[p] = muat(p)
		beriRod(p)
		task.spawn(isiTas, p)
	end
end
Players.PlayerRemoving:Connect(function(p)
	simpan(p)
	data[p] = nil
	sedangSinkron[p] = nil
end)
game:BindToClose(function()
	for _, p in Players:GetPlayers() do simpan(p) end
end)
-- Jaring pengaman: ikan yang tersimpan di data tapi belum punya tool (mis. saat respawn/tas belum siap) ditambahkan lagi
task.spawn(function()
	while true do
		task.wait(4)
		for _, p in Players:GetPlayers() do
			if data[p] and p:FindFirstChild("Backpack") then task.spawn(isiTas, p) end
		end
	end
end)
task.spawn(function()
	while true do
		task.wait(120)
		for _, p in Players:GetPlayers() do simpan(p) end
	end
end)

-- ===== Tangkapan masuk ke tas =====
Fishing.caught:Connect(function(p, catch)
	local d = data[p]
	if not d then return end
	local monsterDef
	for _, def in ipairs(MONSTER_FISH) do
		if def.name == catch.fish then monsterDef = def break end
	end
	local e = {
		id = HttpService:GenerateGUID(false),
		f = catch.fish, l = (monsterDef and monsterDef.label) or catch.label,
		r = monsterDef and "Monsters" or (catch.rarity or "Common"),
		w = tonumber(catch.weight) or 1, m = catch.mutation,
	}
	d.tercatat[e.f] = true
	if #d.ikan >= MAKS_TAS then
		local n = nilaiIkan(e)
		ubahKoin(p, n)
		kabar:FireClient(p, "Tas penuh! " .. e.l .. " langsung dijual +" .. n .. " Koin")
		return
	end
	table.insert(d.ikan, e)
	local bp = p:FindFirstChild("Backpack")
	if bp then buatToolAman(e).Parent = bp end
end)

-- ===== Aksi toko =====
local function ringkas(p)
	local d = data[p]
	local rods = {}
	for name, st in Settings.rods do
		table.insert(rods, { nama = name, urut = st.order, harga = HARGA_ROD[name] or 0, punya = d.rods[name] == true,
			luck = st.luck, lure = st.lure, power = st.power })
	end
	table.sort(rods, function(a, b) return a.urut < b.urut end)
	local ikan, total = {}, 0
	for _, e in d.ikan do
		local n = nilaiIkan(e)
		total += n
		table.insert(ikan, { id = e.id, nama = e.l, rarity = e.r, berat = e.w, harga = n })
	end
	local katalog, sudahAda = {}, {}
	for _, f in ipairs(Settings.fish) do
		if type(f) == "table" and type(f.name) == "string" and not sudahAda[f.name] then
			sudahAda[f.name] = true
			table.insert(katalog, { id = f.name, nama = f.label or f.name, rarity = f.rarity or "Common", tertangkap = d.tercatat[f.name] == true })
		end
	end
	for _, monster in ipairs(MONSTER_FISH) do
		local found = false
		for _, entry in ipairs(katalog) do
			if entry.id == monster.name then found = true break end
		end
		if not found then
			table.insert(katalog, { id = monster.name, nama = monster.label, rarity = "Monsters", tertangkap = d.tercatat[monster.name] == true })
		end
	end
	table.sort(katalog, function(a, b) if a.rarity == b.rarity then return a.nama < b.nama end return a.rarity < b.rarity end)
	return { koin = koin(p), rods = rods, ikan = ikan, total = total, katalog = katalog, auto = p:GetAttribute("LX_Auto") == true }
end

local jeda: { [Player]: number } = {}
aksi.OnServerInvoke = function(p, apa, arg)
	local d = data[p]
	if not d then return nil end
	if jeda[p] and os.clock() - jeda[p] < 0.2 then return ringkas(p) end
	jeda[p] = os.clock()
	if apa == "beli" and type(arg) == "string" and HARGA_ROD[arg] and not d.rods[arg] then
		local h = HARGA_ROD[arg]
		if koin(p) >= h and ubahKoin(p, -h) then
			d.rods[arg] = true
			pcall(Fishing.give, p, arg)
			kabar:FireClient(p, "Kamu membeli joran " .. arg .. "!")
		else
			kabar:FireClient(p, "Koin tidak cukup")
		end
	elseif apa == "jualSatu" and type(arg) == "string" then
		for i, e in d.ikan do
			if e.id == arg then
				table.remove(d.ikan, i)
				hapusTool(p, e.id)
				local n = nilaiIkan(e)
				ubahKoin(p, n)
				kabar:FireClient(p, "Terjual " .. e.l .. " +" .. n .. " Koin")
				break
			end
		end
	elseif apa == "jualSemua" then
		local total = 0
		for _, e in d.ikan do
			total += nilaiIkan(e)
		end
		if total > 0 then
			for _, wadah in { p:FindFirstChild("Backpack"), p.Character } do
				if wadah then
					for _, c in wadah:GetChildren() do
						if c:IsA("Tool") and c:GetAttribute("IkanId") then c:Destroy() end
					end
				end
			end
			table.clear(d.ikan)
			ubahKoin(p, total)
			kabar:FireClient(p, "Semua ikan terjual +" .. total .. " Koin")
		end
	elseif apa == "auto" then
		p:SetAttribute("LX_Auto", arg == true)
	end
	return ringkas(p)
end

-- ===== Bangunan toko + penjaga (Pak Joran) =====
local POS_TOKO = Vector3.new(-24, 0, 2) -- tepi dermaga, geser angka ini untuk memindahkan toko
local HADAP = Vector3.new(1, 0, 0)       -- arah toko menghadap

task.spawn(function()
	task.wait(3) -- tunggu peta selesai dibangun
	local params = RaycastParams.new()
	params.IgnoreWater = true
	local hit = workspace:Raycast(POS_TOKO + Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), params)
	local y = hit and hit.Position.Y or 0
	local dasar = CFrame.lookAt(Vector3.new(POS_TOKO.X, y, POS_TOKO.Z), Vector3.new(POS_TOKO.X, y, POS_TOKO.Z) + HADAP)

	local toko = Instance.new("Model")
	toko.Name = "TokoPancing"
	local function blok(nama, ukuran, cf, warna, bahan)
		local b = Instance.new("Part")
		b.Name = nama
		b.Anchored = true
		b.Size = ukuran
		b.CFrame = dasar * cf
		b.Color = warna
		b.Material = bahan or Enum.Material.WoodPlanks
		b.TopSurface, b.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		b.Parent = toko
		return b
	end
	local kayu = Color3.fromRGB(120, 82, 52)
	local gelap = Color3.fromRGB(78, 52, 34)
	blok("Lantai", Vector3.new(14, 0.6, 10), CFrame.new(0, 0.3, 1), gelap)
	blok("Meja", Vector3.new(10, 3, 2), CFrame.new(0, 2.1, -2.5), kayu)
	blok("MejaAtas", Vector3.new(10.6, 0.3, 2.6), CFrame.new(0, 3.75, -2.5), gelap)
	for _, x in { -6.5, 6.5 } do
		for _, z in { -4, 5.5 } do
			blok("Tiang", Vector3.new(0.7, 10, 0.7), CFrame.new(x, 5.3, z), gelap, Enum.Material.Wood)
		end
	end
	blok("Atap", Vector3.new(15.5, 0.5, 12.5), CFrame.new(0, 10.5, 0.75) * CFrame.Angles(math.rad(-8), 0, 0), Color3.fromRGB(176, 60, 48), Enum.Material.Fabric)
	blok("Dinding", Vector3.new(13, 9.4, 0.4), CFrame.new(0, 5.3, 5.5), kayu)
	local papan = blok("Papan", Vector3.new(9, 2, 0.3), CFrame.new(0, 12.2, -4.2), gelap)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.PixelsPerStud = 40
	sg.Parent = papan
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.FredokaOne
	tl.TextScaled = true
	tl.TextColor3 = Color3.fromRGB(255, 214, 120)
	tl.Text = "TOKO PANCING"
	tl.Parent = sg
	-- Model joran LX lengkap: gagang, reel, ruas dan cincin, bukan Tool yang bisa diambil.
	blok("RakJoran", Vector3.new(11, 0.2, 0.8), CFrame.new(0, 3.5, 4.8), gelap)
	local templates = LX:WaitForChild("Rods")
	for i, name in { "Driftwood", "Ember", "Frost", "Bloom", "Abyss" } do
		local source = templates:FindFirstChild(name)
		if source and source:IsA("Model") then
			local display = source:Clone()
			display.Name = "Pajangan_" .. name
			display:SetAttribute("PajanganSaja", true)
			for _, d in display:GetDescendants() do
				if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
				end
			end
			-- Bobber (pelampung) tidak perlu di rak; ikut dihitung malah membuat ukuran/arah joran melenceng.
			for _, c in display:GetChildren() do
				if c.Name == "Bobber" and c:IsA("Model") then c:Destroy() end
			end
			local size = display:GetExtentsSize()
			local longest = math.max(size.X, size.Y, size.Z)
			if longest > 7.2 then display:ScaleTo(display:GetScale() * 7.2 / longest) end

			-- 1) Putar joran supaya tegak: arah dari gagang (Handle) ke ruas paling ujung (Seg*) menghadap ke atas.
			--    Model aslinya menunjuk ke depan (tidur), jadi tidak bisa memakai arah bawaan modelnya.
			local gagang = display:FindFirstChild("Handle", true)
			local ujung, jauh = nil, -1
			if gagang and gagang:IsA("BasePart") then
				for _, hanyaSeg in { true, false } do
					for _, d in display:GetDescendants() do
						if d:IsA("BasePart") and d ~= gagang and (not hanyaSeg or d.Name:match("^Seg%d+$")) then
							local jarak = (d.Position - gagang.Position).Magnitude
							if jarak > jauh then ujung, jauh = d, jarak end
						end
					end
					if ujung then break end
				end
			end
			if gagang and ujung and jauh > 0.01 then
				local arah = (ujung.Position - gagang.Position).Unit
				local atas = dasar.UpVector
				local sumbu = arah:Cross(atas)
				local putar
				if sumbu.Magnitude < 1e-4 then
					putar = if arah:Dot(atas) > 0 then CFrame.new() else CFrame.Angles(math.pi, 0, 0)
				else
					putar = CFrame.fromAxisAngle(sumbu.Unit, math.acos(math.clamp(arah:Dot(atas), -1, 1)))
				end
				local pivot = display:GetPivot()
				display:PivotTo(CFrame.new(pivot.Position) * putar * pivot.Rotation)
			end
			-- 2) Miring sedikit bersandar di rak (sumbu Z toko)
			do
				local pivot = display:GetPivot()
				local miring = dasar.Rotation * CFrame.Angles(0, 0, math.rad(-6)) * dasar.Rotation:Inverse()
				display:PivotTo(CFrame.new(pivot.Position) * miring * pivot.Rotation)
			end
			-- 3) Letakkan: pangkal gagang menyentuh rak, tengahnya tepat di slot masing-masing
			local lo = Vector3.new(math.huge, math.huge, math.huge)
			local hi = -lo
			for _, d in display:GetDescendants() do
				if d:IsA("BasePart") then
					local h = d.Size / 2
					for _, sx in { -1, 1 } do
						for _, sy in { -1, 1 } do
							for _, sz in { -1, 1 } do
								local pt = dasar:PointToObjectSpace((d.CFrame * CFrame.new(h.X * sx, h.Y * sy, h.Z * sz)).Position)
								lo = Vector3.new(math.min(lo.X, pt.X), math.min(lo.Y, pt.Y), math.min(lo.Z, pt.Z))
								hi = Vector3.new(math.max(hi.X, pt.X), math.max(hi.Y, pt.Y), math.max(hi.Z, pt.Z))
							end
						end
					end
				end
			end
			if lo.X < math.huge then
				local tujuan = Vector3.new(-5.4 + i * 1.8, 3.7, 4.8)
				local sekarang = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
				display:PivotTo(display:GetPivot() + dasar:VectorToWorldSpace(tujuan - sekarang))
			end
			display.Parent = toko
		end
	end
	-- Buku koleksi ikan di atas meja (menggantikan blok/ember biru lama).
	local bookCover = blok("BukuKoleksiIkan", Vector3.new(1.65, 0.22, 2.05),
		CFrame.new(3.5, 3.98, -2.5) * CFrame.Angles(0, math.rad(-12), 0),
		Color3.fromRGB(42, 78, 125), Enum.Material.Leather)
	local pages = blok("HalamanBukuIkan", Vector3.new(1.48, 0.12, 1.92),
		CFrame.new(3.5, 4.15, -2.5) * CFrame.Angles(0, math.rad(-12), 0),
		Color3.fromRGB(238, 226, 190), Enum.Material.SmoothPlastic)
	local bookTitle = Instance.new("SurfaceGui")
	bookTitle.Face = Enum.NormalId.Top
	bookTitle.PixelsPerStud = 60
	bookTitle.Parent = pages
	local bookText = Instance.new("TextLabel")
	bookText.Size = UDim2.fromScale(1, 1)
	bookText.BackgroundTransparency = 1
	bookText.Text = "BUKU IKAN"
	bookText.Font = Enum.Font.Fantasy
	bookText.TextScaled = true
	bookText.TextColor3 = Color3.fromRGB(45, 55, 75)
	bookText.Parent = bookTitle
	local bookPrompt = Instance.new("ProximityPrompt")
	bookPrompt.ActionText = "Buka Koleksi"
	bookPrompt.ObjectText = "Buku Ikan"
	bookPrompt.KeyboardKeyCode = Enum.KeyCode.E
	bookPrompt.HoldDuration = 0
	bookPrompt.MaxActivationDistance = 10
	bookPrompt.RequiresLineOfSight = false
	bookPrompt.Parent = bookCover
	bookPrompt.Triggered:Connect(function(p)
		buka:FireClient(p, "buku")
	end)
	toko.Parent = workspace

	-- penjaga toko
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = Color3.fromRGB(204, 142, 105)
	desc.LeftArmColor, desc.RightArmColor = desc.HeadColor, desc.HeadColor
	desc.LeftLegColor, desc.RightLegColor, desc.TorsoColor = Color3.fromRGB(70, 60, 50), Color3.fromRGB(70, 60, 50), Color3.fromRGB(46, 110, 80)
	local ok, npc = pcall(function() return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15) end)
	if not ok or not npc then
		npc = Instance.new("Model")
		local badan = Instance.new("Part")
		badan.Name = "HumanoidRootPart"
		badan.Size = Vector3.new(2, 5, 1)
		badan.Color = Color3.fromRGB(46, 110, 80)
		badan.Parent = npc
		npc.PrimaryPart = badan
		Instance.new("Humanoid").Parent = npc
	end
	npc.Name = "Pak Joran"
	local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart
	for _, d in npc:GetDescendants() do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	local hum = npc:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayName = "Pak Joran · Penjaga Toko"
		hum.NameDisplayDistance = 40
	end
	local tinggi = hum and hum.HipHeight + root.Size.Y / 2 or 2.5
	npc:PivotTo(dasar * CFrame.new(0, 0.6 + tinggi, -0.8))
	npc.Parent = toko

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Buka Toko"
	prompt.ObjectText = "Pak Joran"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(p)
		buka:FireClient(p)
	end)
end)
