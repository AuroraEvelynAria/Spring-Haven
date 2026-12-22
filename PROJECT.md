# Spring Haven · What I mean by AI life

[Home](README.md) · [中文](PROJECT.zh-CN.md) · [Shared Home controls and tests (Chinese)](INDOOR_ROOM_MVP_HANDOFF.md)

Sometimes I want you to open the game and feel you’ve arrived a little late. The two of them have already eaten, and someone has washed the dishes. But there’s still a covered plate on the table, with a note tucked underneath.

**You can join them, or you can just watch. Either way, you should be able to tell that yesterday happened.**

These labels describe the current source tree. ✅ means implemented, including playable prototypes. 🔧 marks plans and 💭 marks longer-term ideas. See the [changelog](CHANGELOG.md) for release status.

## 1. Local AI life simulation

### ✅ A small disagreement, and breakfast the next day

> **Nai** — Ling… did you fold the corner of my page?
>
> **Ling** — I was worried you’d lose your place.
>
> **Nai** — But I’ve been so careful to keep the corners nice.

This is a translation of *The Dog-Eared Page* from the [story collection](godot/scenes/SharedHome/HomeStories.gd). It can happen one evening after the two have grown close and shared a few other experiences. They spend some time apart. At breakfast, Ling fishes the biggest strawberry out of the jam and slips it over to Nai’s side. When Ling apologises, Nai brings out two strawberry bookmarks she’s made.

| What happened | What the home keeps | What it can change |
| --- | --- | --- |
| The folded page is still a sore point | The days of the disagreement and reconciliation | New small talk waits. Making up takes priority at breakfast. Later, they might read that page together by the window. |
| Ling finished making breakfast yesterday and left a light on for Nai | The cook, the cleanup stage and the day the light was left on | If there’s no earlier promise or unfinished business, Nai may set her alarm early and fry the eggs herself. |
| You missed the toast | A covered plate and a note | Take your share that day and they may talk about the empty plate tomorrow. Watching alone leaves your own bond unchanged. |
| You took a slice only from the fridge | One slice is missing, yet the covered plate is untouched | Tomorrow they might suggest putting the note on the fridge. If both portions stayed put, they might wonder how to make the note easier to spot. |

Godot uses time, relationships and completed actions to choose everyday scenes. With model dialogue on, residents can also pick a memory, talk about it and choose what to do next. Game logic handles cooking, carrying and clearing. The red leaf on the README is a separate reading routine. It can appear without a disagreement.

[Choosing the cook](godot/scenes/SharedHome/HomeMemory.gd) · [Breakfast actions](godot/scenes/SharedHome/HomeBreakfast.gd) · [Home dialogue](godot/scenes/SharedHome/HomeDialogue.gd)

### ✅ Close the game and come back

Each journey has a household journal. On your next visit, [catch-up](godot/scenes/SharedHome/HomeAway.gd) counts whole minutes of real time, up to seven days, and checks which breakfasts, plans and chores fell in that interval. If Nai hung up the laundry before you left, Ling can fold it at the next opportunity once it’s had 135 in-game minutes to dry.

The game can stay closed. Catch-up needs no model calls and skips the individual footsteps. If there’s news, the housemates choose a story to tell when they have a moment. `N` shows up to 24 entries from the last absence with news. `K` opens a separate collection of their 32 most recent stories.

### ✅ How they reach you

Journeys on the main menu use Companion Core for character schedules, proactive messages, speech input and spoken replies. The 3D exploration scene can capture and share photos. The model-generated messages in journeys and the local welcome-home stories have separate sources.

The [role registry](companion-core/config/roles.example.json) includes Ling, Nai and Xixi. Names, aliases, [personas](companion-core/config/personas/) and [memory prompts](companion-core/config/memory_prompts/) are editable. Shared Home currently assigns tasks, lines and positions to Ling and Nai specifically. Adding a role to the registry won’t move a new housemate in.

💭 I’d like to give them a phone they can hold. Sometimes they’d text you, sometimes call, sometimes take a photo out the window. Occasionally they’d hold it upside down. The phone interface and live two-way calls are still ideas.

## 2. Furnishing a home and editing terrain

✅ **Try giving Nai a little round table.** Press `Z` in Shared Home, take the table out of storage, leave room to stand beside it and press `Enter`. Watch where she stops when she picks up a book in the afternoon. If you put the table away or leave no standing room, she’ll use the coffee table.

- The [catalogue](godot/scenes/SharedHome/HomeCatalog.gd) offers six extra pieces. Thirteen pieces can be stored or recoloured. Some rotate. The dining table, seats, pendant lamp and dining positions move together.
- [Layout checks](godot/scenes/SharedHome/HomeLayout.gd) reject blocked paths. Saving rebuilds navigation. Both residents share the furniture layout. Learning a new floor plan individually is still an open problem.
- The single-room studio keeps its own layout. The [2D anchor editor](godot/scenes/HouseEditor/HouseLayoutEditor.gd) edits destinations and icons.

🔧 Terrain editing with GridMap is planned. 💭 I’d like players to draw walls, add floors and decide exactly where a light switch goes. Today the home has a fixed single-storey floor plan.

## 3. The 2D stage and Character Studio

✅ Layered portraits support blinking, gaze, breathing, expressions and lip sync. The 2D stage and the 3D rooms render separately. [Character Studio](godot/scenes/CharacterStudio/CharacterStudio.gd) lets you preview expressions and motion. Edit a resident’s local profile to import a static PNG portrait for journeys, or a compatible self-contained MMD GLB for either Shared Home resident. Each role can have a player form of address, personality and additional dialogue preferences; a resident’s chosen hobby also biases discretionary activities. This is local file import, not Workshop publishing.

The model sends constrained semantic cues. The portrait adapter performs them. The [Live2D adapter](godot/scripts/ui/Live2DRig.gd) shares the layered portrait interface. Supply your own gd_cubism extension and models to enable it. Layered portraits remain available as a fallback.

💭 I’d like to try webcam face tracking so a character can follow your face with her eyes.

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

## 5. Stepping into their world

✅ **Shared Home** has a window-side study, living room, kitchen with dining area and separate bedroom. `Tab` switches between overhead and first person. Watch a whole meal or join halfway through to crack eggs, serve juice or clear cups. Press `I` to open the fridge. It tracks eggs and toast. The produce and drinks are decorative for now.

- Lights respond to daylight and occupancy. Press `V` to see whether each resident can see the other resident, the player and the dining table. [Sight checks](godot/scenes/SharedHome/HomeSight.gd) use direction, distance and occlusion. Walls still block sight when hidden in the overhead view.
- Ling washes the clothes, Nai hangs them up and Ling brings them in when dry. They also sweep up crumbs and restock the fridge. Press `G` to help. Only finished tasks count as shared work. See the [household schedule](godot/scenes/SharedHome/HomeHousehold.gd).
- A separate **3D exploration** experiment includes Xixi in mutual perception. [Life Lab](godot/docs/LifeLab.md) supports shared cooking, reading and watching shows. These scenes currently run independently.

🔧 A town around the house is planned, with the engine handling ordinary passers-by and their routines. 💭 The cinema, amusement park, beach and VR visits are longer-term ideas.

## 6. Sharing characters and homes

🔧 Steam Workshop integration is planned for sharing characters, homes and terrain. Local role editing and furniture placement are available today. Community uploads and subscriptions are still pending.

## 7. Life system

Characters have their own life state.

**Shared by both sexes**: health, stamina, hunger, thirst, drowsiness, affinity, mood,
stress.

**A female-only menstrual cycle system affects their emotional state.**

The engine records the numbers and **notifies the LLM on stage changes** so characters
behave differently — avoiding the polling that would burn enormous tokens and significantly
reduce cache hit rate.

**No NSFW content, and NSFW is not supported.**

> ✅ **Implemented in Companion Core**: **11 stats** in total — health, stamina,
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

I built **Heartloom** as a separate module. Its name means weaving your time together into memory.

✅ **The life system handles the present. Heartloom handles the past.** Heartloom organises journey memories by world time and stores them in local SQLite. Often-recalled experiences gain stability. Details fade and long stretches of time become digests and milestones. Relevant memories and qualitative descriptions of current needs can be sent to the selected model, including a remote service if you use one.

✅ **One note, two memories.** After you take the toast, Nai remembers writing the note and Ling remembers drawing a strawberry. The local Core records [household experiences](companion-core/src/spring_haven_core/home_memories.py) by journey and participant. A solo activity stays with the person who did it. Taking a photo and sharing it are separate events. Heartloom records who took or shared a photo without reading its contents.

✅ **A wind chime reminds Ling of a record.** In one test, Ling saw the chime on day 24 and remembered a record skipping on day 5. They had tapped out the same beat. Nai asked if they could try it again. Both chose music, so one walked to the turntable while the other went to listen.

With model dialogue on, [free association](companion-core/src/spring_haven_core/home_association.py) runs at most once per in-game day. The first resident to spot an object can choose from up to 12 shared experiences at least two days old or stay quiet. The listener gets her own side of the selected memory and the line she just heard. Each can keep her routine, read, write, tend plants, play a record or prepare a snack. The game checks stations and paths. Local dialogue retains [authored recollections](godot/scenes/SharedHome/HomeRecollections.gd) after at least five days.

💭 I’d like the residents to distinguish more of what they saw from what they heard later. Only selected objects can spark these exchanges today. A journey chat can still miss a relevant memory.

**Implemented in Heartloom**

The week-key migration to world weeks was completed in schema v7. See the [Heartloom notes](godot/docs/HeartloomMemory.md).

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
