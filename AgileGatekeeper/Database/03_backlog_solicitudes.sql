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
