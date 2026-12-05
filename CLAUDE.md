# QuestPrereq — Addon para World of Warcraft: Forever

## Qué es este proyecto
Addon que, al escribir el **nombre de una misión**, muestra **todo lo que el personaje necesita para poder aceptarla**:
- Nivel mínimo
- Cadena de misiones previas (árbol completo, recursivo) y cuáles ya están completadas
- Raza / clase / facción requeridas
- Profesión y nivel de habilidad
- Reputación mínima / máxima
- Misiones excluyentes (si completaste X ya no puedes hacer Y)
- Misiones "breadcrumb" (opcionales que llevan a la misión)

Cada requisito se marca como ✅ cumplido / ❌ no cumplido / ❔ desconocido, comparándolo con el personaje actual.

## Plataforma: WoW Forever (IMPORTANTE)
- WoW: Forever (lanzado 2026-11-04) es contenido estilo vanilla **pero corre sobre la UI y la API moderna (familia `mainline`)**, no sobre la API de Classic Era.
- **Interface: `16001`** (parche 1.60.1). Cuando salga un parche nuevo, actualizar el `## Interface` del `.toc` (`/dump select(4, GetBuildInfo())` en el juego).
- Sufijos de TOC válidos: `_Forever.toc` o `_Camelot.toc` (alias). Game type: `forever` / `camelot`.
- Carpeta del juego: `World of Warcraft\_forever_\Interface\AddOns\QuestPrereq\`
- Aplican las restricciones de "secret values" de Midnight en combate. Este addon **no debe hacer nada en combate**: si `InCombatLockdown()` es true, no abrir/mover frames protegidos ni hacer trabajo pesado.
- **Questie toma el control de los enlaces de misión** (`LinkUtil.RegisterLinkHandler("quest"/"questie")`, enlaces `|Hquestie:<id>:<guid>|h`) y pinta `ItemRefTooltip` a mano. Para reaccionar a un clic en un enlace hay que enganchar `OnHyperlinkClick` de las ventanas de chat (ver `UI/Tooltip.lua`); `SetItemRef`, `SetHyperlink` y `TooltipDataProcessor` no se disparan.
- Forever añade contenido nuevo (raza Skyborne, Zephras Isle, Mount Hyjal, Riverglades, Shen'dralas...). Los IDs de raza/misión nuevos **no son los de Classic**: no asumir, verificar.

### Regla de oro sobre la API
Antes de usar cualquier función de la API de WoW, **verificarla en https://warcraft.wiki.gg** (buscar `API_<Nombre>`) y comprobar que existe en mainline. No inventar funciones. Preferir los espacios de nombres `C_*` (`C_QuestLog`, `C_Reputation`, `C_AddOns`...). Si una función no se puede verificar, dejar un `-- TODO(verificar-api):` y aislarla en `Game/PlayerState.lua`.

## Fuente de datos de misiones
El cliente **no expone** los prerrequisitos de una misión vía API. Hace falta una base de datos.

Estrategia actual: **adaptador sobre la librería QuestieDB** (`Data/QuestieDBProvider.lua`, `## Dependencies: QuestieDB`: dependencia OBLIGATORIA).
- QuestieDB es un addon independiente de Questie (la base de datos que Questie consume), con datos de Forever y una **API pública para otros addons**: https://github.com/Questie/QuestieDB/blob/master/docs/api.md . Tipos/campos: `src/types/Quest.t.lua` de ese repo.
- Acceso: global `LibQuestieDB` (`LibQuestieDB.Quest.GetAll(id, {campos})`, `.GetAllIds()`, `.name(id)`, `.questLevel(id)`). Los datos se pueden consultar en cuanto QuestieDB carga (no hay espera asíncrona). El idioma lo detecta QuestieDB con `GetLocale()`: **no** llamar a `l10n.SetLocale` (es estado global compartido con Questie).
- Requiere `LibQuestieDB.RequireContract(3)` (para `Enum.raceMaskById`). Si falla, el proveedor no se activa y se avisa una vez.
- Campos usados (verificados en `Quest.t.lua`): `name`, `questLevel`, `requiredLevel`, `requiredRaces`, `requiredClasses`, `preQuestGroup` (TODAS), `preQuestSingle` (UNA), `exclusiveTo`, `requiredSkill` `{skillId, valor}`, `requiredMinRep` / `requiredMaxRep` `{factionId, valor}`, `breadcrumbForQuestId`, `startedBy` `{[1]=npcIds, [2]=objectIds, [3]=itemIds}` (siempre tabla), `zoneOrSort` (>0 AreaId de zona/mazmorra/banda; <0 categoría, sin enum público), `reputationReward`.
- Ficha (`GetQuestDetails`, solo al abrirla): `objectivesText` (localizado) y `objectives` posicional
  (`src/types/General.t.lua`): `[1]` criaturas `{npcId, texto?, icono}`, `[2]` objetos, `[3]` ítems, `[4]` reputación
  `{factionId, valor}`, `[5]` créditos `{npcIds[], npcId, texto?, icono}`, `[6]` hechizos `{spellId, texto?, itemId}`;
  `triggerEnd` `{texto, spawns}`, `finishedBy` `{[1]=npcIds, [2]=objectIds}` (quién la recoge). **No hay cantidad
  requerida** (sale en el texto o en el registro). Quién suelta un objeto: `Item.GetAll(id, {"npcDrops","objectDrops"})`.
- Iconos de objetos: `C_Item.GetItemInfoInstant(id)` (5.º valor; no consulta al servidor).
- Recompensas de dinero/XP/objetos: del juego (`PlayerState.GetQuestRewards`, tras `C_QuestLog.RequestLoadQuestByID`).
  Comprobado en Forever con misiones FUERA del registro: XP y dinero sí (la wiki dice que el dinero da 0: en Forever
  no), `GetNumQuestLogRewards` también, pero para muchas misiones fuera del registro da 0 objetos (89053).
  Plan B: índice inverso misión → objetos con `LibQuestieDB.Item.GetAllIds()` + `Item.questRewards(id)`, construido
  por tramos de 2000 objetos por frame (`RewardIndexStep`, `ns:EnsureRewardIndex`); no distingue fijos de "elige uno"
  y en Forever está incompleto (89053 da 3 objetos y QuestieDB solo conoce 1).
- La API pública de QuestieDB NO tiene recompensas de objetos, dinero ni XP, ni etiqueta élite/mazmorra/banda (`questFlags` tiene bits internos RAID/EPIC sin contrato público: no usarlos).
- Búsqueda: `Quest.GetRaw(id, "name")` da el nombre base (inglés) — solo como alias de búsqueda, nunca para mostrar. `LibQuestieDB.Enum.zoneIDs` (`BLACKROCK_DEPTHS = 1584`…) da nombres en inglés de zonas, mazmorras y bandas (incluidas las de Forever). Clases: `GetClassInfo` (nombre local + token en inglés).
- NPC/objetos/ítems: `LibQuestieDB.Npc.GetAll(id, {name, subName, zoneID, spawns})`, `.Object` (sin subName), `.Item.name(id)`. `spawns` = `{[AreaId] = {{x, y[, fase]}, ...}}`; las zonas son **AreaId** (no UiMapID): el nombre se saca con `C_Map.GetAreaInfo` (`PlayerState.GetZoneName`; comprobado en el juego). Coordenadas 0–100 (comprobado). No hay conversor público AreaId → UiMapID.
- Semántica de nulos de QuestieDB: número ausente → `0` (nunca nil), tabla vacía → nil, par `{0,0}` → nil, ID desconocido → nil. El adaptador convierte los `0` en nil.
- **Razas**: la máscara de QuestieDB pasa de 32 bits (Skyborne 95 = bit 32, 96 = bit 33). Nunca usar `bit.band` ni suponer bit = raceId − 1: el adaptador la convierte en un conjunto `{[raceId]=true}` con `Enum.raceMaskById`.
- Licencia del addon: **GPL-3.0** (`LICENSE`). Aun así, **no se incluye ni se copia ningún dato de QuestieDB/Questie** en este repo ni en el zip del addon; solo se leen en tiempo de ejecución. QuestieDB va como dependencia obligatoria en CurseForge (`.pkgmeta`: `required-dependencies` → `questiedb`).

Fallback: `Data/StaticQuests.lua` — base de datos propia para corregir o añadir misiones que falten. Solo datos escritos por nosotros, verificados en el juego (no copiados de otras bases de datos). Está **vacía** (el proveedor "Static" no se activa).
Las 4 misiones de EJEMPLO ficticias (IDs 900001+) que usan los tests están en `tests/fixtures/static_quests.lua`: el mock las mete en `ns.StaticQuests` al cargar el addon.

Todo proveedor implementa la misma interfaz (ver `Data/Provider.lua`; son opcionales `GetNpc`, `GetObject`, `GetItemName`, `GetZoneAliases`, `GetQuestDetails`, `GetItemSources`, `RewardIndexStep`/`GetQuestRewardItems`, y `GetAllQuestIds`/`GetQuestPrereqs` —solo las previas, sin cachear la misión— para el índice de misiones siguientes; `ForEachQuest` pasa `info = {zoneId, classes, races, altName}` para la búsqueda). La lógica nunca habla con QuestieDB directamente.

## Arquitectura
```
(raíz del repo)              ← el addon ES la raíz (el empaquetador lo espera así); scripts/link-addon la enlaza
  QuestPrereq.toc              al juego y .pkgmeta deja fuera del zip tests/, docs/, scripts/, art/ y CLAUDE.md
  LICENSE                    ← GPL-3.0
  .pkgmeta                   ← empaquetado (BigWigs packager); publicación: .github/workflows/release.yml,
                               guía en docs/PUBLICAR.md
  Core.lua                   ← namespace, eventos, slash commands (/qp, /questprereq)
  Locales/                   ← enUS (base) + esES: cada uno rellena ns.Translations[idioma]; ns:ApplyLanguage
                               (en ADDON_LOADED) copia a ns.L el inglés y encima el idioma elegido
                               (QuestPrereqDB.language: "auto" = el del juego, inglés si no es español).
                               ns.locale = idioma del CLIENTE (datos del juego/QuestieDB); ns.language = el de
                               los textos. Clave nueva: en los DOS ficheros (hay test que lo comprueba)
  Data/Overrides.lua         ← correcciones propias (razas, nombres) aplicadas sobre cualquier proveedor
  Data/Provider.lua          ← interfaz + registro de proveedores (prioridad)
  Data/QuestieDBProvider.lua ← adaptador sobre la librería QuestieDB
  Data/StaticProvider.lua    ← proveedor con datos propios
  Data/StaticQuests.lua
  Game/PlayerState.lua       ← ÚNICO sitio que llama a la API del juego para el personaje
  Logic/Search.lua           ← nombre → IDs (normaliza acentos/mayúsculas, coincidencia parcial); también por
                               zona, clase y PNJ que da o recoge la misión (info.starterNpcs/enderNpcs del
                               índice + resolver.NpcName; m.viaKind → "Nombre (la da)" en ns:Find) y por objeto
                               (recompensa, lo pide o la empieza: GetItemSearchList, del mismo recorrido por
                               tramos que el índice de recompensas, RewardIndexStep; resolver.ItemEntries) y
                               los objetos de la propia misión (info.itemIds: objetivos, el que da y los que pide;
                               Item.relatedQuests de QuestieDB está incompleto; resolver.ItemName)
  Logic/Requirements.lua     ← evalúa requisitos (PURO, sin API de WoW → testeable)
  Logic/Plan.lua             ← "¿Qué me falta?": orden sugerido, bloqueos, agrupar por zona y pasos
                               conservados del seguimiento (opts.keep) (PURO)
  Logic/Starters.lua         ← quién da cada misión, zona y coordenadas (PURO)
  Logic/Waypoint.lua         ← AreaId → UiMapID por nombre de zona y destino del waypoint (PURO; docs/TomTom.md)
  Logic/Chains.lua           ← agrupa los resultados de búsqueda por cadena: la final arriba, sus previas
                               (a cualquier distancia, y breadcrumbs) debajo con sangría (PURO)
  Logic/Tracking.lua         ← seguimiento de varias misiones: estado guardado, avisos y lo que pinta el panel (PURO)
  Logic/Followers.lua        ← misiones que van DESPUÉS (índice inverso de previas, por tramos) y finales de la
                               cadena; el Árbol dibuja la cadena entera con una raíz virtual (ns:TreeChain) (PURO)
  UI/Theme.lua               ← tema "oscuro moderno": Theme.ui (paleta de la ventana, un acento dorado),
                               Theme.status (colores por estado), componentes Theme.Flat / Theme.Button
                               ("primary"|"secondary"|"ghost") / Theme.Input / Theme.DrawCross / Theme.DrawCheck.
                               Ficha y panel lateral también en oscuro (Theme.colors, Theme.FONTS = GameFont*)
  UI/Output.lua              ← result → filas (ToRows) / líneas / tooltip / ficha (DetailRows) (puro) + salida a chat
  UI/MainFrame.lua           ← ventana de dos paneles: buscador + resultados (en bloques por cadena, con líneas
                               acodadas) | misión con pestañas Ficha / Requisitos / ¿Qué falta? / Árbol
                               (clic en un paso de ¿Qué falta? → su Ficha; clic en la lista de la izquierda →
                               siempre el Árbol; "<" vuelve a la pestaña de antes).
                               Árbol: cadena ENTERA de la misión abierta (view.treeAnchor); clic en una caja → la
                               selecciona sin rehacer el árbol (SelectInTree); clic derecho → su ficha en un
                               panel lateral; se mueve sin límites (view.panX/panY) y "C" lo centra.
                               Requisitos, ¿Qué falta? y Ficha: botones de Wowhead y waypoint por fila.
                               Buscador: filtros rápidos (Output.FilterMatches, db.listFilter) y flechas
                               (MoveCursor; Enter abre la elegida). Sin misión: pantalla de inicio
                               (Output.HomeRows: seguidas + db.recent); "<" sin anterior vuelve a ella
  UI/TreeLayout.lua          ← disposición del diagrama de previas (PURO; Sugiyama simplificado: filas por camino
                               más largo, puntos intermedios, baricentro, alternativas imposibles ocultas,
                               variantes con el mismo nombre agrupadas en una caja "(xN)"; raíz virtual que une
                               los finales de la cadena entera y no se dibuja; opts.targetId = la elegida);
                               TreeLayout.Route: líneas en codo en píxeles (tramo horizontal compartido por
                               caja de llegada, carriles si se solapan); TreeLayout.PathEdges: camino
                               (previas y siguientes) de la caja elegida, que la ventana pinta en el acento
  UI/Tracker.lua             ← panel de seguimiento en pantalla (líneas de Output.TrackerLines), con el tema
  UI/Tooltip.lua             ← resumen de requisitos al pinchar un enlace de misión del chat
  UI/QuestLogButton.lua      ← botón "Cadena" junto a "Volver" en los detalles del registro de misiones del juego
                               y entre "Aceptar" y "Rechazar" en la ventana del PNJ (QuestFrameDetailPanel, GetQuestID)
                               (QuestMapFrame.DetailsFrame.BackFrame.BackButton, sin tocar nada de Blizzard): tooltip
                               con el paso de la cadena (Plan.Build opts.withDone + Output.ChainTip) y clic → Árbol
  UI/Options.lua             ← página en Opciones → AddOns (Settings API, con pcall; casillas y deslizadores, sin
                               desplegables): idioma (deslizador 1–3, `choices`), TomTom/chincheta, escala de la ventana, escala y opacidad del panel
                               de seguimiento, tamaño de letra (Theme.FontDelta; Options.Clamp recorta los
                               valores guardados); las mismas opciones
                               en un menú propio del engranaje de la ventana (Options.CreateMenu). Toda opción
                               nueva va en DEFS y se cambia con Options.Set (así se sincronizan los dos)
  UI/MinimapButton.lua       ← botón propio en el minimapa (sin LibDBIcon); geometría pura testeada
  Media/icon.tga             ← icono propio (lista de addons); icon-round.tga, el del minimapa. Se generan desde
                               art/icon-source.png con scripts/convert-icon.py (Pillow)
tests/
  helpers.lua                ← carga módulos sueltos, proveedor y jugador falsos
  fixtures/static_quests.lua ← misiones de ejemplo ficticias para los tests de carga
  mocks/wow.lua              ← mock de la API de WoW para cargar el addon ENTERO según el .toc
  spec/*_spec.lua            ← tests (busted)
art/icon-source.png          ← imagen original del icono (fuera del zip)
scripts/                     ← enlazar el addon a la carpeta del juego; convert-icon.py (Pillow) crea los iconos de Media/
```

Principios:
1. `Logic/` es **Lua puro**: recibe un `quest` (tabla normalizada) y un `player` (tabla con funciones) → devuelve resultados. Así se testea sin el juego.
2. Todos los accesos a la API de WoW pasan por `Game/PlayerState.lua` o `UI/`.
3. Namespace: cada fichero empieza con `local ADDON_NAME, ns = ...`. **Cero globales** salvo `QuestPrereqDB` (SavedVariables) y los `SLASH_*`.
4. Formato de quest normalizado (lo que devuelven los proveedores):
```lua
{
  id = 123, name = "Nombre", level = 10, minLevel = 8,
  races = nil|{[raceId]=true},  -- conjunto de IDs de raza (NO máscara: cada proveedor traduce la suya)
  classes = nil|bitmask,        -- bit classId - 1
  faction = nil|"Alliance"|"Horde",
  preAll = {ids} | nil,  -- todas obligatorias
  preAny = {ids} | nil,  -- basta una
  exclusiveTo = {ids} | nil,
  skill = {id=, value=} | nil,
  repMin = {factionId=, value=} | nil, repMax = {factionId=, value=} | nil,
  breadcrumbOf = id | nil,
  zone = AreaId | nil,          -- zona/mazmorra/banda de la misión (zoneOrSort > 0)
  repRewards = { {factionId=, value=}, ... } | nil,  -- recompensas de reputación (única recompensa pública)
  starters = { npcs = {ids}|nil, objects = {ids}|nil, items = {ids}|nil } | nil,  -- quién da la misión
  source = "QuestieDB"|"Static",
}
```

## Convenciones de código
- Lua 5.1 (el WoW usa 5.1 + extensiones). Nada de `goto`, `//`, `<const>`, operadores bit nativos → usar `bit.band` (disponible en WoW; en tests hay polyfill).
- 4 espacios, `local` siempre, nombres en inglés en el código; textos visibles SOLO vía `ns.L["..."]`.
- Comentarios y docs pueden ir en español.
- Proteger la recursión de cadenas con un set `visited` (hay ciclos en las bases de datos).
- **El árbol de previas (`Requirements.BuildChain`) comparte nodos**: cada misión se construye una vez y el mismo
  nodo cuelga de todos sus padres. Cualquier recorrido nuevo debe llevar memo/`seen` por nodo o por ID; recorrer
  cada camino por separado es exponencial y cuelga el juego en cadenas como "Mea Culpa, Lord Valthalak"
  (test de regresión en `tests/spec/performance_spec.lua`). `Provider.GetActive():GetQuest` ya tiene caché.
- Nada de `print` suelto: usar `ns:Print()` / `ns:Debug()`.
- **Trampa de Lua con estados triples**: `cond and false or nil` devuelve `nil`, no `false`. Usar `ifKnown()` o un `if` explícito.
- **Listas que pueden contener `nil`** (estados desconocidos): guardar el tamaño en `.n` e iterar con `for i = 1, t.n`; `ipairs` y `#` se paran en el primer `nil`.
- Si se añade una función de la API de WoW, añadirla también a `read_globals` en `.luacheckrc` y a `tests/mocks/wow.lua`.
- **Trampa del mock**: en `tests/mocks/wow.lua` un campo que no existe en un marco devuelve una función vacía
  (metatabla). Guardar datos propios en un marco con `false` en vez de `nil` (`b.wayPoint = ... or false`): si no,
  `if b.campo` es cierto en los tests aunque no lo sea en el juego.
- **Tamaño de letra**: todo texto nuevo de la ventana con `newText` (MainFrame) o `Theme.SetFont`; si se pone a mano
  con `SetFont`, sumarle `Theme.FontDelta()` o no seguirá la opción.
- **Tema**: colores, fuentes y texturas de la ventana salen de `UI/Theme.lua` (`Theme.ui`, `Theme.status`,
  `Theme.colors`, `Theme.AtlasOr`, `Theme.SetFont`). Botones y cajas de texto nuevos: `Theme.Button` y
  `Theme.Input` (nada de `UIPanelButtonTemplate` / `InputBoxTemplate`). Atlas y fuentes del juego siempre con
  respaldo (`HasAtlas` / `_G[fuente]`).
  Texto sin sombra (`SetShadowOffset(0,0)`) en las zonas planas. Estado de una misión: franja de color
  (`Theme.status[...].border`) + icono, no el fondo entero teñido.

## Comandos
```bash
luacheck .                          # lint (config en .luacheckrc)
busted                              # tests (config en .busted)
./scripts/link-addon.sh "<ruta a World of Warcraft>"     # macOS/Linux
powershell -ExecutionPolicy Bypass -File scripts\link-addon.ps1 -WowPath "C:\...\World of Warcraft"   # Windows
```
Waypoints: no hay API AreaId → UiMapID; en Forever el nombre de la zona (`C_Map.GetAreaInfo`) es igual al de su
mapa, así que `PlayerState.GetAllMaps` prueba `C_Map.GetMapInfo(1..5000)` una vez por sesión (hay mapas fuera de
Azeroth 947, p.ej. Isla de Zephras 2665) y `Logic/Waypoint.lua` los indexa por nombre. Con TomTom
(`## OptionalDeps`, "All Rights Reserved": solo se usa si está instalado) `TomTom:AddWaypoint(uiMapID, x 0–1, y 0–1, opts)`;
si no, o si el usuario lo elige (`QuestPrereqDB.useTomTom = false`: casilla en las opciones o `/qp waymode`),
la chincheta del juego (`C_Map.SetUserWaypoint`). `ns:UseTomTom()` dice cuál se usa. Nunca en combate. Botones por fila: `ns:WaypointForLink`
(NPC/objeto → donde está; ítem → quien lo suelta; misión → quien la da). Detalles en `docs/TomTom.md`.

Árbol con la cadena entera: el índice de misiones siguientes (`ns:EnsureFollowerIndex`, `Logic/Followers.lua`) se
construye por tramos la primera vez que se abre un árbol y, al terminar, el árbol abierto se rehace solo
(`MainFrame:OnFollowersReady`). Si la cadena hacia delante pasa de 60 misiones u 8 finales, solo las previas.

Seguimiento: `QuestPrereqDB.tracking["Nombre-Reino"] = { list = { {questId, keep, ready}, ... } }` (varias misiones,
máx. 5; por personaje dentro del único global). Lógica en `Logic/Tracking.lua`; `Core.lua` (`ns:CheckTracking`) solo
avisa en el chat de "ya puedes aceptarla", completada e imposible; el resto se ve en el panel `UI/Tracker.lua`
(`QuestPrereqDB.tracker`: posición, plegado, oculto).

En el juego: `/reload` tras cambios (**si se añade un fichero nuevo al `.toc`, hay que reiniciar el cliente**: `/reload` no lo carga y el addon funciona a medias sin dar error — comprobado 2026-12-01); `/qp <nombre>` para buscar; `/qp plan|wowhead|track|way <nombre>`; `/qp untrack [nombre|ID]`; `/qp tracker` (panel); `/qp waymode [tomtom|juego]`; `/qp idioma [auto|en|es]` (pide `/reload`); `/qp opciones` (página del juego; el engranaje de la ventana abre un menú propio); `/qp mapcheck` (cobertura de mapas); `/qp all` muestra/oculta misiones de otra raza o clase; `/qp debug` activa trazas. Recomendado instalar **BugSack + BugGrabber** para ver errores Lua.

## Flujo de trabajo para Claude
1. Antes de tocar `Logic/`, escribir o actualizar el test en `tests/spec/`.
2. Ejecutar `luacheck` y `busted` antes de dar una tarea por terminada.
3. Nada de API de WoW sin verificar (ver regla de oro).
4. Si cambias el formato de quest normalizado, actualiza esta sección, los dos proveedores y los tests.
5. Ver `docs/ROADMAP.md` para el orden de trabajo y marcar lo completado.
