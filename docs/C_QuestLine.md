# Evaluación de `C_QuestLine` como respaldo de datos

Fecha: 2026-12-01. Fuente: warcraft.wiki.gg (categoría `API_systems/QuestLineUI`), páginas con build "forever" 1.60.1.

## Funciones disponibles (mainline, todas síncronas salvo `RequestQuestLinesForMap`)
| Función | Retorno | Útil para nosotros |
|---|---|---|
| `GetQuestLineInfo(questID [, uiMapID [, displayableOnly]])` | `QuestLineInfo?` (`questLineID`, `questLineName`, `isCampaign`, `inProgress`, `isQuestStart`, `startMapID`…) | Sí: questID → línea a la que pertenece |
| `GetQuestLineQuests(questLineID)` | `number[]` (questIDs) | Sí: misiones de la línea (orden **no documentado**) |
| `IsComplete(questLineID)` | `boolean` | Sí: "línea completada" |
| `GetAvailableQuestLines(uiMapID)` | `QuestLineInfo[]` | No: depende del mapa y de la caché |
| `RequestQuestLinesForMap(uiMapID)` | — (asíncrona, evento `QUESTLINE_UPDATE`) | No |
| `GetForceVisibleQuests(uiMapID)` | `number[]` | No |
| `QuestLineIgnoresAccountCompletedFiltering(uiMapID, questLineID)` | `boolean` | No |

## Conclusión
- **No sirve como fuente de prerrequisitos.** No expone relaciones "A requiere B" (ni TODAS/UNA, ni exclusivas, ni breadcrumbs): solo pertenencia a una línea y un array cuyo orden la wiki no garantiza.
- **Sí puede servir como información complementaria**: mostrar "Forma parte de la línea *X* (n/m completadas)" y, si el orden resulta ser el de la cadena, sugerir las misiones anteriores con estado ❔ "orden según el juego, sin garantía".
- QuestieDB sigue siendo la fuente principal; `C_QuestLine` no sustituye a `Data/StaticQuests.lua` para misiones que falten.

## Resultado en el juego (2026-12-01) → DESCARTADO
`/dump C_QuestLine.GetQuestLineInfo(88821)` ("Establecer contacto", que tiene misión previa) fuera de su zona → `empty result` (nil).
No da información fuera de la zona, así que no aporta nada a una búsqueda por nombre. No se integra.

## Pruebas que se hicieron
```
/dump C_QuestLine.GetQuestLineInfo(<questID>)          -- ¿funciona fuera de la zona de la misión?
/dump C_QuestLine.GetQuestLineQuests(<questLineID>)    -- ¿el orden coincide con la cadena?
```
Si alguna de las dos falla, descartar la idea. Si funcionan, la integración iría en `Game/PlayerState.lua` (es API del juego), no como proveedor de `Data/`, y requiere añadir `C_QuestLine` a `.luacheckrc` y `tests/mocks/wow.lua`.
