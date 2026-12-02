# Publicar QuestPrereq (CurseForge, Wago y GitHub)

La publicación la hace sola la GitHub Action `.github/workflows/release.yml` al subir una etiqueta `v*`:
pasa luacheck y los tests, empaqueta el addon con el **BigWigs packager** (según `.pkgmeta`) y lo sube a
GitHub Releases y, si están configurados, a CurseForge y Wago. Una plataforma sin su ID en el `.toc` o sin su
secreto se omite (no falla).

## 1. Una sola vez

### Repositorio de GitHub
1. Crear el repositorio en GitHub (hecho: https://github.com/Chaemerok/QuestPrereq) y subir `main` (`git remote add origin <url>` y `git push -u origin main`).
2. *Settings → Actions → General → Workflow permissions*: **Read and write permissions** (la Action crea la
   release; sin esto falla con "Resource not accessible by integration").

### CurseForge
1. Crear el proyecto en https://authors.curseforge.com (hecho: Project ID 1847638; juego World of Warcraft, categoría Quests,
   licencia GPL-3.0). Al crearlo da un **Project ID** (número).
2. Añadir al `.toc` (donde está el comentario): `## X-Curse-Project-ID: <número>`.
3. Crear un token en https://legacy.curseforge.com/account/api-tokens y guardarlo en GitHub como secreto
   `CF_API_KEY` (*Settings → Secrets and variables → Actions → New repository secret*).
4. Comprobar que los slugs de `.pkgmeta` son los de CurseForge: QuestieDB (`questiedb`) y TomTom (`tomtom`).
   El slug es la última parte de la URL del proyecto (`curseforge.com/wow/addons/<slug>`).

### Wago
1. Crear el proyecto en https://addons.wago.io (*Developer dashboard*). Da un **ID** (letras y números).
2. Añadir al `.toc`: `## X-Wago-ID: <id>`.
3. Crear un token en el panel de Wago y guardarlo como secreto `WAGO_API_TOKEN`.

## 2. Cada versión
1. Probar en el juego y tener `main` con los tests en verde.
2. Etiquetar y subir la etiqueta:
   ```powershell
   git tag v1.0.0
   git push origin v1.0.0
   ```
   - `v1.0.0` → release estable. `v1.0.0-beta1` → beta. `v1.0.0-alpha1` → alpha (así lo deduce el empaquetador).
   - El número de versión del `.toc` (`@project-version@`) se rellena con la etiqueta; sin empaquetar, el addon
     dice "dev".
   - El changelog se genera de los commits desde la etiqueta anterior.
3. Mirar la Action en la pestaña *Actions* de GitHub y la release en *Releases*.

## Qué va en el zip
Los ficheros del addon (`*.lua`, `Locales/`, `Media/`, `QuestPrereq.toc`), `LICENSE` y `README.md`. Fuera
(`.pkgmeta`): `tests/`, `docs/`, `scripts/`, `art/`, `CLAUDE.md` y todo lo que empieza por punto.
Ningún dato de QuestieDB: se lee en tiempo de ejecución (QuestieDB es dependencia obligatoria).
