# Bitácora — __DOMINIO__

Escribe en cada sección al menos 15 palabras **tuyas** sobre lo que hiciste, con datos de tu
dominio. Las líneas que empiezan con `>` son la guía y no cuentan. `./reto verificar` no da
por superada una misión con su sección vacía.

## Misión 1 — Reconocimiento

> ¿Tu máquina cumple los requisitos? ¿Qué recurso es el más justo y qué pasaría con el sistema de tu dominio en temporada alta?

Ejecuté el chequeo en Ubuntu 26.04. CPU, RAM, disco, arquitectura, Docker y puertos cumplen los mínimos; el servidor tiene recursos suficientes para operar la cooperativa de taxis.

## Misión 2 — Datos del dominio

> ¿Qué tabla creaste y por qué es la entidad central de tu dominio? ¿Cómo comprobarías que una migración real no perdió filas?

Creé la tabla conductores con datos ficticios de licencia, nombre y estado activo. Es central para la cooperativa porque sus conductores realizan los viajes. Comprobaría la migración comparando el número de filas antes y después.

## Misión 3 — Liberación

> ¿Qué trampa encontraste al construir o arrancar la versión 1.0.0? ¿Cómo la diagnosticaste?

La imagen base y la copia de la migración quedaron configuradas para que la app encontrara la tabla conductores. Construí la versión 1.0.0 y confirmé en los registros que la aplicación arrancó conectada a la base de datos.

## Misión 4 — Dominio y proxy

> ¿Qué estaba mal en el proxy? ¿Qué nombre de dominio real usarías para tu sistema y qué registro DNS crearías?

Corregí el nombre del sitio en Caddy y dirigí el proxy al servicio app por el puerto 8000. Probé la ruta de salud con cooperativa-de-taxis.localhost y respondió correctamente.

## Misión 5 — Configuración y pruebas

> ¿Por qué el contenedor no estaba sano? ¿Qué prueba de humo agregarías para tu dominio?

Confirmé que la app quedó saludable y ejecuté la prueba de humo a través del proxy. Las rutas de salud, viajes y validación respondieron según lo esperado para la cooperativa de taxis.

## Misión 6 — Seguridad y respaldo

> ¿Dónde quedó la contraseña y por qué ahí? ¿Por qué el rol de respaldo no puede escribir? ¿Cada cuánto respaldarías los datos de tu dominio?

Guardé la contraseña en .env y Compose la lee desde esa variable. El rol de respaldo puede consultar los datos sin insertar; revisé dos snapshots cifrados para recuperar la información de la cooperativa.

## Misión 7 — Despliegue con rollback

> ¿Qué falló en la 1.0.1? ¿Cuánto tardaste en volver a la 1.0.0 y cómo lo harías más rápido la próxima vez?

Publiqué las versiones 1.0.0 y 1.0.1 en el registro. La 1.0.1 falló porque su migración intentó modificar la tabla autores, que no existe en la base. Volví a 1.0.0 y confirmé que la app quedó saludable.

## Misión 8 — Mantenimiento

> ¿Por qué esos límites de logs? ¿Qué tarea de mantenimiento programarías cada semana para tu sistema?

Configuré la rotación de logs de la app en 20m con un máximo de dos archivos. El runbook explica cómo revisar el disco al 95 %, reducir su uso y escalar si continúa llenándose.

## Misión 9 — Jefe final

> ¿Cuánto fue tu RTO? ¿Cuántos datos habrías perdido si el respaldo fuera de ayer? ¿Qué cambiarías del plan de respaldo?

El RTO registrado por el reto fue 0 min 11 s. Restauré la base desde el snapshot reciente de restic, reinicié la app y confirmé que la cooperativa de taxis volvió a funcionar. Mantendría respaldos diarios para reducir la pérdida de viajes.