# Errores reportados a las fuentes de datos

Cada corrección de `QuestPrereq/Data/Overrides.lua` debería tener aquí su issue. Cuando la fuente lo arregle, se borra la corrección.

| Misión | Problema | Corrección local | Issue | Estado |
|---|---|---|---|---|
| 8413 Vudú | `requiredRaces` sin enano (chamán en Forever) | `addRaces = { 3 }` | _(pendiente de abrir)_ | Abierto |
| 8411 | Nombre esES "ominar los elementos" | `names.esES` | _(el mismo issue)_ | Abierto |

---

## Borrador del issue (QuestieDB)

Abrir en https://github.com/Questie/QuestieDB/issues/new (QuestieDB es el dueño de los datos y de las traducciones).

**Título:** `[Forever] Shaman quest 8413 missing Alliance shaman races (Dwarf); esES name typo in 8411`

**Cuerpo:**

```markdown
**Game flavor:** Forever (client 1.60.1, Interface 16001), locale esES
**QuestieDB version:** <!-- rellenar: versión del addon QuestieDB -->

### 1. Quest 8413 — `requiredRaces` misses Dwarf
In Forever, Dwarves can be Shamans, but quest 8413 only allows Horde races:

/dump LibQuestieDB.Quest.GetAll(8413, {"name", "requiredRaces"})
→ { "Vudú", 8589934770 }

8589934770 = Orc (2) + Undead (16) + Tauren (32) + Troll (128) + Skyborne Horde (2^33).

A Dwarf Shaman (level 53) was able to accept the quest — it is currently in their quest log —
so Dwarf (raceId 3) should be in the mask. Other Alliance races that can be Shamans in Forever
(and probably the rest of this Shaman chain, e.g. 8410 / 8411 / 8412) are likely affected too.

### 2. Quest 8411 — esES name typo
/dump LibQuestieDB.Quest.GetAll(8411, {"name"})
→ { "ominar los elementos" }

The first letter is missing: it should be "Dominar los elementos".
```
