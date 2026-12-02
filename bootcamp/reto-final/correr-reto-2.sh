#!/usr/bin/env bash
# Continuación: misiones 6-9 + informe (la primera tanda falló en restic).
set -uo pipefail

cd "$(dirname "$0")" || exit 1

SLUG="cooperativa-de-taxis"
BD="cooperativa_de_taxis"
USUARIO="cooperativa_de_taxis_app"
ROL="respaldo_cooperativa_de_taxis"
PUERTO=8495
REG=9495

paso() { echo; echo "==================== $* ===================="; }

cd partida || exit 1
mkdir -p evidencias

restic_() {
  docker run --rm -i --user "$(id -u):$(id -g)" -v "$PWD/respaldos:/r" \
    --env-file .env restic/restic:0.19.1 --no-cache -r /r/restic "$@"
}
reto_() { (cd .. && ./reto "$@"); }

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
