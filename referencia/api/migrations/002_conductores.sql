-- Conductores sintéticos de la cooperativa de taxis.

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
    ('LIC-0005', 'Elena Cruz',  '+57-310-565-7878', TRUE);
