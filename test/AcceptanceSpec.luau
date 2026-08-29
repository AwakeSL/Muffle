--!strict
-- THE ACCEPTANCE CASE: a sound occluded by a wall, with reverb derived from raycasts -- both
-- AUTHORED, neither built in.

local Muffle = require("../src")

local function build(): any
	local m = Muffle.new({ voices = 3 })

	-- The game's probes. Muffle ships none: what counts as blocked, and what a room size means,
	-- are rules the game owns.
	m:probe("distance", function(source: any, listener: any): number
		local dx = source.x - listener.x
		local dz = source.z - listener.z
		return math.sqrt(dx * dx + dz * dz)
	end)
	m:probe("blocked", function(source: any, listener: any, world: any): number
		-- A stand-in for a raycast: how many declared walls lie between them on x.
		local count = 0
		for _, wall in world.walls do
			local low = math.min(source.x, listener.x)
			local high = math.max(source.x, listener.x)
			if wall > low and wall < high then
				count += 1
			end
		end
		return count
	end)
	m:probe("roomSize", function(_source: any, _listener: any, world: any): number
		-- A stand-in for casting around the listener's head.
		return world.roomSize
	end)

	m:modifier("distance", function(sound: any, facts: any)
		sound.volume *= 1 / (1 + facts.distance / 40)
	end)
	m:modifier("occlusion", function(sound: any, facts: any)
		if facts.blocked > 0 then
			sound.lowpass = math.min(sound.lowpass, 2000 / facts.blocked)
			sound.volume *= math.max(0, 1 - facts.blocked * 0.35)
		end
	end)
	m:modifier("reverb", function(sound: any, facts: any)
		sound.reverb = facts.roomSize
	end)

	m:chain("world", { "distance", "occlusion", "reverb" })
	m:chain("ui", {})
	return m
end

return function(t: any)
	local m = build()
	local listener = { x = 0, z = 0 }
	local open = { walls = {}, roomSize = 0.1 }
	local walled = { walls = { 5 }, roomSize = 0.1 }
	local cave = { walls = {}, roomSize = 0.9 }

	local source = { x = 10, z = 0, volume = 1, chain = "world" }

	-- ① OCCLUSION, AUTHORED. The same sound at the same distance, with and without a wall.
	local clear = m:resolve({ source }, listener, open)[1]
	local muffled = m:resolve({ source }, listener, walled)[1]

	t.ok(clear.audible, "an unobstructed sound is audible")
	t.ok(muffled.volume < clear.volume, "a wall makes it quieter")
	t.ok(muffled.lowpass < clear.lowpass, "and darker -- the lowpass closes")
	t.eq(clear.lowpass, 20000, "with nothing in the way the filter is wide open")

	-- ⚠ The modifier only ever NARROWS the lowpass, so a chain cannot accidentally brighten a
	-- sound past what it started as.
	t.ok(muffled.lowpass <= 20000, "occlusion narrows rather than sets")

	-- ② REVERB FROM A PROBE. The room size is the game's answer, and the modifier just applies it.
	local dry = m:resolve({ source }, listener, open)[1]
	local wet = m:resolve({ source }, listener, cave)[1]
    t.ok(wet.reverb > dry.reverb, "a bigger room is wetter")
	t.eq(wet.reverb, 0.9, "and the value is exactly what the probe said")

	-- ③ THE CHAIN IS DATA, so dropping a modifier is an edit to a list rather than to code. This
	-- matters because the engine's own Acoustic Simulation may do occlusion instead.
	m:chain("world", { "distance", "reverb" })
	local unoccluded = m:resolve({ source }, listener, walled)[1]
	t.eq(unoccluded.lowpass, 20000, "with occlusion dropped from the chain, the wall stops mattering")
	t.ok(unoccluded.volume > muffled.volume, "and the sound is louder again")

	-- ④ PROBES RUN ONCE PER PAIR, not once per modifier that asks. A raycast per modifier is the
	-- same cast three times.
	local counting = build()
	local runs = 0
	counting:probe("blocked", function(): number
		runs += 1
		return 0
	end)
	counting:resolve({ source }, listener, open)
	-- Three probes over one source: distance, blocked, roomSize -- `blocked` exactly once.
	t.eq(runs, 1, "the shared probe ran once for a chain that uses it once")
	counting:resolve({ source, source }, listener, open)
	t.eq(runs, 3, "and once per source, not once per modifier")

	-- ⑤ AUDIBLE AND VOICED ARE DIFFERENT ANSWERS. Five audible sources against a budget of three.
	local many = build()
	local crowd = {}
	for i = 1, 5 do
		table.insert(crowd, { x = i * 2, z = 0, volume = 1, chain = "world" })
	end
	local resolved = many:resolve(crowd, listener, open)
	local audible, voiced = 0, 0
	for _, row in resolved do
		if row.audible then
			audible += 1
		end
		if row.voiced then
			voiced += 1
		end
	end
	t.eq(audible, 5, "all five are audible")
	t.eq(voiced, 3, "but only three get a voice")

	-- ⚠ And the unvoiced ones are reported as audible-but-unvoiced rather than as silence: a budget
	-- that reported "not audible" would make a mixing decision look like a perception one.
	local silentButAudible = 0
	for _, row in resolved do
		if row.audible and not row.voiced then
			silentButAudible += 1
		end
	end
	t.eq(silentButAudible, 2, "the two that missed out are still reported audible")

	-- ⚠ The nearest win by default, because loudest-first is the only ordering Muffle can justify
	-- from what it knows -- and a game with an opinion passes a rank.
	local nearestVoiced = false
	for _, row in resolved do
		if row.source.x == 2 and row.voiced then
			nearestVoiced = true
		end
	end
	t.ok(nearestVoiced, "the nearest source gets one of the voices")

	local ranked = many:resolve(crowd, listener, open, function(a: any, b: any): boolean
		return a.source.x > b.source.x -- the game says furthest matters
	end)
	local farthestVoiced = false
	for _, row in ranked do
		if row.source.x == 10 and row.voiced then
			farthestVoiced = true
		end
	end
	t.ok(farthestVoiced, "a supplied rank overrides the default entirely")

	-- ⑥ WHO IS TOLD IT EXISTS. Derived listeners need nothing sent; the rest are gated by the game.
	local listeners = { { id = 1, holds = true }, { id = 2, holds = false }, { id = 3, holds = false } }
	local derived, deliver = m:audienceFor(source, listeners,
		function(_s: any, l: any): boolean
			return l.holds
		end,
		function(_s: any, l: any): boolean
			return l.id ~= 3 -- the game refuses to tell listener 3
		end)
	t.eq(#derived, 1, "one listener can work it out from state it already holds")
	t.eq(#deliver, 1, "one must be told")
	t.eq(deliver[1].id, 2, "and it is the one the gate permits")

	-- ⚠ With no gate supplied, everything that cannot derive is delivered -- the permissive default
	-- is stated rather than hidden, because the alternative is silently dropping audio.
	local _, allDeliver = m:audienceFor(source, listeners, function(_s: any, l: any): boolean
		return l.holds
	end)
	t.eq(#allDeliver, 2, "with no gate, both non-deriving listeners are delivered to")
end
