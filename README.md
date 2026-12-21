# Pulso

Monitor de la barra de menús para Mac con Apple Silicon. Muestra el consumo del sistema en watts, el flujo de la batería, el uso de CPU, la memoria y las temperaturas disponibles. Funciona localmente con SwiftUI, AppKit, IOKit y Mach. El lector de sensores es de solo lectura.

**macOS 13 o posterior · Apple Silicon · Swift y C · MIT**

## Instalación local

Cierra una instancia anterior de Pulso con el botón **Salir**. Abre Terminal en la raíz del proyecto y ejecuta

~~~bash
bash Instalar.command
~~~

La primera vez necesitas las herramientas de línea de comandos de Apple. Si el instalador avisa de que faltan, ejecuta `xcode-select --install` y repite el comando al terminar. El script compila y prueba la app antes de copiarla a **~/Applications/Pulso.app**. Si ya existe una instalación con el mismo identificador en ese destino, se guarda una copia en la carpeta de soporte de Pulso. No requiere Homebrew ni un servicio con privilegios. La firma es local y ad hoc. Este proyecto distribuye fuentes, sin certificado de Developer ID ni notarización.

Para probar sin instalar, usa `bash Iniciar.command`. Para una lectura de watts sin compilar, `bash Terminal.command` consulta el registro cada diez segundos. macOS puede publicar las lecturas con retraso. Pulsa Ctrl+C para salir.

## Elegir la barra

Abre Pulso desde Aplicaciones o Spotlight. Funciona en la barra de menús y permanece fuera del Dock. En **Ajustes** marca una o varias métricas. **Solo** selecciona una. Las flechas cambian el orden y **Restablecer** recupera la combinación inicial. La vista previa refleja tu selección. Las combinaciones largas se distribuyen en dos líneas.

| Grupo | Métricas | Qué muestran |
| --- | --- | --- |
| Energía | Consumo, entrada, flujo, nivel | Potencia del sistema, potencia recibida, carga o descarga de batería y porcentaje |
| Recursos | CPU, memoria | Uso agregado de CPU y memoria física estimada en GiB |
| Temperaturas | CPU media, CPU máxima, GPU, batería | Sensores disponibles en °C y estado térmico del sistema |

En la vista principal selecciona una fila para ampliar su gráfica. Puedes alternar entre **1, 5 y 15 minutos** y recorrer la curva con el puntero. La gráfica grande muestra la media ponderada por tiempo y el pico observado. Las miniaturas se ajustan a la amplitud de sus datos. Los intervalos sin lectura dejan huecos. Cada gráfica conserva el historial en memoria mientras la app está abierta. El botón de reinicio, el cambio de fuente, un cambio importante de potencia negociada, una pausa larga y la reactivación reinician el historial.

Elige muestreo de 2, 5 o 10 segundos. Las temperaturas se vuelven a consultar en el primer muestreo que transcurra al menos cinco segundos después del anterior. Puedes activar **Abrir al iniciar sesión**. Es opcional y depende de la autorización de macOS en Ítems de inicio. La firma local puede requerir una nueva autorización después de recompilar.

## Interpretación de la energía

- **Consumo** es la demanda interna del sistema. **Entrada** incluye la recarga de la batería. **Límite** representa los watts negociados con la fuente. Las pérdidas externas y otros dispositivos conectados a la fuente quedan fuera de estas mediciones.
- **Flujo de batería** se expresa en watts. Un signo positivo indica recarga. Un signo negativo indica que la batería entrega energía.
- El indicador de balance espera tres minutos y considera hasta cinco minutos recientes, independientemente del intervalo de gráfica. Un pico puntual por encima del límite no prueba que el cable sea insuficiente. Observa el porcentaje durante una tarea representativa y revisa la carga optimizada de macOS.
- El aviso de posible falta de potencia requiere una descarga media superior a 1 W, aportación de batería por encima de 0,5 W durante al menos el 60 % del tiempo medido y uso cercano al límite. El umbral de cercanía es 85 % de entrada media para trabajo o 90 % de consumo medio. Se exige cobertura de datos de al menos el 75 % de la ventana. Son criterios orientativos de Pulso.

## Sensores y limitaciones

Los sensores opcionales del SMC y las propiedades de AppleSmartBattery son interfaces no documentadas. Pueden cambiar entre equipos y versiones de macOS. La app marca con **≈** las lecturas más lentas de potencia de la barra y muestra **—** cuando falta un dato. No emplea estimaciones por proceso para inventar la potencia del sistema.

- La potencia usa PSTR y PDTR. Como alternativa se leen SystemLoad y SystemPowerIn en PowerTelemetryData. El flujo se calcula con tensión y corriente del paquete, con alternativas del registro cuando están disponibles. No todos los sensores actualizan simultáneamente.
- Para CPU se priorizan las claves agregadas TCMb y TCMz. La familia M2 incluye una alternativa con sensores Tp y sensores de GPU Tg. El rango aceptado por sensor de chip es de 15 a 125 °C. Es una heurística para descartar lecturas de sensores en reposo, como 6,7 °C. Puede omitir temperaturas reales en entornos muy fríos. Si todos fallan, se muestra una raya.
- La batería usa Temperature en el registro o en BatteryData de AppleSmartBatteryPack. La interpretación en centésimas de grado es orientativa. El estado térmico general de macOS es independiente.
- La memoria estima las páginas internas menos las purgables y añade las cableadas y comprimidas. Puede diferir del Monitor de Actividad. El uso de CPU necesita dos muestras.

## Desarrollo

~~~bash
bash Tests/run.sh
bash Iniciar.command --solo-compilar
./build/Pulso.app/Contents/MacOS/Pulso --muestra
./build/Pulso.app/Contents/MacOS/Pulso --terminal
~~~

Las pruebas portables ejercitan la aritmética, el análisis de texto y los sensores con un doble de prueba. La compilación en macOS incluye pruebas de orden, migración y las 1.023 combinaciones no vacías de barra. GitHub Actions ejecuta las comprobaciones portables en Linux y compila en macOS. La presencia de sensores reales requiere comprobación en hardware.

La compilación genera el icono localmente, sin descargar recursos. No se envían datos por red ni se conservan series en disco. Para desinstalar, desactiva el inicio automático, sal de Pulso y elimina la app. Las copias previas están en **~/Library/Application Support/Pulso/Backups**.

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
