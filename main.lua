-- งาน #5: เกมสัตว์ตกฟ้า โหลดรูปภาพ 12 รูป และไฟล์ข้อความ 12 ไฟล์จาก GitHub
local widget = require("widget")

-- repo นี้เก็บรูปไว้ที่ images/ และข้อความไว้ที่ text/
local BASE_URL = "https://raw.githubusercontent.com/sospk000/AnimalGame/main/"
local LIST = {
	"elephant", "lion", "panda", "penguin", "octopus", "dolphin",
	"giraffe", "turtle", "owl", "butterfly", "frog", "crocodile",
}
local GAME_TIME, MAX_HEARTS, CATCH_PER_TARGET = 45, 3, 3

local cx, cy = display.contentCenterX, display.contentCenterY
local font, fontBold = native.systemFont, native.systemFontBold
local INK, WHITE = { 0.07, 0.2, 0.33 }, { 1, 1, 1 }
local ORANGE, GREEN, RED, BLUE = { 0.93, 0.42, 0.13 }, { 0.13, 0.55, 0.33 }, { 0.85, 0.2, 0.25 }, { 0.12, 0.42, 0.72 }

local animals = {}       -- ข้อมูลสัตว์ที่โหลดมาแล้ว
local scene, soundOn = nil, true
local showHome, showGame, showBook

-- ตัวแปรระหว่างเล่น
local playing = false
local falling, target, targetLeft = {}, nil, 0
local score, hearts, combo, timeLeft, caught = 0, 0, 0, 0, 0
local spawnIn, lastTime = 0, 0
local layer, scoreText, timeText, heartText, targetText, targetHint

math.randomseed(os.time())
display.setStatusBar(display.HiddenStatusBar)

------- ฉากหลัง: ท้องฟ้า เมฆ และเนินหญ้า
local sky = display.newRect(cx, cy, display.actualContentWidth, display.actualContentHeight)
sky.fill = { type = "gradient", color1 = { 0.36, 0.72, 0.95 }, color2 = { 0.85, 0.96, 1 }, direction = "down" }
for _, c in ipairs({ { 40, 235, 0.9 }, { 280, 145, 0.7 }, { 285, 330, 0.7 } }) do
	for _, p in ipairs({ { -20, 0, 16 }, { 0, -8, 22 }, { 22, 0, 17 } }) do
		display.newCircle(c[1] + p[1] * c[3], c[2] + p[2] * c[3], p[3] * c[3]):setFillColor(1, 1, 1, 0.75)
	end
end
display.newCircle(50, 640, 210):setFillColor(0.45, 0.76, 0.36)
display.newCircle(270, 650, 210):setFillColor(0.36, 0.68, 0.32)

------- เสียง
local sounds = {}
for _, name in ipairs({ "catch", "wrong", "finish" }) do
	sounds[name] = audio.loadSound("sound/" .. name .. ".wav")
end
audio.setVolume(0.35, { channel = 1 }) -- ช่อง 1 เป็นเสียงถูก/ผิด เบากว่าเสียงร้อง
audio.reserveChannels(1)
local function play(name)
	if not soundOn then return end
	audio.stop(1)
	audio.play(sounds[name], { channel = 1 })
end

-- เสียงร้องประจำตัว ชื่อไฟล์ตรงกับชื่อสัตว์ เช่น sound/lion.wav
local cries = {}
for _, id in ipairs(LIST) do
	cries[id] = audio.loadSound("sound/" .. id .. ".wav")
end
local function cry(a)
	if soundOn then return audio.play(cries[a.id]) end
end

------- เครื่องมือสร้างหน้าจอ
local function newScene()
	playing = false
	falling = {}
	display.remove(scene)
	scene = display.newGroup()
	return scene
end

local function addText(group, text, x, y, size, color, bold, width)
	local t = display.newText({
		parent = group, text = text, x = x, y = y, width = width,
		font = bold and fontBold or font, fontSize = size, align = "center",
	})
	t:setFillColor(unpack(color or INK))
	return t
end

local function addPanel(group, y, h)
	local p = display.newRoundedRect(group, cx, y, 296, h, 16)
	p:setFillColor(1, 1, 1)
	return p
end

local function addButton(group, label, x, y, w, color, onTap)
	local b = widget.newButton({
		label = label, x = x, y = y, width = w, height = 44,
		shape = "roundedRect", cornerRadius = 22, font = fontBold, fontSize = 17,
		fillColor = { default = color, over = INK },
		labelColor = { default = WHITE, over = WHITE },
		onRelease = onTap,
	})
	group:insert(b)
	return b
end

local function addAnimal(group, a, x, y, size)
	local img = display.newImageRect(group, a.filename, a.baseDirectory, size, size)
	img.x, img.y = x, y
	return img
end

------- โหลดข้อมูลจาก GitHub: รูปด้วย network.download ข้อความด้วย network.request
local function loadAll()
	local g = newScene()
	addText(g, "สัตว์ตกฟ้า", cx, 170, 40, INK, true)
	local info = addText(g, "กำลังโหลดจาก GitHub...", cx, 225, 16)
	local done, total, failed = 0, #LIST * 2, false

	local function finish(ok)
		done = done + 1
		failed = failed or not ok
		info.text = "กำลังโหลดจาก GitHub... " .. done .. " / " .. total
		if done < total then return end
		if failed then
			info.text = "โหลดไม่สำเร็จ ตรวจสอบอินเทอร์เน็ต"
			addButton(g, "ลองใหม่", cx, 290, 180, ORANGE, loadAll)
		else
			showHome()
		end
	end

	for i, id in ipairs(LIST) do
		local a = { id = id }
		animals[i] = a

		network.download(BASE_URL .. "images/" .. id .. ".png", "GET", function(event)
			local ok = not event.isError and event.status == 200
			if ok then
				a.filename, a.baseDirectory = event.response.filename, event.response.baseDirectory
			end
			finish(ok)
		end, {}, id .. ".png", system.TemporaryDirectory)

		network.request(BASE_URL .. "text/" .. id .. ".txt", "GET", function(event)
			local ok = not event.isError and event.status == 200
			if ok then
				-- ไฟล์ข้อความมี 4 บรรทัด: ชื่ออังกฤษ ชื่อไทย คำที่เกี่ยวข้อง รหัสอีโมจิ
				local text = event.response:gsub("\r", "")
				a.name, a.thai, a.keywords, a.code = text:match("([^\n]+)\n([^\n]+)\n([^\n]+)\n([^\n]+)")
			end
			finish(ok and a.code ~= nil)
		end)
	end
end

------- สมุดสะสม: จำว่าเคยจับตัวไหนได้แล้ว
local function isFound(a)
	return system.getPreference("app", "got_" .. a.id, "number") == 1
end

------- ระหว่างเล่น
local function updateHud()
	scoreText.text = score .. " คะแนน"
	timeText.text = math.ceil(timeLeft) .. " วิ"
	heartText.text = string.rep("♥", hearts)
end

local function newTarget()
	local old = target
	repeat target = animals[math.random(#animals)] until target ~= old
	targetLeft = CATCH_PER_TARGET
	targetText.text = target.name:upper()
	targetHint.text = "แตะให้ได้อีก " .. targetLeft .. " ตัว"
	targetText.xScale, targetText.yScale = 1.4, 1.4
	transition.to(targetText, { xScale = 1, yScale = 1, time = 250 })
end

local function popText(text, x, y, color)
	local t = addText(layer, text, x, y, 22, color, true)
	transition.to(t, { y = y - 45, alpha = 0, time = 700, onComplete = display.remove })
end

local function endGame()
	local best = math.max(score, system.getPreference("app", "animalBest", "number") or 0)
	local isNew = score > (system.getPreference("app", "animalBest", "number") or 0)
	system.setPreferences("app", { animalBest = best })
	local out = hearts <= 0
	local last = target
	local g = newScene()
	play("finish")
	addPanel(g, 205, 290)
	addText(g, out and "หัวใจหมดแล้ว" or "หมดเวลา!", cx, 90, 28, INK, true)
	addAnimal(g, last, cx, 160, 90)
	addText(g, tostring(score), cx, 245, 54, ORANGE, true)
	addText(g, "จับได้ " .. caught .. " ตัว", cx, 290, 16)
	addText(g, isNew and "สถิติใหม่!" or "สถิติสูงสุด " .. best, cx, 318, 16, GREEN, true)
	addButton(g, "เล่นอีกครั้ง", cx, 385, 220, ORANGE, showGame)
	addButton(g, "หน้าแรก", cx, 437, 220, BLUE, showHome)
end

local function dropObject(obj)
	obj.gone = true
	for i = #falling, 1, -1 do
		if falling[i] == obj then table.remove(falling, i) end
	end
end

local function tapAnimal(obj)
	if not playing or obj.gone then return end
	dropObject(obj)
	cry(obj.animal) -- คลิกตัวไหน ตัวนั้นร้อง ไม่ว่าถูกหรือผิด
	if obj.animal == target then
		combo = combo + 1
		caught = caught + 1
		local points = 10 + math.min(combo - 1, 5) * 2 -- ถูกติดกันได้โบนัส
		score = score + points
		play("catch")
		popText("+" .. points, obj.x, obj.y, GREEN)
		system.setPreferences("app", { ["got_" .. target.id] = 1 })
		transition.to(obj, { xScale = 1.6, yScale = 1.6, alpha = 0, time = 200, onComplete = display.remove })
		targetLeft = targetLeft - 1
		targetHint.text = "แตะให้ได้อีก " .. targetLeft .. " ตัว"
		if targetLeft == 0 then newTarget() end
	else
		combo = 0
		hearts = hearts - 1
		play("wrong")
		popText("ผิด! " .. obj.animal.name, math.max(80, math.min(240, obj.x)), obj.y - 48, RED)
		transition.to(obj, { rotation = 180, alpha = 0, time = 300, onComplete = display.remove })
	end
	updateHud()
	if hearts <= 0 then endGame() end
end

local function spawn()
	local a = math.random() < 0.45 and target or animals[math.random(#animals)]
	local obj = addAnimal(layer, a, math.random(40, 280), 130, 66)
	obj.animal = a
	obj.speed = math.random(85, 120) + (GAME_TIME - timeLeft) * 2 -- ยิ่งเล่นยิ่งเร็ว
	obj.spin = math.random(-40, 40)
	obj:addEventListener("touch", function(event)
		if event.phase == "began" then tapAnimal(obj) end
		return true
	end)
	falling[#falling + 1] = obj
end

local function onFrame()
	local now = system.getTimer()
	local dt = math.min((now - lastTime) / 1000, 0.1)
	lastTime = now
	if not playing then return end

	timeLeft = timeLeft - dt
	spawnIn = spawnIn - dt
	if spawnIn <= 0 then
		spawn()
		spawnIn = 0.45
	end
	for i = #falling, 1, -1 do
		local obj = falling[i]
		obj.y = obj.y + obj.speed * dt
		obj.rotation = obj.rotation + obj.spin * dt
		if obj.y > 540 then
			if obj.animal == target then combo = 0 end
			dropObject(obj)
			display.remove(obj)
		end
	end
	updateHud()
	if timeLeft <= 0 then endGame() end
end
Runtime:addEventListener("enterFrame", onFrame)

function showGame()
	local g = newScene()
	layer = display.newGroup()
	g:insert(layer)
	local bar = display.newRect(g, cx, 48, display.actualContentWidth, 130)
	bar:setFillColor(1, 1, 1, 0.95)
	scoreText = addText(g, "", 60, 18, 15, INK, true)
	timeText = addText(g, "", cx, 18, 15, INK, true)
	heartText = addText(g, "", 270, 18, 20, RED, true)
	targetText = addText(g, "", cx, 55, 30, ORANGE, true)
	targetHint = addText(g, "", cx, 90, 14)
	score, hearts, combo, caught, timeLeft, spawnIn = 0, MAX_HEARTS, 0, 0, GAME_TIME, 0
	newTarget()
	updateHud()
	playing = true
end

------- สมุดสะสม: แสดงรูปและข้อความจากไฟล์บน GitHub
function showBook()
	local g = newScene()
	addText(g, "สมุดสะสม", cx, 30, 26, INK, true)
	addPanel(g, 104, 112)
	local detail = display.newGroup()
	g:insert(detail)

	local function show(a)
		display.remove(detail)
		detail = display.newGroup()
		g:insert(detail)
		if isFound(a) then
			addAnimal(detail, a, 62, 104, 84)
			addText(detail, a.name:upper(), 208, 68, 18, ORANGE, true)
			addText(detail, a.thai, 208, 92, 16, INK, true)
			addText(detail, "คำที่เกี่ยวข้อง: " .. a.keywords, 208, 118, 12, INK, false, 190)
			addText(detail, "รหัสอีโมจิ: " .. a.code, 208, 144, 12)
		else
			addText(detail, "ยังไม่เคยจับตัวนี้ได้\nไปเล่นเกมเพื่อปลดล็อก", cx, 104, 16, INK, false, 270)
		end
	end

	local first
	for i, a in ipairs(animals) do
		local x, y = 52 + ((i - 1) % 4) * 72, 206 + math.floor((i - 1) / 4) * 74
		local cell = display.newRoundedRect(g, x, y, 66, 68, 12)
		cell:setFillColor(1, 1, 1, 0.85)
		local img = addAnimal(g, a, x, y, 54)
		if isFound(a) then
			first = first or a
		else
			img:setFillColor(0.1, 0.15, 0.25) -- ตัวที่ยังไม่เจอเห็นเป็นเงา
		end
		cell:addEventListener("tap", function()
			cry(a)
			show(a)
			return true
		end)
	end
	show(first or animals[1])
	addButton(g, "หน้าแรก", cx, 437, 220, BLUE, showHome)
end

------- หน้าแรก
function showHome()
	local g = newScene()
	addText(g, "สัตว์ตกฟ้า", cx, 60, 42, INK, true)
	addText(g, "อ่านชื่อสัตว์ แล้วแตะให้ถูกตัว!", cx, 102, 16)
	for i, p in ipairs({ { 65, 165, -15 }, { 160, 190, 0 }, { 255, 165, 15 } }) do
		local a = animals[({ 3, 2, 4 })[i]]
		local img = addAnimal(g, a, p[1], p[2], i == 2 and 110 or 80)
		img.rotation = p[3]
		img:addEventListener("tap", function()
			cry(a)
			transition.from(img, { xScale = 1.25, yScale = 1.25, time = 250 })
			return true
		end)
	end
	addText(g, "สถิติสูงสุด " .. (system.getPreference("app", "animalBest", "number") or 0), cx, 262, 16, INK, true)
	addButton(g, "เริ่มเล่น", cx, 305, 230, ORANGE, showGame)
	addButton(g, "สมุดสะสม", cx, 357, 230, BLUE, showBook)
	addButton(g, soundOn and "เสียง: เปิด" or "เสียง: ปิด", cx, 409, 150, GREEN, function()
		soundOn = not soundOn
		showHome()
	end)
end

loadAll()
