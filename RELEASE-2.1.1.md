## Pulso 2.1.1

Corrige la estimación de MHz de la GPU cuando macOS enumera 15 estados y la tabla del equipo contiene 8 frecuencias, como ocurre en algunas Mac con M2 Max.

En **Equipo → Frecuencias estimadas**, Pulso calcula la media durante la actividad. Conserva los índices de los estados sin uso. Si hay actividad fuera de la tabla, las etiquetas son incompatibles o la GPU permanece en reposo, aparece una raya. El porcentaje de uso de la GPU se mide por separado.

La opción sigue desactivada por defecto y usa el mismo intervalo de muestreo. [Instalación y actualización](https://github.com/silviobig96/Pulso/blob/main/README.md).

## English

Fixes the estimated GPU clock when macOS lists 15 performance states and the device reports 8 frequencies, as observed on the M2 Max.

In **Equipo → Frecuencias estimadas**, Pulso reports the time-weighted average clock while the GPU is active. Unused states keep their original indices. Activity outside the table, incompatible labels or an idle GPU produce a dash. GPU utilization is measured separately.

Clock sampling remains opt-in with the same polling interval. [Installation and updates](https://github.com/silviobig96/Pulso/blob/main/README.en.md).
