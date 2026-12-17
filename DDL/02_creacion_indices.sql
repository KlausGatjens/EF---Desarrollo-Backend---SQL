/* =====================================================================
   Sistema de Gestión de Reservas para Coworking
   DDL 02 - Creación de índices
   Requiere: DDL/01_creacion_tablas.sql

   Las PK y las restricciones UNIQUE ya crean sus propios índices
   (PK_*, UQ_*). Aquí se agregan los índices que aceleran las consultas
   que hacen la API y el procedimiento almacenado.
   ===================================================================== */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE CoworkingDB;
GO

/* ---------------------------------------------------------------------
   UX_Usuarios_keycloakId
   Un mismo usuario de Keycloak solo puede vincularse a un registro.
   Es FILTRADO para permitir varios NULL (usuarios de la carga inicial que
   aún no iniciaron sesión). La API busca por esta columna en cada
   petición autenticada.
   --------------------------------------------------------------------- */
DROP INDEX IF EXISTS UX_Usuarios_keycloakId ON dbo.Usuarios;
CREATE UNIQUE NONCLUSTERED INDEX UX_Usuarios_keycloakId
    ON dbo.Usuarios (keycloakId)
    WHERE keycloakId IS NOT NULL;
GO

/* ---------------------------------------------------------------------
   IX_Salas_codigoSede
   Listar las salas de una sede (GET /salas?sede=...).
   --------------------------------------------------------------------- */
DROP INDEX IF EXISTS IX_Salas_codigoSede ON dbo.Salas;
CREATE NONCLUSTERED INDEX IX_Salas_codigoSede
    ON dbo.Salas (codigoSede)
    INCLUDE (nombre, capacidad, precioHora, activo);
GO

/* ---------------------------------------------------------------------
   IX_Reservas_Sala_Fechas
   Índice principal del negocio. Lo usa sp_RegistrarReserva para detectar
   cruces de horario:
       WHERE codigoSala = @sala AND fechaInicio < @fin AND fechaFin > @inicio
   y la API para consultar la disponibilidad de una sala en un día.
   --------------------------------------------------------------------- */
DROP INDEX IF EXISTS IX_Reservas_Sala_Fechas ON dbo.Reservas;
CREATE NONCLUSTERED INDEX IX_Reservas_Sala_Fechas
    ON dbo.Reservas (codigoSala, fechaInicio)
    INCLUDE (fechaFin, estado);
GO

/* ---------------------------------------------------------------------
   IX_Reservas_Usuario_Fecha
   "Mis reservas" ordenadas de la más reciente a la más antigua y la
   validación de que un usuario no tenga dos reservas a la misma hora.
   --------------------------------------------------------------------- */
DROP INDEX IF EXISTS IX_Reservas_Usuario_Fecha ON dbo.Reservas;
CREATE NONCLUSTERED INDEX IX_Reservas_Usuario_Fecha
    ON dbo.Reservas (codigoUsuario, fechaInicio DESC)
    INCLUDE (codigoSala, fechaFin, estado);
GO

PRINT N'Índices creados: UX_Usuarios_keycloakId, IX_Salas_codigoSede, IX_Reservas_Sala_Fechas, IX_Reservas_Usuario_Fecha.';
GO
