/* =====================================================================
   Sistema de Gestión de Reservas para Coworking
   DML 04 - Carga inicial de información (INSERT)
   Requiere: los tres scripts de la carpeta DDL.

   - Es re-ejecutable: vacía las tablas y vuelve a insertar los datos.
   - Los códigos (UUID) son fijos para poder usarlos en request.http:
       Sedes    10000000-0000-4000-8000-0000000000XX
       Salas    20000000-0000-4000-8000-0000000000XX
       Usuarios 30000000-0000-4000-8000-0000000000XX
       Reservas 40000000-0000-4000-8000-0000000000XX
   - Las fechas de las reservas se calculan a partir de HOY, así siempre
     hay reservas futuras sin importar cuándo se ejecute el script.
     Se guardan en UTC: 14:00 UTC = 09:00 hora de Lima (UTC-5).
   - keycloakId queda en NULL: la API lo completa la primera vez que el
     usuario inicia sesión en Keycloak con el mismo correo.
   ===================================================================== */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

USE CoworkingDB;
GO

BEGIN TRANSACTION;

-- Limpieza en orden inverso a las claves foráneas.
DELETE FROM dbo.Reservas;
DELETE FROM dbo.Salas;
DELETE FROM dbo.Usuarios;
DELETE FROM dbo.Sedes;

/* ---------------------------------------------------------------------
   Sedes
   --------------------------------------------------------------------- */
INSERT INTO dbo.Sedes (codigo, nombre, direccion, distrito, activo) VALUES
    ('10000000-0000-4000-8000-000000000001', N'Sede Miraflores', N'Av. José Larco 1232',     N'Miraflores', 1),
    ('10000000-0000-4000-8000-000000000002', N'Sede San Isidro', N'Calle Las Begonias 441',  N'San Isidro', 1),
    ('10000000-0000-4000-8000-000000000003', N'Sede Barranco',   N'Av. Almirante Grau 320',  N'Barranco',   1);

/* ---------------------------------------------------------------------
   Salas (la Sala Olivar está inactiva: en mantenimiento)
   --------------------------------------------------------------------- */
INSERT INTO dbo.Salas (codigo, codigoSede, nombre, capacidad, precioHora, activo) VALUES
    ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', N'Sala Pacífico',    12, 60.00, 1),
    ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', N'Sala Huaca',        6, 35.00, 1),
    ('20000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000001', N'Cabina Focus',      2, 15.00, 1),
    ('20000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000002', N'Sala Directorio',  20, 90.00, 1),
    ('20000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000002', N'Sala Innovación',   8, 45.00, 1),
    ('20000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000002', N'Sala Olivar',       4, 25.00, 0),
    ('20000000-0000-4000-8000-000000000007', '10000000-0000-4000-8000-000000000003', N'Sala Bajada',      10, 50.00, 1),
    ('20000000-0000-4000-8000-000000000008', '10000000-0000-4000-8000-000000000003', N'Sala Puente',       4, 25.00, 1);

/* ---------------------------------------------------------------------
   Usuarios (Jorge Salazar está inactivo)
   Crear en Keycloak usuarios con estos mismos correos para iniciar sesión.
   --------------------------------------------------------------------- */
INSERT INTO dbo.Usuarios (codigo, keycloakId, nombres, correo, activo) VALUES
    ('30000000-0000-4000-8000-000000000001', NULL, N'Administrador Coworking', N'admin@mythos.test',         1),
    ('30000000-0000-4000-8000-000000000002', NULL, N'Ana Torres',              N'ana.torres@mythos.test',    1),
    ('30000000-0000-4000-8000-000000000003', NULL, N'Luis Ramírez',            N'luis.ramirez@mythos.test',  1),
    ('30000000-0000-4000-8000-000000000004', NULL, N'Carla Mendoza',           N'carla.mendoza@mythos.test', 1),
    ('30000000-0000-4000-8000-000000000005', NULL, N'Jorge Salazar',           N'jorge.salazar@mythos.test', 0);

/* ---------------------------------------------------------------------
   Reservas
   montoTotal = precioHora de la sala x horas reservadas.
   --------------------------------------------------------------------- */
DECLARE @hoy DATETIME2(0) = CAST(CAST(SYSUTCDATETIME() AS DATE) AS DATETIME2(0));
DECLARE @ayer         DATETIME2(0) = DATEADD(DAY, -1, @hoy);
DECLARE @manana       DATETIME2(0) = DATEADD(DAY,  1, @hoy);
DECLARE @pasadoManana DATETIME2(0) = DATEADD(DAY,  2, @hoy);
DECLARE @en3Dias      DATETIME2(0) = DATEADD(DAY,  3, @hoy);

INSERT INTO dbo.Reservas (
    codigo, codigoSala, codigoUsuario, fechaInicio, fechaFin,
    cantidadAsistentes, motivo, montoTotal, estado, fechaRegistro, fechaCancelacion
) VALUES
    -- Mañana 09:00-11:00 (Lima) - Ana - Sala Pacífico (60.00 x 2 h)
    ('40000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000002',
     DATEADD(HOUR, 14, @manana), DATEADD(HOUR, 16, @manana), 8, N'Planificación trimestral', 120.00,
     'CONFIRMADA', DATEADD(DAY, -2, @hoy), NULL),

    -- Mañana 11:00-12:00 - Luis - Sala Pacífico (60.00 x 1 h)
    ('40000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000003',
     DATEADD(HOUR, 16, @manana), DATEADD(HOUR, 17, @manana), 5, N'Entrevista con cliente', 60.00,
     'CONFIRMADA', DATEADD(DAY, -1, @hoy), NULL),

    -- Mañana 10:00-13:00 - Carla - Sala Directorio (90.00 x 3 h)
    ('40000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000004', '30000000-0000-4000-8000-000000000004',
     DATEADD(HOUR, 15, @manana), DATEADD(HOUR, 18, @manana), 15, N'Directorio mensual', 270.00,
     'CONFIRMADA', DATEADD(DAY, -5, @hoy), NULL),

    -- Pasado mañana 09:00-10:30 - Ana - Sala Innovación (45.00 x 1.5 h)
    ('40000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000005', '30000000-0000-4000-8000-000000000002',
     DATEADD(HOUR, 14, @pasadoManana), DATEADD(MINUTE, 90, DATEADD(HOUR, 14, @pasadoManana)), 6, N'Sprint review', 67.50,
     'CONFIRMADA', DATEADD(DAY, -1, @hoy), NULL),

    -- Pasado mañana 14:00-16:00 - Luis - Cabina Focus (15.00 x 2 h)
    ('40000000-0000-4000-8000-000000000005', '20000000-0000-4000-8000-000000000003', '30000000-0000-4000-8000-000000000003',
     DATEADD(HOUR, 19, @pasadoManana), DATEADD(HOUR, 21, @pasadoManana), 1, N'Trabajo enfocado', 30.00,
     'CONFIRMADA', @hoy, NULL),

    -- En 3 días 09:00-11:00 - Carla - Sala Bajada (50.00 x 2 h)
    ('40000000-0000-4000-8000-000000000006', '20000000-0000-4000-8000-000000000007', '30000000-0000-4000-8000-000000000004',
     DATEADD(HOUR, 14, @en3Dias), DATEADD(HOUR, 16, @en3Dias), 9, N'Taller de diseño', 100.00,
     'CONFIRMADA', @hoy, NULL),

    -- Ayer 09:00-10:00 - Ana - Sala Huaca (reserva ya pasada) (35.00 x 1 h)
    ('40000000-0000-4000-8000-000000000007', '20000000-0000-4000-8000-000000000002', '30000000-0000-4000-8000-000000000002',
     DATEADD(HOUR, 14, @ayer), DATEADD(HOUR, 15, @ayer), 4, N'Reunión de equipo', 35.00,
     'CONFIRMADA', DATEADD(DAY, -4, @hoy), NULL),

    -- Mañana 09:00-10:00 - Luis - Sala Puente (CANCELADA: libera el horario)
    ('40000000-0000-4000-8000-000000000008', '20000000-0000-4000-8000-000000000008', '30000000-0000-4000-8000-000000000003',
     DATEADD(HOUR, 14, @manana), DATEADD(HOUR, 15, @manana), 3, N'Llamada con proveedor', 25.00,
     'CANCELADA', DATEADD(DAY, -3, @hoy), DATEADD(DAY, -1, @hoy));

COMMIT TRANSACTION;
GO

/* ---------------------------------------------------------------------
   Verificación rápida
   --------------------------------------------------------------------- */
SELECT N'Sedes' AS tabla, COUNT(*) AS registros FROM dbo.Sedes
UNION ALL SELECT N'Salas',    COUNT(*) FROM dbo.Salas
UNION ALL SELECT N'Usuarios', COUNT(*) FROM dbo.Usuarios
UNION ALL SELECT N'Reservas', COUNT(*) FROM dbo.Reservas;
GO
