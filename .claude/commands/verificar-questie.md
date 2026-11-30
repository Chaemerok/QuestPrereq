---
description: Clona Questie y alinea Data/QuestieProvider.lua con su código real
---
Objetivo: completar la Fase 0 de `docs/ROADMAP.md`.

1. Si no existe `../Questie-ref`, ejecuta `git clone --depth 1 https://github.com/Questie/Questie ../Questie-ref`.
2. Localiza en ese repo:
   - `QuestieDB.QueryQuest`, `QueryQuestSingle` (firma, lista de campos válidos)
   - la definición de las claves de quest (`questKeys`) y el significado de `preQuestSingle` / `preQuestGroup` / `exclusiveTo` / `requiredSkill` / `requiredMinRep` / `requiredMaxRep` / `breadcrumbForQuestId`
   - cómo iterar todos los IDs de misión
   - cómo se obtiene el nombre localizado (`l10n`)
   - el bitmask de razas y el valor de la raza Skyborne en Forever
   - la API pública en `Public/`
3. Actualiza `QuestPrereq/Data/QuestieProvider.lua` con lo verificado; quita los `TODO(verificar-api)` resueltos.
4. Actualiza la sección "Fuente de datos" de `CLAUDE.md` con los nombres confirmados.
5. Ejecuta /check.
No copies ficheros de datos de Questie a este repo (licencia GPL-3.0).
