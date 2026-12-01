-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - Universidad Distrital Francisco José de Caldas
-- MICROSERVICIO 6: REPORTES CORPORATIVOS
--   Proyecto Neon : bd-reportes            Esquema : reportes (+ ext_*)
--   Ejecutar en   : la base de datos del proyecto bd-reportes, DESPUÉS de 01-05
--
-- Este servicio NO tiene tablas de negocio: lee a los otros 5 servicios por
-- postgres_fdw (tablas foráneas de solo lectura) y expone vistas en `reportes`.
--
-- ANTES DE EJECUTAR, reemplace en este archivo:
--   HOST_CATALOGO, HOST_COMPRAS, HOST_INVENTARIOS, HOST_VENTAS, HOST_IDENTIDAD
--       -> host SIN POOLING de cada proyecto Neon (Connect > desactivar "Connection pooling";
--          tiene la forma ep-xxxx.region.aws.neon.tech, sin "-pooler")
--   NOMBRE_BD  -> nombre de la base en cada proyecto (por defecto: neondb)
--   CAMBIAR_CLAVE_REPORTES -> la clave que puso al rol reportes_ro en los scripts 01-05
--
-- Esquemas ext_*: copias foráneas de cada servicio (el "mapa" de procedencia de los datos).
-- Las vistas de reportes (próximo script) harán JOIN entre ext_catalogo, ext_ventas, etc.
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS postgres_fdw;

CREATE SCHEMA IF NOT EXISTS reportes;
CREATE SCHEMA IF NOT EXISTS ext_catalogo;
CREATE SCHEMA IF NOT EXISTS ext_compras;
CREATE SCHEMA IF NOT EXISTS ext_inventarios;
CREATE SCHEMA IF NOT EXISTS ext_ventas;
CREATE SCHEMA IF NOT EXISTS ext_identidad;

-- ---------------------------------------------------------------------
-- 1. Servidores remotos (uno por microservicio / proyecto Neon)
--    use_remote_estimate mejora los planes de consulta entre servidores.
-- ---------------------------------------------------------------------
CREATE SERVER srv_catalogo    FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'ep-bitter-tooth-be0fr1wv.c-9.us-east-2.aws.neon.tech',    port '5432', dbname 'neondb', sslmode 'require', use_remote_estimate 'true');
CREATE SERVER srv_compras     FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'ep-misty-field-bdw9u24h.c-8.us-east-2.aws.neon.tech',     port '5432', dbname 'neondb', sslmode 'require', use_remote_estimate 'true');
CREATE SERVER srv_inventarios FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'ep-hidden-poetry-bet61m9d.c-9.us-east-2.aws.neon.tech', port '5432', dbname 'neondb', sslmode 'require', use_remote_estimate 'true');
CREATE SERVER srv_ventas      FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'ep-wandering-fire-bdztw9m0.c-8.us-east-2.aws.neon.tech',      port '5432', dbname 'neondb', sslmode 'require', use_remote_estimate 'true');
CREATE SERVER srv_identidad   FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'ep-misty-haze-bew8ujvc.c-9.us-east-2.aws.neon.tech',   port '5432', dbname 'neondb', sslmode 'require', use_remote_estimate 'true');

-- ---------------------------------------------------------------------
-- 2. Mapeo de usuario: siempre el rol de solo lectura reportes_ro
--    (nunca el dueño de la base). Las vistas usan el mapeo de su dueño.
-- ---------------------------------------------------------------------
    CREATE USER MAPPING FOR CURRENT_USER SERVER srv_catalogo
        OPTIONS (user 'reportes_ro', password 'clave_reportes');
    CREATE USER MAPPING FOR CURRENT_USER SERVER srv_compras
        OPTIONS (user 'reportes_ro', password 'clave_reportes');
    CREATE USER MAPPING FOR CURRENT_USER SERVER srv_inventarios
        OPTIONS (user 'reportes_ro', password 'clave_reportes');
    CREATE USER MAPPING FOR CURRENT_USER SERVER srv_ventas
        OPTIONS (user 'reportes_ro', password 'clave_reportes');
    CREATE USER MAPPING FOR CURRENT_USER SERVER srv_identidad
        OPTIONS (user 'reportes_ro', password 'clave_reportes');

-- ---------------------------------------------------------------------
-- 3. Importación de las tablas/vistas remotas
-- ---------------------------------------------------------------------
-- Catálogo y Terceros: todas las tablas
IMPORT FOREIGN SCHEMA catalogo FROM SERVER srv_catalogo INTO ext_catalogo;

-- Compras y Abastecimiento: todas las tablas
IMPORT FOREIGN SCHEMA compras FROM SERVER srv_compras INTO ext_compras;

-- Inventarios: la vista unificada de los 4 fragmentos + transferencias
IMPORT FOREIGN SCHEMA inventarios
    LIMIT TO (vista_inventarios_consolidado, transferencias, detalle_transferencia)
    FROM SERVER srv_inventarios INTO ext_inventarios;

-- Ventas: las 5 vistas unificadas de los 4 fragmentos
IMPORT FOREIGN SCHEMA ventas
    LIMIT TO (vista_pedidos_consolidado, vista_detalle_pedido_consolidado, vista_pagos_consolidado,
              vista_devoluciones_consolidado, vista_detalle_devolucion_consolidado)
    FROM SERVER srv_ventas INTO ext_ventas;

-- Identidad: solo empleados y auditoría (nunca usuarios / password_hash)
IMPORT FOREIGN SCHEMA identidad
    LIMIT TO (empleados, auditoria_accesos)
    FROM SERVER srv_identidad INTO ext_identidad;

-- ---------------------------------------------------------------------
-- 4. Prueba de conectividad: debe devolver una fila por tabla/vista (0 si aún no hay datos)
-- ---------------------------------------------------------------------
SELECT 'catalogo.sedes'                   AS origen, count(*) AS filas FROM ext_catalogo.sedes
UNION ALL SELECT 'catalogo.productos',               count(*) FROM ext_catalogo.productos
UNION ALL SELECT 'compras.ordenes_compra',           count(*) FROM ext_compras.ordenes_compra
UNION ALL SELECT 'inventarios.vista_inventarios_consolidado', count(*) FROM ext_inventarios.vista_inventarios_consolidado
UNION ALL SELECT 'inventarios.transferencias',       count(*) FROM ext_inventarios.transferencias
UNION ALL SELECT 'ventas.vista_pedidos_consolidado', count(*) FROM ext_ventas.vista_pedidos_consolidado
UNION ALL SELECT 'identidad.empleados',              count(*) FROM ext_identidad.empleados;
