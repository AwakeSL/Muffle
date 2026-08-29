--!strict
local Muffle = require("../src")

local function fresh(): any
	local m = Muffle.new()
	m:modifier("gain", function(sound: any)
		sound.volume *= 0.5
	end)
	return m
end

return function(t: any)
	t.err(function()
		fresh():chain("c", { "ghost" })
	end, "not registered", "a chain naming an unregistered modifier is refused")

	t.err(function()
		local m = fresh()
		m:modifier("gain", function() end)
	end, "already registered", "registering a modifier twice is refused -- the second would shadow the first")

	t.err(function()
		fresh():chain("c", { "gain", "gain" })
	end, "twice", "a chain naming the same modifier twice is refused")

	t.err(function()
		fresh():probe("p", nil :: any)
	end, "needs a function", "a probe with no function is refused")

	t.err(function()
		fresh():modifier("", function() end)
	end, "needs a name", "an unnamed modifier is refused")

	t.err(function()
		fresh():setVoices(-1)
	end, "cannot be negative", "a negative voice budget is refused")

	t.err(function()
		fresh():chain("c", "not a list" :: any)
	end, "not a list", "a chain that is not a list is refused")

	-- ⚠ ORDER IS THE DECLARATION: the same two modifiers in the other order are a different sound.
	local order = Muffle.new()
	order:modifier("halve", function(sound: any)
		sound.volume *= 0.5
	end)
	order:modifier("floor", function(sound: any)
		sound.volume = math.max(sound.volume, 0.8)
	end)
	order:chain("halveThenFloor", { "halve", "floor" })
	order:chain("floorThenHalve", { "floor", "halve" })

	local source = { volume = 1, chain = "halveThenFloor" }
	t.eq(order:resolve({ source }, {})[1].volume, 0.8, "halve then floor lands on the floor")
	source.chain = "floorThenHalve"
	t.eq(order:resolve({ source }, {})[1].volume, 0.5, "floor then halve does not -- the order is the meaning")

	-- Redefining a chain replaces it rather than appending, so a game can swap a chain at runtime.
	order:chain("halveThenFloor", { "halve" })
	source.chain = "halveThenFloor"
	t.eq(order:resolve({ source }, {})[1].volume, 0.5, "redefining a chain replaces its steps")

	-- A source naming no chain, or an unknown one, passes through unmodified rather than falling
	-- silent -- an unheard sound and an unprocessed one are very different bugs.
	local bare = Muffle.new()
	t.eq(bare:resolve({ { volume = 0.7 } }, {})[1].volume, 0.7, "a source with no chain is unmodified")
	t.eq(bare:resolve({ { volume = 0.7, chain = "ghost" } }, {})[1].volume, 0.7, "and so is one naming an unknown chain")

	-- Below the audible threshold a source is reported inaudible rather than dropped, so a caller
	-- can tell "too quiet" from "not there".
	local quiet = Muffle.new({ threshold = 0.01 })
	local rows = quiet:resolve({ { volume = 0.001 }, { volume = 0.5 } }, {})
	t.eq(#rows, 2, "every source is reported")
	t.ok(not rows[1].audible, "the quiet one is inaudible")
	t.ok(rows[2].audible, "the other is not")
	t.ok(not rows[1].voiced, "and an inaudible source never takes a voice")

	-- Defaults a modifier narrows rather than invents.
	local defaults = Muffle.new()
	local row = defaults:resolve({ { volume = 1 } }, {})[1]
	t.eq(row.lowpass, 20000, "lowpass starts wide open")
	t.eq(row.highpass, 0, "highpass starts fully open")
	t.eq(row.reverb, 0, "and reverb starts dry")
	t.eq(row.pitch, 1, "pitch starts unshifted")

	-- A zero budget voices nothing, and says so, rather than erroring.
	local none = Muffle.new({ voices = 0 })
	local silent = none:resolve({ { volume = 1 } }, {})
	t.ok(silent[1].audible, "a zero budget leaves a source audible")
	t.ok(not silent[1].voiced, "but voices nothing")
	t.eq(none:stats().unvoiced, 1, "and counts it")
end
