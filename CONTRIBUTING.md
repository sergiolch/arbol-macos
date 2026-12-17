# Contribuir a Árbol

Puedes enviar incidencias y cambios en español o inglés. Para informar de un problema de seguridad, consulta [SECURITY.md](SECURITY.md).

## Preparar el entorno

Usa macOS 14 o posterior con las herramientas de línea de comandos de Apple. Desde la raíz del proyecto, ejecuta `./build.sh` y luego `open Arbol.app`. No uses `sudo`. Cierra Árbol antes de recompilar.

## Ubicar el cambio

| Área | Archivos |
| --- | --- |
| Interfaz y tabla nativa | `Sources/App.swift`, `Panels.swift`, `ProcessTable.swift` |
| Estado, muestreo y detección de bloqueos | `Sources/Model.swift`, `Sampler.swift`, `Responsiveness.swift` |
| Jerarquía, identidad y cierre | `Sources/Core.swift`, `Monitor.c`, `Monitor.h` |
| Autorización y proceso auxiliar | `Sources/Authorization.swift`, `Helper.swift` |
| Traducciones | `Sources/Localization.swift` y ambos catálogos en `Resources/*.lproj/` |

Usa cuatro espacios de sangría. Si añades un archivo, incluye su ruta en los comandos de compilación que correspondan en `build.sh` y `test.sh`. Mantén las mismas claves y parámetros en los dos idiomas.

## Probar el cambio

Ejecuta `./test.sh`. El script recompila la aplicación, valida la firma local y ejecuta las pruebas de `Tests/Tests.swift`. Para probar el cierre, usa exclusivamente la familia temporal de `Tests/Fixture.c`. Simula los errores de autorización y los cambios de PID. La suite no requiere credenciales de administrador.

Si modificas el árbol o el buscador, comprueba que la confirmación siga mostrando los descendientes ocultos. Si cambias la interfaz, pruébala en los dos idiomas y con apariencia clara y oscura. Indica qué verificaste manualmente.

## Enviar una propuesta

Crea una rama para el cambio. Describe el problema, el resultado esperado y las pruebas. Enlaza la incidencia relacionada si existe. Para cambios visuales, utiliza datos ficticios u oculta los datos personales en las capturas. Conserva los artefactos compilados fuera de Git.
