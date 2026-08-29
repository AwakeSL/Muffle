--!strict
-- Building and driving Roblox's audio graph.
--
-- ⚠ ADAPTER: the only file in the package that touches an engine, so everything the core decides
-- stays provable without one.
--
-- ⚠⚠ THE GRAPH IS WIRES, NOT PROPERTIES. `AudioPlayer` -> effects -> `AudioEmitter`, and an
-- `AudioListener` -> `AudioDeviceOutput`. Audio that never reaches an `AudioDeviceOutput` is not
-- quiet, it is INAUDIBLE -- and a graph missing one wire produces exactly the same silence as a
-- volume of zero, which is why this builds the chain in one place rather than letting callers wire
-- pieces up.
--
-- ⚠ `Sound`/`SoundGroup` is the older API and is not used here. The effect nodes this drives --
-- `AudioFader`, `AudioFilter`, `AudioEqualizer`, `AudioReverb` -- have no equivalent there.

local Graph = {}

local free: { any } = {}

local function wire(source: Instance, target: Instance, parent: Instance): Instance
	local made = Instance.new("Wire")
	made.SourceInstance = source
	made.TargetInstance = target
	made.Parent = parent
	return made
end

Graph.wire = wire

--- Build one voice: a player, a fader, a filter, and an emitter, wired in that order.
---
--- ⚠ The order is the signal path and it is not arbitrary. The fader is before the filter so a
--- volume of zero costs nothing downstream, and the emitter is last because it is the thing that
--- places the sound in the world -- filtering after emission would filter a sound that has already
--- been spatialised.
function Graph.voice(parent: Instance): any
	local count = #free
	if count > 0 then
		local reused = free[count]
		free[count] = nil
		reused.holder.Parent = parent
		return reused
	end

	local holder = Instance.new("Folder")
	holder.Name = "MuffleVoice"

	local player = Instance.new("AudioPlayer")
	player.Parent = holder

	local fader = Instance.new("AudioFader")
	fader.Parent = holder

	local filter = Instance.new("AudioFilter")
	filter.Parent = holder

	local emitter = Instance.new("AudioEmitter")
	emitter.Parent = holder

	wire(player, fader, holder)
	wire(fader, filter, holder)
	wire(filter, emitter, holder)

	holder.Parent = parent
	return { holder = holder, player = player, fader = fader, filter = filter, emitter = emitter }
end

--- Apply a resolved row to a voice.
--- ⚠ Takes the row the CORE produced. Nothing here decides anything: if a number is wrong, it is
--- wrong in a modifier a game wrote, which is where it can be argued with.
function Graph.apply(voice: any, row: any)
	voice.fader.Volume = row.volume
	voice.player.PlaybackSpeed = row.pitch
	-- ⚠ A lowpass at the top of the audible range is not "no filter" but it is indistinguishable
	-- from one, and leaving the node in place costs nothing while removing and re-wiring it per
	-- frame would cost a great deal.
	voice.filter.FilterType = Enum.AudioFilterType.Lowpass24dB
	voice.filter.Frequency = math.clamp(row.lowpass, 20, 20000)
end

function Graph.release(voice: any)
	voice.player:Stop()
	voice.fader.Volume = 0
	voice.holder.Parent = nil
	table.insert(free, voice)
end

--- The listener end of the graph: an `AudioListener` wired to an `AudioDeviceOutput`.
--- ⚠ Without this the whole graph is silent no matter how correct everything upstream is.
function Graph.listener(parent: Instance): any
	local holder = Instance.new("Folder")
	holder.Name = "MuffleListener"

	local listener = Instance.new("AudioListener")
	listener.Parent = holder

	local output = Instance.new("AudioDeviceOutput")
	output.Parent = holder

	wire(listener, output, holder)
	holder.Parent = parent
	return { holder = holder, listener = listener, output = output }
end

function Graph.pooled(): number
	return #free
end

return Graph
