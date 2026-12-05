<!-- Descripción de la página de CurseForge (pegar tal cual: CurseForge admite Markdown). -->
<!-- Resumen corto (campo "Summary"): See everything you need to accept any quest: level, full prerequisite chain, reputation, profession and more. -->

# QuestPrereq

**Know exactly what stands between you and a quest.**

Type the name of a quest and QuestPrereq shows everything your character needs to pick it up, checked against your character in real time. You won't have to dig through old forum posts or guess which earlier step you missed.

## What it checks

Each requirement is marked as met, not met, or unknown, for your current character:

- **Minimum level**
- **The full prerequisite chain**, followed recursively, including which steps you've already completed
- **Race, class and faction** restrictions
- **Profession** and skill level
- **Reputation**, both minimum and maximum
- **Mutually exclusive quests**, where doing one locks you out of another
- **Breadcrumb quests**, the optional ones that lead you there

## The quest window

- **Search** by quest name in English or Spanish, or by zone, dungeon, raid, class, the NPC who gives or takes the quest, or an item: its rewards, the items it asks for (such as a quest drop you need to collect) and items that start it. Results are grouped by chain and can be filtered to available, blocked or completed. You can move through them with the arrow keys.
- **Requirements**: a clear checklist with a progress bar.
- **What's missing**: a suggested order of quests to unlock your goal. It also lists anything holding you back that isn't a quest, such as levels, skill points or reputation, and how much you still need.
- **Tree**: an interactive diagram of the whole chain, covering what comes before and what comes after. Select any quest to highlight its path, and right-click it to see its details.
- **Details**: where the quest starts and where it's turned in, its objectives, and its rewards.

## Quest log integration

Open any quest in the game's quest log and you'll find a **Chain** button next to *Back*. The same button appears between *Accept* and *Decline* when an NPC offers you a quest. Hover over it to see where the quest sits in its chain, for example *Step 4 of 7*, and how many quests follow it. Click it to open that chain in the Tree.

## Waypoints and Wowhead links

Every point of interest has a waypoint button and a Wowhead link: quest givers, turn-in NPCs, objective creatures and objects, and quest items. For items that drop, the waypoint goes to the creatures or objects that drop them. Waypoints use **TomTom** if it's installed, or the game's own map pin if not. Wowhead links open in a box you can copy from.

## Tracking

Follow up to five quest chains in a compact on-screen panel that updates as you progress. QuestPrereq lets you know in chat when a tracked quest becomes available, and can move your waypoint to the next step automatically.

## Also included

- A requirements summary when you click a quest link in chat
- A minimap button and an options page for language, scale, font size, panel opacity and waypoint mode
- English and Spanish, following your game language by default

## Requirements

**QuestieDB** is required. It provides the quest database, and QuestPrereq reads from it without bundling any of its data.

Open the window with the minimap button or type `/qp <quest name>`.

---

*QuestPrereq never runs heavy work or touches its windows during combat.*
