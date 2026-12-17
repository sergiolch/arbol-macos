<p align="center"><img src="docs/images/icon.png" width="88" alt=""></p>

# Árbol · Gestor de procesos para macOS

**Español** · [English](README.en.md) · [Licencia MIT](LICENSE)

Descubre qué aplicación inició un proceso y revisa qué se cerraría si terminaras toda su rama. Árbol muestra la jerarquía de procesos del Mac en una tabla nativa con métricas en vivo, búsqueda y un inspector de archivos, conexiones e hilos.

![En Árbol, el proceso node está seleccionado bajo zsh. Sus hijos vite y esbuild aparecen debajo y una aplicación que no responde está marcada en rojo.](docs/images/arbol-es.png)

*Vista de la aplicación con datos de ejemplo.*

## Instalar desde el DMG

Descarga el archivo `Arbol-<versión>-universal.dmg` de la [última versión](https://github.com/sergiolch/arbol-macos/releases/latest). Funciona en Mac con Apple Silicon o Intel a partir de macOS 14. Abre el DMG, arrastra **Arbol.app** a **Aplicaciones** y expulsa el volumen.

La aplicación tiene firma local, sin certificado Developer ID ni notarización de Apple. macOS puede bloquear su apertura. También puedes compilarla desde el código fuente.

Para verificar la descarga, guarda el DMG y el archivo `.sha256` de la misma versión en una carpeta. Abre Terminal en esa carpeta y ejecuta el comando que corresponda a la versión descargada. Para la versión 1.0.0, usa `shasum -a 256 -c Arbol-1.0.0-universal.dmg.sha256`.

## Compilar y abrir

Necesitas **macOS 14 o posterior** y las herramientas de línea de comandos de Apple. Si te faltan, ejecuta `xcode-select --install` y espera a que termine la instalación.

Descarga y descomprime el código fuente o clona el repositorio. Abre Terminal en la carpeta que contiene `build.sh` y ejecuta estos comandos con tu cuenta habitual.

```sh
./build.sh
open Arbol.app
```

El script compila para la arquitectura de tu Mac, genera el icono y firma localmente la aplicación y su auxiliar. Puedes mover **Arbol.app** a Aplicaciones. La compilación local no está notarizada por Apple. Para actualizarla, cierra Árbol, recompila y sustituye la copia anterior.

## Encontrar y cerrar una rama

En la vista de ejemplo, `zsh` inició `node` y `git`. A su vez, `node` inició `vite` y `esbuild`.

1. Pulsa **⌘F** y busca `node`. El árbol conserva sus antecesores y descendientes. También puedes buscar por PID, usuario o comando.
2. Selecciona la fila y pulsa el nombre del padre en **Información** para subir un nivel.
3. Haz clic derecho sobre el proceso que quieras revisar y elige una acción.

| Acción sobre `node` | Procesos que reciben la solicitud de cierre |
| --- | --- |
| Finalizar proceso | Solo `node`. Sus hijos pueden seguir activos. |
| Finalizar árbol | `node`, `vite` y `esbuild`. La terminal y `git` quedan fuera. |

La confirmación muestra la rama completa y señala los procesos ocultos por el filtro. Si la rama cambia durante la revisión, Árbol vuelve a pedir confirmación. **Finalizar** envía `SIGTERM`. **Forzar cierre** envía `SIGKILL` y puede provocar pérdida de datos sin guardar. Árbol nunca pasa automáticamente al cierre forzado.

El cierre empieza por los descendientes y no es atómico. Pueden aparecer procesos nuevos o reiniciarse servicios. El árbol refleja el padre actual que informa macOS, sin historial de relaciones anteriores.

## Inspeccionar el Mac

- **No responde** muestra solo las apps que macOS marca como bloqueadas. Pulsa de nuevo para volver al árbol. La detección usa una interfaz privada de WindowServer que puede cambiar entre versiones. Un guion indica que la consulta no está disponible.
- **Archivos abiertos**, **Red** e **Hilos** muestran los descriptores de archivo, las conexiones IP y los hilos que macOS permite consultar.
- **CPU y memoria** se actualizan cada dos segundos. En cada fila, el 100 % de CPU equivale a un núcleo y la memoria corresponde al tamaño residente. El gráfico global estima la memoria activa, cableada y comprimida.
- **Navegación**. Usa ← y → para recorrer las ramas, ⌘R para actualizar y Esc para limpiar el buscador. Haz clic en un encabezado para ordenar entre hermanos.
- **Idioma**. El menú del globo permite elegir Sistema, Español o English. La elección se guarda. Por defecto se usa el primer idioma compatible de macOS y, si no hay ninguno, inglés.

## Privacidad y permisos

Árbol procesa los datos localmente. **Autorizar acceso** solicita una lectura puntual de detalles restringidos. El cierre solicita autorización por separado si hace falta. Si cancelas, Árbol no envía señales de cierre. El auxiliar se ejecuta bajo demanda y no instala un servicio permanente.

Los argumentos de los procesos pueden contener credenciales. Oculta los datos privados antes de compartir capturas o diagnósticos. Consulta la [política de seguridad](SECURITY.md) para informar de una vulnerabilidad.

## Desarrollo y licencia

Ejecuta `./test.sh` con Árbol cerrado para recompilar y probar el proyecto con procesos temporales. Lee la [guía de contribución](CONTRIBUTING.md) para conocer la estructura del código y las pruebas.

Árbol es un proyecto independiente escrito en Swift, SwiftUI, AppKit y C. Se distribuye bajo la [licencia MIT](LICENSE).
