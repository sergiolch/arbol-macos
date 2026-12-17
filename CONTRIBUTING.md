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

## Publicar una versión

Para validar un instalador local, ejecuta `./scripts/release.sh v1.0.1` desde la raíz. El script trabaja en un directorio temporal y guarda el DMG universal y su suma SHA-256 en `dist/`. Esta prueba local no publica archivos.

Para publicar, usa una etiqueta nueva sobre el commit revisado de `main`. Sustituye `v1.0.1` por la versión que quieras publicar.

```sh
git switch main
git pull --ff-only origin main
git tag -a v1.0.1 -m "Árbol v1.0.1"
git push origin refs/tags/v1.0.1
```

El flujo [Release](.github/workflows/release.yml) usa etiquetas estables con el formato `vMAJOR.MINOR.PATCH`, por ejemplo `v1.0.1`. El número mayor admite de 1 a 9999, los otros dos de 0 a 99, sin ceros iniciales. La etiqueta determina la versión del paquete. Actualiza también `Resources/Info.plist` si quieres que las compilaciones locales normales reflejen esa versión.

El trabajo de macOS ejecuta las pruebas, monta la imagen y comprueba las firmas locales, ambas arquitecturas y los metadatos. Un segundo trabajo verifica el archivo SHA-256 y publica ambos archivos en GitHub Releases con las notas generadas. Solo ese trabajo recibe permiso de escritura. No se necesitan secretos adicionales. Si falla una ejecución, revisa los registros antes de reintentar. No muevas una etiqueta ya publicada.

Si la infraestructura de GitHub falla antes de publicar, puedes reintentar desde Actions. Para usar una corrección del flujo que ya esté en `main`, ejecuta `git push origin main:refs/heads/retry-release/v1.0.1` con el número de versión correspondiente. El flujo compila el código de la etiqueta original. Cuando termine, elimina la rama temporal con `git push origin --delete retry-release/v1.0.1`.
