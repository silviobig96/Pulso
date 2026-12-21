# Distribuir Pulso desde tu GitHub

Usa el mismo repositorio como tap de Homebrew. La fórmula compila desde los fuentes y fija una etiqueta y un commit. No necesitas GitHub CLI ni una membresía de Apple para este flujo. El repositorio debe ser accesible a quienes vayan a instalarlo. Un paquete descargado sin Developer ID ni notarización sigue sujeto a las comprobaciones de macOS. Mantén Gatekeeper activado.

## 1. Prueba antes de publicar

En tu Mac, sal de Pulso con su menú. Verifica los cambios y el remoto. Sustituye la ruta si elegiste otra carpeta.

~~~bash
cd ~/Pulso
git remote -v
git status --short
git diff --stat
bash Tests/run.sh
bash Instalar.command
bash Scripts/Medir.command 60
~~~

Valida que arranque. Abre Apps dos intervalos y compara con Monitor de Actividad. Prueba Equipo con las frecuencias apagadas, Jornada y el CSV con datos de prueba. Verifica que el equipo se duerma y reactive. Si alguna prueba falla, conserva la instalación anterior y corrige el problema antes de etiquetar.

## 2. Confirma los fuentes

Estos comandos cubren el cambio de 2.1.1 a 2.2.0. Comprueba que ambos README indiquen la versión y la etiqueta que vas a publicar. Revisa primero el índice y verifica que solo vayas a incluir los archivos del cambio.

~~~bash
git status --short --branch
git add Info.plist .github/workflows/checks.yml Scripts/Homebrew/pulso.rb.in COMPATIBILIDAD.md
git add Sources/{App.swift,Clocks.c,Compatibility.h,Compatibility.swift,Extras.h,Hardware.c,Meter.h,Metrics.swift,Panel.swift,Sections.swift,Sensors.c,Settings.swift}
git add Tests/{FakeHost.h,Presentation.swift,Simulated.c,SimulatedClocks.c,Topology.c,run.sh}
git add GUIA.md DISTRIBUCION.md README.md README.en.md RELEASE-2.2.0.md
git diff --cached --check
git diff --cached --stat
git commit -m "Pulso 2.2.0 · Adaptar sensores y grupos de CPU a cada equipo"
~~~

Si usas una rama de desarrollo, integra y comprueba los fuentes en tu rama principal antes del paso siguiente. Para probar con GitHub Actions primero, sube la rama de desarrollo y espera que las pruebas de macOS pasen.

## 3. Prepara la fórmula

En tu rama principal, con los cambios de fuentes confirmados y la etiqueta todavía libre, ejecuta lo siguiente. Si ya publicaste v2.2.0, incrementa antes la versión en Info.plist y usa siempre la nueva etiqueta. Evita cambiar etiquetas ya publicadas.

~~~bash
git tag v2.2.0 &&
bash Preparar-Homebrew.command &&
git add Formula/pulso.rb HOMEBREW.md &&
git diff --cached --check &&
git diff --cached
~~~

Si origin no apunta a GitHub, puedes pasar la URL HTTPS de tu repositorio como único argumento del generador. La fórmula se prepara después de la etiqueta para que pueda fijar el commit de fuentes. El generador no ejecuta operaciones de red. Comprueba la URL de la fórmula.

## 4. Publica cuando estés listo

Estos comandos envían el código y la etiqueta a GitHub. Se presupone que tu rama principal se llama main. Si tiene otro nombre, usa el correcto.

~~~bash
git commit -m "Publicar la fórmula de Homebrew para Pulso 2.2.0" &&
git push --atomic origin refs/heads/main refs/tags/v2.2.0
cat HOMEBREW.md
~~~

Comparte los comandos generados en **HOMEBREW.md** en la rama principal. Para verificar la fórmula de principio a fin, pruébala en otra Mac compatible y ejecuta **brew test USUARIO/pulso/pulso** con el usuario que imprime el generador. Si falla una publicación por permisos o cambios remotos, revisa el error sin forzar el envío.

## 5. Comprueba la instalación y anuncia la versión

Comprueba que **Pulso** pase en la rama principal y en la etiqueta. Los trabajos de macOS de cada envío se procesan de uno en uno para evitar solicitar dos máquinas a la vez. Si GitHub cancela uno antes de asignar una máquina, reintenta únicamente ese trabajo. Si llegó a ejecutar pasos, revisa el error antes de repetirlo. En un repositorio público puedes ejecutar también **Actions → Probar Homebrew → Run workflow** desde la rama principal. Este flujo instala la fórmula publicada en una Mac temporal, ejecuta la prueba de la app, verifica la firma local y desinstala la fórmula. Lee el tap público de la rama predeterminada, aunque elijas otra rama en la interfaz. La prueba necesita que la fórmula y la etiqueta ya estén en GitHub.

Cuando pasen las comprobaciones, en **Releases → Draft a new release** selecciona la etiqueta existente `v2.2.0`, usa el título **Pulso 2.2.0** y pega el contenido de [las notas bilingües](RELEASE-2.2.0.md). Publica el código fuente. Puedes omitir el paquete de pruebas local. Si cambias de repositorio, actualiza las URLs y los comandos de los dos README y de las notas antes de publicarlos.

Homebrew administra su propia copia. Evita abrir simultáneamente la copia de ~/Applications y la de Homebrew. Para volver a la versión anterior, cierra Pulso y usa el respaldo que imprimió Instalar.command.

[Documentación de taps](https://docs.brew.sh/Taps) · [Fórmulas](https://docs.brew.sh/Formula-Cookbook)
