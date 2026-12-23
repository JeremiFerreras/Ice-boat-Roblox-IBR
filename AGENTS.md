# Guía de trabajo para personas y agentes de IA

Proyecto: **Ice Boat (IBR)**, juego de Roblox. Aún no tiene diseño definido; el repo ya trae el flujo
de trabajo (extraer, editar, probar, construir).

## Dónde está cada cosa

| Ruta | Contenido |
|---|---|
| `src/` | **Fuente de verdad.** Un directorio por instancia de Roblox: `instance.json` con sus propiedades y, si es un script, `init.luau` (ModuleScript), `init.server.luau` (Script) o `init.client.luau` (LocalScript). |
| `starter/IceBoat.rbxlx` | Lugar mínimo del que se extrajo `src/` por primera vez. Se puede sustituir por un lugar guardado desde Studio. |
| `tests/luau/` | Pruebas `run-*.luau` que se ejecutan con el CLI de Luau, sin Roblox. |
| `tools/place.py` | `export` / `build` / `verify` entre `.rbxlx` y `src/`. |
| `tools/rbxl-convert/` | Conversor `.rbxl` (binario) a `.rbxlx` (XML), en Rust. |
| `tools/seal.py` | Huellas SHA-256 de archivos que no deben cambiar sin querer. |
| `docs/inventory.json` | Lo genera `export`: instancias, clases y scripts. No editar a mano. |
| `build/` | Salida de `build`. Está en `.gitignore`. |

## Comandos

```bash
python3 tools/place.py build build/IceBoat.rbxlx   # reconstruir el lugar para abrirlo en Studio
python3 tools/place.py export <lugar.rbxlx> --clean # extraer un lugar de Studio sobre src/
python3 tools/place.py verify <lugar.rbxlx>         # export + build reproduce el original
python3 tools/seal.py                               # archivos sellados intactos
luau tests/luau/run-config-tests.luau               # una prueba (Luau CLI 0.748)
```

Un `.rbxl` binario se convierte antes: `cargo run --release --manifest-path tools/rbxl-convert/Cargo.toml -- in.rbxl out.rbxlx`,
o con el workflow **Convert .rbxl to .rbxlx** (lanzar a mano indicando la ruta del archivo en el repo).

## Flujo con Studio

1. Trabajar en Studio, guardar como `.rbxlx` (File → Save to File As) y ejecutar `export --clean`.
2. O editar `src/` (scripts y propiedades), ejecutar `build` y abrir el `.rbxlx` con File → Open from File.
3. Revisar `git status` y `git diff` antes de confirmar. `--clean` borra `src/` entero antes de extraer, así que
   no queda ninguna instancia eliminada en Studio.

## Reglas

- La lógica que se pueda probar (reglas, física, economía, red) va en módulos que **no** usen servicios
  de Roblox, para poder ejecutarlos con `luau` en `tests/luau/`. Los scripts que sí los usan quedan finos.
- Todo archivo `tests/luau/run-*.luau` lo ejecuta el workflow **Tests**; una prueba que falla debe usar `error(...)`.
- Z-fighting: `run-overlap-tests.luau` construye mapas, lobby y bote con un simulador de Roblox y falla si dos
  cajas de distinto aspecto tienen caras visibles en el mismo plano. Antes hay que ejecutar
  `python3 tools/gen_overlap_harness.py`. Las marcas sobre el hielo se crean con `flatMark`, una capa por tipo.
- Para congelar un módulo, añadir su ruta a `SEALED` en `tools/seal.py` y ejecutar `python3 tools/seal.py --reseal`.
- Estas pruebas no sustituyen a probar en Roblox Studio antes de publicar.
- Si un workflow falla por un nombre de instancia o ruta, revisar que `src/` y `place.py` coinciden con lo que
  espera el workflow (`build-place.yml` usa `build/IceBoat.rbxlx`).
