# Roadmap

## Fase 0 — Verificación (hacer primero)
- [ ] Clonar Questie (`git clone https://github.com/Questie/Questie ../Questie-ref`) y confirmar:
  - nombre y firma de `QuestieDB.QueryQuest` / `QueryQuestSingle`
  - nombres exactos de los campos (`preQuestSingle`, `preQuestGroup`, `exclusiveTo`, `requiredSkill`, `requiredMinRep`...)
  - cómo iterar todos los IDs de misión (para el índice de búsqueda por nombre)
  - cómo obtiene Questie el nombre localizado de la misión
  - ID y bit de la raza Skyborne en el bitmask de razas
- [ ] Ajustar `Data/QuestieProvider.lua` con lo verificado (quitar los `TODO(verificar-api)`).
- [ ] Confirmar en warcraft.wiki.gg las funciones usadas en `Game/PlayerState.lua` para mainline/Forever.

## Fase 1 — MVP (comando de chat)
- [ ] `/qp <nombre>` imprime en el chat los requisitos y si se cumplen.
- [ ] Búsqueda insensible a mayúsculas/acentos, coincidencia parcial, varias coincidencias → listado.
- [ ] Árbol de prerrequisitos recursivo con estado completada/pendiente.
- [x] Tests de `Logic/` en verde (30 tests: lógica, búsqueda, proveedores, salida y carga completa con mock).
- [ ] Probar en el juego real con Questie instalado.

## Fase 2 — Interfaz
- [ ] Ventana movible con buscador y autocompletado.
- [ ] Árbol plegable de la cadena; clic en una misión previa → ver sus requisitos.
- [ ] Botón en minimapa (LibDataBroker + LibDBIcon, opcional).
- [ ] Tooltip: al pasar el ratón por un enlace de misión, mostrar resumen de requisitos.

## Fase 3 — Extras
- [ ] "¿Qué me falta?": orden sugerido de misiones para desbloquear la objetivo.
- [ ] Ubicación del NPC que da cada misión previa (coords de Questie) + waypoint TomTom.
- [ ] Integración con Wowhead (copiar enlace `wowhead.com/forever/quest=ID` — verificar URL).
- [ ] Datos propios para misiones que falten en Questie.

## Fase 4 — Publicación
- [ ] Sustituir las misiones de ejemplo de `Data/StaticQuests.lua` (y adaptar `tests/spec/addon_load_spec.lua`).
- [ ] Decidir licencia.
- [ ] `.pkgmeta` + GitHub Action de BigWigs packager → CurseForge / Wago.
