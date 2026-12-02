-- Datos de operación de la cooperativa. Todos los registros son sintéticos.

CREATE TABLE vehiculos (
    id       SERIAL PRIMARY KEY,
    placa    VARCHAR(10) NOT NULL UNIQUE,
    marca    VARCHAR(40) NOT NULL,
    modelo   VARCHAR(50) NOT NULL,
    anio     SMALLINT NOT NULL CHECK (anio BETWEEN 1990 AND 2100),
    estado   VARCHAR(20) NOT NULL CHECK (estado IN ('Disponible', 'En servicio', 'Mantenimiento'))
);

CREATE TABLE viajes (
    id           SERIAL PRIMARY KEY,
    conductor_id INTEGER NOT NULL REFERENCES conductores(id),
    vehiculo_id  INTEGER NOT NULL REFERENCES vehiculos(id),
    origen       VARCHAR(120) NOT NULL,
    destino      VARCHAR(120) NOT NULL,
    fecha        TIMESTAMPTZ NOT NULL DEFAULT now(),
    estado       VARCHAR(20) NOT NULL CHECK (estado IN ('Completado', 'En curso', 'Cancelado')),
    tarifa       NUMERIC(10, 2) NOT NULL CHECK (tarifa >= 0)
);

CREATE TABLE ingresos (
    id         SERIAL PRIMARY KEY,
    viaje_id   INTEGER NOT NULL UNIQUE REFERENCES viajes(id),
    monto      NUMERIC(10, 2) NOT NULL CHECK (monto >= 0),
    medio_pago VARCHAR(20) NOT NULL CHECK (medio_pago IN ('Efectivo', 'Tarjeta', 'Transferencia')),
    fecha      TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO vehiculos (placa, marca, modelo, anio, estado) VALUES
    ('TAX-101', 'Renault', 'Logan', 2022, 'Disponible'),
    ('TAX-102', 'Chevrolet', 'Onix', 2023, 'En servicio'),
    ('TAX-103', 'Kia', 'Picanto', 2021, 'Disponible'),
    ('TAX-104', 'Nissan', 'Versa', 2024, 'Disponible'),
    ('TAX-105', 'Hyundai', 'Grand i10', 2020, 'Mantenimiento');

INSERT INTO viajes (conductor_id, vehiculo_id, origen, destino, fecha, estado, tarifa) VALUES
    (1, 1, 'Terminal de transporte', 'Centro', CURRENT_DATE + TIME '08:15', 'Completado', 18000),
    (2, 2, 'Centro', 'Universidad', CURRENT_DATE + TIME '09:05', 'Completado', 14500),
    (4, 3, 'Hospital', 'Parque principal', CURRENT_DATE + TIME '10:20', 'Completado', 12000),
    (5, 4, 'Centro', 'Aeropuerto', CURRENT_DATE + TIME '11:10', 'En curso', 42000),
    (1, 1, 'Estación', 'Barrio norte', CURRENT_DATE + TIME '07:40', 'Completado', 16000);

INSERT INTO ingresos (viaje_id, monto, medio_pago, fecha) VALUES
    (1, 18000, 'Efectivo', CURRENT_DATE + TIME '08:45'),
    (2, 14500, 'Tarjeta', CURRENT_DATE + TIME '09:40'),
    (3, 12000, 'Transferencia', CURRENT_DATE + TIME '10:55'),
    (5, 16000, 'Efectivo', CURRENT_DATE + TIME '08:05');

-- Conserva el rol de respaldo de solo lectura sobre las tablas nuevas, si ya existe.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'respaldo_cooperativa_de_taxis') THEN
        EXECUTE 'GRANT SELECT ON ALL TABLES IN SCHEMA public TO respaldo_cooperativa_de_taxis';
        EXECUTE 'GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO respaldo_cooperativa_de_taxis';
        EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE cooperativa_de_taxis_app IN SCHEMA public GRANT SELECT ON TABLES TO respaldo_cooperativa_de_taxis';
        EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE cooperativa_de_taxis_app IN SCHEMA public GRANT SELECT ON SEQUENCES TO respaldo_cooperativa_de_taxis';
    END IF;
END
$$;
