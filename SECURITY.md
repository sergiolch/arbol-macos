# Seguridad · Security

## Informar de una vulnerabilidad

Si el repositorio ofrece **Security → Advisories → Report a vulnerability**, envía un informe privado por ese canal. Si la opción no aparece, abre una incidencia que solicite un canal privado de contacto y omite los detalles técnicos hasta que esté disponible.

Incluye la revisión afectada, la versión de macOS, los permisos necesarios, el impacto y los pasos mínimos para reproducir el problema con procesos desechables. Evita publicar credenciales, comandos completos, direcciones privadas o capturas sin revisar.

## Report a vulnerability

If **Security → Advisories → Report a vulnerability** is available, use it to submit a private report. Otherwise, open an issue requesting a private contact channel and withhold technical details until one is available.

Include the affected revision, macOS version, required permissions, impact, and minimal steps to reproduce with disposable processes. Keep credentials, full command lines, private addresses, and unredacted screenshots out of reports.

## Scope

Pay particular attention to process identity checks, hidden descendants, permission prompts, and the boundary between the app and its helper. The build uses local ad hoc signing. Review the source and build scripts before authorizing a build from an unfamiliar source.
