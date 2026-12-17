/* =====================================================================
   Sistema de Gestión de Reservas para Coworking
   Pruebas de dbo.sp_RegistrarReserva (opcional, para evidencias)
   Requiere: DDL/01..03 y DML/04 ejecutados.

   Ejecuta casos válidos y casos que deben fallar y muestra una tabla con
   el resultado esperado y el obtenido. Al final elimina las reservas
   creadas por las pruebas (motivo que empieza con "PRUEBA - "), así la
   carga inicial queda igual.
   ===================================================================== */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET NOCOUNT ON;
GO

USE CoworkingDB;
GO

DECLARE @resultados TABLE (
    caso      INT,
    prueba    NVARCHAR(100),
    esperado  NVARCHAR(20),
    obtenido  NVARCHAR(20),
    mensaje   NVARCHAR(400)
);

-- Datos de la carga inicial
DECLARE @salaHuaca     UNIQUEIDENTIFIER = '20000000-0000-4000-8000-000000000002',
        @cabinaFocus   UNIQUEIDENTIFIER = '20000000-0000-4000-8000-000000000003',
        @salaOlivar    UNIQUEIDENTIFIER = '20000000-0000-4000-8000-000000000006',
        @salaPuente    UNIQUEIDENTIFIER = '20000000-0000-4000-8000-000000000008',
        @salaInexist   UNIQUEIDENTIFIER = '20000000-0000-4000-8000-000000000999',
        @ana           UNIQUEIDENTIFIER = '30000000-0000-4000-8000-000000000002',
        @luis          UNIQUEIDENTIFIER = '30000000-0000-4000-8000-000000000003',
        @carla         UNIQUEIDENTIFIER = '30000000-0000-4000-8000-000000000004',
        @jorgeInactivo UNIQUEIDENTIFIER = '30000000-0000-4000-8000-000000000005';

DECLARE @hoy    DATETIME2(0) = CAST(CAST(SYSUTCDATETIME() AS DATE) AS DATETIME2(0));
DECLARE @manana DATETIME2(0) = DATEADD(DAY, 1, @hoy);
DECLARE @ayer   DATETIME2(0) = DATEADD(DAY, -1, @hoy);
DECLARE @ini DATETIME2(0), @fin DATETIME2(0);

/* Caso 1: reserva válida - Carla, Sala Huaca, mañana 14:00-15:00 (Lima) */
SELECT @ini = DATEADD(HOUR, 19, @manana), @fin = DATEADD(HOUR, 20, @manana);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaHuaca, @carla, @ini, @fin, 4, N'PRUEBA - reserva válida';
    INSERT INTO @resultados VALUES (1, N'Reserva válida', N'OK', N'OK', N'Registrada');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (1, N'Reserva válida', N'OK', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 2: mismo horario y sala por otro usuario -> sala ocupada */
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaHuaca, @luis, @ini, @fin, 2, N'PRUEBA - sala ocupada';
    INSERT INTO @resultados VALUES (2, N'Sala ocupada', N'50020', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (2, N'Sala ocupada', N'50020', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 3: Ana ya tiene reserva mañana 09:00-11:00 en otra sala */
SELECT @ini = DATEADD(HOUR, 15, @manana), @fin = DATEADD(HOUR, 16, @manana);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaPuente, @ana, @ini, @fin, 2, N'PRUEBA - usuario ocupado';
    INSERT INTO @resultados VALUES (3, N'Usuario con otra reserva a la misma hora', N'50021', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (3, N'Usuario con otra reserva a la misma hora', N'50021', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 4: asistentes superan la capacidad (Cabina Focus = 2) */
SELECT @ini = DATEADD(HOUR, 20, @manana), @fin = DATEADD(HOUR, 21, @manana);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @cabinaFocus, @luis, @ini, @fin, 5, N'PRUEBA - capacidad';
    INSERT INTO @resultados VALUES (4, N'Supera la capacidad', N'50005', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (4, N'Supera la capacidad', N'50005', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 5: fecha pasada */
SELECT @ini = DATEADD(HOUR, 20, @ayer), @fin = DATEADD(HOUR, 21, @ayer);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaHuaca, @luis, @ini, @fin, 2, N'PRUEBA - fecha pasada';
    INSERT INTO @resultados VALUES (5, N'Fecha pasada', N'50002', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (5, N'Fecha pasada', N'50002', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 6: sala inactiva (Sala Olivar en mantenimiento) */
SELECT @ini = DATEADD(HOUR, 20, @manana), @fin = DATEADD(HOUR, 21, @manana);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaOlivar, @luis, @ini, @fin, 2, N'PRUEBA - sala inactiva';
    INSERT INTO @resultados VALUES (6, N'Sala inactiva', N'50011', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (6, N'Sala inactiva', N'50011', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 7: sala inexistente */
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaInexist, @luis, @ini, @fin, 2, N'PRUEBA - sala inexistente';
    INSERT INTO @resultados VALUES (7, N'Sala inexistente', N'50010', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (7, N'Sala inexistente', N'50010', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 8: usuario inactivo */
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaPuente, @jorgeInactivo, @ini, @fin, 2, N'PRUEBA - usuario inactivo';
    INSERT INTO @resultados VALUES (8, N'Usuario inactivo', N'50012', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (8, N'Usuario inactivo', N'50012', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 9: duración menor a 30 minutos */
SELECT @fin = DATEADD(MINUTE, 15, @ini);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaPuente, @luis, @ini, @fin, 2, N'PRUEBA - duración';
    INSERT INTO @resultados VALUES (9, N'Duración menor a 30 min', N'50003', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (9, N'Duración menor a 30 min', N'50003', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 10: fin anterior al inicio */
SELECT @fin = DATEADD(HOUR, -1, @ini);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaPuente, @luis, @ini, @fin, 2, N'PRUEBA - fechas invertidas';
    INSERT INTO @resultados VALUES (10, N'Fin anterior al inicio', N'50001', N'OK', N'Registrada (no debía)');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (10, N'Fin anterior al inicio', N'50001', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Caso 11: el horario de una reserva CANCELADA se puede volver a reservar
   (Sala Puente, mañana 09:00-10:00, la reserva de Luis está cancelada) */
SELECT @ini = DATEADD(HOUR, 14, @manana), @fin = DATEADD(HOUR, 15, @manana);
BEGIN TRY
    EXEC dbo.sp_RegistrarReserva @salaPuente, @carla, @ini, @fin, 3, N'PRUEBA - horario liberado';
    INSERT INTO @resultados VALUES (11, N'Horario de reserva cancelada', N'OK', N'OK', N'Registrada');
END TRY
BEGIN CATCH
    INSERT INTO @resultados VALUES (11, N'Horario de reserva cancelada', N'OK', CAST(ERROR_NUMBER() AS NVARCHAR(20)), ERROR_MESSAGE());
END CATCH;

/* Resultado */
SELECT caso, prueba, esperado, obtenido,
       CASE WHEN esperado = obtenido THEN N'APROBADO' ELSE N'FALLIDO' END AS estado,
       mensaje
FROM @resultados
ORDER BY caso;

/* Limpieza: elimina solo las reservas creadas por estas pruebas */
DELETE FROM dbo.Reservas WHERE motivo LIKE N'PRUEBA - %';
GO
