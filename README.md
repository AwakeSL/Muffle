# Muffle

Audio — **including who is told a sound exists.** Occlusion and space probing, per-listener
delivery, the voice budget, the audio graph. The game supplies the rules.

## Why this is not the VFX package

Lantern draws things a client **already knows about**. Muffle decides what a client is **told
exists**, which is simulation rather than presentation. The distinction is easy to state and easy to
lose:

> *"a sound is presentation for whoever it reaches, but WHO it reaches is simulation."*

So Lantern is client-only and Muffle straddles the wire. What they share is a pool, a ceiling and a
handle — plumbing. What Muffle needs beyond that, a VFX runtime has no use for: a listener model,
occlusion caching, space estimation, buses and ducking, a voice budget.

## The requirement that shapes it: two dials, not one

If audio is derived from the mirrors a client already holds, then *what you can see* and *what you
can hear* become **one decision**. A server that wants to withhold a position and an appearance
while still letting the noise through cannot express it.

That is a lost degree of freedom, not a bug — and it is the requirement: **Muffle's input cannot be
the visual replication set.**

## Two delivery modes

|  | derived | delivered |
|---|---|---|
| decides | the client, from state it holds | the server, per listener |
| bandwidth | zero | one message per hearer |
| can voice | only what the held state implies | anything |

⚑ **Open, and the game's call: is a noise broadcast and filtered by the listener, or culled before
it leaves the server?** Whatever the answer, the invariant is that **audio must never widen what a
client knows.**

## The hard parts

- **Occlusion and space** — raycasting around the listener, and caching it, because you cannot cast
  per source per frame.
- **The voice budget** — which forty of the sixty audible things get a voice.
- **State modifiers** — underwater, indoors, ducking under combat.
- **Roblox's audio graph** — `AudioEmitter`, `AudioListener`, `AudioReverb`, `AudioEqualizer`. This
  is where the modifiers and the filtering actually live, and it is dense enough that a game should
  not be learning it twice.

## What the game keeps

How far a noise carries, what a listener can hear, what a perception stat buys, and design calls
like a flat floor for ordinary conversation. Rules, not mechanism.

## Built standalone

Written against its own harness and adopted second. Moving a game's code into a package
carries that game's assumptions with it, so nothing here was lifted from one.
