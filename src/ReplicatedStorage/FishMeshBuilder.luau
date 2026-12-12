-- FishMeshBuilder: membuat ulang model ikan Monsters PERSIS dari geometri file .glb asli, tanpa upload aset.
--
-- Latar belakang: mesh hasil impor GLB di ReplicatedStorage/FishAssets memakai "rbxtemp://..." yang hanya hidup
-- di editor; saat game berjalan mesh itu kosong sehingga MonsterModels jatuh ke ikan "bola lonjong". Di sini
-- geometri asli (ditanam di ReplicatedStorage/FishMeshData/Fish_<Nama>, dihasilkan tools/glb_to_luau.py) dirakit
-- menjadi MeshPart lewat EditableMesh saat game berjalan.
--
-- Hasil per spesies: Model dengan satu MeshPart per bahan (warna/neon/transparansi mengikuti GLB), badan memakai
-- warna vertex hasil "pembakaran" tekstur GLB. Model dibuat sekali lalu di-cache (MonsterModels meng-Clone-nya).
--
-- Urutan: EditableMesh (identik dengan GLB) -> kalau tidak tersedia/gagal: rakitan Part yang di-fit dari geometri GLB.
--
-- Pengaturan ada di Builder.Config di bawah.

local AssetService = game:GetService("AssetService")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Builder = {}

Builder.Config = {
	-- false = jangan pernah pakai EditableMesh (selalu rakitan Part).
	UseEditableMesh = true,
	-- Ikan yang dipegang dibuat di SERVER lalu direplikasi. MeshPart dari EditableMesh buatan server TIDAK sampai ke
	-- klien (tampil sebagai kotak kotak-kotak magenta/cyan), jadi server memakai rakitan Part (pasti ter-replikasi) dan
	-- LocalScript_fishMeshUpgrade di tiap klien menempelkan mesh asli GLB di atasnya. Jangan diubah ke true.
	ServerUseEditableMesh = false,
	-- Urutan sisi depan segitiga mengikuti glTF (berlawanan jarum jam). Kalau di game ikan terlihat "berlubang"/terbalik
	-- (kita melihat bagian dalam badan), ubah ke true.
	FlipWinding = false,
	-- Cetak satu baris info per spesies (mode yang dipakai) ke Output.
	Log = true,
}

-- ============================================================ base64 -> buffer
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64 = {}
for i = 1, 64 do
	B64[string.byte(ALPHABET, i)] = i - 1
end

-- Data sudah di-pad ke kelipatan 3 byte oleh generator, jadi tidak ada karakter "=".
local function decode(s)
	local len = #s
	local out = buffer.create(len // 4 * 3)
	local o = 0
	for i = 1, len, 4 do
		local a, b, c, d = string.byte(s, i, i + 3)
		local n = B64[a] * 262144 + B64[b] * 4096 + B64[c] * 64 + B64[d]
		buffer.writeu8(out, o, n // 65536)
		buffer.writeu8(out, o + 1, (n // 256) % 256)
		buffer.writeu8(out, o + 2, n % 256)
		o += 3
	end
	return out
end

-- ============================================================ dekode satu mesh unik
local function decodeMesh(m)
	local n, t = m.n, m.t
	local bx, by, bz, sx, sy, sz = table.unpack(m.b)
	local pbuf, nbuf, ibuf = decode(m.p), decode(m.m), decode(m.i)
	local small = m.pw == 1

	local px, py, pz = table.create(n), table.create(n), table.create(n)
	local nx, ny, nz = table.create(n), table.create(n), table.create(n)
	for k = 1, n do
		if small then
			local o = (k - 1) * 3
			px[k] = bx + buffer.readu8(pbuf, o) / 255 * sx
			py[k] = by + buffer.readu8(pbuf, o + 1) / 255 * sy
			pz[k] = bz + buffer.readu8(pbuf, o + 2) / 255 * sz
		else
			local o = (k - 1) * 6
			px[k] = bx + buffer.readu16(pbuf, o) / 65535 * sx
			py[k] = by + buffer.readu16(pbuf, o + 2) / 65535 * sy
			pz[k] = bz + buffer.readu16(pbuf, o + 4) / 65535 * sz
		end
		-- normal oktahedral (2 byte)
		local o2 = (k - 1) * 2
		local ox = buffer.readi8(nbuf, o2) / 127
		local oy = buffer.readi8(nbuf, o2 + 1) / 127
		local oz = 1 - math.abs(ox) - math.abs(oy)
		if oz < 0 then
			local fx = (1 - math.abs(oy)) * (if ox >= 0 then 1 else -1)
			local fy = (1 - math.abs(ox)) * (if oy >= 0 then 1 else -1)
			ox, oy = fx, fy
		end
		local l = math.sqrt(ox * ox + oy * oy + oz * oz)
		if l < 1e-6 then
			ox, oy, oz, l = 0, 0, 1, 1
		end
		nx[k], ny[k], nz[k] = ox / l, oy / l, oz / l
	end

	local idx = table.create(t * 3)
	if small then
		for q = 1, t * 3 do
			idx[q] = buffer.readu8(ibuf, q - 1) + 1
		end
	else
		for q = 1, t * 3 do
			idx[q] = buffer.readu16(ibuf, (q - 1) * 2) + 1
		end
	end

	local cr, cg, cb
	if m.c then
		local cbuf = decode(m.c)
		cr, cg, cb = table.create(n), table.create(n), table.create(n)
		for k = 1, n do
			local o = (k - 1) * 3
			cr[k] = buffer.readu8(cbuf, o) / 255
			cg[k] = buffer.readu8(cbuf, o + 1) / 255
			cb[k] = buffer.readu8(cbuf, o + 2) / 255
		end
	end

	return { n = n, t = t, px = px, py = py, pz = pz, nx = nx, ny = ny, nz = nz, idx = idx, cr = cr, cg = cg, cb = cb, thin = m.th == true }
end

-- Terapkan transformasi satu bagian (baris data.inst) pada mesh: posisi, normal (matriks kofaktor), cermin.
local function transform(m, row)
	local r00, r01, r02, r10, r11, r12, r20, r21, r22 = row[3], row[4], row[5], row[6], row[7], row[8], row[9], row[10], row[11]
	local tx, ty, tz = row[12], row[13], row[14]
	local c00 = r11 * r22 - r12 * r21
	local c01 = r12 * r20 - r10 * r22
	local c02 = r10 * r21 - r11 * r20
	local c10 = r02 * r21 - r01 * r22
	local c11 = r00 * r22 - r02 * r20
	local c12 = r01 * r20 - r00 * r21
	local c20 = r01 * r12 - r02 * r11
	local c21 = r02 * r10 - r00 * r12
	local c22 = r00 * r11 - r01 * r10
	local det = r00 * c00 + r01 * c01 + r02 * c02
	local s = if det < 0 then -1 else 1

	local n = m.n
	local X, Y, Z = table.create(n), table.create(n), table.create(n)
	local NX, NY, NZ = table.create(n), table.create(n), table.create(n)
	local px, py, pz, nx, ny, nz = m.px, m.py, m.pz, m.nx, m.ny, m.nz
	for k = 1, n do
		local x, y, z = px[k], py[k], pz[k]
		X[k] = r00 * x + r01 * y + r02 * z + tx
		Y[k] = r10 * x + r11 * y + r12 * z + ty
		Z[k] = r20 * x + r21 * y + r22 * z + tz
		local a, b, c = nx[k], ny[k], nz[k]
		local u = (c00 * a + c01 * b + c02 * c) * s
		local v = (c10 * a + c11 * b + c12 * c) * s
		local w = (c20 * a + c21 * b + c22 * c) * s
		local l = math.sqrt(u * u + v * v + w * w)
		if l < 1e-9 then
			l = 1
		end
		NX[k], NY[k], NZ[k] = u / l, v / l, w / l
	end
	return { X = X, Y = Y, Z = Z, NX = NX, NY = NY, NZ = NZ, mirrored = det < 0 }
end

-- ============================================================ properti bahan
local function terapkanBahan(part, mat)
	local c = mat.c
	part.Color = Color3.fromRGB(c[1], c[2], c[3])
	part.Material = if mat.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Transparency = mat.tr or 0
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
end

-- ============================================================ jalur 1: EditableMesh (identik dengan GLB)
local function buildEditablePart(data, getMesh, mat, matIndex, rows, chunkNo, yieldIfSlow)
	-- 1) transformasi semua bagian ke ruang model, cari pusat kotak pembatas
	local items = {}
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	for _, row in rows do
		local m = getMesh(row[1])
		local g = transform(m, row)
		g.m = m
		for k = 1, m.n do
			local x, y, z = g.X[k], g.Y[k], g.Z[k]
			if x < minX then minX = x end
			if x > maxX then maxX = x end
			if y < minY then minY = y end
			if y > maxY then maxY = y end
			if z < minZ then minZ = z end
			if z > maxZ then maxZ = z end
		end
		table.insert(items, g)
	end
	local cx, cy, cz = (minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2

	-- 2) bangun EditableMesh dengan titik berpusat di kotak pembatas (jadi MeshPart cukup diletakkan di cx,cy,cz)
	local em = AssetService:CreateEditableMesh()
	local okBuild, errBuild = pcall(function()
		local useColor = mat.vc == true
		local white = nil
		local tris = 0
		for _, g in items do
			local m = g.m
			local n = m.n
			local vid, nid, vidBack, nidBack, cid = table.create(n), table.create(n), nil, nil, nil
			local thin = m.thin
			for k = 1, n do
				vid[k] = em:AddVertex(Vector3.new(g.X[k] - cx, g.Y[k] - cy, g.Z[k] - cz))
				nid[k] = em:AddNormal(Vector3.new(g.NX[k], g.NY[k], g.NZ[k]))
			end
			if thin then
				-- lembaran tipis (sirip/selaput): sisi belakang dibuat terpisah (vertex baru, normal dibalik)
				-- supaya tetap terlihat dari kedua sisi.
				vidBack, nidBack = table.create(n), table.create(n)
				for k = 1, n do
					vidBack[k] = em:AddVertex(Vector3.new(g.X[k] - cx, g.Y[k] - cy, g.Z[k] - cz))
					nidBack[k] = em:AddNormal(Vector3.new(-g.NX[k], -g.NY[k], -g.NZ[k]))
				end
			end
			if useColor then
				cid = table.create(n)
				if m.cr then
					for k = 1, n do
						cid[k] = em:AddColor(Color3.new(m.cr[k], m.cg[k], m.cb[k]), 1)
					end
				else
					white = white or em:AddColor(Color3.new(1, 1, 1), 1)
					for k = 1, n do
						cid[k] = white
					end
				end
			end

			local idx = m.idx
			local X, Y, Z = g.X, g.Y, g.Z
			for t = 0, m.t - 1 do
				local a, b, c = idx[t * 3 + 1], idx[t * 3 + 2], idx[t * 3 + 3]
				if g.mirrored ~= Builder.Config.FlipWinding then
					b, c = c, b -- cermin (atau FlipWinding) membalik urutan sisi depan
				end
				if a ~= b and b ~= c and a ~= c then
					-- lewati segitiga tanpa luas (kutub badan)
					local ux, uy, uz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
					local vx, vy, vz = X[c] - X[a], Y[c] - Y[a], Z[c] - Z[a]
					local qx, qy, qz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
					if qx * qx + qy * qy + qz * qz > 1e-14 then
						local f = em:AddTriangle(vid[a], vid[b], vid[c])
						em:SetFaceNormals(f, { nid[a], nid[b], nid[c] })
						if cid then
							em:SetFaceColors(f, { cid[a], cid[b], cid[c] })
						end
						tris += 1
						if thin then
							local f2 = em:AddTriangle(vidBack[a], vidBack[c], vidBack[b])
							em:SetFaceNormals(f2, { nidBack[a], nidBack[c], nidBack[b] })
							if cid then
								em:SetFaceColors(f2, { cid[a], cid[c], cid[b] })
							end
							tris += 1
						end
					end
				end
			end
			yieldIfSlow()
		end
		if tris == 0 then
			error("mesh kosong")
		end
	end)
	if not okBuild then
		pcall(function() em:Destroy() end)
		error(errBuild, 0)
	end

	-- 3) EditableMesh DISIMPAN (jangan di-Destroy) dan tiap pemakaian membuat MeshPart baru darinya (makePart).
	-- MeshPart hasil CreateMeshPartAsync tidak bisa di-Clone: salinannya kehilangan mesh dan tampil sebagai kotak.
	return {
		em = em,
		name = if chunkNo > 1 then string.format("Mat%02d_%d", matIndex, chunkNo) else string.format("Mat%02d", matIndex),
		mat = mat,
		cf = CFrame.new(cx, cy, cz),
	}
end

local function makePart(desc)
	local part = AssetService:CreateMeshPartAsync(Content.fromObject(desc.em), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = Enum.RenderFidelity.Precise,
	})
	part.Name = desc.name
	terapkanBahan(part, desc.mat)
	part.CFrame = desc.cf
	return part
end

-- ============================================================ jalur 2: rakitan Part (fit dari geometri GLB)
local function approxPart(parent, nama, size, cf, mat, bentuk)
	local p = Instance.new("Part")
	p.Name = nama
	p.Size = size
	p.CFrame = cf
	terapkanBahan(p, mat)
	p.CastShadow = false
	if bentuk == "ball" then
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Sphere
		sm.Parent = p
	elseif bentuk == "rod" then
		p.Shape = Enum.PartType.Cylinder -- silinder Roblox bersumbu X lokal
	end
	p.Parent = parent
	return p
end

local function buildApprox(model, data)
	-- badan: irisan elips sepanjang sumbu X, warna per irisan dari tekstur GLB
	for k, s in data.body do
		local mat = { c = { s[7], s[8], s[9] }, neon = false, tr = 0 }
		approxPart(model, "Badan" .. k, Vector3.new(s[4], s[5], s[6]), CFrame.new(s[1], s[2], s[3]), mat, "ball")
	end
	for k, r in data.approx do
		local mat = data.mats[r[1]]
		if r[18] then
			-- bagian kecil yang bertekstur di GLB: pakai warna rata-rata teksturnya
			mat = { c = { r[18], r[19], r[20] }, neon = false, tr = 0 }
		end
		local shape = r[2]
		local cf = CFrame.new(r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12], r[13], r[14])
		local size = Vector3.new(r[15], r[16], r[17])
		approxPart(model, "Bagian" .. k, size, cf, mat, if shape == 3 then "ball" elseif shape == 2 then "rod" else "block")
	end
	return #data.body + #data.approx
end

-- ============================================================ cache & antarmuka
local templates = {} -- id -> { model = Model, mode = "editable" | "part" }
local building = {}
local editableFailures = 0

local function modeEditableBoleh()
	local cfg = Builder.Config
	if not cfg.UseEditableMesh then
		return false
	end
	if RunService:IsServer() and not cfg.ServerUseEditableMesh then
		return false
	end
	return editableFailures < 2
end

local function muatData(id)
	local folder = RS:FindFirstChild("FishMeshData") or RS:WaitForChild("FishMeshData", 10)
	local modul = folder and (folder:FindFirstChild("Fish_" .. id) or folder:WaitForChild("Fish_" .. id, 10))
	if not modul then
		return nil, "data FishMeshData/Fish_" .. id .. " tidak ditemukan"
	end
	local ok, data = pcall(require, modul)
	if not ok then
		return nil, "gagal memuat data: " .. tostring(data)
	end
	return data
end

local function buatModel(id, data, editable)
	local model = Instance.new("Model")
	model.Name = "Fish_" .. id

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.new()
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root

	local jumlah = 0
	local descs = nil
	if editable then
		descs = {}
		local cache = {}
		local function getMesh(i)
			local m = cache[i]
			if not m then
				m = decodeMesh(data.meshes[i])
				cache[i] = m
			end
			return m
		end
		local terakhir = os.clock()
		local function yieldIfSlow()
			if os.clock() - terakhir > 0.03 then
				task.wait()
				terakhir = os.clock()
			end
		end

		-- kelompokkan bagian per bahan, lalu pecah kalau segitiga terlalu banyak untuk satu MeshPart
		local grup = {}
		for _, row in data.inst do
			local g = grup[row[2]]
			if not g then
				g = {}
				grup[row[2]] = g
			end
			table.insert(g, row)
		end
		local maxTris = data.maxTris or 9000
		for mi = 1, #data.mats do
			local rows = grup[mi]
			if rows then
				local mat = data.mats[mi]
				local chunk, chunkTris, chunkNo = {}, 0, 0
				local function flush()
					if #chunk == 0 then
						return
					end
					chunkNo += 1
					local desc = buildEditablePart(data, getMesh, mat, mi, chunk, chunkNo, yieldIfSlow)
					table.insert(descs, desc)
					jumlah += 1
					chunk, chunkTris = {}, 0
				end
				for _, row in rows do
					local m = getMesh(row[1])
					local tris = m.t * (if m.thin then 2 else 1)
					if chunkTris + tris > maxTris and #chunk > 0 then
						flush()
					end
					table.insert(chunk, row)
					chunkTris += tris
				end
				flush()
			end
		end
		if #descs == 0 then
			error("tidak ada bagian EditableMesh yang terbentuk")
		end
	else
		jumlah = buildApprox(model, data)
	end
	return model, jumlah, descs
end

-- Internal: template yang di-cache. Mode "editable": hanya Root + data EditableMesh (descs). Jangan dipakai langsung.
function Builder.getTemplate(id)
	local t = templates[id]
	if t then
		return t.model, t.mode
	end
	if building[id] then
		while building[id] do
			task.wait()
		end
		t = templates[id]
		if t then
			return t.model, t.mode
		end
		return nil, "pembuatan model gagal"
	end

	building[id] = true
	local hasil, alasan
	local okAll, errAll = pcall(function()
		local data, err = muatData(id)
		if not data then
			alasan = err
			return
		end
		local model, mode, jumlah, descs
		if modeEditableBoleh() then
			local ok, res, n, ds = pcall(buatModel, id, data, true)
			if ok then
				model, mode, jumlah, descs = res, "editable", n, ds
			else
				editableFailures += 1
				warn(string.format("[FishMeshBuilder] Fish_%s: EditableMesh gagal (%s); memakai rakitan Part.", id, tostring(res)))
			end
		end
		if not model then
			model, jumlah = buatModel(id, data, false)
			mode = "part"
		end
		templates[id] = { model = model, mode = mode, descs = descs }
		hasil = model
		if Builder.Config.Log then
			print(string.format("[FishMeshBuilder] Fish_%s siap: %s, %d bagian (%s).", id,
				if mode == "editable" then "mesh asli GLB (EditableMesh)" else "rakitan Part", jumlah,
				if RunService:IsServer() then "server" else "klien"))
		end
	end)
	building[id] = nil
	if not okAll then
		return nil, tostring(errAll)
	end
	if not hasil then
		return nil, alasan or "tidak diketahui"
	end
	return hasil, templates[id].mode
end

-- Model baru siap pakai (milik pemanggil) atau (nil, alasan). Kedua nilai balik: Model, mode ("editable" | "part").
-- Bisa yield (membuat MeshPart butuh waktu), jadi panggil dari thread biasa.
function Builder.create(id)
	local template, mode = Builder.getTemplate(id)
	if not template then
		return nil, mode
	end
	local t = templates[id]
	local copy = template:Clone()
	if t.descs and #t.descs > 0 then
		local built = {}
		local failedErr = nil
		for _, desc in t.descs do
			local ok, part = pcall(makePart, desc)
			if not ok or not part then
				failedErr = tostring(part)
				break
			end
			table.insert(built, part)
		end
		if not failedErr and #built > 0 then
			for _, part in built do
				part.Parent = copy
			end
			return copy, t.mode
		end
		for _, part in built do
			pcall(function() part:Destroy() end)
		end
		editableFailures += 1
		warn(string.format("[FishMeshBuilder] Fish_%s: CreateMeshPartAsync gagal (%s); fallback ke rakitan Part.", id, tostring(failedErr)))
		local data = muatData(id)
		if data then
			buildApprox(copy, data)
			return copy, "part"
		end
		copy:Destroy()
		return nil, "CreateMeshPartAsync gagal: " .. tostring(failedErr)
	elseif t.mode == "editable" then
		local data = muatData(id)
		if data then
			buildApprox(copy, data)
			return copy, "part"
		end
	end
	return copy, t.mode
end

return Builder
