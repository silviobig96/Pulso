# Pulso

**¿Te alcanza el cargador para lo que estás haciendo?** Pulso muestra en la barra de menús cuánto consume tu Mac, cuánta energía recibe y cuándo necesita ayuda de la batería.

[English](README.en.md) · [Guía de uso](GUIA.md) · [Novedades de 2.2.0](RELEASE-2.2.0.md) · [Licencia MIT](LICENSE)

<p align="center">
  <img src="docs/images/energia.png" width="348" alt="Consumo de 26,9 W con una fuente de 60 W y sin descarga sostenida">
  <img src="docs/images/recursos.png" width="348" alt="Gráfica de CPU al 24 % y memoria usada de 23 GiB">
</p>

**Apple Silicon · macOS 13 o posterior · Interfaz en español · Swift y C**

## Compatibilidad

Pulso 2.2.0 se probó en un MacBook Pro con M2 Max y macOS 27. Las pruebas simuladas cubren las familias M1 a M6 y A18 Pro. Los sensores disponibles dependen del equipo. En **Equipo** puedes copiar un diagnóstico local para revisarlo y compartirlo si quieres. Consulta la [cobertura comprobada](COMPATIBILIDAD.md).

## Instalar

Elige un método. Ambos compilan el código en tu Mac con las herramientas de Apple. Si te faltan, ejecuta `xcode-select --install` y espera a que termine. La app usa firma local ad hoc y se distribuye como código fuente, sin notarización.

### Con Homebrew

Necesitas una versión de [Homebrew](https://brew.sh/) compatible con tu sistema. La fórmula está en la rama principal del proyecto una vez publicada la versión. Si aún no está disponible, usa la instalación directa.

~~~bash
brew tap silviobig96/pulso https://github.com/silviobig96/Pulso.git
brew install --build-from-source silviobig96/pulso/pulso
pulso
~~~

### Desde el código fuente

~~~bash
git clone --branch v2.2.0 --depth 1 https://github.com/silviobig96/Pulso.git Pulso-2.2.0
cd Pulso-2.2.0
bash Instalar.command
~~~

Si ya tienes el código, basta con ejecutar `bash Instalar.command` en la carpeta del proyecto. El instalador prueba la app antes de copiarla a `~/Applications/Pulso.app`. Conserva una copia de la instalación anterior en `~/Library/Application Support/Pulso/Backups`.

## Empezar

Abre Pulso en la barra de menús. En **Ajustes**, elige una métrica con **Solo** o combina varias y ordénalas con las flechas. Pulso se mantiene fuera del Dock.

| Pestaña | Qué puedes hacer |
| --- | --- |
| **Mac** | Compara consumo, entrada y flujo de batería. Selecciona una fila para ampliar su gráfica de 1, 5 o 15 minutos. |
| **Apps** | Ordena por potencia atribuida, CPU, memoria o cambio en cinco minutos. **Vigilia** identifica procesos que solicitan mantener la Mac despierta. |
| **Equipo** | Consulta la actividad de la GPU, los grupos de CPU, la presión de memoria, los ventiladores, la red y el disco. |
| **Jornada** | Introduce los Wh y la carga de una batería externa, estación portátil o UPS para estimar cuántas horas quedan. |
| **Historial** | Activa resúmenes diarios, compara periodos y exporta un CSV. Los datos permanecen en tu Mac. |

Para probar un cargador, trabaja como de costumbre y consulta **Mac → Energía**. El balance necesita al menos tres minutos. Observa la tendencia de la batería durante la tarea. Un pico aislado dice poco sobre el resto de la jornada.

## Consumo y privacidad

En una prueba de 60 segundos con el panel cerrado en un MacBook Pro con M2 Max y macOS 27, Pulso 2.2.0 promedió **0,18 % de un núcleo**. La memoria residente (RSS) pasó de 46,4 a **43,1 MiB**. Es una medición puntual. Para repetirla, abre Pulso, cierra el panel y ejecuta este comando desde el proyecto.

~~~bash
bash Scripts/Medir.command 60
~~~

Pulso funciona sin cuenta y procesa las lecturas localmente. El historial, los nombres guardados de apps, las frecuencias experimentales y el seguimiento de apps con el panel cerrado son opcionales. Revisa los CSV antes de compartirlos si activaste el registro de nombres.

La CPU y las tasas por proceso necesitan dos muestras. Los watts atribuidos a apps cubren solo parte del consumo. Una raya indica que falta una lectura fiable. En algunos modelos la GPU muestra su porcentaje de uso aunque falten los MHz. La [guía](GUIA.md) explica los sensores, las estimaciones y cómo borrar el historial.

## Actualizar o quitar

Desactiva el inicio automático antes de desinstalar. Sal de Pulso antes de actualizar o quitar la app. Evita ejecutar dos copias a la vez.

**Homebrew** · Para actualizar, ejecuta `brew update`, luego `brew upgrade silviobig96/pulso/pulso` y abre con `pulso`. Para quitarla, usa `brew uninstall silviobig96/pulso/pulso`.

**Instalación directa** · Ejecuta `bash Instalar.command` desde los fuentes de la nueva versión. Para quitarla, mueve `~/Applications/Pulso.app` a la papelera. Ambos métodos conservan tus resúmenes locales.

## Desarrollo

~~~bash
bash Tests/run.sh
bash Iniciar.command --solo-compilar
./build/Pulso.app/Contents/MacOS/Pulso --diagnostico --frecuencias
~~~

En macOS puedes probar la app con `bash Iniciar.command` o ver los watts sin compilar con `bash Terminal.command`. Termina la lectura con Ctrl+C.

[Cómo contribuir](CONTRIBUTING.md) · [Publicar una versión](DISTRIBUCION.md) · [Informar de un problema](https://github.com/silviobig96/Pulso/issues)
