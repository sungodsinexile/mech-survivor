# Game loop

See the [Dry Dock playtest notes](DRY_DOCK_PLAYTEST.md) for the feedback from two playtesters on the five-night prototype and the proposed rally direction.

**Status** — The [five-day prototype](CAMPAIGN.md) implements the first economic loop. The broader design below includes future ideas.

**Decided** means the owner said it or chose it in the design interview. **Active testing** means the idea is wanted, but how it works is not agreed and will change with playtests. **Proposed** is a suggestion to keep, change or throw out. **Open** still needs an answer. Names like "night" and "ranker" are placeholders.

## The question behind everything

**Winning, or your mech?** Every race should make the player weigh what they could win against the machine they have to live with afterward.

## The loop

1. **At home.** Repair, visit the shop, tune, test, paint, and check the event schedule.
2. **Pick an event.** Each day offers a choice of nights out. "Night" is only a name. It can be any time of day.
3. **Race.** A night is a short series of races, each 1 to 3 minutes long.
4. **Leave or stay.** After each race, go home with your winnings or enter the next one with the damage you already have.
5. **Go home.** The day ends, the shop changes, and the schedule moves on.

## A night

**Decided**

- A night has a **set number of races**. The last ones are the hardest.
- **Damage carries over** from race to race.
- If the frame gives out, the night is over. You **keep your winnings but pay for the repairs**.
- **Repairs can cost more than you won.** That is the reason to leave early.
- Between races you can buy **one quick patch**, paid from your winnings at a worse price than at home.
- The patch comes from a character, the **mobile mechanic**. He is kind of skeezy, but there when you need him.
- Once a race starts, there is **no instant retry**.
- Finishing lower means a smaller payout, or none, depending on the event.
- **Contracts and side bets** offer extra money for completing a challenge at some point in the night.

**Proposed**

- Three to five races in a night. Big chapter-ending events can run longer.
- Contracts could include winning without overboosting, or finishing ahead of one named rival. Each pays once, so nobody can farm it.
- Show the repair estimate next to the winnings on the leave-or-stay screen. The gamble only works if players can see it.

## Damage

**Decided**

- Something beyond armor and energy has to be tracked, so that damage can last between races. **A third stat is needed**, whether or not the player sees it.
- Dying is punished in the race and afterward. It must never leave you better supplied than surviving.
- Parts wear out over the long term. **One crash does not take your machine.** A rare, fragile part can be the exception.

**Active testing**

Armor, shield, energy, integrity and repairs form one economy, and it is one of the main mechanics of the game. It needs to be tested and balanced together. There is no consensus yet on any of these:

- Whether armor becomes a pure shield, and whether it can still be burned as boost.
- What the third stat is. "Integrity" is the working name and the working idea.
- Whether the player sees it as a number, sees it as visible wear, or only feels it.
- What lowers it, and how much. Candidates are hard hits, being destroyed and overboosting.
- What happens at zero. The working idea is that the frame gives out and the night ends.
- Whether it belongs to the whole frame or to each part.
- What repairs cost, and what the quick patch restores.

**Proposed**

- Clean racing costs almost nothing. Damage comes from hard hits, being destroyed, overboosting, and staying in while hurt.
- The frame, its name and its paint are never lost.

## Debt

Going broke is a story, not a game over. Armored Core is the reference. Running up costs could put you in debt there, and going deep enough changed your pilot for good. This does not need to be as dark.

**Decided**

- You **can go negative**.
- Being in debt brings its own offers, such as **riskier contracts with big payouts** and **dangerous experimental parts**.

**Proposed**

- **Debt opens doors and never closes them.** The low-rank events, the garage and the story all stay available.
- It gets worse in steps the player can see coming. The mobile mechanic lets you owe him a little. Past that, someone with real money takes an interest.
- Every offer has a catch the player is told about up front. An experimental booster may be the fastest thing in the chapter and one crash from scrap. A sponsor may choose your next event.
- No interest that grows while you play. Debt should come from choices, not from time passing.
- At the very bottom, a lender calls it in with one dangerous job. Win or lose, it moves the story and gives you a way to climb out.
- The corporate-sponsored ace could be someone who took the deal and never got out.

## Rankers

Named pilots who are far more dangerous than the usual field. The local hotdog, the hometown hero, the corporate-sponsored ace. **They are the story**, and meeting them grows out of how the player chooses to play.

**Decided**

- They show up when you **stay in late**, when you **win enough early races to get noticed**, or at **announced appearances** on the schedule.
- They may use parts, weapons or techniques from later chapters. This shows there is more to come and demonstrates advanced play.
- Each has a strong personality, voice lines, and a way of racing you can recognize.
- They remember you. Losing the first meeting changes what they say at the rematch.
- Beating one earns their **signature part**, **notoriety** and their **respect**, which changes how they treat you.

**Proposed**

- Voice lines for at least five situations: first meeting, they beat you, you beat them, the rematch, and you left before facing them.
- Respect can lead to contracts, advice or a warning about another ranker.
- Six to eight important pilots across the game, met repeatedly, with everyone else as background racers.

## Chapters and story

**Decided**

- **Beating the chapter's key ranker opens the next chapter.** You can rematch as often as you like.
- No other race has to be won. Every session should make some progress, through cash, parts, notoriety or a better build.
- The story is a thin plot, a suggestion of a world, and memorable pilots. There is no big branching plot.
- The game does not tell a written "rags to riches" story. It gives the player a world that reacts, and they build that story themselves.

A cautious player may take longer to meet a ranker because they go home early. A bold one may meet them too soon, lose, and come back. Both are good stories.

## Calendar, shop and garage

**Decided**

- **Days pass, and events come back.** A missed event returns later.
- Big events are announced early, so players can shop and build for them.
- Shop stock changes over time.
- Better parts can be truly better, but cost something in weight, energy, integrity or price. No part or frame should make the others pointless.
- Everything shown about a part affects driving. **Weight and booster power together decide how fast you go**, and weight also lets you shove others around.
- **Weapons are bought and fitted into slots**, with limited uses or long cooldowns. Not every racer has one, and there are ways to counter them.
- The garage is a place to spend time, with customizing, tuning, testing, paint, names and decals.

**Proposed**

- One night out is one day.
- Used parts with quirks, and parts from beaten rivals turning up for sale.
- The Piloting Lab becomes the garage's test track.

## What this asks of the AI

Racing personality now has a purpose in the wider game.

1. **A dependable driver first.** It finishes any track without resets and never slows for a reason the player can't see.
2. **Different wants.** Each pilot values position, their machine, energy and contact differently. The current driver scores these things, but with fixed weights that every rival shares.
3. **Rankers on top.** They need their own settings, builds and favorite routes, including rails and branches, which rivals do not choose yet.

Rankers follow the same physics and resource rules as everyone else. Their edge comes from skill and real parts, never hidden speed.

## Tensions to watch

- **The key ranker is a real gate.** That is a deliberate choice, but a stuck player needs a path to getting better. Money, parts, practice and advice from other pilots should all keep flowing while they lose.
- **Keeping your winnings softens the gamble.** Everything rests on repair costs, so they are the first thing to tune. Too low and nobody leaves. Too high and nobody stays.
- **Debt must not be the best strategy.** If the best parts only come to broke players, everyone will go broke on purpose. The catch has to be real.
- **Signature parts could arrive too early.** A part from a later chapter can unbalance the current one. It might be worn, heavy, expensive to run, or limited until you can support it.

## Open questions

1. Who is the big lender, and what do they want from racers?
2. What does the mobile mechanic's patch risk? It could be cheap and unreliable, or he could keep something in return.
3. Does staying in late always bring a ranker, or only sometimes?
4. When a ranker joins a night, do you race them in a full field, alone, or either?
5. Does notoriety ever go down?

## First prototype

The original proposal follows. The five-day prototype uses three benchmark courses and defers the named rival. The smallest version that tests the idea needs:

- Three races in a row on existing tracks
- One value for lasting damage that carries over, as a first test of the third stat
- Winnings, repair costs, and a leave-or-stay screen
- One quick patch
- One stronger named rival in the last race, with a few text lines

The shop, parts, calendar and notoriety can wait. **The thing to look for is hesitation.** If players always stay or always leave, adjust the repair costs before adding anything else.
