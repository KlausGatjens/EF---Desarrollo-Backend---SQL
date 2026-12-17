/* =====================================================================
   Sistema de Gestión de Reservas para Coworking
   DDL 01 - Creación de la base de datos y las tablas
   Motor: Microsoft SQL Server 2019 o superior

   Orden de ejecución:
     1. DDL/01_creacion_tablas.sql
     2. DDL/02_creacion_indices.sql
     3. DDL/03_sp_registrar_reserva.sql
     4. DML/04_carga_inicial.sql

   ATENCIÓN: este script es re-ejecutable. Elimina y vuelve a crear las
   tablas, por lo que BORRA los datos existentes de CoworkingDB.

   Convenciones:
     - Claves primarias UNIQUEIDENTIFIER (UUID) generadas con NEWID().
     - Fechas en UTC (DATETIME2). La API convierte desde/hacia ISO 8601.
     - Nombres de restricciones explícitos: PK_, FK_, UQ_, CK_, DF_.
   ===================================================================== */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DB_ID(N'CoworkingDB') IS NULL
    CREATE DATABASE CoworkingDB;
GO

USE CoworkingDB;
GO

-- Se eliminan en orden inverso a las claves foráneas.
DROP TABLE IF EXISTS dbo.Reservas;
DROP TABLE IF EXISTS dbo.Salas;
DROP TABLE IF EXISTS dbo.Usuarios;
DROP TABLE IF EXISTS dbo.Sedes;
GO

/* ---------------------------------------------------------------------
   Sedes: locales físicos del coworking.
   --------------------------------------------------------------------- */
CREATE TABLE dbo.Sedes (
    codigo          UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Sedes_codigo DEFAULT NEWID(),
    nombre          NVARCHAR(100)    NOT NULL,
    direccion       NVARCHAR(200)    NOT NULL,
    distrito        NVARCHAR(100)    NOT NULL,
    activo          BIT              NOT NULL CONSTRAINT DF_Sedes_activo DEFAULT 1,
    fechaCreacion   DATETIME2(0)     NOT NULL CONSTRAINT DF_Sedes_fechaCreacion DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_Sedes PRIMARY KEY (codigo),
    CONSTRAINT UQ_Sedes_nombre UNIQUE (nombre)
);
GO

/* ---------------------------------------------------------------------
   Salas: salas de reuniones que pertenecen a una sede.
   --------------------------------------------------------------------- */
CREATE TABLE dbo.Salas (
    codigo          UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Salas_codigo DEFAULT NEWID(),
    codigoSede      UNIQUEIDENTIFIER NOT NULL,
    nombre          NVARCHAR(100)    NOT NULL,
    capacidad       INT              NOT NULL,
    precioHora      DECIMAL(10, 2)   NOT NULL,
    activo          BIT              NOT NULL CONSTRAINT DF_Salas_activo DEFAULT 1,
    fechaCreacion   DATETIME2(0)     NOT NULL CONSTRAINT DF_Salas_fechaCreacion DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_Salas PRIMARY KEY (codigo),
    CONSTRAINT FK_Salas_Sedes FOREIGN KEY (codigoSede) REFERENCES dbo.Sedes (codigo),
    -- Dos salas de la misma sede no pueden llamarse igual.
    CONSTRAINT UQ_Salas_sede_nombre UNIQUE (codigoSede, nombre),
    CONSTRAINT CK_Salas_capacidad CHECK (capacidad BETWEEN 1 AND 500),
    CONSTRAINT CK_Salas_precioHora CHECK (precioHora >= 0)
);
GO

/* ---------------------------------------------------------------------
   Usuarios: personas que reservan. La autenticación la realiza Keycloak;
   keycloakId guarda el "sub" del token JWT y se completa en el primer
   inicio de sesión (por eso admite NULL en la carga inicial).
   Los roles (admin / usuario) viven en Keycloak, no se duplican aquí.
   --------------------------------------------------------------------- */
CREATE TABLE dbo.Usuarios (
    codigo          UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Usuarios_codigo DEFAULT NEWID(),
    keycloakId      NVARCHAR(64)     NULL,
    nombres         NVARCHAR(100)    NOT NULL,
    correo          NVARCHAR(150)    NOT NULL,
    activo          BIT              NOT NULL CONSTRAINT DF_Usuarios_activo DEFAULT 1,
    fechaRegistro   DATETIME2(0)     NOT NULL CONSTRAINT DF_Usuarios_fechaRegistro DEFAULT SYSUTCDATETIME(),

    CONSTRAINT PK_Usuarios PRIMARY KEY (codigo),
    CONSTRAINT UQ_Usuarios_correo UNIQUE (correo),
    CONSTRAINT CK_Usuarios_correo CHECK (correo LIKE N'_%@_%._%')
    -- La unicidad de keycloakId (ignorando NULL) se define como índice
    -- filtrado en DDL/02_creacion_indices.sql.
);
GO

/* ---------------------------------------------------------------------
   Reservas: una sala reservada por un usuario en un intervalo de tiempo.
   Se registran SOLO mediante dbo.sp_RegistrarReserva, que valida
   disponibilidad, capacidad y cruces de horario dentro de una transacción.
   montoTotal se guarda porque el precio de la sala puede cambiar después:
   es el precio pactado al momento de reservar (dato histórico).
   --------------------------------------------------------------------- */
CREATE TABLE dbo.Reservas (
    codigo              UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Reservas_codigo DEFAULT NEWID(),
    codigoSala          UNIQUEIDENTIFIER NOT NULL,
    codigoUsuario       UNIQUEIDENTIFIER NOT NULL,
    fechaInicio         DATETIME2(0)     NOT NULL,
    fechaFin            DATETIME2(0)     NOT NULL,
    cantidadAsistentes  INT              NOT NULL,
    motivo              NVARCHAR(200)    NULL,
    montoTotal          DECIMAL(10, 2)   NOT NULL,
    estado              VARCHAR(20)      NOT NULL CONSTRAINT DF_Reservas_estado DEFAULT 'CONFIRMADA',
    fechaRegistro       DATETIME2(0)     NOT NULL CONSTRAINT DF_Reservas_fechaRegistro DEFAULT SYSUTCDATETIME(),
    fechaCancelacion    DATETIME2(0)     NULL,

    CONSTRAINT PK_Reservas PRIMARY KEY (codigo),
    CONSTRAINT FK_Reservas_Salas FOREIGN KEY (codigoSala) REFERENCES dbo.Salas (codigo),
    CONSTRAINT FK_Reservas_Usuarios FOREIGN KEY (codigoUsuario) REFERENCES dbo.Usuarios (codigo),
    CONSTRAINT CK_Reservas_fechas CHECK (fechaFin > fechaInicio),
    CONSTRAINT CK_Reservas_asistentes CHECK (cantidadAsistentes > 0),
    CONSTRAINT CK_Reservas_montoTotal CHECK (montoTotal >= 0),
    CONSTRAINT CK_Reservas_estado CHECK (estado IN ('CONFIRMADA', 'CANCELADA')),
    -- Una reserva cancelada debe tener fecha de cancelación y una
    -- confirmada no.
    CONSTRAINT CK_Reservas_cancelacion CHECK (
        (estado = 'CONFIRMADA' AND fechaCancelacion IS NULL) OR
        (estado = 'CANCELADA'  AND fechaCancelacion IS NOT NULL)
    )
);
GO

PRINT N'Tablas creadas: Sedes, Salas, Usuarios, Reservas.';
GO
