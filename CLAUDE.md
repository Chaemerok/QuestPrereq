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
- Forever añade contenido nuevo (raza Skyborne, Zephras Isle, Mount Hyjal, Riverglades, Shen'dralas...). Los IDs de raza/misión nuevos **no son los de Classic**: no asumir, verificar.

### Regla de oro sobre la API
Antes de usar cualquier función de la API de WoW, **verificarla en https://warcraft.wiki.gg** (buscar `API_<Nombre>`) y comprobar que existe en mainline. No inventar funciones. Preferir los espacios de nombres `C_*` (`C_QuestLog`, `C_Reputation`, `C_AddOns`...). Si una función no se puede verificar, dejar un `-- TODO(verificar-api):` y aislarla en `Game/PlayerState.lua`.

## Fuente de datos de misiones
El cliente **no expone** los prerrequisitos de una misión vía API. Hace falta una base de datos.

Estrategia actual (MVP): **adaptador sobre Questie** (dependencia opcional, `## OptionalDeps: Questie`).
- Questie tiene build para Forever (`QuestieDB_Forever.toc`) con datos de Forever.
- Acceso: módulo `QuestieDB` vía `QuestieLoader:ImportModule("QuestieDB")` y API pública `Questie.API` (`isReady`, `RegisterOnReady`). Docs: https://github.com/Questie/Questie/tree/master/Public
- Campos de Questie relevantes (VERIFICAR nombres exactos en el código fuente de Questie antes de depender de ellos): `name`, `requiredLevel`, `questLevel`, `requiredRaces` (bitmask), `requiredClasses` (bitmask), `preQuestSingle` (basta con UNA), `preQuestGroup` (hacen falta TODAS), `exclusiveTo`, `requiredSkill` `{skillId, valor}`, `requiredMinRep` / `requiredMaxRep` `{factionId, valor}`, `breadcrumbForQuestId`, `nextQuestInChain`.
- Licencia: Questie es GPL-3.0. Leer datos en tiempo de ejecución está bien; **no copiar su base de datos dentro de este repo** sin decidir antes la licencia del proyecto.

Fallback: `Data/StaticQuests.lua` — base de datos propia, pequeña, para pruebas y misiones que falten.
Ahora contiene 4 misiones de EJEMPLO ficticias (IDs 900001+) que usan los tests de carga; sustituirlas por datos reales antes de publicar.

Todo proveedor implementa la misma interfaz (ver `Data/Provider.lua`). La lógica nunca habla con Questie directamente.

## Arquitectura
```
QuestPrereq/                 ← carpeta del addon (la que se copia al juego)
  QuestPrereq.toc
  Core.lua                   ← namespace, eventos, slash commands (/qp, /questprereq)
  Locales/                   ← enUS (base) + esES
  Data/Provider.lua          ← interfaz + registro de proveedores (prioridad)
  Data/QuestieProvider.lua   ← adaptador Questie
  Data/StaticProvider.lua    ← proveedor con datos propios
  Data/StaticQuests.lua
  Game/PlayerState.lua       ← ÚNICO sitio que llama a la API del juego para el personaje
  Logic/Search.lua           ← nombre → IDs (normaliza acentos/mayúsculas, coincidencia parcial)
  Logic/Requirements.lua     ← evalúa requisitos (PURO, sin API de WoW → testeable)
  UI/Output.lua              ← result → líneas de texto (puro, testeable) + salida a chat
  UI/MainFrame.lua           ← ventana: buscador + resultado
tests/
  helpers.lua                ← carga módulos sueltos, proveedor y jugador falsos
  mocks/wow.lua              ← mock de la API de WoW para cargar el addon ENTERO según el .toc
  spec/*_spec.lua            ← tests (busted)
scripts/                     ← enlazar el addon a la carpeta del juego
```

Principios:
1. `Logic/` es **Lua puro**: recibe un `quest` (tabla normalizada) y un `player` (tabla con funciones) → devuelve resultados. Así se testea sin el juego.
2. Todos los accesos a la API de WoW pasan por `Game/PlayerState.lua` o `UI/`.
3. Namespace: cada fichero empieza con `local ADDON_NAME, ns = ...`. **Cero globales** salvo `QuestPrereqDB` (SavedVariables) y los `SLASH_*`.
4. Formato de quest normalizado (lo que devuelven los proveedores):
```lua
{
  id = 123, name = "Nombre", level = 10, minLevel = 8,
  races = nil|bitmask, classes = nil|bitmask, faction = nil|"Alliance"|"Horde",
  preAll = {ids} | nil,  -- todas obligatorias
  preAny = {ids} | nil,  -- basta una
  exclusiveTo = {ids} | nil,
  skill = {id=, value=} | nil,
  repMin = {factionId=, value=} | nil, repMax = {factionId=, value=} | nil,
  breadcrumbOf = id | nil,
  source = "Questie"|"Static",
}
```

## Convenciones de código
- Lua 5.1 (el WoW usa 5.1 + extensiones). Nada de `goto`, `//`, `<const>`, operadores bit nativos → usar `bit.band` (disponible en WoW; en tests hay polyfill).
- 4 espacios, `local` siempre, nombres en inglés en el código; textos visibles SOLO vía `ns.L["..."]`.
- Comentarios y docs pueden ir en español.
- Proteger la recursión de cadenas con un set `visited` (hay ciclos en las bases de datos).
- Nada de `print` suelto: usar `ns:Print()` / `ns:Debug()`.
- **Trampa de Lua con estados triples**: `cond and false or nil` devuelve `nil`, no `false`. Usar `ifKnown()` o un `if` explícito.
- **Listas que pueden contener `nil`** (estados desconocidos): guardar el tamaño en `.n` e iterar con `for i = 1, t.n`; `ipairs` y `#` se paran en el primer `nil`.
- Si se añade una función de la API de WoW, añadirla también a `read_globals` en `.luacheckrc` y a `tests/mocks/wow.lua`.

## Comandos
```bash
luacheck QuestPrereq tests          # lint (config en .luacheckrc)
busted                              # tests (config en .busted)
./scripts/link-addon.sh "<ruta a World of Warcraft>"     # macOS/Linux
pwsh scripts/link-addon.ps1 -WowPath "C:\...\World of Warcraft"   # Windows
```
En el juego: `/reload` tras cambios; `/qp <nombre>` para buscar; `/qp debug` activa trazas. Recomendado instalar **BugSack + BugGrabber** para ver errores Lua.

## Flujo de trabajo para Claude
1. Antes de tocar `Logic/`, escribir o actualizar el test en `tests/spec/`.
2. Ejecutar `luacheck` y `busted` antes de dar una tarea por terminada.
3. Nada de API de WoW sin verificar (ver regla de oro).
4. Si cambias el formato de quest normalizado, actualiza esta sección, los dos proveedores y los tests.
5. Ver `docs/ROADMAP.md` para el orden de trabajo y marcar lo completado.
