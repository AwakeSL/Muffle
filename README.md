# muffle

**Sound: occlusion, space, mixing, a voice budget — and who is told a sound exists.**

You author modifiers and compose them into chains. Muffle runs a chain per source per listener,
using probes you supply, and tells you what each listener should hear, which sources got a voice, and
which listeners need to be *told* the sound happened at all.

```lua
local Muffle = require(path.to.Muffle)
local Graph = require(path.to.Muffle.Graph)

local muffle = Muffle.new({ voices = 24 })

-- Probes are yours. Muffle ships none: what counts as blocked is your rule.
muffle:probe("distance", function(source, listener)
    return (source.position - listener.position).Magnitude
end)
muffle:probe("blocked", function(source, listener, world)
    return world:castCount(source.position, listener.position)
end)

muffle:modifier("falloff", function(sound, facts)
    sound.volume *= 1 / (1 + facts.distance / 40)
end)
muffle:modifier("occlusion", function(sound, facts)
    if facts.blocked > 0 then
        sound.lowpass = math.min(sound.lowpass, 2000 / facts.blocked)
        sound.volume *= math.max(0, 1 - facts.blocked * 0.35)
    end
end)

muffle:chain("world", { "falloff", "occlusion" })
muffle:chain("ui", {})                         -- heard flat, by the actor only

for _, row in muffle:resolve(sources, listener, world) do
    if row.voiced then
        local voice = Graph.voice(workspace)   -- player -> fader -> filter -> emitter
        Graph.apply(voice, row)
    end
end

-- Who can work it out from what they already hold, and who has to be told?
local derived, deliver = muffle:audienceFor(source, listeners, canDerive, mayBeTold)
```

- **Order in a chain is the declaration** — occlusion after falloff and falloff after occlusion are
  different sounds, so a chain is a list and never a set.
- **Audible and voiced are different answers** — sixty things can be audible while forty can play,
  and a source that is audible but unvoiced is reported as exactly that. A budget reporting "not
  audible" would make a mixing decision look like a perception one.
- **The rank is yours** — Muffle knows what a chain cost, not what matters. It sorts loudest-first
  until you pass something better.
- **Probes run once per source-listener pair**, not once per modifier that asks.
- **`audienceFor` keeps two dials** — whether a listener can derive the sound from state it already
  holds, and whether it may be told, are separate questions. Deriving audio from a visual replication
  set collapses them into one and you can no longer hide a position while letting the noise through.
- **`Graph` builds the wired audio graph** — `AudioPlayer` → fader → filter → `AudioEmitter`, and the
  listener end, because audio that never reaches an `AudioDeviceOutput` is inaudible rather than
  quiet.

`docs/Spec.md` is the build spec the implementation is held to.

## Install

```toml
[dependencies]
Muffle = "awakesl/muffle@0.1.0"
```

## Development

```
lune run scripts/headless      # the suite
selene src test scripts        # lint
```
