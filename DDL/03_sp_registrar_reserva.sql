/* =====================================================================
   Sistema de Gestión de Reservas para Coworking
   DDL 03 - Procedimiento almacenado: registrar una reserva
   Requiere: DDL/01_creacion_tablas.sql y DDL/02_creacion_indices.sql

   dbo.sp_RegistrarReserva valida y registra una reserva dentro de una
   transacción. Si alguna regla falla lanza un error con THROW y hace
   ROLLBACK. La API (NestJS) traduce cada número de error a un código HTTP:

   | Error | Regla                                              | HTTP |
   |-------|----------------------------------------------------|------|
   | 50001 | La fecha de fin debe ser posterior a la de inicio  | 400  |
   | 50002 | No se puede reservar en una fecha pasada           | 400  |
   | 50003 | Duración fuera de rango (30 min a 8 h)             | 400  |
   | 50004 | Cantidad de asistentes inválida                    | 400  |
   | 50005 | Los asistentes superan la capacidad de la sala     | 400  |
   | 50010 | La sala no existe                                  | 404  |
   | 50011 | La sala o su sede no están activas                 | 409  |
   | 50012 | El usuario no existe o está inactivo               | 404  |
   | 50020 | La sala ya está reservada en ese horario           | 409  |
   | 50021 | El usuario ya tiene otra reserva en ese horario    | 409  |

   Concurrencia: la fila de la sala se bloquea con UPDLOCK + HOLDLOCK hasta
   el COMMIT. Si dos personas reservan la misma sala al mismo tiempo, la
   segunda transacción espera a la primera y luego ve su reserva, por lo
   que nunca se registran dos reservas cruzadas.

   Las fechas se reciben y se guardan en UTC.
   ===================================================================== */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE CoworkingDB;
GO

CREATE OR ALTER PROCEDURE dbo.sp_RegistrarReserva
    @codigoSala          UNIQUEIDENTIFIER,
    @codigoUsuario       UNIQUEIDENTIFIER,
    @fechaInicio         DATETIME2(0),
    @fechaFin            DATETIME2(0),
    @cantidadAsistentes  INT,
    @motivo              NVARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    -- Ante cualquier error en tiempo de ejecución se revierte la transacción.
    SET XACT_ABORT ON;

    /* -------- 1. Validaciones que no necesitan consultar tablas -------- */
    IF @fechaInicio IS NULL OR @fechaFin IS NULL OR @fechaFin <= @fechaInicio
        THROW 50001, N'La fecha de fin debe ser posterior a la fecha de inicio.', 1;

    IF @fechaInicio < SYSUTCDATETIME()
        THROW 50002, N'No se puede reservar en una fecha pasada.', 1;

    DECLARE @minutos INT = DATEDIFF(MINUTE, @fechaInicio, @fechaFin);
    IF @minutos < 30 OR @minutos > 480
        THROW 50003, N'La reserva debe durar entre 30 minutos y 8 horas.', 1;

    IF @cantidadAsistentes IS NULL OR @cantidadAsistentes <= 0
        THROW 50004, N'La cantidad de asistentes debe ser mayor a cero.', 1;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    BEGIN TRY
        BEGIN TRANSACTION;

        /* -------- 2. Sala: existe, está activa y tiene capacidad -------- */
        DECLARE @capacidad  INT,
                @precioHora DECIMAL(10, 2),
                @disponible BIT;

        -- UPDLOCK + HOLDLOCK: bloquea la sala hasta el COMMIT para que
        -- otra transacción no registre una reserva cruzada a la vez.
        SELECT @capacidad  = s.capacidad,
               @precioHora = s.precioHora,
               @disponible = CASE WHEN s.activo = 1 AND se.activo = 1 THEN 1 ELSE 0 END
        FROM dbo.Salas AS s WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN dbo.Sedes AS se ON se.codigo = s.codigoSede
        WHERE s.codigo = @codigoSala;

        IF @capacidad IS NULL
            THROW 50010, N'La sala no existe.', 1;

        IF @disponible = 0
            THROW 50011, N'La sala no está disponible para reservas.', 1;

        IF @cantidadAsistentes > @capacidad
            THROW 50005, N'La cantidad de asistentes supera la capacidad de la sala.', 1;

        /* -------- 3. Usuario: existe y está activo -------- */
        IF NOT EXISTS (
            SELECT 1 FROM dbo.Usuarios
            WHERE codigo = @codigoUsuario AND activo = 1
        )
            THROW 50012, N'El usuario no existe o está inactivo.', 1;

        /* -------- 4. Cruces de horario (solo reservas confirmadas) -------- */
        -- Dos intervalos se cruzan si uno empieza antes de que el otro termine.
        IF EXISTS (
            SELECT 1 FROM dbo.Reservas
            WHERE codigoSala = @codigoSala
              AND estado = 'CONFIRMADA'
              AND fechaInicio < @fechaFin
              AND fechaFin > @fechaInicio
        )
            THROW 50020, N'La sala ya está reservada en ese horario.', 1;

        IF EXISTS (
            SELECT 1 FROM dbo.Reservas
            WHERE codigoUsuario = @codigoUsuario
              AND estado = 'CONFIRMADA'
              AND fechaInicio < @fechaFin
              AND fechaFin > @fechaInicio
        )
            THROW 50021, N'Ya tienes otra reserva en ese horario.', 1;

        /* -------- 5. Registro -------- */
        DECLARE @codigo UNIQUEIDENTIFIER = NEWID();
        DECLARE @montoTotal DECIMAL(10, 2) =
            CAST(ROUND(@precioHora * @minutos / 60.0, 2) AS DECIMAL(10, 2));

        INSERT INTO dbo.Reservas (
            codigo, codigoSala, codigoUsuario, fechaInicio, fechaFin,
            cantidadAsistentes, motivo, montoTotal, estado
        )
        VALUES (
            @codigo, @codigoSala, @codigoUsuario, @fechaInicio, @fechaFin,
            @cantidadAsistentes, @motivo, @montoTotal, 'CONFIRMADA'
        );

        COMMIT TRANSACTION;

        /* -------- 6. Devuelve la reserva registrada -------- */
        SELECT r.codigo,
               r.codigoSala,
               s.nombre AS nombreSala,
               r.codigoUsuario,
               r.fechaInicio,
               r.fechaFin,
               r.cantidadAsistentes,
               r.motivo,
               r.montoTotal,
               r.estado,
               r.fechaRegistro
        FROM dbo.Reservas AS r
        INNER JOIN dbo.Salas AS s ON s.codigo = r.codigoSala
        WHERE r.codigo = @codigo;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        -- Relanza el error original (mismo número y mensaje) hacia la API.
        THROW;
    END CATCH
END;
GO

PRINT N'Procedimiento creado: dbo.sp_RegistrarReserva.';
GO
