## Pulso 2.2.0

**Equipo** identifica el chip y adapta los grupos de CPU a los datos de macOS. Pulso omite los ventiladores y las métricas de batería cuando el equipo carece de esas lecturas. Conserva tus preferencias de la barra de menús si un sensor deja de responder.

Se añaden perfiles de temperatura por familia y una comprobación de las tablas de GPU con trece entradas. El diagnóstico opcional puede copiarse desde **Equipo** o consultarse con `--compatibilidad`. Nada se envía automáticamente.

En un MacBook Pro con M2 Max y macOS 27, Pulso identificó los 4 núcleos de eficiencia y los 8 de rendimiento. En una prueba de 60 segundos con el panel cerrado promedió el 0,18 % de un núcleo y terminó con 43,1 MiB de memoria residente.

Las pruebas simuladas cubren M1 a M6 y A18 Pro. La disponibilidad de sensores y frecuencias depende del equipo.

[Instalación y actualización](https://github.com/silviobig96/Pulso/blob/v2.2.0/README.md) · [Cobertura y límites](https://github.com/silviobig96/Pulso/blob/v2.2.0/COMPATIBILIDAD.md)

## English

The device panel adapts CPU groups to macOS, hides unavailable fan and battery readings, and preserves menu bar preferences. This version adds family-specific temperature profiles and checks for 13-entry GPU clock tables.

Use **Equipo → Copiar diagnóstico de compatibilidad** or `--compatibilidad` to review a local report. Sharing is manual.

On a MacBook Pro with M2 Max running macOS 27, Pulso detected 4 efficiency and 8 performance cores. In a single 60-second test with the panel closed, Pulso averaged 0.18% of one core and ended at 43.1 MiB RSS.

Simulated coverage includes M1 through M6 and A18 Pro. Sensor and frequency availability varies by Mac.

[Installation and updates](https://github.com/silviobig96/Pulso/blob/v2.2.0/README.en.md)
