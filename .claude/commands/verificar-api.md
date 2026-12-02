---
description: Verifica en warcraft.wiki.gg las funciones de la API de WoW usadas en el código
argument-hint: [fichero opcional]
---
1. Busca en los `.lua` del addon (raíz del repo, sin `tests/`; o en `$ARGUMENTS` si se indica) todas las llamadas a la API de WoW: funciones globales que no estén definidas en el addon y los espacios `C_*`.
2. Para cada una, consulta `https://warcraft.wiki.gg/wiki/API_<Nombre>` (para `C_X.Y` la página es `API_C_X.Y`).
3. Comprueba que existe en mainline (WoW Forever usa la API mainline, Interface 16001), la firma y los valores de retorno.
4. Devuelve una tabla: función | fichero:línea | estado (OK / deprecada / no existe / dudosa) | nota.
5. Corrige los usos incorrectos y elimina los `TODO(verificar-api)` que queden resueltos.
