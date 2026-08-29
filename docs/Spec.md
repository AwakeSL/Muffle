# Muffle — specification

Everything sound: occlusion and space, state modifiers, mixing and the voice budget — **and who is
told a sound exists.**

## The requirement that shapes it

> If the server wants to hide a body's position and view, but not a sound they made, it cannot —
> because those are coupled.

Deriving audio from the mirrors a client already holds collapses *what you can see* and *what you
can hear* into **one decision**. A server that wants to withhold a position while letting the noise
through cannot express it. That is a lost degree of freedom, and it is the requirement:

⚠⚠ **Muffle's input cannot be the visual replication set.**

## Two delivery modes

| | derived | delivered |
|---|---|---|
| decides | the client, from state it holds | the server, per listener |
| bandwidth | zero | one message per hearer |
| can voice | only what the held state implies | anything |

Derived is free and leaks nothing structurally. Delivered can voice a sound with no mirror behind
it — a cast two servers away, something in a region you hold no state for.

⚠ **The invariant either mode must hold: audio never widens what a client knows.** Derived satisfies
it by construction. Delivered has to be gated.

## The modifier chain

A modifier is a named transform on a sound's parameters. They **compose**, and a game authors both
the modifiers and the chains:

```lua
muffle:modifier("distance", function(sound, facts)
    sound.volume *= 1 / (1 + facts.distance / facts.rolloff)
end)

muffle:modifier("occlusion", function(sound, facts)
    -- `blocked` is whatever the game's probe put there -- a raycast count, a material sum
    sound.lowpass = math.min(sound.lowpass, 2000 - facts.blocked * 400)
    sound.volume *= (1 - facts.blocked * 0.2)
end)

muffle:modifier("reverb", function(sound, facts)
    sound.reverb = facts.roomSize          -- from a probe that casts around the listener
end)

muffle:chain("world", { "distance", "occlusion", "reverb" })
muffle:chain("ui", {})                      -- heard flat, by the actor and nobody else
```

⚠ **Order is the declaration.** A chain is a list because occlusion after distance and distance
after occlusion are different sounds, and a set would leave that to table order.

## Probes

```lua
muffle:probe("blocked", function(source, listener, world) ... end)
muffle:probe("roomSize", function(source, listener, world) ... end)
```

⚠ **Probes run once per (source, listener) pair per resolve**, not once per modifier that asks. A
raycast per modifier is the same cast three times.

⚠ **And they are the game's.** *"I want reverb based off raycasts? I can do that."* Muffle supplies
no probe of its own: what counts as blocked, and what a room size means, are the game's rules.

## Audibility and the voice budget

`muffle:resolve(sources, listener, now)` returns, per source: whether it is audible at all, its
parameters after the chain, and whether it got a voice.

⚠⚠ **Audible and voiced are different answers.** Sixty things may be audible while forty can play;
the cut is by declared rank, and a source that is audible but unvoiced is reported as exactly that
rather than as silence. A budget that reported "not audible" would make a mixing decision look like
a perception one.

⚠ **The rank is the host's.** Muffle knows what a chain cost; it does not know what matters.

## What the compiler refuses

| refused | because |
|---|---|
| a chain naming an unregistered modifier | it would silently do nothing |
| a modifier registered twice under one name | the second would shadow the first invisibly |
| a chain with a duplicate step | applying a modifier twice is almost never meant, and never readable |
| a probe with no function | the fact would be nil in every modifier that read it |
| a negative voice budget | there would be nothing to allocate |

## The engine adapter

Roblox's audio graph is `Wire`-connected: `AudioPlayer` → effects → `AudioEmitter`, and an
`AudioListener` → `AudioDeviceOutput`. Muffle's `Graph` builds and reuses that wiring; the effect
nodes it drives are `AudioFader`, `AudioFilter`, `AudioEqualizer` and `AudioReverb`.

⚠ **Acoustic Simulation** is the engine's own occlusion and reflection. Where it is available a game
may want it *instead of* an occlusion modifier — so the chain is data, and dropping the modifier is
an edit to a list rather than to code.
