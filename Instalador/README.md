# Instalador nativo de Pulso

Abre **Crear-PKG.command** desde la raíz del proyecto. Se compilará y verificará la app, se creará un instalador y Finder mostrará el resultado en **build/instaladores**. El nombre incorpora la versión de Info.plist y la arquitectura. Si ya hay un archivo con ese nombre, el nuevo incluye un sufijo.

## Para quien instala Pulso

1. Abre el archivo .pkg y sigue las instrucciones del Instalador de macOS. El destino es la carpeta Aplicaciones de tu cuenta. Si Pulso está abierta, el asistente solicita cerrarla para actualizar.
2. Al terminar, usa ⌘ + espacio y escribe Pulso. También puedes abrir ~/Applications/Pulso.app en Finder. Busca las cifras en la barra de menús.
3. En Ajustes elige las métricas y decide si quieres que se abra al iniciar sesión.

El paquete contiene la aplicación compilada. No instala herramientas de desarrollo, no incluye el repositorio ni ejecuta scripts de instalación. El actualizador reconoce el identificador de Pulso y verifica la versión. Al cambiar de versión conserva las preferencias de la cuenta. Una copia anterior que se haya movido a otra carpeta no se reubica. Para desinstalar, desactiva el inicio automático, sal de Pulso y mueve la app a la Papelera.

## Generación desde Terminal

En macOS con Apple Silicon, desde la raíz del repositorio puedes elegir entre compilar y reutilizar una aplicación ya instalada.

~~~bash
bash Crear-PKG.command --compilar --mostrar
~~~

~~~bash
bash Crear-PKG.command --app "$HOME/Applications/Pulso.app" --salida "$HOME/Downloads" --mostrar
~~~

El segundo comando empaqueta la aplicación sin ejecutarla. Revisa la ruta y la versión que imprime al principio. Para actualizar el software, aumenta CFBundleVersion y CFBundleShortVersionString en Info.plist y genera un paquete nuevo desde el código actualizado. La app de origen queda intacta.

Por defecto se genera un paquete local sin firma Developer ID, útil para pruebas en la Mac donde se crea. Gatekeeper puede impedir abrirlo después de descargarlo de internet. Distribuye públicamente un paquete firmado y notarizado, o deja disponibles los fuentes para compilar localmente. No hace falta desactivar controles de macOS.

## GitHub Actions

Una vez que este cambio llegue a la rama predeterminada, abre **Actions → Crear instalador de Pulso → Run workflow** y selecciona la rama. El trabajo usa un equipo virtual macOS arm64, ejecuta las pruebas y la compilación, extrae el resultado y verifica su contenido. Guarda como artefactos el paquete de pruebas y su SHA-256 durante siete días. No crea releases, etiquetas ni commits. En un repositorio público, los artefactos de Actions pueden ser accesibles a terceros con permisos de lectura.

## Distribución con Developer ID

Este paso opcional requiere las dos identidades de Developer ID, un perfil de notarytool en el llavero de la Mac y las herramientas de Apple. Usa los nombres reales de tus identidades. Los ejemplos son marcadores. Nunca escribas certificados privados, contraseñas o tokens en el repositorio.

~~~bash
export PULSO_APP_IDENTITY='Developer ID Application: NOMBRE (TEAMID)'
export PULSO_INSTALLER_IDENTITY='Developer ID Installer: NOMBRE (TEAMID)'
export PULSO_NOTARY_PROFILE='perfil-pulso'
bash Crear-PKG.command --compilar --notarizar --mostrar
~~~

Solo la opción explícita --notarizar envía el paquete a Apple. Firma una copia de la aplicación con Hardened Runtime y el instalador con Developer ID Installer. Espera la notarización, adjunta y valida el comprobante, y verifica la política de instalación. Si algo falla no genera un resultado final como notarizado. Revisa el funcionamiento de los sensores en una Mac real antes de distribuir.

## Comprobación manual

- Comprueba el SHA-256 desde el directorio de salida con el nombre exacto del archivo generado. Por ejemplo, para la versión 2.0.0, ejecuta el siguiente comando.

~~~bash
shasum -a 256 -c Pulso-2.0.0-arm64.pkg.sha256
~~~

- En una cuenta de prueba instala desde cero, abre Pulso y cambia la selección. Prueba una actualización con un número de compilación mayor. Confirma que no se cree otra copia, que se conserven las preferencias y que el inicio automático siga autorizado si lo activaste.
- Verifica que el paquete de una versión anterior no sustituya una versión más nueva y que se respete una app con distinto identificador.

## Referencias

- [Apple · Paquetes de distribución de software](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)
- [Apple · Dominio del usuario y definición del instalador](https://developer.apple.com/library/archive/documentation/DeveloperTools/Reference/DistributionDefinitionRef/Chapters/Distribution_XML_Ref.html)
- [Apple · Notarización](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)
