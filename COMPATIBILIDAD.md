# Qué puedes comprobar en tu Mac

Abre **Equipo** y espera dos lecturas. En una Mac con batería, comprueba también **Mac → Energía** con el cargador conectado y desconectado. Para consultar MHz, activa **Frecuencias estimadas**. El porcentaje de uso de la GPU se obtiene por separado.

## Estado de las pruebas

| Familia | Pruebas en el proyecto | Evidencia en hardware |
| --- | --- | --- |
| M1, M3 y M4 | Perfiles térmicos, grupos y lecturas ausentes | Pendiente para 2.2.0 |
| M2 | Sensores por grupo, estados de GPU y tabla de ocho frecuencias | Pulso 2.2.0 compilado y probado en un MacBook Pro con M2 Max y macOS 27. Mapa verificado de 4 núcleos de eficiencia y 8 de rendimiento. |
| M5 y M6 | Perfiles experimentales, variantes de dos y tres grupos, canales parciales | Pendiente |
| A18 Pro | Identificación y sensores simulados | Pendiente |
| Chip desconocido | Nombre genérico y datos de macOS cuando estén disponibles | Sin garantía para sensores opcionales |

En la prueba del M2 Max se obtuvieron lecturas de potencia, batería, memoria, CPU, GPU, dos ventiladores y las cuatro temperaturas. El diagnóstico identificó los mismos grupos de CPU antes y después de instalar la app. Se observaron estas frecuencias estimadas en la segunda lectura de cada prueba.

| Prueba en M2 Max | CPU de eficiencia | CPU de rendimiento | GPU |
| --- | ---: | ---: | ---: |
| Compilación temporal | 2223 MHz | 3248 MHz | 517 MHz |
| App instalada | 2064 MHz | 2735 MHz | 444 MHz |

Las estimaciones dependen de la actividad y requieren dos lecturas. La prueba confirma la recepción de datos en ese equipo. La precisión de los sensores y las frecuencias queda sin verificar de forma independiente.

Con la app instalada y el panel cerrado, la CPU promedió el 0,18 % de un núcleo en 60 segundos. El RSS pasó de 46,4 a 43,1 MiB. El RSS incluye páginas compartidas y puede variar entre ejecuciones.

El reconocimiento del nombre de una familia y sus sufijos no certifica la existencia de cada combinación ni su compatibilidad. Las pruebas automatizadas usan entradas sintéticas y una muestra de tiempos de GPU de un M2 Max. Los sensores pueden variar entre equipos de la misma familia.

## Cómo compartir un diagnóstico

En **Equipo**, pulsa **Copiar diagnóstico de compatibilidad**. La app usa la última muestra disponible. Si las frecuencias están desactivadas o en reposo, los MHz aparecerán sin lectura. También puedes ejecutar dos muestras locales, con una consulta temporal de frecuencias, sin cambiar los ajustes.

~~~bash
./build/Pulso.app/Contents/MacOS/Pulso --compatibilidad
~~~

Desde la instalación en tu carpeta de usuario, usa `~/Applications/Pulso.app/Contents/MacOS/Pulso --compatibilidad`. En la fórmula de Homebrew de 2.2.0, usa `pulso --compatibilidad`.

El informe indica versión de Pulso, familia del chip, versión principal de macOS, grupos de CPU, cantidad de ventiladores con lectura y disponibilidad de métricas. Omite nombres de apps, procesos, rutas, números de serie, direcciones de red, identificadores de hardware y valores de consumo. La combinación de chip y sistema puede ser poco común. Revisa el texto antes de compartirlo. Para ayudar, puedes pegarlo en [Issues](https://github.com/silviobig96/Pulso/issues) con una descripción breve de la métrica que esperabas ver. El envío es manual.

## Criterios técnicos

- La identificación admite nombres completos predefinidos. Los grupos usan los niveles de rendimiento que declara macOS. Cuando hay un mapa completo de índices lógicos y tipos de núcleo, Pulso contrasta sus cantidades. Si faltan todos los identificadores, la asignación por orden es aproximada. Datos parciales o contradictorios ocultan los grupos. La CPU global se mide aparte.
- Pulso usa listas acotadas de claves de lectura del SMC y vuelve a intentar las ausentes tras una pausa. Prefiere TCMb y TCMz, salvo en el perfil experimental del M6, que intenta leer sensores individuales. Las listas de M5 y M6 son candidatas. Una lectura dentro del rango permitido no demuestra que represente el sensor esperado.
- Las tablas de frecuencia heredadas de CPU solo se consultan para M1–M4. Una GPU que anuncia OFF y P1–P15 con 8 o 13 frecuencias consecutivas solo se estima cuando todos los estados sin correspondencia permanecen inactivos y cada etiqueta coincide. Los MHz son una media de estados activos.
- La consulta de grupos, ventiladores y frecuencias se reserva a Equipo y al diagnóstico solicitado. Al cerrar el panel se mantiene el intervalo mínimo de 5 segundos. Para medir el coste real de la versión instalada, usa `bash Scripts/Medir.command 60` con el panel cerrado.

## Referencias

- [Apple, consulta de capacidades mediante sysctl](https://developer.apple.com/documentation/kernel/1387446-sysctlbyname/determining_system_capabilities).
- [Inventario comunitario de claves SMC](https://github.com/sebhildebrandt/macos-smc/blob/main/docs/smc-keys.md).
- [Observaciones de sensores en un Mac mini con M6](https://github.com/HDZucht/Mac-mini-M6-fan-control-LLM/blob/main/README.md).
- [Lecturas comunitarias de un equipo con A18 Pro](https://github.com/exelban/stats/issues/3625).
