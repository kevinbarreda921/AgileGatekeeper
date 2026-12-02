-- ==============================================================================
-- Script Maestro de Despliegue: 00_master_deploy.sql
-- Proyecto: Agile Gatekeeper | Base de Datos: db_agile_gatekeeper
-- Contenido (todo-en-uno, generado concatenando en orden):
--   01_security_login_init.sql  -> usuario, rol, usuario_rol, login
--   02_security_menu_rol.sql    -> menu, rol_menu, roles y permisos
--   03_backlog_solicitudes.sql  -> solicitudes, detalles, estados, SLA y notificaciones
-- Ejecutar: sqlcmd -S <servidor> -E -f 65001 -i 00_master_deploy.sql
-- ==============================================================================
-- ==============================================================================
-- Script 01: Inicialización de Seguridad, Roles y Autenticación (Login)
-- Proyecto: Agile Gatekeeper
-- Base de Datos: db_agile_gatekeeper
-- Convención: snake_case estricto con prefijos de tipo de dato
-- Regla Obligatoria: Toda tabla incluye los 5 campos de auditoría y estado:
--   [bo_flag_activo], [dt_fecha_registro], [vc_usuario_creacion],
--   [dt_fecha_actualizacion], [vc_usuario_actualizacion]
-- ==============================================================================

USE master;
GO

IF NOT EXISTS (SELECT 1 FROM sys.databases WHERE name = N'db_agile_gatekeeper')
BEGIN
    CREATE DATABASE db_agile_gatekeeper;
    PRINT 'Base de datos db_agile_gatekeeper creada.';
END
GO

USE db_agile_gatekeeper;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Esquema de Seguridad
IF SCHEMA_ID(N'security') IS NULL
    EXEC(N'CREATE SCHEMA security');
GO

-- ------------------------------------------------------------------------------
-- 2. Limpieza de tablas existentes para recreación limpia
-- (incluye tablas dependientes de scripts 02 y 03 para permitir re-ejecución)
-- ------------------------------------------------------------------------------
IF OBJECT_ID(N'notification.notificacion', N'U') IS NOT NULL
    DROP TABLE notification.notificacion;
GO

IF OBJECT_ID(N'backlog.requerimiento_detalle', N'U') IS NOT NULL
    DROP TABLE backlog.requerimiento_detalle;
GO

IF OBJECT_ID(N'backlog.requerimiento', N'U') IS NOT NULL
    DROP TABLE backlog.requerimiento;
GO

IF OBJECT_ID(N'backlog.estado_requerimiento', N'U') IS NOT NULL
    DROP TABLE backlog.estado_requerimiento;
GO

IF OBJECT_ID(N'security.rol_menu', N'U') IS NOT NULL
    DROP TABLE security.rol_menu;
GO

IF OBJECT_ID(N'security.menu', N'U') IS NOT NULL
    DROP TABLE security.menu;
GO

IF OBJECT_ID(N'security.usuario_rol', N'U') IS NOT NULL
    DROP TABLE security.usuario_rol;
GO

IF OBJECT_ID(N'security.usuario', N'U') IS NOT NULL
    DROP TABLE security.usuario;
GO

IF OBJECT_ID(N'security.rol', N'U') IS NOT NULL
    DROP TABLE security.rol;
GO

-- ------------------------------------------------------------------------------
-- 3. Tabla: security.rol (Roles del Sistema)
-- ------------------------------------------------------------------------------
CREATE TABLE security.rol
(
    in_rol_id INT IDENTITY(1,1) NOT NULL,
    vc_codigo VARCHAR(50) NOT NULL,
    vc_nombre VARCHAR(100) NOT NULL,
    vc_descripcion VARCHAR(255) NULL,
    
    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL 
        CONSTRAINT df_rol_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL 
        CONSTRAINT df_rol_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_rol
        PRIMARY KEY (in_rol_id),

    CONSTRAINT uq_rol_codigo
        UNIQUE (vc_codigo)
);
GO

-- ------------------------------------------------------------------------------
-- 4. Tabla Principal: security.usuario
-- ------------------------------------------------------------------------------
CREATE TABLE security.usuario
(
    in_usuario_id INT IDENTITY(1,1) NOT NULL,
    vc_nombre VARCHAR(100) NOT NULL,
    vc_apellido VARCHAR(100) NOT NULL,
    vc_correo VARCHAR(255) NOT NULL,
    vc_password_hash VARCHAR(255) NULL,
    vc_tenant_id VARCHAR(100) NULL, -- Tenant ID de Microsoft Entra / Organización
    vc_ubicacion VARCHAR(150) NULL,
    vc_avatar_url VARCHAR(500) NULL,
    bo_flag_entra_id BIT NOT NULL 
        CONSTRAINT df_usuario_entra_id DEFAULT (0),
    dt_fecha_ultimo_login DATETIME2(3) NULL,

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL 
        CONSTRAINT df_usuario_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL 
        CONSTRAINT df_usuario_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_usuario
        PRIMARY KEY (in_usuario_id),

    CONSTRAINT uq_usuario_correo
        UNIQUE (vc_correo)
);
GO

-- ------------------------------------------------------------------------------
-- 5. Tabla Intermedia: security.usuario_rol (Relación Muchos a Muchos)
-- ------------------------------------------------------------------------------
CREATE TABLE security.usuario_rol
(
    in_usuario_id INT NOT NULL,
    in_rol_id INT NOT NULL,

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL 
        CONSTRAINT df_usuario_rol_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL 
        CONSTRAINT df_usuario_rol_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_usuario_rol
        PRIMARY KEY (in_usuario_id, in_rol_id),

    CONSTRAINT fk_usuario_rol_usuario
        FOREIGN KEY (in_usuario_id) 
        REFERENCES security.usuario (in_usuario_id)
        ON DELETE CASCADE,

    CONSTRAINT fk_usuario_rol_rol
        FOREIGN KEY (in_rol_id) 
        REFERENCES security.rol (in_rol_id)
        ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------------------------
-- 6. Índices de Desempeño
-- ------------------------------------------------------------------------------
CREATE NONCLUSTERED INDEX ix_usuario_correo 
    ON security.usuario (vc_correo) 
    INCLUDE (bo_flag_activo, vc_nombre, vc_apellido, vc_tenant_id);
GO

CREATE NONCLUSTERED INDEX ix_usuario_tenant 
    ON security.usuario (vc_tenant_id) 
    WHERE vc_tenant_id IS NOT NULL;
GO

CREATE NONCLUSTERED INDEX ix_rol_codigo 
    ON security.rol (vc_codigo);
GO

CREATE NONCLUSTERED INDEX ix_usuario_rol_activo 
    ON security.usuario_rol (in_usuario_id, in_rol_id, bo_flag_activo);
GO

-- ------------------------------------------------------------------------------
-- 7. Stored Procedure: security.sp_login_local
-- Autenticación clásica por correo y contraseña
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_login_local
    @vc_correo VARCHAR(255),
    @vc_password_hash VARCHAR(255)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @in_usuario_id INT;

    SELECT TOP 1
        @in_usuario_id = in_usuario_id
    FROM security.usuario
    WHERE vc_correo = @vc_correo
      AND vc_password_hash = @vc_password_hash
      AND bo_flag_activo = 1;

    IF @in_usuario_id IS NOT NULL
    BEGIN
        UPDATE security.usuario
        SET dt_fecha_ultimo_login = SYSUTCDATETIME()
        WHERE in_usuario_id = @in_usuario_id;

        SELECT
            u.in_usuario_id,
            u.vc_nombre,
            u.vc_apellido,
            u.vc_correo,
            u.vc_tenant_id,
            u.vc_ubicacion,
            u.vc_avatar_url,
            ISNULL(r.vc_codigo, 'usuario') AS vc_rol_codigo,
            ISNULL(r.vc_nombre, 'Usuario') AS vc_rol_nombre,
            ISNULL((
                SELECT STRING_AGG(r2.vc_codigo, ',')
                FROM security.usuario_rol ur2
                INNER JOIN security.rol r2 ON r2.in_rol_id = ur2.in_rol_id AND r2.bo_flag_activo = 1
                WHERE ur2.in_usuario_id = u.in_usuario_id AND ur2.bo_flag_activo = 1
            ), '') AS vc_roles_codigos,
            u.bo_flag_activo,
            u.bo_flag_entra_id,
            u.dt_fecha_registro,
            u.vc_usuario_creacion,
            u.dt_fecha_actualizacion,
            u.vc_usuario_actualizacion,
            u.dt_fecha_ultimo_login
        FROM security.usuario u
        LEFT JOIN security.usuario_rol ur 
            ON u.in_usuario_id = ur.in_usuario_id 
           AND ur.bo_flag_activo = 1
        LEFT JOIN security.rol r 
            ON ur.in_rol_id = r.in_rol_id 
           AND r.bo_flag_activo = 1
        WHERE u.in_usuario_id = @in_usuario_id;
    END
END;
GO

-- ------------------------------------------------------------------------------
-- 8. Stored Procedure: security.sp_validar_usuario_microsoft
-- Valida el correo y compara el Tenant ID obtenido de Microsoft con el registrado
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_validar_usuario_microsoft
    @vc_correo VARCHAR(255),
    @vc_tenant_id VARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @in_usuario_id INT;

    SELECT TOP 1
        @in_usuario_id = in_usuario_id
    FROM security.usuario
    WHERE vc_correo = @vc_correo
      AND bo_flag_activo = 1
      AND (
          @vc_tenant_id IS NULL 
          OR vc_tenant_id IS NULL 
          OR vc_tenant_id = @vc_tenant_id
      );

    IF @in_usuario_id IS NOT NULL
    BEGIN
        UPDATE security.usuario
        SET dt_fecha_ultimo_login = SYSUTCDATETIME(),
            bo_flag_entra_id = 1,
            vc_tenant_id = COALESCE(vc_tenant_id, @vc_tenant_id),
            dt_fecha_actualizacion = SYSUTCDATETIME(),
            vc_usuario_actualizacion = 'microsoft_auth'
        WHERE in_usuario_id = @in_usuario_id;

        SELECT
            u.in_usuario_id,
            u.vc_nombre,
            u.vc_apellido,
            u.vc_correo,
            u.vc_tenant_id,
            u.vc_ubicacion,
            u.vc_avatar_url,
            ISNULL(r.vc_codigo, 'usuario') AS vc_rol_codigo,
            ISNULL(r.vc_nombre, 'Usuario') AS vc_rol_nombre,
            ISNULL((
                SELECT STRING_AGG(r2.vc_codigo, ',')
                FROM security.usuario_rol ur2
                INNER JOIN security.rol r2 ON r2.in_rol_id = ur2.in_rol_id AND r2.bo_flag_activo = 1
                WHERE ur2.in_usuario_id = u.in_usuario_id AND ur2.bo_flag_activo = 1
            ), '') AS vc_roles_codigos,
            u.bo_flag_activo,
            u.bo_flag_entra_id,
            u.dt_fecha_registro,
            u.vc_usuario_creacion,
            u.dt_fecha_actualizacion,
            u.vc_usuario_actualizacion,
            u.dt_fecha_ultimo_login
        FROM security.usuario u
        LEFT JOIN security.usuario_rol ur 
            ON u.in_usuario_id = ur.in_usuario_id 
           AND ur.bo_flag_activo = 1
        LEFT JOIN security.rol r 
            ON ur.in_rol_id = r.in_rol_id 
           AND r.bo_flag_activo = 1
        WHERE u.in_usuario_id = @in_usuario_id;
    END
END;
GO

-- ------------------------------------------------------------------------------
-- 9. Stored Procedure: security.sp_obtener_usuario_por_correo
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_obtener_usuario_por_correo
    @vc_correo VARCHAR(255)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 1
        u.in_usuario_id,
        u.vc_nombre,
        u.vc_apellido,
        u.vc_correo,
        u.vc_tenant_id,
        u.vc_ubicacion,
        u.vc_avatar_url,
        ISNULL(r.vc_codigo, 'admin') AS vc_rol_codigo,
        ISNULL(r.vc_nombre, 'Administrador') AS vc_rol_nombre,
        u.bo_flag_activo,
        u.bo_flag_entra_id,
        u.dt_fecha_registro,
        u.vc_usuario_creacion,
        u.dt_fecha_actualizacion,
        u.vc_usuario_actualizacion,
        u.dt_fecha_ultimo_login
    FROM security.usuario u
    LEFT JOIN security.usuario_rol ur 
        ON u.in_usuario_id = ur.in_usuario_id 
       AND ur.bo_flag_activo = 1
    LEFT JOIN security.rol r 
        ON ur.in_rol_id = r.in_rol_id 
       AND r.bo_flag_activo = 1
    WHERE u.vc_correo = @vc_correo;
END;
GO

-- ------------------------------------------------------------------------------
-- 10. Datos Iniciales: Roles y Usuario de Prueba admin@agile.com
-- ------------------------------------------------------------------------------

-- Rol Administrador
IF NOT EXISTS (SELECT 1 FROM security.rol WHERE vc_codigo = 'admin')
BEGIN
    INSERT INTO security.rol
    (
        vc_codigo,
        vc_nombre,
        vc_descripcion,
        bo_flag_activo,
        vc_usuario_creacion
    )
    VALUES
    (
        'admin',
        'Administrador',
        'Administrador General con acceso a todos los módulos y configuraciones.',
        1,
        'sistema'
    );
    PRINT 'Rol "admin" registrado exitosamente.';
END
GO

-- Rol Usuario Estándar
IF NOT EXISTS (SELECT 1 FROM security.rol WHERE vc_codigo = 'usuario')
BEGIN
    INSERT INTO security.rol
    (
        vc_codigo,
        vc_nombre,
        vc_descripcion,
        bo_flag_activo,
        vc_usuario_creacion
    )
    VALUES
    (
        'usuario',
        'Usuario',
        'Usuario estándar del sistema.',
        1,
        'sistema'
    );
    PRINT 'Rol "usuario" registrado exitosamente.';
END
GO

-- Usuario de prueba: admin@agile.com
IF NOT EXISTS (SELECT 1 FROM security.usuario WHERE vc_correo = 'admin@agile.com')
BEGIN
    INSERT INTO security.usuario
    (
        vc_nombre,
        vc_apellido,
        vc_correo,
        vc_password_hash,
        vc_tenant_id,
        vc_ubicacion,
        vc_avatar_url,
        bo_flag_entra_id,
        bo_flag_activo,
        vc_usuario_creacion
    )
    VALUES
    (
        'Administrador',
        'Agile',
        'admin@agile.com',
        'password123',
        'common', -- Tenant ID de prueba Microsoft
        'Sede Central',
        '/images/avatar.jpg',
        1,
        1,
        'sistema'
    );
    PRINT 'Usuario de prueba admin@agile.com registrado exitosamente.';
END
GO

-- Asignar rol 'admin' al usuario admin@agile.com
DECLARE @in_user_id INT = (SELECT in_usuario_id FROM security.usuario WHERE vc_correo = 'admin@agile.com');
DECLARE @in_role_id INT = (SELECT in_rol_id FROM security.rol WHERE vc_codigo = 'admin');

IF @in_user_id IS NOT NULL AND @in_role_id IS NOT NULL
BEGIN
    IF NOT EXISTS (SELECT 1 FROM security.usuario_rol WHERE in_usuario_id = @in_user_id AND in_rol_id = @in_role_id)
    BEGIN
        INSERT INTO security.usuario_rol
        (
            in_usuario_id,
            in_rol_id,
            bo_flag_activo,
            vc_usuario_creacion
        )
        VALUES
        (
            @in_user_id,
            @in_role_id,
            1,
            'sistema'
        );
        PRINT 'Rol "admin" asignado a admin@agile.com.';
    END
END
GO

PRINT 'Inicialización de seguridad, roles y usuario admin@agile.com completada.';
GO

-- ==============================================================================
-- Script 02: Menú Dinámico por Rol + Administración de Roles y Usuarios
-- Proyecto: Agile Gatekeeper
-- Base de Datos: db_agile_gatekeeper
-- Depende de: 01_security_login_init.sql (security.usuario, security.rol, security.usuario_rol)
-- Convención: snake_case estricto con prefijos de tipo de dato
-- Regla Obligatoria: Toda tabla incluye los 5 campos de auditoría y estado.
-- ==============================================================================

USE db_agile_gatekeeper;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

-- ------------------------------------------------------------------------------
-- 1. Limpieza para recreación limpia (orden inverso de dependencias)
-- ------------------------------------------------------------------------------
IF OBJECT_ID(N'security.rol_menu', N'U') IS NOT NULL
    DROP TABLE security.rol_menu;
GO

IF OBJECT_ID(N'security.menu', N'U') IS NOT NULL
    DROP TABLE security.menu;
GO

-- ------------------------------------------------------------------------------
-- 2. Tabla: security.menu (Opciones de navegación jerárquicas)
-- ------------------------------------------------------------------------------
CREATE TABLE security.menu
(
    in_menu_id INT IDENTITY(1,1) NOT NULL,
    in_menu_padre_id INT NULL,
    vc_codigo VARCHAR(50) NOT NULL,
    vc_titulo VARCHAR(100) NOT NULL,
    vc_icono VARCHAR(60) NOT NULL
        CONSTRAINT df_menu_icono DEFAULT ('circle'),
    vc_ruta VARCHAR(200) NULL, -- NULL para menús agrupadores (padres)
    si_orden SMALLINT NOT NULL
        CONSTRAINT df_menu_orden DEFAULT (0),

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL
        CONSTRAINT df_menu_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL
        CONSTRAINT df_menu_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_menu
        PRIMARY KEY (in_menu_id),

    CONSTRAINT uq_menu_codigo
        UNIQUE (vc_codigo),

    CONSTRAINT fk_menu_menu_padre
        FOREIGN KEY (in_menu_padre_id)
        REFERENCES security.menu (in_menu_id)
);
GO

-- ------------------------------------------------------------------------------
-- 3. Tabla: security.rol_menu (Permisos de menú por rol)
-- ------------------------------------------------------------------------------
CREATE TABLE security.rol_menu
(
    in_rol_id INT NOT NULL,
    in_menu_id INT NOT NULL,

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL
        CONSTRAINT df_rol_menu_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL
        CONSTRAINT df_rol_menu_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_rol_menu
        PRIMARY KEY (in_rol_id, in_menu_id),

    CONSTRAINT fk_rol_menu_rol
        FOREIGN KEY (in_rol_id)
        REFERENCES security.rol (in_rol_id)
        ON DELETE CASCADE,

    CONSTRAINT fk_rol_menu_menu
        FOREIGN KEY (in_menu_id)
        REFERENCES security.menu (in_menu_id)
        ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------------------------
-- 4. Índices
-- ------------------------------------------------------------------------------
CREATE NONCLUSTERED INDEX ix_menu_menu_padre
    ON security.menu (in_menu_padre_id)
    INCLUDE (si_orden, bo_flag_activo);
GO

CREATE NONCLUSTERED INDEX ix_rol_menu_menu
    ON security.rol_menu (in_menu_id)
    INCLUDE (bo_flag_activo);
GO

-- ------------------------------------------------------------------------------
-- 5. Función de integridad: fn_existe_acceso_configuracion
-- Garantiza que siempre exista al menos un usuario activo, con un rol activo,
-- que tenga acceso activo a la opción "Menú por Rol". Evita que el sistema
-- quede sin nadie capaz de administrar permisos (lockout).
-- ------------------------------------------------------------------------------
CREATE OR ALTER FUNCTION security.fn_existe_acceso_configuracion()
RETURNS BIT
AS
BEGIN
    DECLARE @bo_resultado BIT = 0;

    IF EXISTS
    (
        SELECT 1
        FROM security.menu m
        INNER JOIN security.rol_menu rm
            ON rm.in_menu_id = m.in_menu_id
           AND rm.bo_flag_activo = 1
        INNER JOIN security.rol r
            ON r.in_rol_id = rm.in_rol_id
           AND r.bo_flag_activo = 1
        INNER JOIN security.usuario_rol ur
            ON ur.in_rol_id = r.in_rol_id
           AND ur.bo_flag_activo = 1
        INNER JOIN security.usuario u
            ON u.in_usuario_id = ur.in_usuario_id
           AND u.bo_flag_activo = 1
        WHERE m.vc_codigo = 'config_menu_rol'
          AND m.bo_flag_activo = 1
    )
        SET @bo_resultado = 1;

    RETURN @bo_resultado;
END;
GO

-- ==============================================================================
-- STORED PROCEDURES — MENÚ
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 6. security.sp_listar_menu_por_usuario
-- Devuelve el menú permitido para el usuario según TODOS sus roles activos.
-- Incluye automáticamente los menús padre de las opciones permitidas.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_listar_menu_por_usuario
    @in_usuario_id INT
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH permitidos AS
    (
        SELECT DISTINCT rm.in_menu_id
        FROM security.usuario_rol ur
        INNER JOIN security.rol r
            ON r.in_rol_id = ur.in_rol_id
           AND r.bo_flag_activo = 1
        INNER JOIN security.rol_menu rm
            ON rm.in_rol_id = ur.in_rol_id
           AND rm.bo_flag_activo = 1
        WHERE ur.in_usuario_id = @in_usuario_id
          AND ur.bo_flag_activo = 1
    ),
    con_padres AS
    (
        SELECT m.in_menu_id, m.in_menu_padre_id
        FROM security.menu m
        INNER JOIN permitidos p
            ON p.in_menu_id = m.in_menu_id
        WHERE m.bo_flag_activo = 1

        UNION ALL

        SELECT pm.in_menu_id, pm.in_menu_padre_id
        FROM security.menu pm
        INNER JOIN con_padres c
            ON c.in_menu_padre_id = pm.in_menu_id
        WHERE pm.bo_flag_activo = 1
    )
    SELECT DISTINCT
        m.in_menu_id,
        m.in_menu_padre_id,
        m.vc_codigo,
        m.vc_titulo,
        m.vc_icono,
        m.vc_ruta,
        m.si_orden
    FROM security.menu m
    INNER JOIN con_padres c
        ON c.in_menu_id = m.in_menu_id
    ORDER BY m.si_orden;
END;
GO

-- ------------------------------------------------------------------------------
-- 7. security.sp_listar_menu
-- Catálogo completo de menús activos (para el árbol de configuración).
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_listar_menu
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        m.in_menu_id,
        m.in_menu_padre_id,
        m.vc_codigo,
        m.vc_titulo,
        m.vc_icono,
        m.vc_ruta,
        m.si_orden
    FROM security.menu m
    WHERE m.bo_flag_activo = 1
    ORDER BY m.si_orden;
END;
GO

-- ------------------------------------------------------------------------------
-- 8. security.sp_listar_menu_por_rol
-- IDs de menú asignados (activos) a un rol.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_listar_menu_por_rol
    @in_rol_id INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT rm.in_menu_id
    FROM security.rol_menu rm
    INNER JOIN security.menu m
        ON m.in_menu_id = rm.in_menu_id
       AND m.bo_flag_activo = 1
    WHERE rm.in_rol_id = @in_rol_id
      AND rm.bo_flag_activo = 1;
END;
GO

-- ------------------------------------------------------------------------------
-- 9. security.sp_guardar_menu_rol
-- Sincroniza los permisos de menú de un rol (soft-delete + upsert).
-- @vc_menu_ids: lista separada por comas. Los padres se agregan automáticamente.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_guardar_menu_rol
    @in_rol_id INT,
    @vc_menu_ids VARCHAR(MAX),
    @vc_usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM security.rol WHERE in_rol_id = @in_rol_id)
        THROW 50010, 'El rol indicado no existe.', 1;

    DECLARE @ids TABLE (in_menu_id INT PRIMARY KEY);

    INSERT INTO @ids (in_menu_id)
    SELECT DISTINCT m.in_menu_id
    FROM STRING_SPLIT(ISNULL(@vc_menu_ids, ''), ',') s
    INNER JOIN security.menu m
        ON m.in_menu_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT)
       AND m.bo_flag_activo = 1;

    -- Agregar padres de las opciones seleccionadas
    INSERT INTO @ids (in_menu_id)
    SELECT DISTINCT m.in_menu_padre_id
    FROM security.menu m
    INNER JOIN @ids i
        ON i.in_menu_id = m.in_menu_id
    WHERE m.in_menu_padre_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM @ids x WHERE x.in_menu_id = m.in_menu_padre_id);

    BEGIN TRY
    BEGIN TRANSACTION;

        -- Desactivar permisos que ya no están seleccionados
        UPDATE rm
        SET bo_flag_activo = 0,
            dt_fecha_actualizacion = SYSUTCDATETIME(),
            vc_usuario_actualizacion = @vc_usuario
        FROM security.rol_menu rm
        WHERE rm.in_rol_id = @in_rol_id
          AND rm.bo_flag_activo = 1
          AND NOT EXISTS (SELECT 1 FROM @ids i WHERE i.in_menu_id = rm.in_menu_id);

        -- Reactivar permisos existentes
        UPDATE rm
        SET bo_flag_activo = 1,
            dt_fecha_actualizacion = SYSUTCDATETIME(),
            vc_usuario_actualizacion = @vc_usuario
        FROM security.rol_menu rm
        INNER JOIN @ids i
            ON i.in_menu_id = rm.in_menu_id
        WHERE rm.in_rol_id = @in_rol_id
          AND rm.bo_flag_activo = 0;

        -- Insertar permisos nuevos
        INSERT INTO security.rol_menu (in_rol_id, in_menu_id, bo_flag_activo, vc_usuario_creacion)
        SELECT @in_rol_id, i.in_menu_id, 1, @vc_usuario
        FROM @ids i
        WHERE NOT EXISTS
        (
            SELECT 1 FROM security.rol_menu rm
            WHERE rm.in_rol_id = @in_rol_id
              AND rm.in_menu_id = i.in_menu_id
        );

        IF security.fn_existe_acceso_configuracion() = 0
            THROW 50011, 'Operación cancelada: el sistema debe conservar al menos un usuario activo con acceso a "Menú por Rol".', 1;

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- ==============================================================================
-- STORED PROCEDURES — ROLES
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 10. security.sp_listar_roles
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_listar_roles
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        r.in_rol_id,
        r.vc_codigo,
        r.vc_nombre,
        r.vc_descripcion,
        r.bo_flag_activo,
        r.dt_fecha_registro,
        (
            SELECT COUNT(1)
            FROM security.usuario_rol ur
            INNER JOIN security.usuario u
                ON u.in_usuario_id = ur.in_usuario_id
               AND u.bo_flag_activo = 1
            WHERE ur.in_rol_id = r.in_rol_id
              AND ur.bo_flag_activo = 1
        ) AS in_total_usuarios,
        (
            SELECT COUNT(1)
            FROM security.rol_menu rm
            INNER JOIN security.menu m
                ON m.in_menu_id = rm.in_menu_id
               AND m.bo_flag_activo = 1
               AND m.vc_ruta IS NOT NULL
            WHERE rm.in_rol_id = r.in_rol_id
              AND rm.bo_flag_activo = 1
        ) AS in_total_menus
    FROM security.rol r
    ORDER BY r.bo_flag_activo DESC, r.vc_nombre;
END;
GO

-- ------------------------------------------------------------------------------
-- 11. security.sp_guardar_rol
-- Inserta (@in_rol_id NULL) o actualiza un rol. Retorna in_rol_id.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_guardar_rol
    @in_rol_id INT = NULL,
    @vc_codigo VARCHAR(50),
    @vc_nombre VARCHAR(100),
    @vc_descripcion VARCHAR(255) = NULL,
    @bo_flag_activo BIT = 1,
    @vc_usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @vc_codigo = LOWER(LTRIM(RTRIM(@vc_codigo)));
    SET @vc_nombre = LTRIM(RTRIM(@vc_nombre));

    IF EXISTS
    (
        SELECT 1 FROM security.rol
        WHERE vc_codigo = @vc_codigo
          AND (@in_rol_id IS NULL OR in_rol_id <> @in_rol_id)
    )
    BEGIN
        DECLARE @vc_mensaje NVARCHAR(300) = CONCAT(N'Ya existe un rol con el código "', @vc_codigo, N'".');
        THROW 50020, @vc_mensaje, 1;
    END

    IF @in_rol_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM security.rol WHERE in_rol_id = @in_rol_id)
        THROW 50021, 'El rol que intenta actualizar no existe.', 1;

    BEGIN TRY
    BEGIN TRANSACTION;

        IF @in_rol_id IS NULL
        BEGIN
            INSERT INTO security.rol (vc_codigo, vc_nombre, vc_descripcion, bo_flag_activo, vc_usuario_creacion)
            VALUES (@vc_codigo, @vc_nombre, @vc_descripcion, @bo_flag_activo, @vc_usuario);

            SET @in_rol_id = CAST(SCOPE_IDENTITY() AS INT);
        END
        ELSE
        BEGIN
            UPDATE security.rol
            SET vc_codigo = @vc_codigo,
                vc_nombre = @vc_nombre,
                vc_descripcion = @vc_descripcion,
                bo_flag_activo = @bo_flag_activo,
                dt_fecha_actualizacion = SYSUTCDATETIME(),
                vc_usuario_actualizacion = @vc_usuario
            WHERE in_rol_id = @in_rol_id;
        END

        IF security.fn_existe_acceso_configuracion() = 0
            THROW 50022, 'Operación cancelada: el sistema debe conservar al menos un rol activo con acceso a "Menú por Rol".', 1;

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT @in_rol_id AS in_rol_id;
END;
GO

-- ==============================================================================
-- STORED PROCEDURES — ASIGNACIÓN USUARIO / ROL
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 12. security.sp_listar_usuarios_roles
-- Usuarios con sus roles activos concatenados.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_listar_usuarios_roles
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        u.in_usuario_id,
        u.vc_nombre,
        u.vc_apellido,
        u.vc_correo,
        u.vc_avatar_url,
        u.bo_flag_activo,
        u.dt_fecha_ultimo_login,
        ISNULL(
        (
            SELECT STRING_AGG(r.vc_nombre, ', ') WITHIN GROUP (ORDER BY r.vc_nombre)
            FROM security.usuario_rol ur
            INNER JOIN security.rol r
                ON r.in_rol_id = ur.in_rol_id
               AND r.bo_flag_activo = 1
            WHERE ur.in_usuario_id = u.in_usuario_id
              AND ur.bo_flag_activo = 1
        ), '') AS vc_roles
    FROM security.usuario u
    ORDER BY u.bo_flag_activo DESC, u.vc_nombre, u.vc_apellido;
END;
GO

-- ------------------------------------------------------------------------------
-- 13. security.sp_listar_roles_por_usuario
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_listar_roles_por_usuario
    @in_usuario_id INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT ur.in_rol_id
    FROM security.usuario_rol ur
    WHERE ur.in_usuario_id = @in_usuario_id
      AND ur.bo_flag_activo = 1;
END;
GO

-- ------------------------------------------------------------------------------
-- 14. security.sp_guardar_usuario_rol
-- Sincroniza los roles de un usuario (soft-delete + upsert).
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE security.sp_guardar_usuario_rol
    @in_usuario_id INT,
    @vc_rol_ids VARCHAR(MAX),
    @vc_usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM security.usuario WHERE in_usuario_id = @in_usuario_id)
        THROW 50030, 'El usuario indicado no existe.', 1;

    DECLARE @ids TABLE (in_rol_id INT PRIMARY KEY);

    INSERT INTO @ids (in_rol_id)
    SELECT DISTINCT r.in_rol_id
    FROM STRING_SPLIT(ISNULL(@vc_rol_ids, ''), ',') s
    INNER JOIN security.rol r
        ON r.in_rol_id = TRY_CAST(LTRIM(RTRIM(s.value)) AS INT);

    BEGIN TRY
    BEGIN TRANSACTION;

        UPDATE ur
        SET bo_flag_activo = 0,
            dt_fecha_actualizacion = SYSUTCDATETIME(),
            vc_usuario_actualizacion = @vc_usuario
        FROM security.usuario_rol ur
        WHERE ur.in_usuario_id = @in_usuario_id
          AND ur.bo_flag_activo = 1
          AND NOT EXISTS (SELECT 1 FROM @ids i WHERE i.in_rol_id = ur.in_rol_id);

        UPDATE ur
        SET bo_flag_activo = 1,
            dt_fecha_actualizacion = SYSUTCDATETIME(),
            vc_usuario_actualizacion = @vc_usuario
        FROM security.usuario_rol ur
        INNER JOIN @ids i
            ON i.in_rol_id = ur.in_rol_id
        WHERE ur.in_usuario_id = @in_usuario_id
          AND ur.bo_flag_activo = 0;

        INSERT INTO security.usuario_rol (in_usuario_id, in_rol_id, bo_flag_activo, vc_usuario_creacion)
        SELECT @in_usuario_id, i.in_rol_id, 1, @vc_usuario
        FROM @ids i
        WHERE NOT EXISTS
        (
            SELECT 1 FROM security.usuario_rol ur
            WHERE ur.in_usuario_id = @in_usuario_id
              AND ur.in_rol_id = i.in_rol_id
        );

        IF security.fn_existe_acceso_configuracion() = 0
            THROW 50031, 'Operación cancelada: el sistema debe conservar al menos un usuario activo con acceso a "Menú por Rol".', 1;

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- ==============================================================================
-- 15. DATOS INICIALES — Catálogo de Menú (Solo Dashboard y Configurar sistema)
-- ==============================================================================
INSERT INTO security.menu (in_menu_padre_id, vc_codigo, vc_titulo, vc_icono, vc_ruta, si_orden, vc_usuario_creacion)
VALUES
    (NULL, 'dashboard',      'Dashboard',          'home',                 '',   10, 'sistema'),
    (NULL, 'config_sistema', 'Configurar sistema', 'admin_panel_settings', NULL, 90, 'sistema');
GO

DECLARE @in_padre_id INT = (SELECT in_menu_id FROM security.menu WHERE vc_codigo = 'config_sistema');

INSERT INTO security.menu (in_menu_padre_id, vc_codigo, vc_titulo, vc_icono, vc_ruta, si_orden, vc_usuario_creacion)
VALUES
    (@in_padre_id, 'config_roles',    'Roles y usuarios', 'manage_accounts', 'configuracion/roles',    91, 'sistema'),
    (@in_padre_id, 'config_menu_rol', 'Menú por rol',     'account_tree',    'configuracion/menu-rol', 92, 'sistema');
GO

-- ==============================================================================
-- 16. DATOS INICIALES — Permisos
-- Administrador: acceso total. Usuario estándar: solo Dashboard.
-- ==============================================================================
INSERT INTO security.rol_menu (in_rol_id, in_menu_id, bo_flag_activo, vc_usuario_creacion)
SELECT r.in_rol_id, m.in_menu_id, 1, 'sistema'
FROM security.rol r
CROSS JOIN security.menu m
WHERE r.vc_codigo = 'admin';
GO

INSERT INTO security.rol_menu (in_rol_id, in_menu_id, bo_flag_activo, vc_usuario_creacion)
SELECT r.in_rol_id, m.in_menu_id, 1, 'sistema'
FROM security.rol r
INNER JOIN security.menu m
    ON m.vc_codigo IN ('dashboard')
WHERE r.vc_codigo = 'usuario';
GO

PRINT 'Menú dinámico por rol inicializado correctamente.';
GO


-- ==============================================================================
-- Script 03: Módulo de Solicitudes de Requerimientos, Estados y SLA de Triaje
-- Proyecto: Agile Gatekeeper
-- Base de Datos: db_agile_gatekeeper
-- Depende de: 01_security_login_init.sql, 02_security_menu_rol.sql
-- Convención: snake_case estricto con prefijos de tipo de dato
-- Regla Obligatoria: Toda tabla incluye los 5 campos de auditoría y estado:
--   [bo_flag_activo], [dt_fecha_registro], [vc_usuario_creacion],
--   [dt_fecha_actualizacion], [vc_usuario_actualizacion]
-- ==============================================================================

USE db_agile_gatekeeper;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Esquemas de Dominio
IF SCHEMA_ID(N'backlog') IS NULL
    EXEC(N'CREATE SCHEMA backlog');
GO

IF SCHEMA_ID(N'notification') IS NULL
    EXEC(N'CREATE SCHEMA notification');
GO

-- ------------------------------------------------------------------------------
-- 2. Limpieza para recreación limpia (orden inverso de dependencias)
-- ------------------------------------------------------------------------------
IF OBJECT_ID(N'notification.notificacion', N'U') IS NOT NULL
    DROP TABLE notification.notificacion;
GO

IF OBJECT_ID(N'backlog.requerimiento_detalle', N'U') IS NOT NULL
    DROP TABLE backlog.requerimiento_detalle;
GO

IF OBJECT_ID(N'backlog.requerimiento', N'U') IS NOT NULL
    DROP TABLE backlog.requerimiento;
GO

IF OBJECT_ID(N'backlog.estado_requerimiento', N'U') IS NOT NULL
    DROP TABLE backlog.estado_requerimiento;
GO

-- ------------------------------------------------------------------------------
-- 3. Tabla Catálogo: backlog.estado_requerimiento
-- Estados de épica / requerimiento y detalle de cara al usuario y al PO
-- ------------------------------------------------------------------------------
CREATE TABLE backlog.estado_requerimiento
(
    in_estado_requerimiento_id INT IDENTITY(1,1) NOT NULL,
    vc_codigo VARCHAR(40) NOT NULL,
    vc_nombre VARCHAR(80) NOT NULL,
    vc_descripcion VARCHAR(350) NULL,
    vc_color VARCHAR(30) NOT NULL
        CONSTRAINT df_estado_requerimiento_color DEFAULT ('slate'),
    si_orden SMALLINT NOT NULL
        CONSTRAINT df_estado_requerimiento_orden DEFAULT (0),

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL
        CONSTRAINT df_estado_requerimiento_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL
        CONSTRAINT df_estado_requerimiento_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_estado_requerimiento
        PRIMARY KEY (in_estado_requerimiento_id),

    CONSTRAINT uq_estado_requerimiento_codigo
        UNIQUE (vc_codigo)
);
GO

-- ------------------------------------------------------------------------------
-- 4. Tabla Principal: backlog.requerimiento (Cabecera de solicitud + SLA)
-- ------------------------------------------------------------------------------
CREATE TABLE backlog.requerimiento
(
    in_requerimiento_id INT IDENTITY(1,1) NOT NULL,
    in_anio INT NOT NULL,
    in_correlativo INT NOT NULL,
    vc_codigo_correlativo VARCHAR(30) NOT NULL, -- Ej: REQ-2026-1
    in_solicitante_id INT NOT NULL,
    in_product_owner_id INT NULL,
    vc_titulo VARCHAR(200) NOT NULL,
    in_estado_requerimiento_id INT NOT NULL,
    vc_observacion_po VARCHAR(500) NULL,

    -- Control de SLA de Triaje (9 horas hábiles)
    dt_fecha_envio DATETIME2(3) NOT NULL
        CONSTRAINT df_requerimiento_fecha_envio DEFAULT (SYSUTCDATETIME()),
    dt_fecha_apertura_po DATETIME2(3) NULL,
    dt_fecha_limite_sla DATETIME2(3) NOT NULL,
    dt_fecha_cierre_sla DATETIME2(3) NULL,
    bo_flag_alerta_previa_enviada BIT NOT NULL
        CONSTRAINT df_requerimiento_alerta_previa DEFAULT (0),
    bo_flag_infraccion_sla BIT NOT NULL
        CONSTRAINT df_requerimiento_infraccion_sla DEFAULT (0),

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL
        CONSTRAINT df_requerimiento_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL
        CONSTRAINT df_requerimiento_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_requerimiento
        PRIMARY KEY (in_requerimiento_id),

    CONSTRAINT uq_requerimiento_codigo_correlativo
        UNIQUE (vc_codigo_correlativo),

    CONSTRAINT uq_requerimiento_anio_correlativo
        UNIQUE (in_anio, in_correlativo),

    CONSTRAINT fk_requerimiento_solicitante
        FOREIGN KEY (in_solicitante_id)
        REFERENCES security.usuario (in_usuario_id),

    CONSTRAINT fk_requerimiento_product_owner
        FOREIGN KEY (in_product_owner_id)
        REFERENCES security.usuario (in_usuario_id),

    CONSTRAINT fk_requerimiento_estado_requerimiento
        FOREIGN KEY (in_estado_requerimiento_id)
        REFERENCES backlog.estado_requerimiento (in_estado_requerimiento_id)
);
GO

-- ------------------------------------------------------------------------------
-- 5. Tabla Detalle: backlog.requerimiento_detalle
-- Cada ítem/detalle del requerimiento con su propio estado
-- ------------------------------------------------------------------------------
CREATE TABLE backlog.requerimiento_detalle
(
    in_requerimiento_detalle_id INT IDENTITY(1,1) NOT NULL,
    in_requerimiento_id INT NOT NULL,
    si_orden SMALLINT NOT NULL
        CONSTRAINT df_requerimiento_detalle_orden DEFAULT (1),
    nv_descripcion NVARCHAR(MAX) NOT NULL,
    in_estado_requerimiento_id INT NOT NULL,

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL
        CONSTRAINT df_requerimiento_detalle_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL
        CONSTRAINT df_requerimiento_detalle_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_requerimiento_detalle
        PRIMARY KEY (in_requerimiento_detalle_id),

    CONSTRAINT fk_requerimiento_detalle_requerimiento
        FOREIGN KEY (in_requerimiento_id)
        REFERENCES backlog.requerimiento (in_requerimiento_id)
        ON DELETE CASCADE,

    CONSTRAINT fk_requerimiento_detalle_estado
        FOREIGN KEY (in_estado_requerimiento_id)
        REFERENCES backlog.estado_requerimiento (in_estado_requerimiento_id)
);
GO

-- ------------------------------------------------------------------------------
-- 6. Tabla de Notificaciones: notification.notificacion
-- Registra alertas de SLA (1h previa e infracción) y eventos de solicitudes
-- ------------------------------------------------------------------------------
CREATE TABLE notification.notificacion
(
    in_notificacion_id INT IDENTITY(1,1) NOT NULL,
    in_usuario_id INT NOT NULL,
    in_requerimiento_id INT NULL,
    vc_tipo VARCHAR(40) NOT NULL, -- SLA_ADVERTENCIA, SLA_INFRACCION, SOLICITUD_NUEVA, SOLICITUD_RESUELTA
    vc_titulo VARCHAR(150) NOT NULL,
    nv_mensaje NVARCHAR(500) NOT NULL,
    bo_flag_leido BIT NOT NULL
        CONSTRAINT df_notificacion_leido DEFAULT (0),

    -- 5 Campos obligatorios de auditoría y estado
    bo_flag_activo BIT NOT NULL
        CONSTRAINT df_notificacion_estado DEFAULT (1),
    dt_fecha_registro DATETIME2(3) NOT NULL
        CONSTRAINT df_notificacion_fecha_registro DEFAULT (SYSUTCDATETIME()),
    vc_usuario_creacion VARCHAR(100) NULL,
    dt_fecha_actualizacion DATETIME2(3) NULL,
    vc_usuario_actualizacion VARCHAR(100) NULL,

    CONSTRAINT pk_notificacion
        PRIMARY KEY (in_notificacion_id),

    CONSTRAINT fk_notificacion_usuario
        FOREIGN KEY (in_usuario_id)
        REFERENCES security.usuario (in_usuario_id),

    CONSTRAINT fk_notificacion_requerimiento
        FOREIGN KEY (in_requerimiento_id)
        REFERENCES backlog.requerimiento (in_requerimiento_id)
        ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------------------------
-- 7. Índices
-- ------------------------------------------------------------------------------
CREATE NONCLUSTERED INDEX ix_requerimiento_solicitante
    ON backlog.requerimiento (in_solicitante_id, dt_fecha_envio DESC);
GO

CREATE NONCLUSTERED INDEX ix_requerimiento_sla_abierto
    ON backlog.requerimiento (dt_fecha_limite_sla, bo_flag_alerta_previa_enviada, bo_flag_infraccion_sla)
    WHERE dt_fecha_cierre_sla IS NULL AND bo_flag_activo = 1;
GO

CREATE NONCLUSTERED INDEX ix_requerimiento_detalle_req
    ON backlog.requerimiento_detalle (in_requerimiento_id, si_orden);
GO

CREATE NONCLUSTERED INDEX ix_notificacion_usuario_leido
    ON notification.notificacion (in_usuario_id, bo_flag_leido, dt_fecha_registro DESC)
    WHERE bo_flag_activo = 1;
GO

-- ==============================================================================
-- STORED PROCEDURES — SOLICITUDES Y SLA
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 8. backlog.sp_listar_estados_requerimiento
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE backlog.sp_listar_estados_requerimiento
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        in_estado_requerimiento_id,
        vc_codigo,
        vc_nombre,
        vc_descripcion,
        vc_color,
        si_orden
    FROM backlog.estado_requerimiento
    WHERE bo_flag_activo = 1
    ORDER BY si_orden;
END;
GO

-- ------------------------------------------------------------------------------
-- 9. backlog.sp_crear_requerimiento
-- Registra cabecera + detalles con correlativo REQ-{AÑO}-{N} y activa SLA.
-- @nv_detalles_json: JSON array de strings ["Detalle 1", "Detalle 2"]
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE backlog.sp_crear_requerimiento
    @in_solicitante_id INT,
    @vc_titulo VARCHAR(200),
    @nv_detalles_json NVARCHAR(MAX),
    @dt_fecha_envio DATETIME2(3),
    @dt_fecha_limite_sla DATETIME2(3),
    @vc_usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @vc_titulo = LTRIM(RTRIM(@vc_titulo));
    IF LEN(@vc_titulo) = 0
        THROW 50100, 'El título del requerimiento es obligatorio.', 1;

    DECLARE @detalles TABLE
    (
        si_orden SMALLINT IDENTITY(1,1) NOT NULL,
        nv_descripcion NVARCHAR(MAX) NOT NULL
    );

    INSERT INTO @detalles (nv_descripcion)
    SELECT LTRIM(RTRIM([value]))
    FROM OPENJSON(@nv_detalles_json)
    WHERE LEN(LTRIM(RTRIM(ISNULL([value], N'')))) > 0;

    IF NOT EXISTS (SELECT 1 FROM @detalles)
        THROW 50101, 'Debe agregar al menos un detalle para el requerimiento.', 1;

    DECLARE @in_estado_inicial_id INT = (
        SELECT in_estado_requerimiento_id
        FROM backlog.estado_requerimiento
        WHERE vc_codigo = 'EN_REVISION' AND bo_flag_activo = 1
    );

    IF @in_estado_inicial_id IS NULL
        THROW 50102, 'No se encontró el estado inicial EN_REVISION en backlog.estado_requerimiento.', 1;

    DECLARE @in_anio INT = YEAR(@dt_fecha_envio);
    DECLARE @in_correlativo INT;
    DECLARE @vc_codigo_correlativo VARCHAR(30);
    DECLARE @in_requerimiento_id INT;

    BEGIN TRY
    BEGIN TRANSACTION;

        SELECT @in_correlativo = ISNULL(MAX(in_correlativo), 0) + 1
        FROM backlog.requerimiento WITH (UPDLOCK, HOLDLOCK)
        WHERE in_anio = @in_anio;

        SET @vc_codigo_correlativo = CONCAT('REQ-', @in_anio, '-', @in_correlativo);

        INSERT INTO backlog.requerimiento
        (
            in_anio,
            in_correlativo,
            vc_codigo_correlativo,
            in_solicitante_id,
            vc_titulo,
            in_estado_requerimiento_id,
            dt_fecha_envio,
            dt_fecha_limite_sla,
            bo_flag_activo,
            vc_usuario_creacion
        )
        VALUES
        (
            @in_anio,
            @in_correlativo,
            @vc_codigo_correlativo,
            @in_solicitante_id,
            @vc_titulo,
            @in_estado_inicial_id,
            @dt_fecha_envio,
            @dt_fecha_limite_sla,
            1,
            @vc_usuario
        );

        SET @in_requerimiento_id = CAST(SCOPE_IDENTITY() AS INT);

        INSERT INTO backlog.requerimiento_detalle
        (
            in_requerimiento_id,
            si_orden,
            nv_descripcion,
            in_estado_requerimiento_id,
            bo_flag_activo,
            vc_usuario_creacion
        )
        SELECT
            @in_requerimiento_id,
            d.si_orden,
            d.nv_descripcion,
            @in_estado_inicial_id,
            1,
            @vc_usuario
        FROM @detalles d;

        -- Notificar a los Product Owners activos
        INSERT INTO notification.notificacion
        (
            in_usuario_id,
            in_requerimiento_id,
            vc_tipo,
            vc_titulo,
            nv_mensaje,
            bo_flag_leido,
            bo_flag_activo,
            vc_usuario_creacion
        )
        SELECT DISTINCT
            ur.in_usuario_id,
            @in_requerimiento_id,
            'SOLICITUD_NUEVA',
            CONCAT('Nueva solicitud ', @vc_codigo_correlativo),
            CONCAT(N'Se registró el requerimiento "', @vc_titulo, N'". SLA de triaje iniciado (9 horas hábiles).'),
            0,
            1,
            @vc_usuario
        FROM security.usuario_rol ur
        INNER JOIN security.rol r ON r.in_rol_id = ur.in_rol_id AND r.bo_flag_activo = 1
        INNER JOIN security.usuario u ON u.in_usuario_id = ur.in_usuario_id AND u.bo_flag_activo = 1
        WHERE r.vc_codigo = 'product_owner'
          AND ur.bo_flag_activo = 1;

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT
        @in_requerimiento_id AS in_requerimiento_id,
        @vc_codigo_correlativo AS vc_codigo_correlativo;
END;
GO

-- ------------------------------------------------------------------------------
-- 10. backlog.sp_listar_requerimientos
-- Si @bo_ver_todos = 1 (PO / Admin): devuelve todas las solicitudes.
-- Si @bo_ver_todos = 0 (Solicitante): devuelve solo las del usuario.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE backlog.sp_listar_requerimientos
    @in_usuario_id INT,
    @bo_ver_todos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        req.in_requerimiento_id,
        req.vc_codigo_correlativo,
        req.vc_titulo,
        req.in_solicitante_id,
        CONCAT(sol.vc_nombre, ' ', sol.vc_apellido) AS vc_solicitante_nombre,
        sol.vc_correo AS vc_solicitante_correo,
        req.in_product_owner_id,
        CASE WHEN po.in_usuario_id IS NOT NULL THEN CONCAT(po.vc_nombre, ' ', po.vc_apellido) ELSE NULL END AS vc_po_nombre,
        req.in_estado_requerimiento_id,
        est.vc_codigo AS vc_estado_codigo,
        est.vc_nombre AS vc_estado_nombre,
        est.vc_color AS vc_estado_color,
        req.vc_observacion_po,
        req.dt_fecha_envio,
        req.dt_fecha_apertura_po,
        req.dt_fecha_limite_sla,
        req.dt_fecha_cierre_sla,
        req.bo_flag_alerta_previa_enviada,
        req.bo_flag_infraccion_sla,
        (
            SELECT COUNT(1)
            FROM backlog.requerimiento_detalle d
            WHERE d.in_requerimiento_id = req.in_requerimiento_id
              AND d.bo_flag_activo = 1
        ) AS in_total_detalles
    FROM backlog.requerimiento req
    INNER JOIN backlog.estado_requerimiento est
        ON est.in_estado_requerimiento_id = req.in_estado_requerimiento_id
    INNER JOIN security.usuario sol
        ON sol.in_usuario_id = req.in_solicitante_id
    LEFT JOIN security.usuario po
        ON po.in_usuario_id = req.in_product_owner_id
    WHERE req.bo_flag_activo = 1
      AND (@bo_ver_todos = 1 OR req.in_solicitante_id = @in_usuario_id)
    ORDER BY req.dt_fecha_envio DESC, req.in_requerimiento_id DESC;
END;
GO

-- ------------------------------------------------------------------------------
-- 11. backlog.sp_obtener_requerimiento_detalle
-- Retorna cabecera (ResultSet 1) y lista de detalles (ResultSet 2).
-- Regla de negocio PO: al abrir un requerimiento en estado EN_REVISION siendo PO,
-- cambia automáticamente a EN_ANALISIS (en progreso para el PO). El SLA continúa.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE backlog.sp_obtener_requerimiento_detalle
    @in_requerimiento_id INT,
    @in_usuario_id INT,
    @bo_es_po BIT = 0,
    @vc_usuario VARCHAR(100) = 'sistema'
AS
BEGIN
    SET NOCOUNT ON;

    IF @bo_es_po = 1
    BEGIN
        DECLARE @in_estado_revision_id INT = (SELECT in_estado_requerimiento_id FROM backlog.estado_requerimiento WHERE vc_codigo = 'EN_REVISION');
        DECLARE @in_estado_analisis_id INT = (SELECT in_estado_requerimiento_id FROM backlog.estado_requerimiento WHERE vc_codigo = 'EN_ANALISIS');

        IF EXISTS
        (
            SELECT 1 FROM backlog.requerimiento
            WHERE in_requerimiento_id = @in_requerimiento_id
              AND in_estado_requerimiento_id = @in_estado_revision_id
              AND bo_flag_activo = 1
        )
        BEGIN
            UPDATE backlog.requerimiento
            SET in_estado_requerimiento_id = @in_estado_analisis_id,
                in_product_owner_id = COALESCE(in_product_owner_id, @in_usuario_id),
                dt_fecha_apertura_po = COALESCE(dt_fecha_apertura_po, SYSUTCDATETIME()),
                dt_fecha_actualizacion = SYSUTCDATETIME(),
                vc_usuario_actualizacion = @vc_usuario
            WHERE in_requerimiento_id = @in_requerimiento_id;

            UPDATE backlog.requerimiento_detalle
            SET in_estado_requerimiento_id = @in_estado_analisis_id,
                dt_fecha_actualizacion = SYSUTCDATETIME(),
                vc_usuario_actualizacion = @vc_usuario
            WHERE in_requerimiento_id = @in_requerimiento_id
              AND in_estado_requerimiento_id = @in_estado_revision_id
              AND bo_flag_activo = 1;
        END
    END

    -- ResultSet 1: Cabecera
    SELECT
        req.in_requerimiento_id,
        req.vc_codigo_correlativo,
        req.vc_titulo,
        req.in_solicitante_id,
        CONCAT(sol.vc_nombre, ' ', sol.vc_apellido) AS vc_solicitante_nombre,
        sol.vc_correo AS vc_solicitante_correo,
        req.in_product_owner_id,
        CASE WHEN po.in_usuario_id IS NOT NULL THEN CONCAT(po.vc_nombre, ' ', po.vc_apellido) ELSE NULL END AS vc_po_nombre,
        req.in_estado_requerimiento_id,
        est.vc_codigo AS vc_estado_codigo,
        est.vc_nombre AS vc_estado_nombre,
        est.vc_descripcion AS vc_estado_descripcion,
        est.vc_color AS vc_estado_color,
        req.vc_observacion_po,
        req.dt_fecha_envio,
        req.dt_fecha_apertura_po,
        req.dt_fecha_limite_sla,
        req.dt_fecha_cierre_sla,
        req.bo_flag_alerta_previa_enviada,
        req.bo_flag_infraccion_sla
    FROM backlog.requerimiento req
    INNER JOIN backlog.estado_requerimiento est
        ON est.in_estado_requerimiento_id = req.in_estado_requerimiento_id
    INNER JOIN security.usuario sol
        ON sol.in_usuario_id = req.in_solicitante_id
    LEFT JOIN security.usuario po
        ON po.in_usuario_id = req.in_product_owner_id
    WHERE req.in_requerimiento_id = @in_requerimiento_id
      AND req.bo_flag_activo = 1;

    -- ResultSet 2: Detalles
    SELECT
        d.in_requerimiento_detalle_id,
        d.in_requerimiento_id,
        d.si_orden,
        d.nv_descripcion,
        d.in_estado_requerimiento_id,
        est.vc_codigo AS vc_estado_codigo,
        est.vc_nombre AS vc_estado_nombre,
        est.vc_color AS vc_estado_color
    FROM backlog.requerimiento_detalle d
    INNER JOIN backlog.estado_requerimiento est
        ON est.in_estado_requerimiento_id = d.in_estado_requerimiento_id
    WHERE d.in_requerimiento_id = @in_requerimiento_id
      AND d.bo_flag_activo = 1
    ORDER BY d.si_orden;
END;
GO

-- ------------------------------------------------------------------------------
-- 12. backlog.sp_resolver_requerimiento
-- Acción del PO: APROBAR REQUERIMIENTO (LISTO_DESARROLLO) o RECHAZAR (RECHAZADO).
-- Detiene el SLA registrando dt_fecha_cierre_sla y notifica al solicitante.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE backlog.sp_resolver_requerimiento
    @in_requerimiento_id INT,
    @vc_codigo_estado VARCHAR(40),
    @vc_observacion_po VARCHAR(500) = NULL,
    @in_usuario_id INT,
    @vc_usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @vc_codigo_estado NOT IN ('LISTO_DESARROLLO', 'RECHAZADO')
        THROW 50110, 'El estado de resolución debe ser LISTO_DESARROLLO o RECHAZADO.', 1;

    DECLARE @in_estado_id INT = (
        SELECT in_estado_requerimiento_id
        FROM backlog.estado_requerimiento
        WHERE vc_codigo = @vc_codigo_estado AND bo_flag_activo = 1
    );

    DECLARE @in_solicitante_id INT;
    DECLARE @vc_codigo_correlativo VARCHAR(30);
    DECLARE @vc_titulo VARCHAR(200);
    DECLARE @dt_fecha_cierre_actual DATETIME2(3);

    SELECT
        @in_solicitante_id = in_solicitante_id,
        @vc_codigo_correlativo = vc_codigo_correlativo,
        @vc_titulo = vc_titulo,
        @dt_fecha_cierre_actual = dt_fecha_cierre_sla
    FROM backlog.requerimiento
    WHERE in_requerimiento_id = @in_requerimiento_id
      AND bo_flag_activo = 1;

    IF @in_solicitante_id IS NULL
        THROW 50111, 'El requerimiento indicado no existe.', 1;

    IF @dt_fecha_cierre_actual IS NOT NULL
        THROW 50112, 'El requerimiento ya fue resuelto anteriormente.', 1;

    BEGIN TRY
    BEGIN TRANSACTION;

        UPDATE backlog.requerimiento
        SET in_estado_requerimiento_id = @in_estado_id,
            in_product_owner_id = @in_usuario_id,
            dt_fecha_apertura_po = COALESCE(dt_fecha_apertura_po, SYSUTCDATETIME()),
            dt_fecha_cierre_sla = SYSUTCDATETIME(),
            vc_observacion_po = NULLIF(LTRIM(RTRIM(ISNULL(@vc_observacion_po, ''))), ''),
            dt_fecha_actualizacion = SYSUTCDATETIME(),
            vc_usuario_actualizacion = @vc_usuario
        WHERE in_requerimiento_id = @in_requerimiento_id;

        UPDATE backlog.requerimiento_detalle
        SET in_estado_requerimiento_id = @in_estado_id,
            dt_fecha_actualizacion = SYSUTCDATETIME(),
            vc_usuario_actualizacion = @vc_usuario
        WHERE in_requerimiento_id = @in_requerimiento_id
          AND bo_flag_activo = 1;

        DECLARE @vc_accion_texto NVARCHAR(60) = CASE WHEN @vc_codigo_estado = 'LISTO_DESARROLLO'
            THEN N'APROBADO (Listo para Desarrollo)'
            ELSE N'RECHAZADO'
        END;

        INSERT INTO notification.notificacion
        (
            in_usuario_id,
            in_requerimiento_id,
            vc_tipo,
            vc_titulo,
            nv_mensaje,
            bo_flag_leido,
            bo_flag_activo,
            vc_usuario_creacion
        )
        VALUES
        (
            @in_solicitante_id,
            @in_requerimiento_id,
            'SOLICITUD_RESUELTA',
            CONCAT(@vc_codigo_correlativo, ' — ', @vc_accion_texto),
            CONCAT(N'Tu solicitud "', @vc_titulo, N'" cambió a estado ', @vc_accion_texto, N'.'),
            0,
            1,
            @vc_usuario
        );

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- ------------------------------------------------------------------------------
-- 13. backlog.sp_actualizar_estado_detalle
-- Permite al PO actualizar el estado de un detalle individual durante el análisis
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE backlog.sp_actualizar_estado_detalle
    @in_requerimiento_detalle_id INT,
    @in_estado_requerimiento_id INT,
    @vc_usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE backlog.requerimiento_detalle
    SET in_estado_requerimiento_id = @in_estado_requerimiento_id,
        dt_fecha_actualizacion = SYSUTCDATETIME(),
        vc_usuario_actualizacion = @vc_usuario
    WHERE in_requerimiento_detalle_id = @in_requerimiento_detalle_id
      AND bo_flag_activo = 1;
END;
GO

-- ------------------------------------------------------------------------------
-- 14. backlog.sp_evaluar_alertas_sla
-- Evalúa requerimientos abiertos (dt_fecha_cierre_sla IS NULL):
--   1) 1 hora antes de dt_fecha_limite_sla -> 1ra notificación (SLA_ADVERTENCIA)
--   2) Al vencer dt_fecha_limite_sla -> 2da notificación (SLA_INFRACCION)
-- Retorna las alertas recién disparadas para despacho de correo / registro.
-- ------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE backlog.sp_evaluar_alertas_sla
    @dt_ahora DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dt_ahora IS NULL
        SET @dt_ahora = SYSUTCDATETIME();

    DECLARE @alertas TABLE
    (
        in_requerimiento_id INT,
        vc_codigo_correlativo VARCHAR(30),
        vc_titulo VARCHAR(200),
        vc_tipo VARCHAR(40),
        dt_fecha_limite_sla DATETIME2(3)
    );

    BEGIN TRY
    BEGIN TRANSACTION;

        -- 1) Advertencia: 1 hora antes del vencimiento del SLA
        INSERT INTO @alertas (in_requerimiento_id, vc_codigo_correlativo, vc_titulo, vc_tipo, dt_fecha_limite_sla)
        SELECT
            req.in_requerimiento_id,
            req.vc_codigo_correlativo,
            req.vc_titulo,
            'SLA_ADVERTENCIA',
            req.dt_fecha_limite_sla
        FROM backlog.requerimiento req
        WHERE req.bo_flag_activo = 1
          AND req.dt_fecha_cierre_sla IS NULL
          AND req.bo_flag_alerta_previa_enviada = 0
          AND req.bo_flag_infraccion_sla = 0
          AND @dt_ahora >= DATEADD(MINUTE, -60, req.dt_fecha_limite_sla)
          AND @dt_ahora < req.dt_fecha_limite_sla;

        UPDATE req
        SET bo_flag_alerta_previa_enviada = 1,
            dt_fecha_actualizacion = @dt_ahora,
            vc_usuario_actualizacion = 'sla_monitor'
        FROM backlog.requerimiento req
        INNER JOIN @alertas a
            ON a.in_requerimiento_id = req.in_requerimiento_id
           AND a.vc_tipo = 'SLA_ADVERTENCIA';

        -- 2) Infracción: vencieron las 9 horas hábiles y sigue abierto
        INSERT INTO @alertas (in_requerimiento_id, vc_codigo_correlativo, vc_titulo, vc_tipo, dt_fecha_limite_sla)
        SELECT
            req.in_requerimiento_id,
            req.vc_codigo_correlativo,
            req.vc_titulo,
            'SLA_INFRACCION',
            req.dt_fecha_limite_sla
        FROM backlog.requerimiento req
        WHERE req.bo_flag_activo = 1
          AND req.dt_fecha_cierre_sla IS NULL
          AND req.bo_flag_infraccion_sla = 0
          AND @dt_ahora >= req.dt_fecha_limite_sla;

        UPDATE req
        SET bo_flag_infraccion_sla = 1,
            bo_flag_alerta_previa_enviada = 1,
            dt_fecha_actualizacion = @dt_ahora,
            vc_usuario_actualizacion = 'sla_monitor'
        FROM backlog.requerimiento req
        INNER JOIN @alertas a
            ON a.in_requerimiento_id = req.in_requerimiento_id
           AND a.vc_tipo = 'SLA_INFRACCION';

        -- Insertar notificaciones para los Product Owners activos
        IF EXISTS (SELECT 1 FROM @alertas)
        BEGIN
            INSERT INTO notification.notificacion
            (
                in_usuario_id,
                in_requerimiento_id,
                vc_tipo,
                vc_titulo,
                nv_mensaje,
                bo_flag_leido,
                bo_flag_activo,
                vc_usuario_creacion
            )
            SELECT DISTINCT
                ur.in_usuario_id,
                a.in_requerimiento_id,
                a.vc_tipo,
                CASE WHEN a.vc_tipo = 'SLA_ADVERTENCIA'
                    THEN CONCAT('Recordatorio SLA (1h restante): ', a.vc_codigo_correlativo)
                    ELSE CONCAT('Infracción de SLA (9h vencidas): ', a.vc_codigo_correlativo)
                END,
                CASE WHEN a.vc_tipo = 'SLA_ADVERTENCIA'
                    THEN CONCAT(N'El requerimiento "', a.vc_titulo, N'" está a menos de 1 hora de vencer su SLA de triaje. Aprueba o rechaza antes del vencimiento.')
                    ELSE CONCAT(N'Infracción al tiempo de ciclo: el requerimiento "', a.vc_titulo, N'" superó el límite de 9 horas hábiles sin aprobación ni rechazo.')
                END,
                0,
                1,
                'sla_monitor'
            FROM @alertas a
            CROSS JOIN security.usuario_rol ur
            INNER JOIN security.rol r ON r.in_rol_id = ur.in_rol_id AND r.bo_flag_activo = 1
            INNER JOIN security.usuario u ON u.in_usuario_id = ur.in_usuario_id AND u.bo_flag_activo = 1
            WHERE r.vc_codigo IN ('product_owner', 'admin')
              AND ur.bo_flag_activo = 1;
        END

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT
        in_requerimiento_id,
        vc_codigo_correlativo,
        vc_titulo,
        vc_tipo,
        dt_fecha_limite_sla
    FROM @alertas;
END;
GO

-- ==============================================================================
-- STORED PROCEDURES — NOTIFICACIONES
-- ==============================================================================

CREATE OR ALTER PROCEDURE notification.sp_listar_notificaciones_usuario
    @in_usuario_id INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 50
        n.in_notificacion_id,
        n.in_usuario_id,
        n.in_requerimiento_id,
        n.vc_tipo,
        n.vc_titulo,
        n.nv_mensaje,
        n.bo_flag_leido,
        n.dt_fecha_registro
    FROM notification.notificacion n
    WHERE n.in_usuario_id = @in_usuario_id
      AND n.bo_flag_activo = 1
    ORDER BY n.bo_flag_leido ASC, n.dt_fecha_registro DESC;
END;
GO

CREATE OR ALTER PROCEDURE notification.sp_marcar_notificacion_leida
    @in_notificacion_id INT = NULL,
    @in_usuario_id INT,
    @vc_usuario VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE notification.notificacion
    SET bo_flag_leido = 1,
        dt_fecha_actualizacion = SYSUTCDATETIME(),
        vc_usuario_actualizacion = @vc_usuario
    WHERE in_usuario_id = @in_usuario_id
      AND (@in_notificacion_id IS NULL OR in_notificacion_id = @in_notificacion_id)
      AND bo_flag_activo = 1
      AND bo_flag_leido = 0;
END;
GO

-- ==============================================================================
-- DATOS INICIALES: Estados, Roles (Solicitante y Product Owner), Menú y Usuarios
-- ==============================================================================

-- 1. Catálogo de Estados de Épica / Requerimiento
INSERT INTO backlog.estado_requerimiento (vc_codigo, vc_nombre, vc_descripcion, vc_color, si_orden, vc_usuario_creacion)
VALUES
    ('EN_REVISION',      'En Revisión',           'El PO recibió el requerimiento, pero aún no lo abre ni lo revisa.', 'amber',   10, 'sistema'),
    ('EN_ANALISIS',      'En Análisis',           'El PO ya lo abrió (en progreso para el PO, gestionando las historias) o el SM lo está validando técnicamente.', 'blue', 20, 'sistema'),
    ('LISTO_DESARROLLO', 'Listo para Desarrollo', 'El PO lo aprobó y el SM validó todas las historias. El requerimiento cruzó la frontera y entrará al próximo Sprint.', 'emerald', 30, 'sistema'),
    ('RECHAZADO',        'Rechazado',             'El Product Owner rechazó el requerimiento.', 'red', 40, 'sistema');
GO

-- 2. Nuevos Roles: Solicitante y Product Owner
IF NOT EXISTS (SELECT 1 FROM security.rol WHERE vc_codigo = 'solicitante')
BEGIN
    INSERT INTO security.rol (vc_codigo, vc_nombre, vc_descripcion, bo_flag_activo, vc_usuario_creacion)
    VALUES ('solicitante', 'Solicitante', 'Registra solicitudes de requerimientos y consulta su estado de avance.', 1, 'sistema');
END
GO

IF NOT EXISTS (SELECT 1 FROM security.rol WHERE vc_codigo = 'product_owner')
BEGIN
    INSERT INTO security.rol (vc_codigo, vc_nombre, vc_descripcion, bo_flag_activo, vc_usuario_creacion)
    VALUES ('product_owner', 'Product Owner', 'Evalúa, analiza, aprueba o rechaza requerimientos dentro del SLA de triaje.', 1, 'sistema');
END
GO

-- 3. Nuevo Menú: Solicitudes
IF NOT EXISTS (SELECT 1 FROM security.menu WHERE vc_codigo = 'solicitudes')
BEGIN
    INSERT INTO security.menu (in_menu_padre_id, vc_codigo, vc_titulo, vc_icono, vc_ruta, si_orden, vc_usuario_creacion)
    VALUES (NULL, 'solicitudes', 'Solicitudes', 'assignment', 'solicitudes', 20, 'sistema');
END
GO

-- 4. Permisos de Menú por Rol
-- Admin -> acceso a Solicitudes
INSERT INTO security.rol_menu (in_rol_id, in_menu_id, bo_flag_activo, vc_usuario_creacion)
SELECT r.in_rol_id, m.in_menu_id, 1, 'sistema'
FROM security.rol r
INNER JOIN security.menu m ON m.vc_codigo = 'solicitudes'
WHERE r.vc_codigo = 'admin'
  AND NOT EXISTS (SELECT 1 FROM security.rol_menu rm WHERE rm.in_rol_id = r.in_rol_id AND rm.in_menu_id = m.in_menu_id);
GO

-- Solicitante y Product Owner -> acceso a Dashboard y Solicitudes
INSERT INTO security.rol_menu (in_rol_id, in_menu_id, bo_flag_activo, vc_usuario_creacion)
SELECT r.in_rol_id, m.in_menu_id, 1, 'sistema'
FROM security.rol r
INNER JOIN security.menu m ON m.vc_codigo IN ('dashboard', 'solicitudes')
WHERE r.vc_codigo IN ('solicitante', 'product_owner')
  AND NOT EXISTS (SELECT 1 FROM security.rol_menu rm WHERE rm.in_rol_id = r.in_rol_id AND rm.in_menu_id = m.in_menu_id);
GO

-- 5. Usuarios de prueba para Solicitante y Product Owner
IF NOT EXISTS (SELECT 1 FROM security.usuario WHERE vc_correo = 'solicitante@agile.com')
BEGIN
    INSERT INTO security.usuario
    (
        vc_nombre, vc_apellido, vc_correo, vc_password_hash, vc_tenant_id,
        vc_ubicacion, vc_avatar_url, bo_flag_entra_id, bo_flag_activo, vc_usuario_creacion
    )
    VALUES
    (
        'Carlos', 'Solicitante', 'solicitante@agile.com', 'password123', 'common',
        'Área Negocio', '/images/avatar.jpg', 1, 1, 'sistema'
    );
END
GO

IF NOT EXISTS (SELECT 1 FROM security.usuario WHERE vc_correo = 'po@agile.com')
BEGIN
    INSERT INTO security.usuario
    (
        vc_nombre, vc_apellido, vc_correo, vc_password_hash, vc_tenant_id,
        vc_ubicacion, vc_avatar_url, bo_flag_entra_id, bo_flag_activo, vc_usuario_creacion
    )
    VALUES
    (
        'Laura', 'Product Owner', 'po@agile.com', 'password123', 'common',
        'Producto Digital', '/images/avatar.jpg', 1, 1, 'sistema'
    );
END
GO

-- Asignar roles a usuarios de prueba
INSERT INTO security.usuario_rol (in_usuario_id, in_rol_id, bo_flag_activo, vc_usuario_creacion)
SELECT u.in_usuario_id, r.in_rol_id, 1, 'sistema'
FROM security.usuario u
INNER JOIN security.rol r ON r.vc_codigo = 'solicitante'
WHERE u.vc_correo = 'solicitante@agile.com'
  AND NOT EXISTS (SELECT 1 FROM security.usuario_rol ur WHERE ur.in_usuario_id = u.in_usuario_id AND ur.in_rol_id = r.in_rol_id);
GO

INSERT INTO security.usuario_rol (in_usuario_id, in_rol_id, bo_flag_activo, vc_usuario_creacion)
SELECT u.in_usuario_id, r.in_rol_id, 1, 'sistema'
FROM security.usuario u
INNER JOIN security.rol r ON r.vc_codigo = 'product_owner'
WHERE u.vc_correo = 'po@agile.com'
  AND NOT EXISTS (SELECT 1 FROM security.usuario_rol ur WHERE ur.in_usuario_id = u.in_usuario_id AND ur.in_rol_id = r.in_rol_id);
GO

PRINT 'Módulo de Solicitudes, Estados y SLA de Triaje inicializado correctamente.';
GO

PRINT 'Despliegue completo de db_agile_gatekeeper finalizado con exito.';
GO
