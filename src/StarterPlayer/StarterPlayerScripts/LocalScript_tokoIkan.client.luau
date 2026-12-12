-- Toko Pancing (beli joran, jual ikan) dan tombol Auto Mancing
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local folder = RS:WaitForChild("LX_Toko")
local aksi = folder:WaitForChild("Aksi")
local buka = folder:WaitForChild("BukaToko")
local kabar = folder:WaitForChild("Kabar")

local MonsterModels
do
	local modul = RS:WaitForChild("MonsterModels", 10)
	if modul then
		local ok, hasil = pcall(require, modul)
		if ok then MonsterModels = hasil end
	end
end

local WARNA_RARITY = {
	Common = Color3.fromRGB(200, 200, 200), Uncommon = Color3.fromRGB(110, 220, 120), Rare = Color3.fromRGB(90, 160, 255),
	Epic = Color3.fromRGB(190, 110, 255), Legendary = Color3.fromRGB(255, 190, 60), Mythic = Color3.fromRGB(255, 90, 120),
	Secret = Color3.fromRGB(255, 255, 255), Monsters = Color3.fromRGB(95, 0, 35),
}

local gui = Instance.new("ScreenGui")
gui.Name = "TokoIkan"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 12 -- di atas hotbar tas (9), di bawah menu admin/profil
gui.Parent = player:WaitForChild("PlayerGui")

local function sudut(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = o
end
local function teks(parent, t, size, pos, warna, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos or UDim2.new()
	l.Font = font or Enum.Font.GothamBold
	l.TextScaled = true
	l.TextColor3 = warna or Color3.new(1, 1, 1)
	l.Text = t
	l.Parent = parent
	return l
end
local function tombol(parent, t, size, pos, warna)
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos or UDim2.new()
	b.BackgroundColor3 = warna or Color3.fromRGB(60, 140, 90)
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = t
	b.AutoButtonColor = true
	b.Parent = parent
	sudut(b, 8)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
	pad.Parent = b
	return b
end

-- ===== Pesan singkat =====
local pesan = teks(gui, "", UDim2.new(0.6, 0, 0, 34), UDim2.new(0.2, 0, 0.12, 0), Color3.fromRGB(255, 230, 150))
pesan.TextStrokeTransparency = 0.2
pesan.Visible = false
local nomorPesan = 0
local function tampilPesan(t)
	nomorPesan += 1
	local n = nomorPesan
	pesan.Text = t
	pesan.Visible = true
	task.delay(2.5, function()
		if n == nomorPesan then pesan.Visible = false end
	end)
end
kabar.OnClientEvent:Connect(tampilPesan)

-- ===== Tombol Auto Mancing =====
local tAuto = tombol(gui, "AUTO: MATI", UDim2.fromOffset(88, 24), UDim2.new(1, -12, 1, -115), Color3.fromRGB(110, 110, 110))
tAuto.AnchorPoint = Vector2.new(1, 1) -- rata kanan dengan tombol CAST (lihat LocalScript_ukuranTombol), tepat di atasnya
tAuto.TextScaled = false
tAuto.TextSize = 12
tAuto.BackgroundTransparency = 0.15
for _, c in tAuto:GetChildren() do
	if c:IsA("UIPadding") then c:Destroy() end
end
local function segarkanAuto()
	local on = player:GetAttribute("LX_Auto") == true
	tAuto.Text = on and "AUTO: NYALA" or "AUTO: MATI"
	tAuto.BackgroundColor3 = on and Color3.fromRGB(40, 170, 90) or Color3.fromRGB(110, 110, 110)
end
player:GetAttributeChangedSignal("LX_Auto"):Connect(segarkanAuto)
segarkanAuto()
tAuto.MouseButton1Click:Connect(function()
	local on = not (player:GetAttribute("LX_Auto") == true)
	aksi:InvokeServer("auto", on)
	if on then
		tampilPesan("Auto Mancing nyala: pegang joran dan berdiri di dekat air. Lebih lambat & luck turun.")
	end
end)

-- ===== Jendela toko =====
local jendela = Instance.new("Frame")
local LEBAR, TINGGI = 500, 420
jendela.Size = UDim2.new(0, LEBAR, 0, TINGGI)
jendela.AnchorPoint = Vector2.new(0.5, 0)
jendela.Position = UDim2.new(0.5, 0, 0, 64)
jendela.BackgroundColor3 = Color3.fromRGB(34, 28, 24)
jendela.Visible = false
jendela.Parent = gui
sudut(jendela, 14)
local batas = Instance.new("UISizeConstraint")
batas.MaxSize = Vector2.new(LEBAR, TINGGI)
batas.Parent = jendela
local skala = Instance.new("UIScale")
skala.Parent = jendela
local function sesuaikan()
	-- Letakkan jendela di bawah topbar Roblox (ikon di atas layar) dan skalakan agar selalu muat di layar HP.
	local ukuran = gui.AbsoluteSize
	if ukuran.X < 10 then
		local cam = workspace.CurrentCamera
		ukuran = cam and cam.ViewportSize or Vector2.new(1280, 720)
	end
	local atas = 58
	local ok, inset = pcall(function() return GuiService.TopbarInset end)
	if ok and inset and inset.Max.Y > 0 then atas = inset.Max.Y end
	atas += 6
	jendela.Position = UDim2.new(0.5, 0, 0, atas)
	skala.Scale = math.clamp(math.min((ukuran.X - 24) / LEBAR, (ukuran.Y - atas - 8) / TINGGI), 0.4, 1)
end
sesuaikan()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(sesuaikan)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(sesuaikan)

teks(jendela, "Toko Pancing · Pak Joran", UDim2.new(1, -80, 0, 28), UDim2.fromOffset(16, 8), Color3.fromRGB(255, 214, 120))
local lKoin = teks(jendela, "", UDim2.new(0, 200, 0, 20), UDim2.new(0, 16, 0, 38), Color3.fromRGB(255, 240, 200), Enum.Font.Gotham)
lKoin.TextXAlignment = Enum.TextXAlignment.Left
local tTutup = tombol(jendela, "X", UDim2.fromOffset(34, 34), UDim2.new(1, -46, 0, 8), Color3.fromRGB(170, 60, 60))
local tabJoran = tombol(jendela, "Beli Joran", UDim2.fromOffset(112, 32), UDim2.fromOffset(16, 66), Color3.fromRGB(200, 130, 50))
local tabIkan = tombol(jendela, "Jual Ikan", UDim2.fromOffset(112, 32), UDim2.fromOffset(134, 66), Color3.fromRGB(90, 90, 90))
local tabBuku = tombol(jendela, "📖 Buku Ikan", UDim2.fromOffset(112, 32), UDim2.fromOffset(252, 66), Color3.fromRGB(65, 105, 145))
local tJualSemua = tombol(jendela, "Jual Semua", UDim2.fromOffset(104, 32), UDim2.new(1, -120, 0, 66), Color3.fromRGB(40, 150, 90))

local daftar = Instance.new("ScrollingFrame")
daftar.Size = UDim2.new(1, -32, 1, -112)
daftar.Position = UDim2.fromOffset(16, 104)
daftar.BackgroundTransparency = 1
daftar.ScrollBarThickness = 6
daftar.AutomaticCanvasSize = Enum.AutomaticSize.Y
daftar.CanvasSize = UDim2.new()
daftar.Parent = jendela
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = daftar

local tab = "joran"
local terakhir = nil
local TAMPIL_AWAL, TAMBAH = 40, 40
local tampilIkan = TAMPIL_AWAL -- jumlah ikan yang digambar; sisanya lewat "Muat lebih banyak"

local function baris(urut)
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, -8, 0, 48)
	f.BackgroundColor3 = Color3.fromRGB(52, 44, 38)
	f.LayoutOrder = urut
	f.Parent = daftar
	sudut(f, 8)
	return f
end

local gambar

-- ===== Buku Ikan: kartu dengan preview 3D =====
local URUTAN_RARITY = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Secret = 7, Monsters = 8 }
-- true: ikan yang belum didapatkan tampil sebagai bayangan gelap. false: tampil berwarna penuh.
local SILUET_BELUM = true

local barBuku = Instance.new("Frame")
barBuku.BackgroundTransparency = 1
barBuku.Size = UDim2.new(1, -32, 0, 28)
barBuku.Position = UDim2.fromOffset(16, 104)
barBuku.Visible = false
barBuku.Parent = jendela
local lKoleksi = teks(barBuku, "", UDim2.new(0, 170, 1, 0), UDim2.new(), Color3.fromRGB(255, 220, 145))
lKoleksi.TextXAlignment = Enum.TextXAlignment.Left

local filterBuku = "semua"
local tombolFilter = {}
for i, f in { { "semua", "Semua" }, { "sudah", "Sudah" }, { "belum", "Belum" } } do
	local b = tombol(barBuku, f[2], UDim2.fromOffset(84, 26), UDim2.new(1, -(3 - i) * 90, 0, 1), Color3.fromRGB(90, 90, 90))
	b.AnchorPoint = Vector2.new(1, 0)
	tombolFilter[f[1]] = b
	b.MouseButton1Click:Connect(function()
		filterBuku = f[1]
		gambar()
	end)
end

local daftarBuku = Instance.new("ScrollingFrame")
daftarBuku.Size = UDim2.new(1, -32, 1, -142)
daftarBuku.Position = UDim2.fromOffset(16, 138)
daftarBuku.BackgroundTransparency = 1
daftarBuku.ScrollBarThickness = 6
daftarBuku.AutomaticCanvasSize = Enum.AutomaticSize.Y
daftarBuku.CanvasSize = UDim2.new()
daftarBuku.Visible = false
daftarBuku.Parent = jendela
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(146, 158)
grid.CellPadding = UDim2.fromOffset(8, 8)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = daftarBuku

-- Cari model ikan: LX_Fishing/Fish, lalu Sea Creatures Pack, lalu MonsterModels (GLB di FishAssets / model sederhana).
local function cariModel(id)
	local lx = RS:FindFirstChild("LX_Fishing")
	local dirIkan = lx and lx:FindFirstChild("Fish")
	local sumber = dirIkan and dirIkan:FindFirstChild(id)
	if not sumber then
		local pack = RS:FindFirstChild("LXSTRZG_SeaCreatures")
		local assets = pack and pack:FindFirstChild("Assets")
		local models = assets and assets:FindFirstChild("Models")
		sumber = models and models:FindFirstChild(id)
	end
	if not sumber and MonsterModels then
		return MonsterModels.spawn(id), true
	end
	return sumber, false
end

-- Pasang preview 3D ikan ke dalam "wadah". Mengembalikan false kalau modelnya tidak ada.
local function pasangPreview(wadah, sumber, siluet, isDynamic)
	if not sumber then return false end
	local model
	if isDynamic and sumber:IsA("Model") then
		-- Model dari FishMeshBuilder (EditableMesh) tidak boleh di-:Clone() karena MeshPart-nya bisa hilang.
		model = sumber
	elseif sumber:IsA("Model") then
		model = sumber:Clone()
	else
		model = Instance.new("Model")
		if sumber:IsA("BasePart") then
			sumber:Clone().Parent = model
		else
			for _, c in sumber:GetChildren() do c:Clone().Parent = model end
		end
	end
	local adaBagian = false
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			adaBagian = true
			d.Anchored = true
			d.CanCollide = false
			if siluet then
				d.Color = Color3.fromRGB(20, 18, 22)
				d.Material = Enum.Material.SmoothPlastic
				d.Reflectance = 0
				if d:IsA("MeshPart") then d.TextureID = "" end
			end
		elseif siluet and d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	if not adaBagian then
		model:Destroy()
		return false
	end

	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.Ambient = siluet and Color3.fromRGB(60, 60, 64) or Color3.fromRGB(150, 150, 150)
	vp.LightColor = Color3.fromRGB(255, 244, 230)
	vp.LightDirection = Vector3.new(-0.6, -1, -0.8)
	vp.Parent = wadah
	model.Parent = vp

	-- Kamera menghadap sisi samping ikan (sumbu paling tipis), sedikit miring supaya terlihat 3D.
	local cf, ukuran = model:GetBoundingBox()
	local sumbu = { cf.RightVector, cf.UpVector, cf.LookVector }
	local dim = { ukuran.X, ukuran.Y, ukuran.Z }
	local kecil = 1
	for i = 2, 3 do
		if dim[i] < dim[kecil] then kecil = i end
	end
	local naik = kecil == 2 and cf.RightVector or cf.UpVector
	local arah = CFrame.fromAxisAngle(naik, math.rad(18)) * sumbu[kecil]
	local lebar = 0
	for i = 1, 3 do
		if i ~= kecil then lebar = math.max(lebar, dim[i]) end
	end
	local fov = 30
	local jarak = ((lebar / 2) / math.tan(math.rad(fov / 2)) + dim[kecil] / 2) * 1.2
	local kamera = Instance.new("Camera")
	kamera.FieldOfView = fov
	kamera.CFrame = CFrame.lookAt(cf.Position + arah * math.max(jarak, 0.5), cf.Position, naik)
	kamera.Parent = vp
	vp.CurrentCamera = kamera
	return true
end

local function kartuIkan(e, sudah, urut)
	local warna = WARNA_RARITY[e.rarity] or Color3.new(1, 1, 1)
	if e.rarity == "Monsters" then warna = Color3.fromRGB(200, 60, 110) end -- lebih terang supaya terbaca di kartu
	local siluet = (not sudah) and SILUET_BELUM

	local k = Instance.new("Frame")
	k.BackgroundColor3 = Color3.fromRGB(52, 44, 38)
	k.LayoutOrder = urut
	k.Parent = daftarBuku
	sudut(k, 10)
	local garis = Instance.new("UIStroke")
	garis.Color = sudah and warna or Color3.fromRGB(85, 78, 72)
	garis.Thickness = sudah and 1.5 or 1
	garis.Parent = k

	-- [ Foto ]
	local foto = Instance.new("Frame")
	foto.Size = UDim2.new(1, -12, 0, 98)
	foto.Position = UDim2.fromOffset(6, 6)
	foto.BackgroundColor3 = siluet and Color3.fromRGB(95, 88, 82) or Color3.fromRGB(28, 36, 46)
	foto.ClipsDescendants = true
	foto.Parent = k
	sudut(foto, 8)
	local sumberPreview, isDyn = cariModel(e.id)
	if not pasangPreview(foto, sumberPreview, siluet, isDyn) then
		teks(foto, siluet and "?" or "🐟", UDim2.new(1, 0, 0.6, 0), UDim2.new(0, 0, 0.2, 0), Color3.fromRGB(190, 185, 180))
	end
	local tag = Instance.new("TextLabel")
	tag.AutomaticSize = Enum.AutomaticSize.X
	tag.Size = UDim2.fromOffset(0, 16)
	tag.Position = UDim2.fromOffset(4, 4)
	tag.BackgroundColor3 = Color3.new(0, 0, 0)
	tag.BackgroundTransparency = 0.45
	tag.Font = Enum.Font.GothamBold
	tag.TextSize = 11
	tag.TextColor3 = sudah and warna or Color3.fromRGB(170, 165, 160)
	tag.Text = " " .. e.rarity .. " "
	tag.ZIndex = 3
	tag.Parent = foto
	sudut(tag, 4)

	-- nama ikan
	local nama = teks(k, e.nama, UDim2.new(1, -10, 0, 22), UDim2.fromOffset(5, 108), sudah and warna or Color3.fromRGB(150, 143, 136))
	if sudah and e.rarity == "Monsters" then
		nama.Font = Enum.Font.Fantasy
		nama.TextStrokeColor3 = Color3.fromRGB(20, 0, 24)
		nama.TextStrokeTransparency = 0.1
	end

	-- Sudah / Belum didapatkan
	teks(k, sudah and "Sudah didapatkan" or "Belum didapatkan", UDim2.new(1, -10, 0, 16), UDim2.fromOffset(5, 134),
		sudah and Color3.fromRGB(100, 220, 130) or Color3.fromRGB(150, 140, 130), Enum.Font.Gotham)
end
local function kirim(apa, arg)
	local ok, hasil = pcall(function() return aksi:InvokeServer(apa, arg) end)
	if ok and hasil then
		terakhir = hasil
		gambar()
	end
end

function gambar()
	for _, c in daftar:GetChildren() do
		if c:IsA("Frame") or c:IsA("TextLabel") or c:IsA("TextButton") then c:Destroy() end
	end
	for _, c in daftarBuku:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	daftar.Visible = tab ~= "buku"
	daftarBuku.Visible = tab == "buku"
	barBuku.Visible = tab == "buku"
	local d = terakhir
	if not d then return end
	lKoin.Text = "Koin: " .. tostring(d.koin)
	tabJoran.BackgroundColor3 = tab == "joran" and Color3.fromRGB(200, 130, 50) or Color3.fromRGB(90, 90, 90)
	tabIkan.BackgroundColor3 = tab == "ikan" and Color3.fromRGB(200, 130, 50) or Color3.fromRGB(90, 90, 90)
	tabBuku.BackgroundColor3 = tab == "buku" and Color3.fromRGB(200, 130, 50) or Color3.fromRGB(65, 105, 145)
	tJualSemua.Visible = tab == "ikan" and #d.ikan > 0
	tJualSemua.Text = "Jual Semua (" .. d.total .. ")"
	if tab == "joran" then
		for i, r in d.rods do
			local f = baris(i)
			local n = teks(f, r.nama, UDim2.new(0.5, 0, 0, 24), UDim2.fromOffset(10, 4))
			n.TextXAlignment = Enum.TextXAlignment.Left
			local s = teks(f, string.format("Luck x%.1f · Umpan x%.2f · Tarik x%.2f", r.luck, r.lure, r.power), UDim2.new(0.62, 0, 0, 18), UDim2.fromOffset(10, 29), Color3.fromRGB(200, 190, 170), Enum.Font.Gotham)
			s.TextXAlignment = Enum.TextXAlignment.Left
			if r.punya then
				local b = tombol(f, "Dimiliki", UDim2.fromOffset(130, 36), UDim2.new(1, -140, 0, 8), Color3.fromRGB(80, 80, 80))
				b.AutoButtonColor = false
			else
				local b = tombol(f, "Beli " .. r.harga, UDim2.fromOffset(130, 36), UDim2.new(1, -140, 0, 8), d.koin >= r.harga and Color3.fromRGB(40, 150, 90) or Color3.fromRGB(120, 70, 60))
				b.MouseButton1Click:Connect(function() kirim("beli", r.nama) end)
			end
		end
	elseif tab == "ikan" then
		if #d.ikan == 0 then
			local l = teks(daftar, "Belum ada ikan. Pergi memancing dulu!", UDim2.new(1, -8, 0, 30), nil, Color3.fromRGB(200, 190, 170), Enum.Font.Gotham)
			l.LayoutOrder = 1
		end
		for i, e in d.ikan do
			if i > tampilIkan then break end
			local f = baris(i)
			local n = teks(f, e.nama, UDim2.new(0.55, 0, 0, 24), UDim2.fromOffset(10, 4), WARNA_RARITY[e.rarity])
			n.TextXAlignment = Enum.TextXAlignment.Left
			if e.rarity == "Monsters" then
				n.Font = Enum.Font.Fantasy
				n.TextColor3 = Color3.fromRGB(105, 0, 35)
				n.TextStrokeColor3 = Color3.fromRGB(20, 0, 24)
				n.TextStrokeTransparency = 0.08
				local gradient = Instance.new("UIGradient")
				gradient.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(75, 0, 20)),
					ColorSequenceKeypoint.new(0.48, Color3.fromRGB(145, 0, 55)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(75, 0, 120)),
				})
				gradient.Parent = n
			end
			local s = teks(f, string.format("%s · %.1f lb", e.rarity, e.berat), UDim2.new(0.55, 0, 0, 18), UDim2.fromOffset(10, 29), Color3.fromRGB(200, 190, 170), Enum.Font.Gotham)
			s.TextXAlignment = Enum.TextXAlignment.Left
			local b = tombol(f, "Jual " .. e.harga, UDim2.fromOffset(130, 36), UDim2.new(1, -140, 0, 8), Color3.fromRGB(40, 150, 90))
			b.MouseButton1Click:Connect(function() kirim("jualSatu", e.id) end)
		end
		if #d.ikan > tampilIkan then
			local lagi = tombol(daftar, string.format("Muat lebih banyak (%d lagi)", #d.ikan - tampilIkan), UDim2.new(1, -8, 0, 34), nil, Color3.fromRGB(90, 90, 90))
			lagi.LayoutOrder = #d.ikan + 1
			lagi.MouseButton1Click:Connect(function()
				tampilIkan += TAMBAH
				gambar()
			end)
		end
	elseif tab == "buku" then
		local katalog = table.clone(d.katalog or {})
		table.sort(katalog, function(a, b)
			local ra, rb = URUTAN_RARITY[a.rarity] or 0, URUTAN_RARITY[b.rarity] or 0
			if ra ~= rb then return ra < rb end
			return a.nama < b.nama
		end)
		local ditemukan = 0
		for _, e in katalog do
			if e.tertangkap == true then ditemukan += 1 end
		end
		lKoleksi.Text = string.format("Koleksi: %d / %d", ditemukan, #katalog)
		for kunci, b in tombolFilter do
			b.BackgroundColor3 = kunci == filterBuku and Color3.fromRGB(200, 130, 50) or Color3.fromRGB(90, 90, 90)
		end
		local urut = 0
		for _, e in katalog do
			local sudah = e.tertangkap == true
			if (filterBuku == "sudah" and not sudah) or (filterBuku == "belum" and sudah) then continue end
			urut += 1
			kartuIkan(e, sudah, urut)
		end
	end
end

tabJoran.MouseButton1Click:Connect(function() tab = "joran"; gambar() end)
tabIkan.MouseButton1Click:Connect(function() tab = "ikan"; tampilIkan = TAMPIL_AWAL; gambar() end)
tabBuku.MouseButton1Click:Connect(function() tab = "buku"; gambar(); kirim("data") end)
tJualSemua.MouseButton1Click:Connect(function() kirim("jualSemua") end)
tTutup.MouseButton1Click:Connect(function() jendela.Visible = false end)

buka.OnClientEvent:Connect(function(mode)
	tab = mode == "buku" and "buku" or "joran"
	tampilIkan = TAMPIL_AWAL
	jendela.Visible = true
	sesuaikan()
	kirim("data")
end)

-- tutup kalau pemain menjauh dari toko
task.spawn(function()
	while true do
		task.wait(0.5)
		if jendela.Visible then
			local toko = workspace:FindFirstChild("TokoPancing")
			local npc = toko and toko:FindFirstChild("Pak Joran")
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if npc and root and (npc:GetPivot().Position - root.Position).Magnitude > 20 then
				jendela.Visible = false
			end
		end
	end
end)
