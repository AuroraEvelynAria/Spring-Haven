# Spring Haven — Main Features

> [中文版 · Chinese version](PROJECT.zh-CN.md)

This document describes what Spring Haven is, what is **actually built**, what is
**designed but not built**, and what is still **just an idea**. Every section is marked
so nothing is overstated:

**✅ shipped ｜ 🔧 designed / planned ｜ 💭 longer-term idea**

---

## 1. Local AI life simulation

The characters live freely inside a fixed area and keep their own schedules. They reach
out to the user through a "phone" — voice calls or text messages — and occasionally take
photos with it, capturing what's happening in the 3D space. (Sometimes they hold the
phone upside down.)

> ✅ **Shipped**: characters **message you proactively** (offline messages are generated
> by the character's own LLM with her stable persona prompt — never faked by local
> templates), and they **take photos inside the 3D scene and send them to you**.
> Schedules are laid out hour by hour. On the user's side **voice input already works**:
> hold the mic button and speak → Whisper transcribes it → the character answers out
> loud through TTS.
>
> 💭 **Still an idea**: the **phone as a device** (a real phone-shaped UI), two-way
> real-time voice calls, and text messages in the shape of a phone app.
>
> ✅ **Ling and Nai are the built-in example characters — not hard-coded.** Characters come
> from a registry (`user_data/roles.json`; template in `config/roles.example.json`). Each
> entry can define `display_name` / `full_name` / **aliases** / a **persona prompt** / a
> **memory prompt** / `age`, and the personas themselves are plain markdown
> (`config/personas/ling.md`, `nai.md`) — **players can edit them, or add characters from
> scratch.** Every table in the database carries a `role_id`, so memory, schedules, life
> state and achievements are all **stored per character**.

## 2. A built-in terrain editor

Lets the user customise the geography of the area the house sits in, and the interior
decoration — down to where the wall switches are and which way each piece of furniture
faces.

> ✅ **Shipped**: a **2D top-down layout editor** — drag-and-drop anchors for the places
> characters can walk to, an icon picker for each anchor, saved to `user_data/house_layout.json`
> (`godot/scenes/HouseEditor/HouseLayoutEditor.gd`, 391 lines).
>
> 🔧 **Planned** (Phase 3, GridMap-based): editing the geography itself.
>
> 💭 **Still an idea**: the "wall switch positions / furniture orientation" detail — that is
> my design intent, not built yet.

## 3. 2D interaction — the cheapest way to spend time with them

The user can enable a non-static character display mode: with **Live2D** you can talk to
the character face to face, and the program does not keep the 3D space rendered — it saves
and shuts it down to save performance. If the user has a webcam, the character's eyes
follow the user's face and she reacts accordingly.

> ✅ **Shipped**: a **layered portrait adapter** (blink, gaze following, breathing,
> TTS-volume-driven lip sync, 7 expressions, life-state-driven expression changes). The 2D
> stage and the 3D scenes are **separate scenes**, so nothing 3D is rendered while you're
> in 2D.
>
> 🔧 **Not built**: Live2D itself.
>
> 💭 **Still an idea**: webcam face tracking.

On "driving Live2D from the LLM sounds hard" — my approach is to **keep the LLM away from
the presentation layer entirely**. The portrait adapter exposes only a minimal surface:

```text
set_role(role_id)
set_expression(expression)
set_thinking(active)
set_body_state(state)
speak(text, duration)
set_tts_mouth_level(level)
```

The LLM emits constrained semantic signals; the adapter handles the performance.
Integrating Live2D then means adding one adapter that implements the same interface — not
changing the Core protocol, and the layered portrait rig stays as a shippable fallback.

**I haven't proven this path though — if anyone has worked on the Live2D side, I'd love to
hear how you did it.**

## 4. ASR and TTS

Everything above involves basic ASR and TTS. Whisper should be enough for ASR. For TTS I
want to find something that gives **natural pitch variation and emotion**.

> ✅ **Already wired up**: ASR through OpenAI-compatible `/audio/transcriptions` or
> Open-LLM-VTuber `/asr`; TTS through **GPT-SoVITS** or **any OpenAI-compatible speech
> endpoint** — two adapters exist today (`openai_speech`, `gpt_sovits_get`).
>
> 🔧 **Still researching**: **VoxCPM2** (my first idea for this) and **CozyVoice** — neither
> is an adapter yet. **Voicebox** has its own integration doc and works through the
> OpenAI-compatible path, but there's no dedicated adapter for it either.
>
> 💭 **Still looking for**: "natural pitch variation + emotion" — I'm not satisfied yet.
> Recommendations welcome.

## 5. 3D display mode (VR support)

The user can enter the house the characters live in and live alongside them — cooking,
watching TV, reading, and so on. The development plan adds a full town later, so you can
take them out: a cinema, an amusement park, a beach — plus other AI NPCs, who are
**engine-driven and not connected to the LLM by default**.

> ✅ **Shipped**: a 3D exploration scene exists as a prototype (autonomous navigation +
> obstacle avoidance); **cooking, reading and watching are already two-character shared
> activities**, triggerable in the Life Lab.
>
> 🔧 **Planned**: the full town.
>
> 💭 **Still an idea**: the cinema, amusement park, beach, VR, and the "user physically
> walks into the house" form.
>
> "NPCs driven by the engine, not the LLM" is my design intent — it also **caps token cost**.

## 6. UGC — a Workshop-like community

Everyone can upload the characters and houses they made (including terrain) and share and
use each other's work. **I believe this is what extends a project's lifespan most.**

> 🔧 **Planned** (Phase 3, Steam Workshop).

## 7. Life system

Characters have their own life state.

**Shared by both sexes**: health, stamina, hunger, thirst, drowsiness, affinity, mood,
stress.

**A female-only menstrual cycle system affects their emotional state.**

The engine records the numbers and **notifies the LLM on stage changes** so characters
behave differently — avoiding the polling that would burn enormous tokens and significantly
reduce cache hit rate.

**No NSFW content, and NSFW is not supported.**

> ✅ **Shipped — and it's more than listed here**: **11 stats** in total — health, stamina,
> hunger, thirst, **awake** (`awake` in code; the positive form of "drowsiness"),
> **bladder fullness**, affinity, mood, stress, **endometrial receptivity**, and
> **implantation tendency**. The "menstrual cycle" is modelled in code as those last two,
> which is more specific than "affects mood".
>
> ✅ The "notify the LLM on stage changes, avoid polling" point is **exactly right** — it
> maps to ADR-002 numeric hygiene plus hysteresis: **no raw physiological float ever enters
> the context**; stats are bucketed into qualitative descriptions first.
>
> ✅ **No NSFW, and it's enforced at the application level**: a dedicated
> `[Spring Haven content rating policy]` block in the system prompt that explicitly outranks
> every other part of the prompt and **cannot be overridden by runtime markers, persona
> config, or user instructions**, reinforced by the persona files. The adult-content toggle
> was **removed from the settings UI**, and a startup diagnostic fails if it ever returns.

## 8. Heartloom memory system

I built it as a separate module called **Heartloom** — "weaving your time together into
memory".

It is not "a vector store plus stuffing the chat log back in". I designed it as a **system
with a lifecycle**:

- Memory works like a person's: what comes up often stays sharp, what hasn't been mentioned
  for a long time slowly becomes a blurry impression — **but it is never lost**
- Time is anchored to **world time**, not real time — so what happened while the character
  was offline lines up with her memory
- **Numbers never enter the context**: every life-state number is converted into a
  qualitative description before reaching the LLM. Not a single raw value gets in —
  otherwise the model gets dragged around by the numbers and drifts out of character
- Long-term material is compressed into **digests and milestones** rather than piling up raw
  text forever
- Everything lives in **local SQLite**, never the cloud

Its relationship to the life system: **the life system owns "now", Heartloom owns "the
past"**. State changes get recorded, and come back as memory the next time she speaks.

> ✅ **All implemented** — including the week-key → world-week migration that used to be
> the honest caveat here (issue #23, closed with schema v7).
>
> A few things I built on top (doesn't change the description above):
>
> - **Local keyword indexing for Chinese and English** — Chinese uses 2–4 character
>   n-grams, so it recalls **without any cloud embedding**; with an embedding provider
>   configured, **BGE-M3 vectors** join a hybrid blend (0.40 semantic / 0.25 lexical /
>   0.20 importance / 0.10 recency / +0.05 graph boost), and a **semantic rescue scan**
>   catches paraphrased questions when the lexical pool runs thin
> - **Cross-encoder reranking** (BGE-Reranker-v2) re-orders the top-12 shortlist at
>   0.55 rerank / 0.45 hybrid, with silent fallback when the rerank provider is off —
>   the shortlist width was settled by an A/B on a frozen eval corpus
> - Recall results go into a **dynamic** `<heartloom_memory_context>` that leaves the
>   **stable system prefix untouched**, so prefix caching stays reusable — hits are accounted
>   per reply (`cached_tokens` is reported with every response)
> - **An entity–claim layer with belief revision** (schema v8): subject–predicate–object
>   triples over normalized entities; when a fact changes, the new claim **supersedes**
>   the old one and a conflict audit edge is kept — "what she used to believe" stays
>   queryable, and only non-superseded claims are injected as current facts
> - **Decay, formalized** (schema v10): effective half-life = `half_life_days × intrinsic`;
>   every successful recall **multiplies** stability up (capped) — "recalled often" now
>   truly means "forgotten slower", and existing saves were migrated losslessly
> - **A consolidation ladder**: post-turn organizer (≤3 memories) → daily digests →
>   **nightly weaving** (≤1 theme memory per day, fabrication forbidden) → weekly
>   reflections (with a forgotten-memories archive sweep) → a **seasonal "who I am"**
>   identity memory every 90 world days
> - **Hearsay tracking**: high-importance moments travel to the other character as
>   `heard_from_*` memories flagged `is_second_hand` — the prompt marks them as
>   second-hand, so nobody narrates hearsay as lived experience, and private memories
>   never leak across scopes
> - **A PAD mood baseline** (schema v9): bounded mood deltas flow in per turn and decay
>   back to the character's home baseline over world days; the prompt only ever sees
>   qualitative words, while the raw PAD vector goes to the 3D scene for idle animation
> - The **memory network** gained a **time cursor** (scrub back to "what did she know on
>   day N" — pure client-side dimming) and an **entity constellation** overlay: typed
>   entity nodes, predicate-labeled claim edges, and superseded claims that dim out as
>   the cursor passes them
> - Memories are linked into an **explainable graph** where every edge returns its reason,
>   with IDF downweighting and hard caps on node/edge/degree so it stays interactive over
>   long runs
> - Recall quality is guarded by a **deterministic eval harness**: a synthetic-corpus
>   ratchet (14/14) runs in CI on every commit, plus a local-only real-archive anchor
>   that never leaves this machine

## 9. Milestones and achievements

It isn't a separate achievements table — it's the thing **wired between the life state and
Heartloom**.

The rules are **deterministic**: the engine runs them after each digest, and they are
**idempotent** — an achievement unlocks once. The moment it unlocks, three things happen:

- An **always-active relationship memory** is written — so "the first time you…" is something
  she **actually remembers**, not just a badge that pops up
- It's written into the `role_milestones` achievement archive
- It's linked into the memory relation graph (`milestone` is one of the `link_type` values)

The achievement **copy isn't hard-coded**: the character's own LLM writes the title and
description on unlock (capped at 60 / 240 characters), and if that fails it falls back to a
**template placeholder** — the important part is that it **never blocks the unlock**.

The client keeps its own ledger too: the **first time** a life stat hits its maximum, a
deterministic `full-` milestone is recorded (e.g. Ling's affinity reaching full), with
archive migration so a restart can't double-count.

> ✅ **All implemented**: the `milestones` / `role_milestones` tables, the
> `run_due_milestones()` scheduler, idempotent `unlock_role_milestone()`,
> `_polish_milestone_copy()` with its LLM copy + template fallback, and the client-side
> full-stat ledger (`full_stat_milestones`).

## 10. Inspirations

- **Stanford generative_agents** — https://github.com/joonspk-research/generative_agents
- **Neuro-Sama** (not open source)
- **Atri** — fictional character
- **Cyrene desktop-pet Agent** — https://github.com/Playa-0v0/Cyrene-Agent
  (the original repo has problems; you can see my fork at
  https://github.com/AuroraEvelynAria/Study-from-Cyrene-Agent)
- **LifeBook** — https://github.com/Anson-Trio/LifeBook
- **Open-LLM-VTuber** — https://github.com/Open-LLM-VTuber/Open-LLM-VTuber

---

## License

- **First-party software**: [AGPL-3.0-or-later](LICENSE), including the Godot client and Companion Core (Heartloom). Commercial use is allowed under its terms.
- **Standalone project-owned assets** already licensed under CC BY-NC 4.0 keep those terms; third-party materials retain their own licenses. See [Third-party notices](THIRD-PARTY-NOTICES.md).
- **Historical MIT grants** remain valid. See [License migration](LICENSE-CHANGE.md) for the full scope, including documentation, and the source obligations for distribution and remote interaction.
