# EF - Desarrollo Backend - SQL

Base de datos **SQL Server** del *Sistema de Gestión de Reservas para Coworking*.
Guarda la información persistente: sedes, salas, usuarios y reservas.

Repositorios del proyecto:

| Repositorio | Contenido |
| --- | --- |
| [EF---Desarrollo-Backend](https://github.com/KlausGatjens/EF---Desarrollo-Backend) | API en NestJS + TypeScript |
| **EF---Desarrollo-Backend---SQL** (este) | Scripts de SQL Server |
| [EF---Desarrollo-Backend---Redis](https://github.com/KlausGatjens/EF---Desarrollo-Backend---Redis) | Configuración y claves de Redis |

## Estructura

```
DDL/
  01_creacion_tablas.sql          Base de datos CoworkingDB y tablas
  02_creacion_indices.sql         Índices
  03_sp_registrar_reserva.sql     Procedimiento almacenado dbo.sp_RegistrarReserva
DML/
  04_carga_inicial.sql            INSERT de la carga inicial
pruebas/
  05_pruebas_sp_registrar_reserva.sql   Casos de prueba del procedimiento (opcional)
diagrama/
  diagrama_bd.png                 Diagrama de la base de datos
```

## Ejecución

Requisitos: SQL Server 2019 o superior (Developer o Express) y SQL Server
Management Studio (SSMS) o `sqlcmd`.

Abrir y ejecutar los scripts **en orden** en SSMS (F5):

1. `DDL/01_creacion_tablas.sql`
2. `DDL/02_creacion_indices.sql`
3. `DDL/03_sp_registrar_reserva.sql`
4. `DML/04_carga_inicial.sql`
5. (Opcional) `pruebas/05_pruebas_sp_registrar_reserva.sql`

O desde la terminal, con `sqlcmd` y autenticación de Windows:

```powershell
sqlcmd -S localhost -E -I -f 65001 -i DDL\01_creacion_tablas.sql,DDL\02_creacion_indices.sql,DDL\03_sp_registrar_reserva.sql,DML\04_carga_inicial.sql
```

(`-I` activa `QUOTED_IDENTIFIER` y `-f 65001` lee los archivos en UTF-8 para
conservar las tildes.)

> `01_creacion_tablas.sql` y `04_carga_inicial.sql` son re-ejecutables:
> eliminan las tablas o los datos y los vuelven a crear. **Borran la información
> existente** de `CoworkingDB`.

Para que la API se conecte, SQL Server debe tener habilitado TCP/IP (puerto 1433)
y la autenticación en modo mixto si se usa un login SQL (por ejemplo `sa`).

## Diagrama de la base de datos

![Diagrama de base de datos](diagrama/diagrama_bd.png)

```mermaid
erDiagram
    Sedes ||--o{ Salas : "tiene"
    Salas ||--o{ Reservas : "se reserva en"
    Usuarios ||--o{ Reservas : "realiza"

    Sedes {
        UNIQUEIDENTIFIER codigo PK
        NVARCHAR nombre UK
        NVARCHAR direccion
        NVARCHAR distrito
        BIT activo
        DATETIME2 fechaCreacion
    }
    Salas {
        UNIQUEIDENTIFIER codigo PK
        UNIQUEIDENTIFIER codigoSede FK
        NVARCHAR nombre
        INT capacidad
        DECIMAL precioHora
        BIT activo
        DATETIME2 fechaCreacion
    }
    Usuarios {
        UNIQUEIDENTIFIER codigo PK
        NVARCHAR keycloakId UK
        NVARCHAR nombres
        NVARCHAR correo UK
        BIT activo
        DATETIME2 fechaRegistro
    }
    Reservas {
        UNIQUEIDENTIFIER codigo PK
        UNIQUEIDENTIFIER codigoSala FK
        UNIQUEIDENTIFIER codigoUsuario FK
        DATETIME2 fechaInicio
        DATETIME2 fechaFin
        INT cantidadAsistentes
        NVARCHAR motivo
        DECIMAL montoTotal
        VARCHAR estado
        DATETIME2 fechaRegistro
        DATETIME2 fechaCancelacion
    }
```

## Tablas

| Tabla | Descripción | Restricciones principales |
| --- | --- | --- |
| `Sedes` | Locales del coworking | `nombre` único |
| `Salas` | Salas de reuniones de una sede | FK a `Sedes`; `nombre` único por sede; `capacidad` entre 1 y 500; `precioHora >= 0` |
| `Usuarios` | Personas que reservan | `correo` único y con formato; `keycloakId` único (ignorando NULL) |
| `Reservas` | Sala reservada por un usuario en un intervalo | FK a `Salas` y `Usuarios`; `fechaFin > fechaInicio`; `estado` CONFIRMADA o CANCELADA; una reserva cancelada debe tener `fechaCancelacion` |

**Autenticación con Keycloak.** Las contraseñas y los roles (admin / usuario) los
gestiona Keycloak, no la base de datos. `Usuarios.keycloakId` guarda el `sub` del
token JWT. En el primer inicio de sesión la API busca al usuario por correo y
completa su `keycloakId`; si no existe, lo registra.

**Fechas en UTC.** Todas las fechas se guardan en UTC (`DATETIME2`). La API recibe
y devuelve fechas ISO 8601. En la carga inicial, 14:00 UTC corresponde a las
09:00 en Lima (UTC-5).

## Índices

| Índice | Columnas | Uso |
| --- | --- | --- |
| `UX_Usuarios_keycloakId` | `keycloakId` (único, filtrado `IS NOT NULL`) | Identificar al usuario autenticado en cada petición |
| `IX_Salas_codigoSede` | `codigoSede` + INCLUDE | Listar las salas de una sede |
| `IX_Reservas_Sala_Fechas` | `codigoSala, fechaInicio` + INCLUDE `fechaFin, estado` | Detectar cruces de horario y consultar la disponibilidad de una sala |
| `IX_Reservas_Usuario_Fecha` | `codigoUsuario, fechaInicio DESC` + INCLUDE | "Mis reservas" y cruces de horario del usuario |

Las PK y restricciones UNIQUE crean además sus propios índices.

## Procedimiento almacenado: `dbo.sp_RegistrarReserva`

```sql
EXEC dbo.sp_RegistrarReserva
    @codigoSala         = '20000000-0000-4000-8000-000000000001',
    @codigoUsuario      = '30000000-0000-4000-8000-000000000002',
    @fechaInicio        = '2027-01-15T14:00:00',   -- UTC
    @fechaFin           = '2027-01-15T16:00:00',   -- UTC
    @cantidadAsistentes = 6,
    @motivo             = N'Reunión de planificación';
```

Valida las reglas de negocio y registra la reserva dentro de una transacción.
Calcula `montoTotal` con el precio por hora de la sala y devuelve la reserva
creada. Si una regla falla, hace `ROLLBACK` y lanza un error que la API traduce
a un código HTTP:

| Error | Regla | HTTP |
| --- | --- | --- |
| 50001 | La fecha de fin debe ser posterior a la de inicio | 400 |
| 50002 | No se puede reservar en una fecha pasada | 400 |
| 50003 | La reserva debe durar entre 30 minutos y 8 horas | 400 |
| 50004 | La cantidad de asistentes debe ser mayor a cero | 400 |
| 50005 | Los asistentes superan la capacidad de la sala | 400 |
| 50010 | La sala no existe | 404 |
| 50011 | La sala o su sede no están activas | 409 |
| 50012 | El usuario no existe o está inactivo | 404 |
| 50020 | La sala ya está reservada en ese horario | 409 |
| 50021 | El usuario ya tiene otra reserva en ese horario | 409 |

**Cruce de horarios.** Dos intervalos se cruzan si uno empieza antes de que el
otro termine (`fechaInicio < @fechaFin AND fechaFin > @fechaInicio`). Solo cuentan
las reservas `CONFIRMADA`: el horario de una reserva cancelada queda libre.

**Concurrencia.** La fila de la sala se lee con `UPDLOCK, HOLDLOCK`, que la bloquea
hasta el `COMMIT`. Si dos personas reservan la misma sala al mismo tiempo, la
segunda espera a que termine la primera y luego detecta el cruce. Así no se
registran dos reservas superpuestas.

## Carga inicial

| Tabla | Registros |
| --- | --- |
| Sedes | 3 (Miraflores, San Isidro, Barranco) |
| Salas | 8 (la Sala Olivar está inactiva) |
| Usuarios | 5 (Jorge Salazar está inactivo) |
| Reservas | 8 (una pasada y una cancelada) |

Los códigos son UUID fijos para usarlos en las pruebas de la API (`request.http`):
sedes `10000000-…`, salas `20000000-…`, usuarios `30000000-…` y reservas
`40000000-…`. Las fechas de las reservas se calculan a partir del día de
ejecución, por lo que siempre hay reservas futuras.

Para iniciar sesión en la API, crear en Keycloak usuarios con los mismos correos
(por ejemplo `admin@mythos.test` con rol admin y `ana.torres@mythos.test` con rol
usuario).

## Normalización (3FN)

- **1FN:** todas las columnas son atómicas y no hay grupos repetidos.
- **2FN:** cada tabla tiene una clave primaria simple (`codigo`), por lo que no hay
  dependencias parciales.
- **3FN:** los atributos dependen solo de la clave de su tabla. `Reservas` referencia
  a la sala y al usuario por clave foránea, sin repetir nombres, correos ni
  capacidades. La dirección de una sala se obtiene a través de su sede.

`Reservas.montoTotal` no rompe la 3FN: es el precio pactado al momento de
reservar. Si después cambia `Salas.precioHora`, las reservas anteriores conservan
su monto.
