---
description: Revisa la API pública de QuestieDB y alinea Data/QuestieDBProvider.lua con ella
---
Objetivo: comprobar que `QuestPrereq/Data/QuestieDBProvider.lua` sigue coincidiendo con la API pública de QuestieDB.

1. Lee la documentación y los tipos actuales de QuestieDB (no hace falta clonar):
   - `gh api repos/Questie/QuestieDB/contents/docs/api.md -H "Accept: application/vnd.github.raw"`
   - `gh api repos/Questie/QuestieDB/contents/src/types/Quest.t.lua -H "Accept: application/vnd.github.raw"`
   - `gh api repos/Questie/QuestieDB/contents/src/types/General.t.lua -H "Accept: application/vnd.github.raw"`
2. Comprueba:
   - firma de `Quest.GetAll`, `Quest.GetAllIds`, `Quest.name`, `Quest.questLevel`
   - nombres de campo de `FIELDS` y forma de los pares (`requiredSkill`, `requiredMinRep`, `requiredMaxRep`)
   - semántica de nulos (sección "Nil and empty semantics")
   - `Enum.raceMaskById` y la versión de contrato que lo garantiza (`REQUIRED_CONTRACT`)
3. Si algo ha cambiado: primero actualiza `tests/helpers.lua` (`fakeQuestieDB`) y `tests/spec/questiedb_provider_spec.lua`, después el proveedor, y por último la sección "Fuente de datos" de `CLAUDE.md`.
4. Ejecuta /check.

No copies datos de QuestieDB ni de Questie a este repo: solo se leen en tiempo de ejecución.
