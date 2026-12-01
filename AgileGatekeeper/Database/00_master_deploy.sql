-- ==============================================================================
-- Script Maestro de Despliegue: 00_master_deploy.sql
-- Proyecto: Agile Gatekeeper | Base de Datos: db_agile_gatekeeper
-- Contenido (todo-en-uno, generado concatenando en orden):
--   01_security_login_init.sql  -> usuario, rol, usuario_rol, login
--   02_security_menu_rol.sql    -> menu, rol_menu, roles y permisos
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
-- (incluye tablas dependientes del script 02 para permitir re-ejecución)
-- ------------------------------------------------------------------------------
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

PRINT 'Despliegue completo de db_agile_gatekeeper finalizado con exito.';
GO
