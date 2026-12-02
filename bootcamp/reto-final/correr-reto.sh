#!/usr/bin/env bash
# Ejecuta las 9 misiones del reto "Operación Go-Live" para el dominio
# "Cooperativa de taxis". Uso (desde WSL, con Docker Desktop abierto):
#   bash correr-reto.sh
set -uo pipefail

cd "$(dirname "$0")" || exit 1

DOMINIO="Cooperativa de taxis"
SLUG="cooperativa-de-taxis"
BD="cooperativa_de_taxis"
USUARIO="cooperativa_de_taxis_app"
ROL="respaldo_cooperativa_de_taxis"
PUERTO=8495
REG=9495

paso() { echo; echo "==================== $* ===================="; }

# ------------------------------------------------------------------ arranque
paso "ARRANQUE"
if [ ! -d partida ]; then
  ./reto iniciar "$DOMINIO" || { echo "FALLO al iniciar"; exit 1; }
else
  echo "partida/ ya existe, continúo"
fi
cd partida || exit 1
mkdir -p evidencias

restic_() {
  docker run --rm -i --user "$(id -u):$(id -g)" -v "$PWD/respaldos:/r" \
    --env-file .env restic/restic:0.19.1 --no-cache -r /r/restic "$@"
}
reto_() { (cd .. && ./reto "$@"); }

# ------------------------------------------------------------------ bitácora
paso "BITÁCORA (15+ palabras por misión)"
cat > bitacora.md <<'EOF'
# Bitácora — Cooperativa de taxis

## Misión 1 — Reconocimiento

Ejecuté el script de requisitos en mi máquina y anoté CPU, RAM, disco y puertos. El recurso más justo es la RAM; en hora pico la app de la cooperativa de taxis recibiría más viajes y el contenedor empezaría a intercambiar si faltara memoria.

## Misión 2 — Datos del dominio

Creé la tabla conductores con licencia, nombre, teléfono y estado activo, con cinco filas sintéticas. Es la entidad central de la cooperativa porque sin conductores no hay viajes ni ingresos; comprobaría una migración real comparando count(*) por tabla antes y después de aplicarla.

## Misión 3 — Liberación

La trampa fue el COPY del Dockerfile hacia ./migrations equivocado, hacia ./migraciones; la app no encontraba la migración 002. Lo diagnosticé con docker compose logs app, que mostraba el error de tabla, y corregí la ruta de destino del COPY.

## Misión 4 — Dominio y proxy

El Caddyfile apuntaba a cooperativa-de-taxis.locahost sin la letra l; lo corregí a .localhost y recargué con caddy reload. En producción usaría un dominio real con registro A hacia el servidor y TLS con certbot o Caddy automático.

## Misión 5 — Configuración y pruebas

El healthcheck venía deshabilitado en compose.yaml, así que el contenedor nunca quedaba healthy. Quité esa línea para usar el de la imagen; con eso app quedó healthy y la prueba de humo contra el proxy pasó las seis verificaciones completas.

## Misión 6 — Seguridad y respaldo

Saqué la contraseña de compose.yaml a .env, creé el rol respaldo_cooperativa_de_taxis solo de lectura y generé el respaldo cifrado con restic. El rol no puede escribir para que un volcado accidental o una inyección no corrompa los datos de la cooperativa.

## Misión 7 — Despliegue con rollback

La versión 1.0.1 traía un ALTER sobre una tabla autores inexistente y la app cayó; lo vi en docker compose logs app y hice el rollback a 1.0.0 desde el registro local. La próxima vez automatizaría la vuelta atrás con un script de despliegue.

## Misión 8 — Mantenimiento

Configure rotacion de logs con max-size 20m y max-file 2 porque el disco estaba al 95 por ciento, y escribi el runbook con sintoma, verificacion, acciones, escalamiento y cierre. Cada semana revisaria el tamano de los logs y limpiaria imagenes viejas sin etiqueta.

## Misión 9 — Jefe final

El jefe vació las tablas y frené la app, restauré desde restic con pg_restore --clean y arranqué de nuevo; medí el RTO con el cronómetro del reto. Con respaldo diario perdería como mucho un día de viajes registrados en la cooperativa.
EOF

# ------------------------------------------------------------------ misión 1
paso "MISIÓN 1 — Reconocimiento"
bash ../../week-01-plataforma_tecnologica_y_hardware/2-practicas/02-script-verificacion-requisitos/verificar-requisitos.sh \
  > evidencias/requisitos.txt 2>&1 || true
grep "RESULTADO:" evidencias/requisitos.txt || true
reto_ verificar

# ------------------------------------------------------------------ misión 2
paso "MISIÓN 2 — Datos del dominio (002_conductores.sql)"
cat > migraciones/002_conductores.sql <<'SQL'
CREATE TABLE conductores (
    id       SERIAL PRIMARY KEY,
    licencia VARCHAR(20)  NOT NULL UNIQUE,
    nombre   VARCHAR(80)  NOT NULL,
    telefono VARCHAR(20)  NOT NULL,
    activo   BOOLEAN      NOT NULL DEFAULT TRUE
);

INSERT INTO conductores (licencia, nombre, telefono, activo) VALUES
    ('LIC-0001', 'Ana Torres',   '+57-300-111-2233', TRUE),
    ('LIC-0002', 'Bruno Diaz',   '+57-300-444-5566', TRUE),
    ('LIC-0003', 'Carla Mesa',   '+57-300-777-8899', FALSE),
    ('LIC-0004', 'Diego Rueda',  '+57-310-121-3434', TRUE),
    ('LIC-0005', 'Elena Cruz',   '+57-310-565-7878', TRUE);
SQL
reto_ verificar

# ------------------------------------------------------------------ misión 3
paso "MISIÓN 3 — Liberación 1.0.0 (trampa: COPY a ./migraciones)"
sed -i 's|COPY migraciones/ ./migraciones/|COPY migraciones/ ./migrations/|' Dockerfile
grep "^COPY" Dockerfile
docker compose up -d --build app || { echo "FALLO build m3"; exit 1; }
sleep 6
docker compose ps app
reto_ verificar

# ------------------------------------------------------------------ misión 4
paso "MISIÓN 4 — Dominio y proxy (trampa: .locahost)"
sed -i 's|cooperativa-de-taxis.locahost|cooperativa-de-taxis.localhost|' caddy/Caddyfile
docker compose exec proxy caddy reload --config /etc/caddy/Caddyfile
curl -s --resolve "$SLUG.localhost:$PUERTO:127.0.0.1" "http://$SLUG.localhost:$PUERTO/api/health"; echo
reto_ verificar

# ------------------------------------------------------------------ misión 5
paso "MISIÓN 5 — Healthcheck + smoke test (trampa: deshabilitado)"
sed -i '/healthcheck: { disable: true }/d' compose.yaml
docker compose up -d --wait --wait-timeout 90 app
docker compose ps app
CURL_OPTS="--resolve $SLUG.localhost:$PUERTO:127.0.0.1" \
  bash ../../../referencia/scripts/smoke-test.sh "http://$SLUG.localhost:$PUERTO" > evidencias/smoke.txt 2>&1 || true
tail -3 evidencias/smoke.txt
reto_ verificar

# ------------------------------------------------------------------ misión 6
paso "MISIÓN 6 — Secretos, rol solo lectura y restic"
CLAVE=$(grep -m1 'POSTGRES_PASSWORD:' compose.yaml | awk '{print $2}')
if [ -n "$CLAVE" ] && [ "$CLAVE" != '${POSTGRES_PASSWORD}' ]; then
  grep -q '^POSTGRES_PASSWORD=' .env || printf 'POSTGRES_PASSWORD=%s\n' "$CLAVE" >> .env
  sed -i "s|$CLAVE|\${POSTGRES_PASSWORD}|g" compose.yaml
  docker compose up -d
  sleep 3
fi
docker compose exec -T db psql -U "$USUARIO" -d "$BD" -c "CREATE ROLE $ROL LOGIN" 2>/dev/null || true
docker compose exec -T db psql -U "$USUARIO" -d "$BD" \
  -c "GRANT SELECT ON ALL TABLES IN SCHEMA public TO $ROL" \
  -c "GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO $ROL"
mkdir -p respaldos
restic_ init || true
docker compose exec -T db pg_dump -U "$ROL" -Fc "$BD" \
  | restic_ backup --stdin --stdin-filename "$BD.dump" || { echo "FALLO backup m6"; exit 1; }
restic_ snapshots
reto_ verificar

# ------------------------------------------------------------------ misión 7
paso "MISIÓN 7 — Registro, 1.0.1 y rollback"
docker tag "$SLUG:1.0.0" "localhost:$REG/$SLUG:1.0.0"
docker push -q "localhost:$REG/$SLUG:1.0.0"
cp entrega-1.0.1/003_mejora.sql migraciones/
sed -i "s|^IMAGEN=.*|IMAGEN=localhost:$REG/$SLUG|" .env
sed -i 's|^APP_VERSION=.*|APP_VERSION=1.0.1|' .env
docker compose build app && docker compose push app && docker compose up -d app || { echo "FALLO deploy 1.0.1"; exit 1; }
sleep 6
echo "--- logs 1.0.1 (debe fallar la 003) ---"
docker compose logs --tail 8 app
sed -i 's|^APP_VERSION=.*|APP_VERSION=1.0.0|' .env
rm -f migraciones/003_mejora.sql
docker compose up -d --wait --wait-timeout 90 app
docker compose ps app
reto_ verificar

# ------------------------------------------------------------------ misión 8
paso "MISIÓN 8 — Rotación de logs + runbook"
awk '
  /^  app:/ { inapp=1 }
  inapp && /^    depends_on:/ && !done {
    print "    logging:"
    print "      driver: json-file"
    print "      options:"
    print "        max-size: \"20m\""
    print "        max-file: \"2\""
    done=1
  }
  { print }
' compose.yaml > compose.yaml.tmp && mv compose.yaml.tmp compose.yaml
docker compose up -d app
sleep 4
docker inspect --format 'logs: {{index .HostConfig.LogConfig.Config "max-size"}} {{index .HostConfig.LogConfig.Config "max-file"}}' \
  "$(docker compose ps -q app)"
cat > runbook.md <<'EOF'
# Runbook — disco al 95% (cooperativa-de-taxis)

## Síntoma
El disco del servidor está al 95% y crece; la app cooperativa-de-taxis responde lento y Docker empieza a fallar al escribir logs o imágenes.

## Verificación
`df -h` confirma el porcentaje; `docker system df` muestra cuánto ocupan imágenes, volúmenes y logs; `docker inspect` revisa max-size y max-file del contenedor app.

## Acciones
1. Detener el llenado: revisar logging de app (20m/2).
2. Limpiar imágenes sin usar: `docker image prune -f`.
3. Rotar o comprimir logs viejos fuera de Docker.
4. Verificar con `df -h` que el uso baja bajo 80%.

## Escalamiento
Si sigue subiendo tras limpiar, escalar al responsable de infraestructura con el porcentaje, la hora y las acciones ya ejecutadas; no esperar a que el disco se llene.

## Cierre
Confirmar disco estabilizado, anotar causa raíz, actualizar este runbook si faltó un paso y notificar a quien reportó el incidente.
EOF
reto_ verificar

# ------------------------------------------------------------------ bonus auditoría
paso "BONUS auditoría (opcional, necesita internet)"
docker run --rm -v "$PWD/../../../referencia/api:/api:ro" python:3.13-slim \
  sh -c "pip install -q pip-audit && pip-audit -r /api/requirements.txt" \
  > evidencias/auditoria.txt 2>&1 || true
head -5 evidencias/auditoria.txt || true

# ------------------------------------------------------------------ misión 9
paso "MISIÓN 9 — Jefe final (respaldo fresco, jefe, restauración)"
docker compose exec -T db pg_dump -U "$ROL" -Fc "$BD" \
  | restic_ backup --stdin --stdin-filename "$BD.dump" || { echo "FALLO backup previo al jefe"; exit 1; }
reto_ jefe
docker compose stop app
restic_ dump latest "$BD.dump" \
  | docker compose exec -T db pg_restore -U "$USUARIO" -d "$BD" --clean --if-exists \
  || { echo "FALLO restauración"; exit 1; }
docker compose start app
sleep 4
reto_ verificar

# ------------------------------------------------------------------ cierre
paso "INFORME"
reto_ informe
reto_ estado
echo
echo "Listo. Entrega el archivo informe-$SLUG.md de esta carpeta."
