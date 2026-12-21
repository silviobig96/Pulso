## Pulso 2.1.0

Pulso muestra la demanda de tu Mac y el aporte de la batería mientras trabajas. Esta versión añade cuatro pestañas al monitor de la barra de menús.

- **Apps** agrupa procesos por aplicación. Compara CPU, memoria, potencia atribuida y cambios en cinco minutos. Consulta qué procesos solicitan mantener la Mac despierta.
- **Equipo** muestra la actividad de los grupos de CPU y la GPU, los ventiladores, la presión de memoria, el disco, la red y la salud estimada de la batería.
- **Jornada** calcula la autonomía con los datos que introduzcas de una batería externa, estación portátil o UPS.
- **Historial** conserva resúmenes locales de los últimos 90 días si lo activas. Puedes comparar periodos y exportar CSV. Guardar nombres de apps requiere activación adicional.

En una prueba de 60 segundos con el panel cerrado en una MacBook Pro con M2 Max, Pulso promedió 0,18 % de un núcleo y terminó con 47,0 MiB de memoria residente. El resultado depende del equipo y la configuración.

**Compatibilidad** · Apple Silicon y macOS 13 o posterior. Interfaz en español. La potencia por app es parcial y las frecuencias son experimentales. Los MHz de la GPU se omiten si los estados y la tabla de frecuencias del chip no coinciden. El porcentaje de uso se obtiene por separado.

[Instalación, actualización y desinstalación](https://github.com/silviobig96/Pulso/blob/main/README.md) · [Guía de uso](https://github.com/silviobig96/Pulso/blob/v2.1.0/GUIA.md)

## English

Pulso shows how much power your Mac draws and when the battery helps supply it. This release adds four panels to the menu bar monitor.

- **Apps** groups processes by application and compares CPU, memory, attributed power and five-minute changes. It also lists requests to prevent sleep.
- **Equipo** shows CPU cluster and GPU activity, fans, memory pressure, disk, network and estimated battery health.
- **Jornada** estimates runtime from the capacity and charge you enter for a power bank, portable power station or UPS.
- **Historial** offers optional daily summaries for the last 90 days, period comparisons and CSV export. Saving app names requires a separate opt-in.

In one 60-second test on a MacBook Pro with M2 Max, Pulso averaged 0.18% of one core with the panel closed and finished at 47.0 MiB RSS. Results vary by device and settings.

**Requirements** · Apple silicon, macOS 13 or later. The interface is in Spanish. Per-app power is partial and clock readings are experimental. GPU clock speed stays blank if the chip’s reported states and frequency table do not match. GPU utilization is measured separately.

[Installation, updates and removal](https://github.com/silviobig96/Pulso/blob/main/README.en.md)

## Homebrew

~~~bash
brew tap silviobig96/pulso https://github.com/silviobig96/Pulso.git
brew install --build-from-source silviobig96/pulso/pulso
pulso
~~~
