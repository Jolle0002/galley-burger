-- BurgerClient (19.11.2026, Mangelliste 5: "like bra eller bedre enn cockpiten"): the show of the Galley Burger b2 kitchen.
-- Modules.Tasks builds the kitchen (ReplicatedStorage.BurgerB2, data BurgerB2Data) and only sets the attributes
-- Step / StepAt / Build on plane.TaskStations.BurgerKitchen. Every movement is played here, locally, so it is smooth on all screens:
--   GRILL: the rail lid swings up, the knob turns, the grill glows, the raw patty lands with a squash and a puff of steam.
--   It sizzles (flames flicker, fat spits, sizzle loop, the timer screen fills), FLIP: the spatula slides under it and flips it
--   (raw -> half in the air, flame poff), the cheese drops on and melts, TAKE: the bun lands on the plate, the spatula carries the
--   patty onto it. STACK: lettuce, tomato, onion, pickles, the ketchup bottle is squeezed (swirl + stream), the top bun bounces on,
--   ding! The passenger eats it in three bites, hops and is happy. Burnt: black, smoke, a flare, and it is thrown away.
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = require(RS:WaitForChild("Config"))
local BD = require(RS:WaitForChild("BurgerB2Data"))
local LIB = RS:WaitForChild("BurgerB2")
local fxRE = RS:WaitForChild("Remotes"):WaitForChild("Fx")
local plane = workspace:WaitForChild("Plane")
local SND = Config.Sounds or {}
local J = (Config.Juice and Config.Juice.Sounds) or {}

local function V(t) return Vector3.new(t[1], t[2], t[3]) end
local function G() return Config.Tasks.Galley end

local kitchen, KCF
local show = Instance.new("Folder"); show.Name = "BurgerShow"; show.Parent = workspace -- local only (made on the client)
local seq = 0          -- bumps on every step change: running sequences stop when it changes
local L = {}           -- local pieces: patty, cheese, bun, stack (list), burger, swirl, timer, anchor
local state = { step = "", grillOn = false, open = false }
local home = {}        -- station part -> its home pivot

---------------------------------------------------------------- small helpers
local function point(partName, pt)
	local e = BD[partName]
	return KCF * CFrame.new(V(e.pv)) * (pt and CFrame.new(V(e.at[pt])) or CFrame.new())
end
local function st(name) return kitchen and kitchen:FindFirstChild(name) end
local function new(name, cf)
	local m = LIB[name]:Clone()
	m:PivotTo(cf)
	m.Parent = show
	return m
end
local function kill(m) if m and m.Parent then m:Destroy() end end
local function wait_(t, tok) task.wait(t); return tok == seq end
local function rot() return KCF and KCF.Rotation or CFrame.new() end

local function anchorPart()
	if L.anchor and L.anchor.Parent then return L.anchor end
	local p = Instance.new("Part"); p.Name = "BurgerSound"; p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false
	p.Transparency = 1; p.Size = Vector3.new(0.2, 0.2, 0.2); p.CFrame = point("Brg_Grill", "SmokePoint"); p.Parent = show
	L.anchor = p
	return p
end
local function sfx(id, vol, pitch, at)
	if not id then return end
	local holder = anchorPart()
	if at then
		holder = Instance.new("Part"); holder.Anchored = true; holder.CanCollide = false; holder.CanQuery = false; holder.CanTouch = false
		holder.Transparency = 1; holder.Size = Vector3.new(0.2, 0.2, 0.2); holder.Position = at; holder.Parent = show
		Debris:AddItem(holder, 4)
	end
	local s = Instance.new("Sound"); s.SoundId = id; s.Volume = vol or 0.5; s.PlaybackSpeed = pitch or 1
	s.RollOffMinDistance = 8; s.RollOffMaxDistance = 70; s.Parent = holder
	s:Play(); s.Ended:Once(function() s:Destroy() end); Debris:AddItem(s, 4)
end

-- non-uniform scale of a one-part model around its pivot (the pivot stays where it is)
local function setScale(m, sx, sy, sz)
	local mp = m and m.PrimaryPart
	if not mp then return end
	if not m:GetAttribute("BaseSize") then
		m:SetAttribute("BaseSize", mp.Size)
		m:SetAttribute("BaseOff", -mp.PivotOffset.Position)
	end
	local base, off = m:GetAttribute("BaseSize"), m:GetAttribute("BaseOff")
	local pv = m:GetPivot()
	local k = Vector3.new(sx, sy, sz)
	mp.Size = base * k
	mp.PivotOffset = CFrame.new(-off * k)
	mp.CFrame = pv * CFrame.new(off * k)
end

-- a timed loop (one frame each), f(alpha) each frame; false when the step changed
local function run(t, tok, f)
	local t0 = os.clock()
	while true do
		if tok and tok ~= seq then return false end
		local a = math.min(1, (os.clock() - t0) / t)
		f(a)
		if a >= 1 then return true end
		RunService.RenderStepped:Wait()
	end
end
local function easeOut(a) return 1 - (1 - a) * (1 - a) end
local function easeIn(a) return a * a end
local function backOut(a) local c1 = 1.70158; local c3 = c1 + 1; return 1 + c3 * (a - 1) ^ 3 + c1 * (a - 1) ^ 2 end

-- a piece flies on a bow from one CFrame to another
local function arc(m, from, to, t, h, tok, extra)
	return run(t, tok, function(a)
		local e = easeOut(a)
		local cf = from:Lerp(to, e) + Vector3.new(0, 4 * h * a * (1 - a), 0)
		if extra then cf = cf * extra(a) end
		m:PivotTo(cf)
	end)
end

-- lands: squash and back (Y 0.8 -> 1.08 -> 1)
local function squash(m, deep)
	deep = deep or 0.8
	task.spawn(function()
		run(0.16, nil, function(a)
			local y = a < 0.4 and (1 - (1 - deep) * (a / 0.4)) or (deep + (1.08 - deep) * ((a - 0.4) / 0.35))
			if a > 0.75 then y = 1.08 - 0.08 * ((a - 0.75) / 0.25) end
			local w = 1 + (1 - y) * 0.5
			if m.Parent then setScale(m, w, y, w) end
		end)
		if m.Parent then setScale(m, 1, 1, 1) end
	end)
end

local function burst(cf, color, n, speed, size, life, up)
	local p = Instance.new("Part"); p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.Transparency = 1
	p.Size = Vector3.new(0.3, 0.3, 0.3); p.CFrame = typeof(cf) == "CFrame" and cf or CFrame.new(cf); p.Parent = show
	local e = Instance.new("ParticleEmitter"); e.Enabled = false; e.Color = ColorSequence.new(color); e.Speed = NumberRange.new(speed * 0.5, speed)
	e.Size = NumberSequence.new(size, size * 0.2); e.Lifetime = NumberRange.new(life * 0.6, life); e.SpreadAngle = Vector2.new(70, 70)
	e.Acceleration = Vector3.new(0, up or -18, 0); e.Transparency = NumberSequence.new(0.1, 1); e.LightEmission = 0.2; e.Parent = p
	e:Emit(n)
	Debris:AddItem(p, life + 0.5)
end
local function steam(cf, n, dark)
	burst(cf, dark and Color3.fromRGB(45, 42, 40) or Color3.fromRGB(245, 245, 245), n or 10, 3, dark and 1.4 or 0.9, dark and 1.8 or 1.1, 2.5)
end

---------------------------------------------------------------- the station itself (moving parts, glow, timer)
local function homeOf(name)
	local m = st(name)
	if not m then return nil end
	if not home[m] then home[m] = m:GetPivot() end
	return home[m], m
end

local function swing(name, angleCF, t, ease)
	local h, m = homeOf(name)
	if not m then return end
	local from = m:GetPivot()
	local to = h * angleCF
	task.spawn(function()
		run(t, nil, function(a) m:PivotTo(from:Lerp(to, (ease or easeOut)(a))) end)
	end)
end

local function lidOpen(on)
	if state.open == on then return end
	state.open = on
	local cf = on and CFrame.Angles(math.rad(100), 0, 0) or CFrame.new()
	swing("Brg_RailLid", cf, on and 0.38 or 0.3, on and backOut or easeIn)
	swing("Brg_RailLidGlass", cf, on and 0.38 or 0.3, on and backOut or easeIn)
	sfx(SND.DoorKlonk, 0.35, on and 1.5 or 1.3)
end

local OFF_GLOW = Color3.fromRGB(70, 66, 64)
local ON_GLOW = Color3.fromRGB(255, 120, 35)
local function grillPower(on)
	if state.grillOn == on then return end
	state.grillOn = on
	swing("Brg_GrillKnob_1", on and CFrame.Angles(0, 0, -math.pi / 2) or CFrame.new(), 0.15)
	sfx(SND.Click, 0.6, on and 1.1 or 0.9)
	local glow = st("Brg_GrillGlow"); glow = glow and glow.PrimaryPart
	if glow then
		TweenService:Create(glow, TweenInfo.new(on and 0.6 or 0.9), { Color = on and ON_GLOW or OFF_GLOW }):Play()
		glow.Material = Enum.Material.Neon
	end
	local lamp = st("Brg_HoodLamp"); lamp = lamp and lamp.PrimaryPart
	if lamp then lamp.Color = on and Color3.fromRGB(255, 236, 190) or Color3.fromRGB(120, 118, 112) end
	local fl = st("Brg_GrillFlame"); fl = fl and fl.PrimaryPart
	if fl then fl.Transparency = on and 0.05 or 1 end
	if L.light then L.light.Enabled = on end
	-- the sizzle loop
	if on and not L.sizzle then
		local s = Instance.new("Sound"); s.SoundId = SND.Flame or ""; s.Looped = true; s.Volume = 0; s.PlaybackSpeed = 1.7
		s.RollOffMinDistance = 6; s.RollOffMaxDistance = 50; s.Parent = anchorPart(); s:Play()
		L.sizzle = s
	elseif not on and L.sizzle then
		local s = L.sizzle; L.sizzle = nil
		TweenService:Create(s, TweenInfo.new(0.5), { Volume = 0 }):Play(); Debris:AddItem(s, 0.6)
	end
end

local function timerPart()
	if L.timer and L.timer.Parent then return L.timer end
	local p = Instance.new("Part"); p.Name = "TimerLight"; p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false
	p.Material = Enum.Material.Neon; p.Size = Vector3.new(0.7, 0.32, 0.04); p.CastShadow = false
	p.CFrame = point("Brg_Counter", "TimerScreen") * CFrame.new(0, 0, -0.03); p.Color = Color3.fromRGB(40, 50, 60); p.Parent = show
	L.timer = p
	return p
end

local function bell()
	local h, m = homeOf("Brg_OrderBellPlunger")
	if not m then return end
	task.spawn(function()
		run(0.06, nil, function(a) m:PivotTo(h * CFrame.new(0, -0.08 * a, 0)) end)
		run(0.12, nil, function(a) m:PivotTo(h * CFrame.new(0, -0.08 * (1 - a), 0)) end)
	end)
	sfx(SND.Ping, 0.9, 1.25)
	task.delay(0.18, function() sfx(SND.Ping, 0.5, 1.6) end)
end

---------------------------------------------------------------- the patty and the spatula
local function grillSpot() return point("Brg_Grill", "GrillSpot_1") end
local function pattyH(name) local e = BD[name]; return e.hi[2] end

local function setPatty(name, cf)
	local old = L.patty
	L.patty = new(name, cf or (old and old:GetPivot()) or grillSpot())
	L.pattyName = name
	kill(old)
	-- fat spits while it is on the grill
	local a = Instance.new("Attachment"); a.Name = "FX"; a.CFrame = L.patty.PrimaryPart.PivotOffset * CFrame.new(0, 0.3, 0); a.Parent = L.patty.PrimaryPart
	local e = Instance.new("ParticleEmitter"); e.Name = "Fat"; e.Rate = 0; e.Color = ColorSequence.new(Color3.fromRGB(255, 215, 120))
	e.Size = NumberSequence.new(0.09, 0.03); e.Lifetime = NumberRange.new(0.25, 0.45); e.Speed = NumberRange.new(3, 6); e.SpreadAngle = Vector2.new(55, 55)
	e.Acceleration = Vector3.new(0, -30, 0); e.LightEmission = 0.6; e.Parent = a
	local s = Instance.new("ParticleEmitter"); s.Name = "Steam"; s.Rate = 0; s.Color = ColorSequence.new(Color3.fromRGB(240, 240, 240))
	s.Size = NumberSequence.new(0.35, 1.1); s.Transparency = NumberSequence.new(0.55, 1); s.Lifetime = NumberRange.new(0.8, 1.3)
	s.Speed = NumberRange.new(1.2, 2.4); s.SpreadAngle = Vector2.new(20, 20); s.Parent = a
	return L.patty
end
local function pattyFx(fat, steamRate)
	local a = L.patty and L.patty.PrimaryPart and L.patty.PrimaryPart:FindFirstChild("FX")
	if not a then return end
	a.Fat.Rate = fat; a.Steam.Rate = steamRate
end

-- spatula CFrame so its blade centre is at p (blade pointing into the counter, handle toward the cook)
local function spatulaAt(p, tilt)
	return CFrame.new(p) * rot() * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(tilt or 0, 0, 0) * CFrame.new(-V(BD.Brg_Spatula.at.BladeCenter))
end
local function spatulaGo(to, t, tok)
	local _, sp = homeOf("Brg_Spatula")
	if not sp then return true end
	local from = sp:GetPivot()
	return run(t, tok, function(a) sp:PivotTo(from:Lerp(to, easeOut(a))) end)
end
local function spatulaHome(t)
	local h, sp = homeOf("Brg_Spatula")
	if not sp then return end
	task.spawn(function()
		local from = sp:GetPivot()
		run(t or 0.35, nil, function(a) sp:PivotTo(from:Lerp(h, easeOut(a)) + Vector3.new(0, 0.5 * math.sin(a * math.pi), 0)) end)
		sp:PivotTo(h)
		sfx(J.Clang or SND.Click, 0.25, 1.6)
	end)
end

---------------------------------------------------------------- the sequences
local function clearAll()
	for _, k in { "patty", "cheese", "bun", "burger", "swirl", "stream" } do kill(L[k]); L[k] = nil end
	for _, m in L.stack or {} do kill(m) end
	L.stack = {}
	local h, sp = homeOf("Brg_Spatula")
	if sp then sp:PivotTo(h) end
	for _, n in { "Brg_SauceKetchup", "Brg_SauceMustard" } do local hh, m = homeOf(n); if m then m:PivotTo(hh); setScale(m, 1, 1, 1) end end
end

local function plateTop() return point("Brg_Plate", "StackBase") end
local STACK_Y = { Brg_BunBottom = 0, Brg_PattyCooked = 0.27, Brg_CheeseMelted = 0.61, Brg_Lettuce = 0.67, Brg_Tomato = 0.77, Brg_Onion = 0.87, Brg_Pickles = 0.95, Brg_SauceSwirl_Ketchup = 1.02, Brg_BunTop = 1.12 }
local function stackCF(name) return plateTop() * CFrame.new(0, STACK_Y[name], 0) end

-- "" -> Grill: open the station
local function openStation(tok)
	lidOpen(true)
	grillPower(true)
	local tp = timerPart(); tp.Color = Color3.fromRGB(70, 140, 255)
end

-- Grill -> Cook: the raw patty comes out of the rail and lands on the grill
local function dropPatty(tok)
	local from = point("Brg_ColdRail", "PattyRawPick") * CFrame.new(0, 0.1, 0)
	local p = setPatty("Brg_PattyRaw", from)
	sfx(J.Whoosh or SND.Slap, 0.3, 1.8)
	if not arc(p, from, grillSpot(), 0.42, 1.3, tok, function(a) return CFrame.Angles(0, a * 1.2, 0) end) then return end
	squash(p, 0.78)
	sfx(J.Thump or SND.Slap, 0.5, 1.3)
	sfx(SND.Pour, 0.35, 1.8)
	steam(point("Brg_Grill", "SmokePoint"), 14)
	pattyFx(10, 4)
	if L.sizzle then TweenService:Create(L.sizzle, TweenInfo.new(0.3), { Volume = 0.35 }):Play() end
end

-- Flip -> Cook2: spatula under, lift, flip (raw -> half in the air), land with a flame poff; then the cheese melts on
local function flipPatty(tok)
	if not L.patty then setPatty("Brg_PattyRaw", grillSpot()) end
	local base = grillSpot()
	local under = (base * CFrame.new(V(BD.Brg_PattyRaw.at.SpatulaUnder)) * CFrame.new(0, 0, 0.3)).Position
	local front = under + (rot() * Vector3.new(0, 0.5, -1.4))
	sfx(J.Whoosh or SND.Slap, 0.25, 2)
	if not spatulaGo(spatulaAt(front, -0.25), 0.22, tok) then return end
	if not spatulaGo(spatulaAt(under, 0), 0.14, tok) then return end
	sfx(J.Clang or SND.Click, 0.3, 1.9)
	-- lift + flip
	local _, sp = homeOf("Brg_Spatula")
	local h = pattyH("Brg_PattyRaw")
	local swapped = false
	local ok = run(0.42, tok, function(a)
		local up = 1.1 * math.sin(a * math.pi)
		local ang = a < 0.5 and (math.pi * a) or (-math.pi * (1 - a))
		if a >= 0.5 and not swapped then
			swapped = true
			setPatty("Brg_PattyHalf", base)
			pattyFx(0, 0)
		end
		local c = base * CFrame.new(0, h / 2 + up, 0)
		-- roll about the spatula's long axis (the kitchen Z axis) through the middle of the patty
		if L.patty then L.patty:PivotTo(c * CFrame.Angles(0, 0, ang) * CFrame.new(0, -h / 2, 0)) end
		if sp then sp:PivotTo(spatulaAt(under + Vector3.new(0, math.min(up, 0.5), 0), -0.5 * math.sin(a * math.pi))) end
	end)
	if not ok then return end
	if L.patty then L.patty:PivotTo(base) end
	squash(L.patty, 0.8)
	pattyFx(12, 5)
	sfx(J.Thump or SND.Slap, 0.45, 1.4)
	-- flame poff
	local fl = st("Brg_GrillFlame")
	if fl then L.poff = os.clock() + 0.35 end
	sfx(SND.Flame, 0.45, 1.1)
	steam(point("Brg_Grill", "SmokePoint"), 12)
	spatulaHome(0.35)
	-- the cheese: from the rail onto the patty, then it melts down over the edge
	if not wait_(0.7, tok) then return end
	local top = base * CFrame.new(0, pattyH("Brg_PattyHalf"), 0)
	local from = point("Brg_ColdRail", "CheesePick") * CFrame.new(0, 0.1, 0)
	L.cheese = new("Brg_CheeseFlat", from)
	if not arc(L.cheese, from, top * CFrame.Angles(0, 0.4, 0), 0.4, 1.0, tok) then return end
	squash(L.cheese, 0.7)
	sfx(J.Thump or SND.Slap, 0.25, 1.9)
	if not wait_(0.5, tok) then return end
	local old = L.cheese
	L.cheese = new("Brg_CheeseMelted", top * CFrame.Angles(0, 0.4, 0))
	kill(old)
	setScale(L.cheese, 1, 0.4, 1)
	steam(top, 6)
	run(0.55, tok, function(a) if L.cheese then setScale(L.cheese, 1 + 0.04 * math.sin(a * math.pi), 0.4 + 0.6 * easeOut(a), 1 + 0.04 * math.sin(a * math.pi)) end end)
	if L.cheese then setScale(L.cheese, 1, 1, 1) end
end

-- Cook2 -> Take: done! the cooked side, a ready puff
local function pattyReady(tok)
	if not L.patty then return end
	local cf = L.patty:GetPivot()
	setPatty("Brg_PattyCooked", cf)
	pattyFx(4, 6)
	if L.cheese then L.cheese:PivotTo(cf * CFrame.new(0, pattyH("Brg_PattyCooked"), 0) * CFrame.Angles(0, 0.4, 0)) end
	steam(cf * CFrame.new(0, 0.5, 0), 16)
	sfx(SND.Ping, 0.35, 2)
end

-- Take -> Stack: the bottom bun lands on the plate, the spatula carries patty + cheese onto it
local function pattyToBun(tok)
	if not L.patty then setPatty("Brg_PattyCooked", grillSpot()) end
	local bunFrom = point("Brg_ShelfStock", "BunPick")
	L.bun = new("Brg_BunBottom", bunFrom)
	table.insert(L.stack, L.bun)
	if not arc(L.bun, bunFrom, stackCF("Brg_BunBottom"), 0.35, 0.8, tok) then return end
	squash(L.bun, 0.8)
	sfx(J.Thump or SND.Slap, 0.3, 1.6)
	-- scoop
	local base = L.patty:GetPivot()
	local under = (base * CFrame.new(0, 0.02, 0)).Position
	if not spatulaGo(spatulaAt(under + rot() * Vector3.new(0, 0.3, -1.2), -0.2), 0.16, tok) then return end
	if not spatulaGo(spatulaAt(under, 0), 0.1, tok) then return end
	grillPower(false)
	local _, sp = homeOf("Brg_Spatula")
	local to = stackCF("Brg_PattyCooked")
	local ch = pattyH("Brg_PattyCooked")
	local ok = run(0.5, tok, function(a)
		local e = easeOut(a)
		local cf = base:Lerp(to, e) + Vector3.new(0, 1.2 * math.sin(a * math.pi), 0)
		if L.patty then L.patty:PivotTo(cf) end
		if L.cheese then L.cheese:PivotTo(cf * CFrame.new(0, ch, 0) * CFrame.Angles(0, 0.4, 0)) end
		if sp then sp:PivotTo(spatulaAt(cf.Position, 0)) end
	end)
	if not ok then return end
	pattyFx(0, 2)
	squash(L.patty, 0.85)
	sfx(J.Thump or SND.Slap, 0.35, 1.4)
	table.insert(L.stack, L.patty); if L.cheese then table.insert(L.stack, L.cheese) end
	spatulaHome(0.3)
end

-- Build: lettuce, tomato, onion, pickles, ketchup squeeze, top bun, ding
local function buildBurger(tok)
	local picks = { { "Brg_Lettuce", "LettucePick" }, { "Brg_Tomato", "TomatoPick" }, { "Brg_Onion", "OnionPick" }, { "Brg_Pickles", "PicklesPick" } }
	for i, pk in picks do
		local from = point("Brg_ColdRail", pk[2]) * CFrame.new(0, 0.1, 0)
		local m = new(pk[1], from)
		table.insert(L.stack, m)
		local twist = CFrame.Angles(0, math.rad(math.random(-10, 10)) + i * 0.7, 0)
		if not arc(m, from, stackCF(pk[1]) * twist, 0.36, 1.0, tok) then return end
		squash(m, 0.75)
		sfx(J.Thump or SND.Slap, 0.22, 1.7 + i * 0.1)
		if not wait_(0.2, tok) then return end
	end
	-- ketchup: up out of the caddy, upside down over the burger, three squeezes
	local kh, bottle = homeOf("Brg_SauceKetchup")
	if bottle then
		local over = stackCF("Brg_SauceSwirl_Ketchup") * CFrame.new(0, 2.35, 0) * CFrame.Angles(math.pi, 0, 0)
		if not arc(bottle, kh, over, 0.32, 0.6, tok) then return end
		L.swirl = new("Brg_SauceSwirl_Ketchup", stackCF("Brg_SauceSwirl_Ketchup"))
		setScale(L.swirl, 0.05, 0.3, 0.05)
		local s = Instance.new("Part"); s.Anchored = true; s.CanCollide = false; s.CanQuery = false; s.CanTouch = false; s.CastShadow = false
		s.Material = Enum.Material.SmoothPlastic; s.Color = Color3.fromRGB(200, 25, 20); s.Shape = Enum.PartType.Cylinder; s.Transparency = 1
		s.Parent = show; L.stream = s
		local nozzle = (over * CFrame.new(V(BD.Brg_SauceKetchup.at.Nozzle))).Position
		local tgt = (stackCF("Brg_SauceSwirl_Ketchup") * CFrame.new(0, 0.12, 0)).Position
		s.Size = Vector3.new((nozzle - tgt).Magnitude, 0.09, 0.09)
		s.CFrame = CFrame.lookAt((nozzle + tgt) / 2, tgt) * CFrame.Angles(0, math.pi / 2, 0)
		for q = 1, 3 do
			sfx(SND.Spray or J.Spray, 0.35, 1.6 + q * 0.1)
			s.Transparency = 0
			local ok = run(0.24, tok, function(a)
				local k = math.sin(a * math.pi)
				setScale(bottle, 1 - 0.2 * k, 1 + 0.04 * k, 1 - 0.2 * k)
				local g = ((q - 1) + a) / 3
				if L.swirl then
					setScale(L.swirl, 0.05 + 0.95 * g, 0.3 + 0.7 * g, 0.05 + 0.95 * g)
					L.swirl:PivotTo(stackCF("Brg_SauceSwirl_Ketchup") * CFrame.Angles(0, g * math.pi * 2, 0))
				end
			end)
			if not ok then return end
			s.Transparency = 1
			setScale(bottle, 1, 1, 1)
			if not wait_(0.12, tok) then return end
		end
		kill(s); L.stream = nil
		table.insert(L.stack, L.swirl); L.swirl = nil
		local back = bottle:GetPivot()
		task.spawn(function() arc(bottle, back, kh, 0.3, 0.5, nil); bottle:PivotTo(kh) end)
	end
	-- the top bun: from the shelf, high, lands with a big bounce
	local from = point("Brg_ShelfStock", "BunPick")
	local top = new("Brg_BunTop", from)
	table.insert(L.stack, top)
	if not arc(top, from, stackCF("Brg_BunTop"), 0.42, 1.6, tok) then return end
	squash(top, 0.7)
	sfx(J.Boing or J.Thump, 0.4, 1.2)
	if not wait_(0.3, tok) then return end
	-- the finished burger replaces the stack, a hop and a sparkle, ding!
	for _, m in L.stack do kill(m) end
	L.stack = {}
	L.burger = new("Brg_BurgerDone", plateTop())
	local b = L.burger
	task.spawn(function()
		run(0.3, nil, function(a) if b.Parent then b:PivotTo(plateTop() + Vector3.new(0, 0.5 * math.sin(a * math.pi), 0)) end end)
		if b.Parent then b:PivotTo(plateTop()); squash(b, 0.85) end
	end)
	burst(plateTop() * CFrame.new(0, 1.2, 0), Color3.fromRGB(255, 230, 120), 18, 7, 0.22, 0.7, -6)
	bell()
	lidOpen(false)
end

-- burnt: black, smoke, a flare, thrown away
local function burnt(tok)
	local p = L.patty
	if not p then return end
	L.patty = nil
	local mp = p.PrimaryPart
	local sa = mp and mp:FindFirstChildOfClass("SurfaceAppearance")
	if sa then sa.Color = Color3.fromRGB(40, 32, 28) elseif mp then mp.Color = Color3.fromRGB(30, 25, 22) end
	steam(p:GetPivot() * CFrame.new(0, 0.4, 0), 22, true)
	L.poff = os.clock() + 0.6
	sfx(SND.Flame, 0.6, 0.8)
	local tp = timerPart(); tp.Color = Color3.fromRGB(255, 40, 30)
	task.spawn(function()
		task.wait(0.9)
		local from = p:GetPivot()
		local to = from * CFrame.new(0, -1.6, -2.6)
		arc(p, from, to, 0.45, 1.2, nil, function(a) return CFrame.Angles(a * 4, 0, a * 2) end)
		kill(p)
	end)
	kill(L.cheese); L.cheese = nil
end

-- late join / anything unexpected: put the pieces where this step has them, without a show
local function snapshot(step, build)
	clearAll()
	lidOpen(step ~= "" and step ~= "Pick" and step ~= "Serve")
	grillPower(step == "Grill" or step == "Cook" or step == "Flip" or step == "Cook2" or step == "Take")
	if step == "Cook" or step == "Flip" then setPatty("Brg_PattyRaw", grillSpot()); pattyFx(10, 4)
	elseif step == "Cook2" or step == "Take" then
		setPatty("Brg_PattyCooked", grillSpot()); pattyFx(6, 4)
		L.cheese = new("Brg_CheeseMelted", grillSpot() * CFrame.new(0, pattyH("Brg_PattyCooked"), 0))
	elseif step == "Stack" then
		L.bun = new("Brg_BunBottom", stackCF("Brg_BunBottom"))
		setPatty("Brg_PattyCooked", stackCF("Brg_PattyCooked")); pattyFx(0, 2)
		L.cheese = new("Brg_CheeseMelted", stackCF("Brg_CheeseMelted"))
		L.stack = { L.bun, L.patty, L.cheese }
	elseif step == "Pick" then
		L.burger = new("Brg_BurgerDone", plateTop())
	end
end

---------------------------------------------------------------- step changes
local function onStep()
	if not kitchen then return end
	local step = kitchen:GetAttribute("Step") or ""
	local prev = state.step
	if step == prev then return end
	state.step = step
	seq += 1
	local tok = seq
	local tp = timerPart()
	if step == "" then
		clearAll(); lidOpen(false); grillPower(false); tp.Color = Color3.fromRGB(40, 50, 60)
		return
	end
	task.spawn(function()
		if prev == "" and step == "Grill" then openStation(tok)
		elseif prev == "Grill" and step == "Cook" then dropPatty(tok)
		elseif prev == "Cook" and step == "Flip" then pattyFx(18, 7); sfx(SND.Ping, 0.4, 1.4)
		elseif prev == "Flip" and step == "Cook2" then flipPatty(tok)
		elseif prev == "Cook2" and step == "Take" then pattyReady(tok)
		elseif prev == "Take" and step == "Stack" then pattyToBun(tok)
		elseif (prev == "Flip" or prev == "Cook") and step == "Grill" then burnt(tok)
		elseif prev == "Stack" and step == "Pick" then
			if not L.burger then snapshot("Pick") end
		elseif prev == "Pick" and step == "Serve" then
			kill(L.burger); L.burger = nil
		else
			snapshot(step)
		end
	end)
end

local function onBuild()
	if not kitchen or kitchen:GetAttribute("Build") ~= true or state.step ~= "Stack" then return end
	local tok = seq
	task.spawn(buildBurger, tok)
end

---------------------------------------------------------------- every frame: flames, timer, a sizzling patty
local lastFlick = 0
RunService.RenderStepped:Connect(function()
	if not kitchen or not kitchen.Parent then return end
	local t = os.clock()
	local fl = st("Brg_GrillFlame")
	if fl and state.grillOn and t - lastFlick > 0.09 then
		lastFlick = t
		local big = L.poff and t < L.poff
		local y = big and (1.6 + math.random() * 0.6) or (0.6 + math.random() * 0.7)
		setScale(fl, big and 1.15 or 1, y, big and 1.15 or 1)
	end
	-- the patty trembles a little while it cooks
	if L.patty and state.grillOn and (state.step == "Cook" or state.step == "Flip" or state.step == "Cook2") then
		local base = grillSpot()
		if (L.patty:GetPivot().Position - base.Position).Magnitude < 0.05 then
			L.patty:PivotTo(base * CFrame.new(0, 0.012 * math.sin(t * 40), 0))
		end
	end
	-- the timer screen: fills green while it cooks, yellow -> red when it must be flipped, blinks when it is done
	local tp = L.timer
	if tp and kitchen then
		local at = workspace:GetServerTimeNow() - (kitchen:GetAttribute("StepAt") or 0)
		local g = G()
		if state.step == "Cook" or state.step == "Cook2" then
			local k = math.clamp(at / (state.step == "Cook" and g.CookTime or g.CookTime2), 0, 1)
			tp.Color = Color3.fromRGB(40, 50, 60):Lerp(Color3.fromRGB(80, 230, 90), k)
		elseif state.step == "Flip" then
			local k = math.clamp(at / g.BurnTime, 0, 1)
			local c = Color3.fromRGB(255, 220, 40):Lerp(Color3.fromRGB(255, 40, 30), k)
			tp.Color = (math.floor(t * (3 + 6 * k)) % 2 == 0) and c or c:Lerp(Color3.new(0, 0, 0), 0.5)
			if L.sizzle then L.sizzle.Volume = 0.35 + 0.25 * k end
		elseif state.step == "Take" then
			tp.Color = (math.floor(t * 3) % 2 == 0) and Color3.fromRGB(90, 255, 110) or Color3.fromRGB(30, 90, 40)
		end
	end
end)

---------------------------------------------------------------- the passenger eats it
fxRE.OnClientEvent:Connect(function(name, data)
	if name ~= "BurgerEat" or type(data) ~= "table" then return end
	local pax = data.pax
	if typeof(pax) ~= "Instance" or not pax.Parent then return end
	local head = pax:FindFirstChild("Head") or pax.PrimaryPart
	if not head then return end
	local mouth = head.CFrame * CFrame.new(0, -0.25, -1.0)
	local from = typeof(data.from) == "Vector3" and CFrame.new(data.from) or (mouth + Vector3.new(0, 2, 0))
	local b = new("Brg_BurgerDone", from)
	b:ScaleTo(0.75)
	task.spawn(function()
		arc(b, from, mouth * CFrame.new(0, -0.6, 0), 0.4, 0.8, nil)
		for i, k in { 0.55, 0.36, 0.18 } do
			task.wait(0.22)
			local base = b:GetPivot()
			run(0.09, nil, function(a) b:PivotTo(base * CFrame.new(0, 0, 0.25 * a)) end)
			sfx(SND.Eat, 0.6, 1 + i * 0.08, head.Position)
			burst(mouth, Color3.fromRGB(215, 160, 80), 8, 4, 0.12, 0.5, -25)
			b:ScaleTo(k)
			run(0.09, nil, function(a) b:PivotTo(base * CFrame.new(0, 0, 0.25 * (1 - a))) end)
		end
		task.wait(0.15)
		kill(b)
		-- a happy hop (twice) and a burst of hearts-pink and gold sparkles
		sfx(J.Boing or SND.Cheer, 0.45, 1.3, head.Position)
		burst(head.CFrame * CFrame.new(0, 1.4, 0), Color3.fromRGB(255, 110, 170), 14, 6, 0.3, 0.9, -4)
		burst(head.CFrame * CFrame.new(0, 1.4, 0), Color3.fromRGB(255, 220, 90), 10, 7, 0.2, 0.8, -4)
		if pax.Parent and not pax:GetAttribute("CarriedBy") then
			local p0 = pax:GetPivot()
			for _ = 1, 2 do
				run(0.26, nil, function(a) if pax.Parent then pax:PivotTo(p0 + Vector3.new(0, 0.75 * math.sin(a * math.pi), 0)) end end)
			end
			if pax.Parent then pax:PivotTo(p0) end
		end
	end)
end)

---------------------------------------------------------------- find the kitchen (it is rebuilt with TaskStations)
local function attach(k)
	if kitchen == k then return end
	kitchen = k
	home = {}
	L.anchor = nil; L.timer = nil; L.sizzle = nil
	show:ClearAllChildren()
	L.stack = {}
	state = { step = "", grillOn = false, open = false }
	KCF = k.WorldPivot
	local glow = st("Brg_GrillGlow"); if glow and glow.PrimaryPart then glow.PrimaryPart.Color = OFF_GLOW end
	local fl = st("Brg_GrillFlame"); if fl and fl.PrimaryPart then fl.PrimaryPart.Transparency = 1 end
	local lamp = st("Brg_HoodLamp"); if lamp and lamp.PrimaryPart then lamp.PrimaryPart.Color = Color3.fromRGB(120, 118, 112) end
	local li = Instance.new("PointLight"); li.Color = Color3.fromRGB(255, 150, 70); li.Range = 9; li.Brightness = 1.2; li.Enabled = false
	li.Parent = anchorPart(); L.light = li
	timerPart()
	k:GetAttributeChangedSignal("Step"):Connect(function() if kitchen == k then onStep() end end)
	k:GetAttributeChangedSignal("Build"):Connect(function() if kitchen == k then onBuild() end end)
	onStep()
end

task.spawn(function()
	while true do
		local ts = plane:FindFirstChild("TaskStations")
		local k = ts and ts:FindFirstChild("BurgerKitchen")
		if k and k ~= kitchen then attach(k) end
		task.wait(1)
	end
end)
