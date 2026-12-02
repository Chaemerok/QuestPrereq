# Waypoints (TomTom y flecha nativa): estudio

Estado: **implementado** (2026-12-02), pendiente de probar en el juego. Ver "Plan de implementación".

## Qué hace falta
Para poner un waypoint en la zona de quien da una misión hacen falta tres cosas:
1. **UiMapID** de la zona (el ID del mapa del mundo).
2. **Coordenadas** en ese mapa.
3. Una forma de **mostrar el waypoint**: TomTom (si está instalado) o la chincheta nativa del juego.

Lo que tenemos de QuestieDB: `spawns = {[AreaId] = {{x, y}, ...}}`, con coordenadas 0–100 por **AreaId**
(AreaTable.db2). El AreaId **no es** un UiMapID.

## 1. Mostrar el waypoint

### Opción A — Chincheta nativa (sin dependencias) ✅ verificada en la wiki
Funciones de mainline desde 9.0.1, ninguna obsoleta:

| Función | Uso |
|---|---|
| `C_Map.CanSetUserWaypointOnMap(uiMapID)` → `bool` | ¿se puede poner en ese mapa? (no en instancias) |
| `UiMapPoint.CreateFromCoordinates(uiMapID, x, y [, z])` | punto; **x, y en 0–1** (la wiki no lo dice en esta página; sí en `GetMapInfoAtPosition` y el enlace `worldmap` guarda x·10000) |
| `C_Map.SetUserWaypoint(point)` → `wasSet` | pone la chincheta (`AllowedWhenUntainted`: **solo fuera de combate**) |
| `C_SuperTrack.SetSuperTrackedUserWaypoint(true)` | flecha/indicador en pantalla hacia la chincheta |
| `C_Map.ClearUserWaypoint()`, `C_Map.HasUserWaypoint()` | quitar / consultar |

Extra: el enlace de chat `|Hworldmap:uiMapID:x·10000:y·10000|h` ("Map Pin Location") se puede imprimir en el
chat para compartir la posición.

Limitación: solo **una** chincheta a la vez (vale para "siguiente paso", no para toda la ruta).

### Opción B — TomTom (opcional) ✅ API verificada en una copia instalada
Leído (solo lectura) en `_forever_\Interface\AddOns\TomTom` el 2026-12-02: **v4.5.0-release**,
`## Interface: 120107, 11509, 16001, ...` (incluye Forever 16001), `## License: All Rights Reserved` → no se
incluye ni se copia nada; solo se usa si está instalado (`## OptionalDeps: TomTom`). Fuente: la sección
"Supported Addon API" de su `README.md` y `core/waypoints.lua`.

- Global `TomTom`. Para saber si es el TomTom real: `TomTom and TomTom.IsCrazyArrowEmpty` (otros addons
  crean un `TomTom` falso con solo `AddWaypoint`).
- **`uid = TomTom:AddWaypoint(uiMapID, x, y, opts)`** — `x, y` en **0–1** (no 0–100). Opciones útiles:
  `title`, `from` (nombre del addon; sale en el tooltip), `persistent` (guardar entre sesiones; por defecto
  lo que diga el usuario → pasar `false`), `minimap`/`world` (pines, por defecto `true`), `crazy` (fijar la
  flecha), `cleardistance` (yardas; 0 = no borrar al llegar), `arrivaldistance`, `silent` (no anunciar en el chat),
  `callbacks`. TomTom escribe en `opts`: **una tabla nueva por waypoint**.
- El `uid` es una tabla `{ uiMapID, x, y, title=, from=, ...opts }`. Mismo mapa+x+y+título → devuelve el uid
  existente sin aplicar opciones nuevas.
- `TomTom:RemoveWaypoint(uid)` (uid tabla; `nil` no hace nada), `TomTom:SetCustomWaypoint(...)` (= AddWaypoint
  con `persistent = false`), `TomTom:SetCrazyArrow(uid, arrivalDistance, title)`, `TomTom:SetClosestWaypoint()`.
- Varios waypoints a la vez → se puede marcar **toda la ruta** del plan y fijar la flecha en el siguiente paso.
- Su librería de mapas (HereBeDragons-2.0, que trae dentro) hace en Forever lo mismo que proponemos abajo:
  recorre desde **947** y "rellena huecos" probando `C_Map.GetMapInfo(i)` para `i = 1..3000`. Usa la constante
  `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` para detectar Forever.

Propuesta: **nativa por defecto; TomTom si está cargado** (`C_AddOns.IsAddOnLoaded("TomTom")` y global
`TomTom`). Las dos necesitan lo mismo: UiMapID y coordenadas 0–1.

## 2. AreaId → UiMapID (el problema de verdad)

- **API del juego**: no hay ninguna función que convierta AreaId en UiMapID. La única de `C_Map` que recibe
  un AreaId es `GetAreaInfo(areaID) → nombre` (lista de C_Map no revisada entera en la wiki).
- **QuestieDB público**: no lo expone. Contratos documentados 1–5 (3: razas/facciones; 4: clases y flags de
  NPC; 5: `Support.Get("PetFood")`). Solo es público lo que documenta `Enum`.
  - Hay `LibQuestieDB.EraToForever(areaId, x, y)` / `EraToForeverByUiMapId(...)`: convierten coordenadas
    **de Era a Forever** en 4 zonas que cambiaron (Mulgore, Eastern Plaguelands, Redridge, Stormwind). No
    convierten IDs. Ojo: no aplicarlas a datos que ya están en coordenadas de Forever (sin confirmar qué son
    los `spawns` de QuestieDB para Forever).
  - `Support.Get("ZoneDB").private.areaIdToUiMapId` existe pero es **privado** (sin garantía). Además es
    código Lua en texto que hay que pasar por `loadstring`. Descartado salvo como último recurso.
- **Tabla propia**: posible (son IDs, datos de hecho), pero escrita a mano y sin copiar de Questie (GPL).
  Mantenimiento alto y Forever tiene zonas nuevas.

### Propuesta: índice por nombre en tiempo de ejecución (sin datos copiados)
1. Recorrer los mapas con `C_Map.GetMapChildrenInfo(raíz, nil, true)` (todos los descendientes) →
   `{ mapID, name, mapType, parentMapID }`.
2. Para un AreaId, `C_Map.GetAreaInfo(areaId)` da el nombre (localizado, igual que los mapas) y se busca un
   mapa con el mismo nombre. Desempate: tipo Zona (3) > Ciudad/Micro > Continente; descartar instancias.
3. Si no hay coincidencia → sin waypoint (se sigue mostrando zona y coordenadas en texto).

Esto es **lógica pura** salvo las dos llamadas al juego (irían en `Game/PlayerState.lua`), y testeable con
un mapa falso. Riesgos a comprobar en el juego:
- ¿Cuál es el mapa raíz en Forever? (en retail 946 = Cosmic; en Forever puede ser otro). Alternativa:
  subir con `parentMapID` desde `C_Map.GetBestMapForUnit("player")` hasta el que tenga `parentMapID == 0`.
- ¿Coinciden los nombres de AreaTable y UiMap en todas las zonas? (p.ej. "Stormwind City" sí; subzonas no
  tienen mapa → caer al mapa de la zona padre, que el AreaId no da).
- ¿Las coordenadas 0–100 de QuestieDB son del mapa de la zona? (Questie las usa así; dividir entre 100.)

## 3. Comprobaciones en el juego (hechas)
Pegar en el chat con un personaje en Forever:
```
/dump C_Map.GetBestMapForUnit("player"), C_Map.GetMapInfo(C_Map.GetBestMapForUnit("player"))
/dump C_Map.GetAreaInfo(12), C_Map.GetAreaInfo(1519)
/dump #C_Map.GetMapChildrenInfo(946, nil, true)
```
- 1.ª línea: UiMapID y nombre de la zona actual; subir por `parentMapID` hasta la raíz.
- 2.ª: nombres de Elwynn (12) y Ventormenta (1519) como AreaId.
- 3.ª: si 946 existe en Forever y cuántos mapas tiene.

### Resultados (2026-12-02, cliente esES, en Bosque del Ocaso)
- `GetBestMapForUnit("player")` = **1431**, `GetMapInfo(1431)` = `{ name="Bosque del Ocaso", mapType=3 (Zona),
  parentMapID=1415, flags=2 }` → Forever usa los **UiMapID de Classic** (Duskwood 1431, Reinos del Este 1415).
- `GetAreaInfo(12)` = "Bosque de Elwynn", `GetAreaInfo(1519)` = "Ciudad de Ventormenta" → nombres localizados,
  con el mismo estilo que los de los mapas.
- `GetMapChildrenInfo(946, nil, true)` = vacío → **946 (Cosmic de retail) no existe** en Forever. En Classic la
  raíz es 947 (Azeroth). Siguiente comprobación: subir desde 1415 y recorrer desde la raíz real.
- `GetMapInfo(1415)` = Reinos del Este (tipo 2, padre 947); `GetMapInfo(947)` = **Azeroth** (tipo 1 Mundo,
  `parentMapID = 0`) → raíz confirmada.
- `#GetMapChildrenInfo(947, nil, true)` = **56 mapas**, **0 nombres repetidos**.
- Mapa 1429 = "Bosque de Elwynn" y 1453 = "Ciudad de Ventormenta": **idénticos** a `GetAreaInfo(12)` y
  `GetAreaInfo(1519)`. El índice por nombre funciona para las zonas de Classic.

**Conclusión**: el índice por nombre es viable y, de momento, sin ambigüedades. Queda una duda: 56 mapas son
pocos. ¿Están dentro de 947 las zonas nuevas de Forever (Zephras Isle, Mount Hyjal, Riverglades...)? Si
cuelgan de otra raíz, el índice no las vería. Solución robusta: en vez de recorrer desde 947, probar
`C_Map.GetMapInfo(id)` para `id = 1..N` una vez por sesión (barato; en tramos si hace falta) y así encontrar
también los mapas huérfanos o de otras raíces.

- Prueba de IDs 1..5000 (`parentMapID == 0`): **947 Azeroth (1)**, **1463 Reinos del Este (2)**,
  **1464 Kalimdor (2)**, **2665 Isla de Zephras (3, Zona)**; **60 mapas en total**.
  - **Isla de Zephras (zona nueva de Forever) NO cuelga de Azeroth** → recorrer desde 947 no basta.
  - "Reinos del Este" aparece dos veces (1415 bajo Azeroth y 1463 huérfano): hay nombres repetidos fuera
    del árbol de 947. Para zonas no importa (los AreaId de misiones son zonas), pero hace falta desempate.
  - Mount Hyjal, Riverglades, Shen'dralas no salen como raíces: o están dentro de Kalimdor/Reinos del Este
    (entre los 56) o no tienen mapa propio. Lo dirá el diagnóstico `/qp mapcheck`.

- `/qp mapcheck` (1.ª versión, por `zoneOrSort` de las misiones): 60 mapas; **54 de 118 zonas** con mapa. Las que
  fallan son **subzonas** (Valle de Villanorte, Kharanos, Camposanto, Cañada Umbría, Campamento Narache…: en
  Classic no tienen mapa propio) y **mazmorras** (Las Mazmorras, Cuevas de los Lamentos, Gnomeregan…: sin mapa
  exterior y con coordenadas -1). Pero esa cifra mide la zona de la misión, no dónde está quien la da: el
  waypoint usa los `spawns` del NPC, que suelen ir por zona entera. Segunda versión: mide quienes dan misiones.
- `/qp mapcheck` (2.ª versión, 2026-12-02): de **5534** que dan misiones con coordenadas, **5511 con mapa
  (99,6 %)**; 178 en instancias o sin coordenadas. Sin mapa solo **10074** (22) y **10089** (1), sin nombre en
  `C_Map.GetAreaInfo`. Son IDs propios de QuestieDB (`Enum.zoneIDs`): **10074 = `EASTERN_KINGDOMS`**,
  **10089 = `AZEROTH`** (comprobado en el juego 2026-12-02). Resueltos con una tabla propia en
  `Data/Overrides.lua` (`Overrides.MapForArea`): 10074 → 1415 (Reinos del Este), 10089 → 947 (Azeroth).
  Pendiente comprobar en el juego que sus coordenadas son relativas al mapa del continente/mundo y que
  `C_Map.CanSetUserWaypointOnMap` acepta esos mapas (si no, el aviso es "nomap" y no se pone nada).

## Decisión (estudio cerrado)
- **Índice**: `C_Map.GetMapInfo(id)` para `id = 1..5000`, una vez por sesión, en tramos de 1000 por frame
  (60 mapas hoy; el ID más alto visto es 2665, margen de sobra).
- **Resolución AreaId → UiMapID**: `C_Map.GetAreaInfo(areaId)` y buscar el mapa con el mismo nombre.
  Desempate: tipo Zona (3) > Micro (5) > Ciudad/otros > Continente (2) > Mundo (1); si sigue el empate, el
  que tenga padre (`parentMapID ~= 0`) y después el ID menor.
- **Sin mapa** (instancias, subzonas, coordenadas -1): no se ofrece waypoint; se sigue mostrando el texto.
- **Waypoint**: coordenadas / 100. Si está TomTom (`TomTom and TomTom.IsCrazyArrowEmpty`):
  `TomTom:AddWaypoint(uiMapID, x, y, { title, from = "QuestPrereq", persistent = false, silent = true, crazy = true })`
  y guardar los uid para quitarlos (`RemoveWaypoint`) al poner otros. Si no: chincheta nativa
  (`C_Map.SetUserWaypoint` + `C_SuperTrack`). Nada en combate.
- En el seguimiento, con TomTom: toda la ruta (un waypoint por paso pendiente) y la flecha en el siguiente.
- Primer paso: `/qp mapcheck` (cuántos AreaId de `LibQuestieDB.Enum.zoneIDs` y de las misiones se resuelven).

## 4. Implementado (2026-12-02)
1. `Game/PlayerState.lua`: `GetAllMaps()` (C_Map.GetMapInfo 1..5000, una vez por sesión) y
   `SetWaypoints(points)` → "tomtom" | "native" | nil, motivo ("combat", "nomap", "noapi").
2. `Logic/Waypoint.lua` (puro): `BuildIndex`, `Resolve` (desempate de arriba), `Target(starter, resolve)` y
   `StarterCoverage` (para `/qp mapcheck`).
3. `Data/Overrides.lua` → `Overrides.MapForArea`: zonas propias de QuestieDB sin nombre de área
   (10074 `EASTERN_KINGDOMS` → 1415, 10089 `AZEROTH` → 947).
4. `Core.lua`: `ns:ResolveMap`, `ns:WaypointTarget`, `ns:GoTo`, `ns:WayToQuest`, `ns:WayToTracked` y
   `ns:WaypointForLink({kind, id})`: NPC u objeto del mundo → donde está; objeto (ítem) → donde está el primero
   que lo suelta (un punto general); misión → quien la da (o, si la inicia un objeto, donde se suelta).
5. UI: botón con la chincheta del juego (`Waypoint-MapPin-ChatIcon`; si no existe, un icono de mapa) en cada fila
   donde aplique de Requisitos, ¿Qué falta?, Ficha y el panel lateral del Árbol; clic en las filas "Se consigue
   de"; `/qp way [nombre|ID]` (sin nada: el siguiente paso del seguimiento) y waypoint automático al avanzar en el
   seguimiento (`db.trackWaypoint`; con TomTom, toda la ruta con la flecha en el siguiente).
6. Tests con mapas falsos (nombres repetidos, huérfanos, sin padre, instancias) en `tests/spec/waypoint_spec.lua`
   y de carga completa en `tests/spec/addon_load_spec.lua`.

Pendiente en el juego: `/qp way` con y sin TomTom (flecha y ruta) y un NPC de la zona 10074.
