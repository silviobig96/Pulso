# Contribuir a Pulso

Antes de proponer cambios, ejecuta las pruebas portables con `bash Tests/run.sh` y compila en Apple Silicon con `bash Iniciar.command --solo-compilar`. Describe el modelo de chip y la versión de macOS. Si una lectura no está disponible, marca ese caso y evita rellenarla con cero.

Para cambios de sensores, añade un caso sintético a Tests y documenta la procedencia, las unidades y la cadencia. Comprueba reposo, actividad, alimentación externa y desconexión. Evita adjuntar volcados completos del registro, números de serie, identificadores del equipo, nombres de usuario o rutas privadas.

Antes de enviar una propuesta, prueba seleccionar una métrica, fijar varias, reordenarlas, cerrar y volver a abrir. Comprueba la gráfica al mover el puntero y el cambio de intervalo. Si no pudiste validar una parte, indícalo en la descripción.
