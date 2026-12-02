"""API de la cooperativa de taxis y rutas compatibles con la app de referencia."""

import os
from contextlib import asynccontextmanager
from decimal import Decimal
from pathlib import Path
from typing import Literal

import psycopg
from fastapi import FastAPI, HTTPException
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

DATABASE_URL = os.environ["DATABASE_URL"]
APP_VERSION = os.environ.get("APP_VERSION", "dev")
MIGRATIONS_DIR = Path(__file__).resolve().parent.parent / "migrations"
STATIC_DIR = Path(__file__).resolve().parent.parent / "static"


def conectar():
    return psycopg.connect(DATABASE_URL, connect_timeout=5)


def aplicar_migraciones():
    """Aplica en orden las migraciones SQL que aún no se hayan registrado."""
    with conectar() as conn:
        conn.execute("SELECT pg_advisory_lock(20260925)")
        if conn.execute("SELECT to_regclass('schema_migrations')").fetchone()[0] is None:
            conn.execute(
                "CREATE TABLE schema_migrations ("
                " version TEXT PRIMARY KEY, aplicada_en TIMESTAMPTZ NOT NULL DEFAULT now())"
            )
        aplicadas = {fila[0] for fila in conn.execute("SELECT version FROM schema_migrations")}
        for archivo in sorted(MIGRATIONS_DIR.glob("*.sql")):
            if archivo.stem in aplicadas:
                continue
            with conn.transaction():
                conn.execute(archivo.read_text(encoding="utf-8"))
                conn.execute("INSERT INTO schema_migrations (version) VALUES (%s)", (archivo.stem,))
            print(f"Migración aplicada: {archivo.stem}", flush=True)


@asynccontextmanager
async def ciclo_de_vida(_app: FastAPI):
    aplicar_migraciones()
    yield


app = FastAPI(title="Cooperativa de taxis", version=APP_VERSION, lifespan=ciclo_de_vida)


class LibroNuevo(BaseModel):
    isbn: str = Field(min_length=10, max_length=13)
    titulo: str = Field(min_length=1, max_length=200)
    autor: str = Field(min_length=1, max_length=120)
    anio: int = Field(ge=1450, le=2100)


class Libro(LibroNuevo):
    id: int


class ViajeNuevo(BaseModel):
    conductor_id: int = Field(gt=0)
    vehiculo_id: int = Field(gt=0)
    origen: str = Field(min_length=2, max_length=120)
    destino: str = Field(min_length=2, max_length=120)
    tarifa: Decimal = Field(gt=0, max_digits=10, decimal_places=2)
    medio_pago: Literal["Efectivo", "Tarjeta", "Transferencia"] = "Efectivo"


@app.get("/api/health")
def health():
    """Verifica que la API responde y alcanza la base de datos."""
    try:
        with conectar() as conn:
            conn.execute("SELECT 1")
    except psycopg.Error as error:
        raise HTTPException(status_code=503, detail=f"base de datos no disponible: {error.__class__.__name__}")
    return {"status": "ok", "version": APP_VERSION}


@app.get("/api/version")
def version():
    return {"version": APP_VERSION}


@app.get("/api/cooperativa/resumen")
def resumen_cooperativa():
    with conectar() as conn:
        fila = conn.execute(
            """
            SELECT
              (SELECT count(*) FROM conductores WHERE activo) AS conductores_activos,
              (SELECT count(*) FROM vehiculos WHERE estado = 'Disponible') AS vehiculos_disponibles,
              (SELECT count(*) FROM viajes WHERE fecha::date = CURRENT_DATE) AS viajes_hoy,
              (SELECT COALESCE(sum(monto), 0) FROM ingresos WHERE fecha::date = CURRENT_DATE) AS ingresos_hoy
            """
        ).fetchone()
    return {
        "conductores_activos": fila[0],
        "vehiculos_disponibles": fila[1],
        "viajes_hoy": fila[2],
        "ingresos_hoy": fila[3],
    }


@app.get("/api/conductores")
def listar_conductores():
    with conectar() as conn:
        filas = conn.execute(
            "SELECT id, licencia, nombre, telefono, activo FROM conductores ORDER BY nombre"
        ).fetchall()
    return [
        {"id": f[0], "licencia": f[1], "nombre": f[2], "telefono": f[3], "activo": f[4]}
        for f in filas
    ]


@app.get("/api/vehiculos")
def listar_vehiculos():
    with conectar() as conn:
        filas = conn.execute(
            "SELECT id, placa, marca, modelo, anio, estado FROM vehiculos ORDER BY placa"
        ).fetchall()
    return [
        {"id": f[0], "placa": f[1], "marca": f[2], "modelo": f[3], "anio": f[4], "estado": f[5]}
        for f in filas
    ]


@app.get("/api/viajes")
def listar_viajes():
    with conectar() as conn:
        filas = conn.execute(
            """
            SELECT v.id, v.fecha, c.nombre, c.licencia, a.placa,
                   v.origen, v.destino, v.estado, v.tarifa,
                   COALESCE(i.monto, 0), i.medio_pago
            FROM viajes v
            JOIN conductores c ON c.id = v.conductor_id
            JOIN vehiculos a ON a.id = v.vehiculo_id
            LEFT JOIN ingresos i ON i.viaje_id = v.id
            ORDER BY v.fecha DESC, v.id DESC
            LIMIT 50
            """
        ).fetchall()
    return [
        {
            "id": f[0], "fecha": f[1], "conductor": f[2], "licencia": f[3],
            "placa": f[4], "origen": f[5], "destino": f[6], "estado": f[7],
            "tarifa": f[8], "ingreso": f[9], "medio_pago": f[10],
        }
        for f in filas
    ]


@app.post("/api/viajes", status_code=201)
def crear_viaje(viaje: ViajeNuevo):
    with conectar() as conn:
        conductor = conn.execute(
            "SELECT 1 FROM conductores WHERE id = %s AND activo", (viaje.conductor_id,)
        ).fetchone()
        if conductor is None:
            raise HTTPException(status_code=422, detail="selecciona un conductor activo")
        vehiculo = conn.execute(
            "SELECT 1 FROM vehiculos WHERE id = %s AND estado = 'Disponible'", (viaje.vehiculo_id,)
        ).fetchone()
        if vehiculo is None:
            raise HTTPException(status_code=422, detail="selecciona un vehículo disponible")
        fila = conn.execute(
            """
            INSERT INTO viajes (conductor_id, vehiculo_id, origen, destino, estado, tarifa)
            VALUES (%s, %s, %s, %s, 'Completado', %s)
            RETURNING id
            """,
            (viaje.conductor_id, viaje.vehiculo_id, viaje.origen, viaje.destino, viaje.tarifa),
        ).fetchone()
        conn.execute(
            "INSERT INTO ingresos (viaje_id, monto, medio_pago) VALUES (%s, %s, %s)",
            (fila[0], viaje.tarifa, viaje.medio_pago),
        )
    return {"id": fila[0], "mensaje": "Viaje registrado"}


# Se conservan estas rutas para que la prueba de humo y el reto de implantación
# sigan funcionando mientras la pantalla principal representa la cooperativa.
@app.get("/api/libros", response_model=list[Libro])
def listar_libros():
    with conectar() as conn:
        filas = conn.execute("SELECT id, isbn, titulo, autor, anio FROM libros ORDER BY id").fetchall()
    return [Libro(id=f[0], isbn=f[1], titulo=f[2], autor=f[3], anio=f[4]) for f in filas]


@app.post("/api/libros", response_model=Libro, status_code=201)
def crear_libro(libro: LibroNuevo):
    try:
        with conectar() as conn:
            fila = conn.execute(
                "INSERT INTO libros (isbn, titulo, autor, anio) VALUES (%s, %s, %s, %s) RETURNING id",
                (libro.isbn, libro.titulo, libro.autor, libro.anio),
            ).fetchone()
    except psycopg.errors.UniqueViolation:
        raise HTTPException(status_code=409, detail="ya existe un libro con ese ISBN")
    return Libro(id=fila[0], **libro.model_dump())


if STATIC_DIR.is_dir():
    app.mount("/", StaticFiles(directory=STATIC_DIR, html=True), name="frontend")


if __name__ == "__main__":
    aplicar_migraciones()
