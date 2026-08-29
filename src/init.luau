--!strict
-- Muffle -- everything sound, including who is told a sound exists.
--
-- ⚠⚠ ITS INPUT CANNOT BE THE VISUAL REPLICATION SET. Deriving audio from the mirrors a client
-- already holds collapses *what you can see* and *what you can hear* into ONE decision, so a server
-- that wants to withhold a position while letting the noise through cannot express it. That lost
-- degree of freedom is the requirement this package is shaped around.
--
-- ⚠ Modifiers, chains and probes are all the game's. Muffle supplies no probe of its own: what
-- counts as blocked, and what a room size means, are rules a game owns.
--
-- ⚠ No engine here. The graph adapter is a separate file.

local Muffle = {}
Muffle.__index = Muffle

local DERIVED = "derived"
local DELIVERED = "delivered"

Muffle.DERIVED = DERIVED
Muffle.DELIVERED = DELIVERED

function Muffle.new(config: any?): any
	local settings = config or {}
	return setmetatable({
		modifiers = {},
		chains = {},
		chainOrder = {},
		probes = {},
		probeOrder = {},

		voices = settings.voices or 32,
		threshold = settings.threshold or 0.001,

		-- ⚠ Reused across resolves. A resolve happens per listener per frame, and a fresh table per
		-- source would be one allocation per audible thing per frame.
		facts = {},
		sound = {},
		results = {},

		counts = { resolves = 0, probeRuns = 0, modifierRuns = 0, audible = 0, inaudible = 0, voiced = 0, unvoiced = 0 },
	}, Muffle)
end

--- A named transform on a sound's parameters.
function Muffle:modifier(name: string, fn: (sound: any, facts: any) -> ()): any
	if type(name) ~= "string" or name == "" then
		error("a modifier needs a name", 2)
	end
	if type(fn) ~= "function" then
		error(("modifier '%s' needs a function"):format(name), 2)
	end
	if self.modifiers[name] ~= nil then
		-- The second would shadow the first invisibly, and a chain naming it would silently change
		-- meaning depending on load order.
		error(("modifier '%s' is already registered"):format(name), 2)
	end
	self.modifiers[name] = fn
	return self
end

--- ⚠ ORDER IS THE DECLARATION. Occlusion after distance and distance after occlusion are different
--- sounds, so a chain is a list rather than a set -- a set would leave that to table order.
function Muffle:chain(name: string, steps: { string }): any
	if type(name) ~= "string" or name == "" then
		error("a chain needs a name", 2)
	end
	if type(steps) ~= "table" then
		error(("chain '%s' is not a list"):format(name), 2)
	end
	local seen: { [string]: boolean } = {}
	for _, step in steps do
		if self.modifiers[step] == nil then
			error(("chain '%s' names modifier '%s', which is not registered"):format(name, tostring(step)), 2)
		end
		if seen[step] then
			-- Applying a modifier twice is almost never meant and never readable; a game that
			-- genuinely wants it can register a second modifier that says so.
			error(("chain '%s' names '%s' twice"):format(name, step), 2)
		end
		seen[step] = true
	end
	if self.chains[name] == nil then
		table.insert(self.chainOrder, name)
	end
	self.chains[name] = steps
	return self
end

--- A fact about a (source, listener) pair. ⚠ The game's, always: what counts as blocked is a rule
--- Muffle has no business holding.
function Muffle:probe(name: string, fn: (source: any, listener: any, world: any) -> any): any
	if type(name) ~= "string" or name == "" then
		error("a probe needs a name", 2)
	end
	if type(fn) ~= "function" then
		error(("probe '%s' needs a function"):format(name), 2)
	end
	if self.probes[name] == nil then
		table.insert(self.probeOrder, name)
	end
	self.probes[name] = fn
	return self
end

function Muffle:setVoices(count: number)
	if type(count) ~= "number" or count < 0 then
		error("a voice budget cannot be negative", 2)
	end
	self.voices = count
end

--- Resolve every source for one listener.
---
--- ⚠⚠ AUDIBLE AND VOICED ARE DIFFERENT ANSWERS. Sixty things may be audible while forty can play,
--- and a source that is audible but unvoiced is reported as exactly that rather than as silence --
--- a budget that reported "not audible" would make a mixing decision look like a perception one.
---
--- ⚠ The RANK is the host's. Muffle knows what a chain cost; it does not know what matters.
function Muffle:resolve(sources: { any }, listener: any, world: any?, rank: ((a: any, b: any) -> boolean)?): { any }
	self.counts.resolves += 1
	local out = self.results
	table.clear(out)

	for _, source in sources do
		local facts = self.facts
		table.clear(facts)
		facts.source = source
		facts.listener = listener

		-- ⚠ Probes run ONCE per (source, listener) pair, not once per modifier that asks. A raycast
		-- per modifier is the same cast three times.
		for _, name in self.probeOrder do
			self.counts.probeRuns += 1
			facts[name] = self.probes[name](source, listener, world)
		end

		local sound = {}
		-- Defaults a modifier narrows rather than invents. `lowpass` starts open so a chain that
		-- only ever lowers it cannot accidentally brighten a sound.
		sound.volume = source.volume or 1
		sound.pitch = source.pitch or 1
		sound.lowpass = source.lowpass or 20000
		sound.highpass = source.highpass or 0
		sound.reverb = source.reverb or 0

		local chain = self.chains[source.chain or "default"]
		if chain then
			for _, step in chain do
				self.counts.modifierRuns += 1
				self.modifiers[step](sound, facts)
			end
		end

		local audible = sound.volume > self.threshold
		if audible then
			self.counts.audible += 1
		else
			self.counts.inaudible += 1
		end
		table.insert(out, {
			source = source,
			audible = audible,
			voiced = false,
			volume = sound.volume,
			pitch = sound.pitch,
			lowpass = sound.lowpass,
			highpass = sound.highpass,
			reverb = sound.reverb,
		})
	end

	-- The voice budget, over the audible ones only.
	local playable: { any } = {}
	for _, row in out do
		if row.audible then
			table.insert(playable, row)
		end
	end
	if rank ~= nil then
		table.sort(playable, rank)
	else
		-- ⚠ Loudest-first is a DEFAULT, not a policy: it is the only ordering Muffle can justify
		-- from what it knows, and a game with an opinion passes one.
		table.sort(playable, function(a, b)
			return a.volume > b.volume
		end)
	end
	for index, row in playable do
		if index <= self.voices then
			row.voiced = true
			self.counts.voiced += 1
		else
			self.counts.unvoiced += 1
		end
	end

	return out
end

--- ⚠⚠ WHO IS TOLD A SOUND EXISTS. `derived` means the listener can work it out from state it
--- already holds and nothing need be sent. `delivered` means it must be sent, and the gate is the
--- game's -- Muffle asks, it does not decide.
---
--- The invariant either mode holds: audio never widens what a client knows.
function Muffle:audienceFor(source: any, listeners: { any }, canDerive: (source: any, listener: any) -> boolean, mayBeTold: ((source: any, listener: any) -> boolean)?): ({ any }, { any })
	local derived: { any } = {}
	local deliver: { any } = {}
	for _, listener in listeners do
		if canDerive(source, listener) then
			table.insert(derived, listener)
		elseif mayBeTold == nil or mayBeTold(source, listener) then
			table.insert(deliver, listener)
		end
	end
	return derived, deliver
end

function Muffle:stats(): any
	local out = table.clone(self.counts)
	out.chains = #self.chainOrder
	out.probes = #self.probeOrder
	out.voices = self.voices
	return out
end

return Muffle
