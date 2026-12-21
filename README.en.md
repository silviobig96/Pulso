# Pulso

**Can your charger keep up with your workload?** Pulso shows your Mac’s power draw, incoming power and battery contribution in the menu bar.

[Español](README.md) · [Release notes](RELEASE-2.2.0.md) · [MIT license](LICENSE)

<p align="center">
  <img src="docs/images/energia.png" width="348" alt="Power draw of 26.9 W on a 60 W source with no sustained battery drain">
  <img src="docs/images/recursos.png" width="348" alt="CPU at 24 percent with 23 GiB of memory in use">
</p>

**Apple silicon · macOS 13 or later · Spanish interface · Swift and C**

## Compatibility

Pulso 2.2.0 was tested on a MacBook Pro with M2 Max running macOS 27. Simulated tests cover M1 through M6 and A18 Pro. Sensors vary by device. Use **Equipo** to copy a local report for review. [Coverage and limitations in Spanish](COMPATIBILIDAD.md).

## Installation

Choose one method. Both build Pulso on your Mac with Apple’s Command Line Tools. If needed, run `xcode-select --install` first and wait for installation to finish. Pulso ships as source code. The local build is ad hoc signed and has no Apple notarization.

### Homebrew

Use a [Homebrew](https://brew.sh/) version compatible with your system. The formula lives on the default branch once a release is published. If it is unavailable, build from source directly.

~~~bash
brew tap silviobig96/pulso https://github.com/silviobig96/Pulso.git
brew install --build-from-source silviobig96/pulso/pulso
pulso
~~~

### Direct installation

~~~bash
git clone --branch v2.2.0 --depth 1 https://github.com/silviobig96/Pulso.git Pulso-2.2.0
cd Pulso-2.2.0
bash Instalar.command
~~~

If you already have the sources, run `bash Instalar.command` at the repository root. The script tests the app before installing it into `~/Applications/Pulso.app`. It keeps a backup of the previous installation in `~/Library/Application Support/Pulso/Backups`.

## Reading the panel

Pulso runs in the menu bar and stays out of the Dock. In **Ajustes** (Settings), select one metric with **Solo** or combine several and reorder them with the arrows.

| Tab | What to look for |
| --- | --- |
| **Mac** | Compare power draw, incoming power and battery flow. Select a row for a 1, 5 or 15 minute chart. |
| **Apps** | Sort by attributed watts, CPU, memory or five-minute changes. **Vigilia** lists requests to prevent sleep. |
| **Equipo** | Check GPU utilization, CPU clusters, memory pressure, fans, network and disk activity. |
| **Jornada** | Enter the capacity and charge of an external battery, power station or UPS to estimate remaining work time. |
| **Historial** | Enable daily summaries, compare time periods and export CSV files. Data stays on your Mac. |

To evaluate a charger, work normally and open **Mac → Energía**. The first assessment needs at least three minutes. Look for sustained battery drain under your typical workload. A brief spike alone tells you little about the rest of the day.

## Overhead and privacy

In a single 60-second test on a MacBook Pro with M2 Max running macOS 27, Pulso 2.2.0 averaged **0.18% of one CPU core** with the panel closed. Resident memory (RSS) went from 46.4 to **43.1 MiB**. Results depend on your setup. To repeat the measurement, open Pulso, close its panel and run the following from the source directory.

~~~bash
bash Scripts/Medir.command 60
~~~

Pulso processes all readings locally and requires no account. History, saved app names, experimental clocks and background app tracking are opt-in. History retains daily summaries for up to 90 days of recording. Disabling it preserves saved summaries. To remove them, quit Pulso and move `~/Library/Application Support/Pulso/Historial` to the Trash. Exported CSV files are separate and can include names if enabled.

CPU and per-process rates need two samples. Per-app watts account for only part of total power. A dash means a reliable value is unavailable. GPU utilization may be visible even when the clock speed is unknown. Sensor availability varies across devices and macOS versions.

## Updates and removal

Disable automatic launch before uninstalling. Quit Pulso before updating or removing it. Avoid running two copies.

**Homebrew** · Run `brew update`, then `brew upgrade silviobig96/pulso/pulso` and launch with `pulso`. To remove the app, run `brew uninstall silviobig96/pulso/pulso`.

**Direct installation** · Run `bash Instalar.command` from the new version’s sources. To uninstall, move `~/Applications/Pulso.app` to the Trash. Both methods keep your local history.

## Development

~~~bash
bash Tests/run.sh
bash Iniciar.command --solo-compilar
./build/Pulso.app/Contents/MacOS/Pulso --diagnostico --frecuencias
~~~

To check power without compiling, use `bash Terminal.command` on macOS and press Ctrl+C to stop.

[Technical guide in Spanish](GUIA.md) · [Contributing in Spanish](CONTRIBUTING.md) · [Report an issue](https://github.com/silviobig96/Pulso/issues)
