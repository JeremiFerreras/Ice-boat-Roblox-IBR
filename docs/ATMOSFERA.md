# Aspecto visual (luz, cielo y sensación de velocidad)

Estilo: **sutil y frío**, igual para todos los jugadores (sin niveles de calidad). Roblox no permite shaders
propios (GLSL/HLSL), así que el aspecto sale de la iluminación, la atmósfera, la corrección de color y
efectos baratos de interfaz y partículas.

## Piezas

| Archivo | Qué hace |
|---|---|
| `src/Lighting/instance.json` | `Technology = ShadowMap` (3): sombras de sol más "de juego" y más baratas que `Future` (4). Esa propiedad no se puede cambiar desde un script. |
| `Shared/Atmosphere` | **Los valores**: vistas Día y Atardecer, ciclo y `BlendStep`. Sin servicios de Roblox. |
| `StarterPlayerScripts/AtmosphereClient` | Aplica la vista según la hora del servidor (`GetServerTimeNow`): no se replica nada. Sin bloom ni rayos de sol. |
| `Shared/SpeedFeel` + `SpeedFeelClient` | Viñeteado de bordes (cuatro marcos con degradado) que crece con la velocidad, máx. 40 % de opacidad. El campo de visión ya lo abre `BoatClient`. |
| `StarterPlayerScripts/BoatEffects` | Marcas de derrape: cintas planas que se quedan 2,2 s en el hielo y se desvanecen. |
| `BoatBuilder` | `SpotLight` apagado en cada bote (etiqueta `BoatLight`); `AtmosphereClient` lo enciende al atardecer. |
| `TrackBuilder` | `Reflectance = 0.06` en el hielo (reflejo suave). |

## Ajustar

- **Colores, brillo, niebla, contraste:** `DAY` y `SUNSET` en `Shared/Atmosphere`. Los dos deben tener los mismos
  campos y todos numéricos (una prueba lo comprueba). Colores `{ r, g, b }` de 0 a 255.
- **Duración del ciclo:** `Atmosphere.CycleSeconds` (480 s: día, atardecer y vuelta al día).
- **Más o menos viñeteado:** `SpeedFeel.MaxAlpha`, `SpeedStart` y `SpeedFull`.
- **Marcas de derrape:** `MARK_SECONDS` y los umbrales `SLIDE_ON` / `SLIDE_OFF` en `BoatEffects`.
- **Volver a `Future`:** cambiar el token `Technology` de `src/Lighting/instance.json` de `3` a `4` (da reflejos y luces
  locales con sombras, pero es más claro y más pesado).

## Rendimiento

- Una sola cuenta por fotograma (`cos`); las propiedades solo se reescriben cada `BlendStep` de mezcla.
- Sin bloom, rayos de sol ni desenfoque de profundidad (los efectos de pantalla más caros).
- El viñeteado solo escribe una propiedad por marco y solo si cambió.
- Marcas y faros se calculan en el cliente; los faros no proyectan sombras.

## Pendiente de ver en Studio

Los valores iniciales están elegidos sin ver el resultado: hay que mirarlos en el juego (PC y móvil) y afinarlos.
