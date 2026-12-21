# Pulso 2.2 · Guía de uso

## Lo que consume Pulso

Un solo temporizador toma muestras cada 5 o 10 segundos con el panel cerrado y se cancela al dormir. Las vistas se crean al abrir y se liberan al cerrar el panel. El monitor no instala servicios. Las gráficas de la Mac tienen un límite de 15 minutos y 600 puntos.

- Apps enumera procesos al ver esa sección o si activas el seguimiento. Equipo consulta sensores adicionales aproximadamente cada cuatro segundos o más y se detiene al cambiar de sección.
- El seguimiento en segundo plano, las frecuencias, los avisos y el historial vienen apagados. Pulso no requiere una cuenta ni envía tus mediciones por internet.
- Para medir el monitor, inicia Pulso, cierra el panel y ejecuta **bash Scripts/Medir.command 60**. El script valida el formato antes de esperar, mide la diferencia de tiempo de CPU durante un minuto y toma dos muestras de memoria residente. Puedes ejecutar **bash Scripts/Medir.command --prueba** para comprobar los cálculos de inmediato con datos simulados. La meta es menos de 1 % de un núcleo y 50 MiB de RSS al final en reposo. Repite tres veces y compara con el seguimiento activo. RSS incluye páginas compartidas y puede diferir de la huella física.

## Apps

El primer muestreo muestra memoria. El segundo permite calcular tasas. Selecciona una fila para ver su gráfica. La curva ocupa el ancho disponible desde las primeras lecturas y el reloj indica el tiempo observado en minutos y segundos. La pestaña Δ 5 min muestra el progreso hasta que pueda comparar dos lecturas válidas de una misma app.

| Orden | Lectura |
| --- | --- |
| CPU | Tiempo de CPU dividido entre tiempo transcurrido y núcleos lógicos. En 12 núcleos, un núcleo ocupado representa aproximadamente 8,3 %. |
| RAM | Suma de las huellas físicas de los procesos. Puede incluir páginas compartidas. |
| Watts | Diferencia del contador de energía atribuido por el kernel entre muestras. Es parcial y puede faltar. |
| Δ 5 min | Cambio de watts desde la muestra de hace unos cinco minutos. La curva sigue mostrando potencia. |
| Vigilia | Procesos de esta cuenta con solicitudes activas para evitar el reposo de pantalla o sistema. |

Se consultan como máximo 4.096 procesos del usuario actual. Se agrupa por nombre de la primera app de la ruta o por nombre del ejecutable. Puede fusionar nombres iguales o separar servicios externos. Se mantienen hasta 64 puntos para 96 grupos prioritarios en memoria. Se liberan al salir de Apps si no hay seguimiento. Con seguimiento el intervalo fuera de Apps es de unos 15–20 segundos.

La suma de watts por aplicación no cubre pantalla, periféricos ni necesariamente GPU o toda la actividad del sistema. Se usa el contador ri_energy_nj si existe. Los intervalos sin contador válido, con PID reutilizado o tras el reposo se omiten. Si todos los contadores siguen a cero, se muestra una raya. El uso de GPU es global.

## Equipo

El disco usa las estadísticas de almacenamiento que publica IOKit. La red suma las interfaces en*, típicamente Wi-Fi y Ethernet. Cambiar interfaces o discos puede causar picos. Pulso consulta los grupos de CPU disponibles. En **Equipo** puedes copiar un informe local de [compatibilidad](COMPATIBILIDAD.md). La salud de batería compara capacidad nominal o bruta con la de diseño. Puede diferir de la cifra de macOS.

Las frecuencias experimentales usan IOReport y tablas de voltaje del propio equipo. Si son compatibles, se muestra la media de los estados activos solicitados en MHz. Puede diferir de la frecuencia efectiva con regulación térmica. Estas interfaces pueden cambiar.

En algunas Mac con M2 Max aparecen 15 estados de GPU y 8 frecuencias. A partir de 2.1.1, cuando el canal GPUPH presenta exactamente OFF seguido de P1 a P15 y la tabla tiene ocho entradas consecutivas, Pulso asocia P1 a P8 con esas entradas en orden. Calcula la media de los MHz ponderada por el tiempo de actividad y excluye el reposo. Si alguno de los estados P9 a P15 registra tiempo o falta una etiqueta, omite el intervalo. El uso de GPU se obtiene por separado.

Para probarlo, activa **Equipo → Frecuencias estimadas** y deja el panel abierto durante dos lecturas. En reposo puede ocultarse el valor en MHz. En una captura de dos segundos con actividad en P1 a P4, el cálculo dio unos 456 MHz. La cifra cambia con la tarea y es una estimación.

## Jornada y autonomía

Para estimar la autonomía de una batería externa, estación portátil o UPS, escribe la capacidad en Wh, la carga actual, la eficiencia estimada, los watts de otros equipos y las horas de trabajo. Sustituye los valores de ejemplo por los de tu fuente y pulsa **Iniciar jornada**. La proyección supone que esa fuente alimenta la Mac. Pulso no detecta la capacidad ni las recargas externas de forma automática.

La reserva inicial es capacidad por fracción de carga. Para calcular la demanda de la fuente, Pulso toma el mayor valor entre el consumo de la Mac y la potencia de entrada, suma el consumo de otros equipos y divide por la eficiencia. Se descuenta esa demanda con el tiempo y se proyecta según las medias recientes. Se excluyen reposo e intervalos perdidos. **Actualizar carga** sincroniza la reserva con el porcentaje escrito sin borrar la jornada. Hazlo después de una pausa, recarga o cambio de fuente. Terminar la jornada o salir reinicia la sesión.

Si activas avisos, un signo de exclamación en la barra permite leer el motivo al dejar el puntero encima. Se avisa de falta de reserva, media superior al presupuesto tras un minuto, subida de 5 W por app con suficientes datos, poco margen o descarga con fuente externa. Para avisos por app con el panel cerrado activa el seguimiento.

## Historial y privacidad

Pulso guarda los resúmenes diarios solo en esta Mac. Se agrupan segundos, Wh, pico de potencia y estadísticas térmicas de CPU. Se escribe cada cinco minutos y al dormir o cerrar normalmente. Un cierre forzado puede perder los minutos recientes. Al guardar se eliminan días anteriores a la ventana de 90 días. Desactivar conserva lo guardado.

Registrar nombres requiere activar historial, seguimiento de apps y guardar nombres. No se conservan rutas completas, argumentos, títulos de ventanas ni contenido de documentos. El CSV va a Descargas e incluye los nombres históricos si los guardaste. Revísalo antes de compartirlo.

Hoy, 7 días y 30 días comparan días de calendario locales con el periodo anterior del mismo tamaño. Hoy es parcial. Revisa las horas medidas. Para borrar el historial, cierra Pulso y mueve exclusivamente la carpeta `~/Library/Application Support/Pulso/Historial` a la papelera en Finder. Los CSV exportados son independientes.

## Diagnóstico en Mac

~~~bash
bash Tests/run.sh
bash Iniciar.command --solo-compilar
./build/Pulso.app/Contents/MacOS/Pulso --diagnostico
./build/Pulso.app/Contents/MacOS/Pulso --diagnostico --frecuencias
~~~

El diagnóstico toma dos muestras y muestra recuentos y métricas sin imprimir nombres de aplicaciones. La última opción prueba el acceso experimental a frecuencias.

## Elegir la barra

Abre Pulso desde Aplicaciones o Spotlight. Funciona en la barra de menús y permanece fuera del Dock. En **Ajustes** marca una o varias métricas. **Solo** selecciona una. Las flechas cambian el orden y **Restablecer** recupera la combinación inicial. La vista previa refleja tu selección. Las combinaciones largas se distribuyen en dos líneas.

| Grupo | Métricas | Qué muestran |
| --- | --- | --- |
| Energía | Consumo, entrada, flujo, nivel | Potencia del sistema, potencia recibida, carga o descarga de batería y porcentaje |
| Recursos | CPU, memoria | Uso agregado de CPU y memoria física estimada en GiB |
| Temperaturas | CPU media, CPU máxima, GPU, batería | Sensores disponibles en °C y estado térmico del sistema |

En la vista principal selecciona una fila para ampliar su gráfica. Puedes alternar entre **1, 5 y 15 minutos** y recorrer la curva con el puntero. La gráfica grande muestra la media ponderada por tiempo y el pico observado. Las miniaturas se ajustan a la amplitud de sus datos. Los intervalos sin lectura dejan huecos. Cada gráfica conserva el historial en memoria mientras la app está abierta. El botón de reinicio, el cambio de fuente, un cambio importante de potencia negociada, una pausa larga y la reactivación reinician el historial.

Elige muestreo de 2, 5 o 10 segundos. Con el panel cerrado se usa un mínimo de 5 segundos. Las temperaturas se vuelven a consultar en el primer muestreo que transcurra al menos cinco segundos después del anterior. Puedes activar **Abrir al iniciar sesión**. Es opcional y depende de la autorización de macOS en Ítems de inicio. La firma local puede requerir una nueva autorización después de recompilar.

## Interpretación de la energía

- **Consumo** es la demanda interna del sistema. **Entrada** incluye la recarga de la batería. **Límite** representa los watts negociados con la fuente. Las pérdidas externas y otros dispositivos conectados a la fuente quedan fuera de estas mediciones.
- **Flujo de batería** se expresa en watts. Un signo positivo indica recarga. Un signo negativo indica que la batería entrega energía.
- El indicador de balance espera tres minutos y considera hasta cinco minutos recientes, independientemente del intervalo de gráfica. Un pico puntual por encima del límite no prueba que el cable sea insuficiente. Observa el porcentaje durante una tarea representativa y revisa la carga optimizada de macOS.
- El aviso de posible falta de potencia requiere una descarga media superior a 1 W, aportación de batería por encima de 0,5 W durante al menos el 60 % del tiempo medido y uso cercano al límite. El umbral de cercanía es 85 % de entrada media para trabajo o 90 % de consumo medio. Se exige cobertura de datos de al menos el 75 % de la ventana. Son criterios orientativos de Pulso.

## Sensores y limitaciones

Los sensores opcionales del SMC y las propiedades de AppleSmartBattery son interfaces no documentadas. Pueden cambiar entre equipos y versiones de macOS. La app marca con **≈** las lecturas más lentas de potencia de la barra y muestra **—** cuando falta un dato. No emplea estimaciones por proceso para inventar la potencia del sistema.

- La potencia usa PSTR y PDTR. Como alternativa se leen SystemLoad y SystemPowerIn en PowerTelemetryData. El flujo se calcula con tensión y corriente del paquete, con alternativas del registro cuando están disponibles. No todos los sensores actualizan simultáneamente.
- Pulso usa las claves agregadas de CPU o listas breves por familia con sensores Tp, Te y Tg. El rango aceptado por sensor de chip es de 15 a 125 °C. Es una heurística para descartar lecturas de sensores en reposo, como 6,7 °C. Puede omitir temperaturas reales en entornos muy fríos. Cuando una métrica queda sin lectura, la gráfica conserva el intervalo vacío. Si no hay datos recientes, la fila se oculta. Si ninguna métrica fijada está disponible, la barra muestra la CPU sin cambiar la selección.
- La batería usa Temperature en el registro o en BatteryData de AppleSmartBatteryPack. La interpretación en centésimas de grado es orientativa. El estado térmico general de macOS es independiente.
- La memoria estima las páginas internas menos las purgables y añade las cableadas y comprimidas. Puede diferir del Monitor de Actividad. El uso de CPU necesita dos muestras.

## Referencias

- [Apple · Potencia del adaptador](https://support.apple.com/es-lamr/109509)
- [Apple · Herramientas de línea de comandos](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools)
- [Apple · Inicio de sesión de aplicaciones](https://developer.apple.com/documentation/servicemanagement/smappservice)
- [Apple · Estado térmico](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property)
- [Lecturas de núcleos inactivos en Apple Silicon](https://github.com/vladkens/macmon/issues/12)
- [Claves SMC por generación de chip](https://github.com/sebhildebrandt/macos-smc/blob/main/docs/smc-keys.md)
- [Watts de entrada y del sistema](https://github.com/fourlexboehm/wattson)
- [Cambios de temperatura de batería en macOS 27](https://tendmac.app/guides/macos-27-battery-data-ioreg)

El código se distribuye conforme a la [licencia MIT](LICENSE).
