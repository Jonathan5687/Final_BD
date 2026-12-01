-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - Universidad Distrital Francisco José de Caldas
-- MICROSERVICIO 6: REPORTES CORPORATIVOS  -  CAPA DBLINK
--   Ejecutar en : la base bd-reportes, DESPUÉS de 01-05 (y de 06 si ya se ejecutó;
--                 no depende de él: usa sus propios servidores dbl_*).
--
-- Cada servicio es una base de datos distinta. Este script define UNA vista por
-- tabla/vista remota en el esquema `dbl`; cada vista es una llamada dblink()
-- hacia el servicio dueño del dato. Las 20 consultas (08_consultas.sql) se
-- escriben sobre estas vistas, así toda lectura entre servicios pasa por dblink.
--
-- ANTES DE EJECUTAR reemplace (igual que en 06_reportes.sql):
--   HOST_CATALOGO, HOST_COMPRAS, HOST_INVENTARIOS, HOST_VENTAS, HOST_IDENTIDAD
--       -> host SIN POOLING de cada proyecto Neon (sin "-pooler")  
--   NOMBRE_BD               -> nombre de la base en cada proyecto (por defecto: neondb)
--   CAMBIAR_CLAVE_REPORTES  -> la clave del rol reportes_ro
--
-- Seguridad: la conexión remota siempre usa reportes_ro (solo lectura). El
-- USER MAPPING es FOR PUBLIC porque dblink busca el mapeo del usuario que
-- ejecuta la consulta, no el del dueño de la vista. El acceso a los servidores y
-- la ejecución directa de dblink() se controlan en 09_roles.sql.
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS dblink;

CREATE SCHEMA IF NOT EXISTS reportes;
CREATE SCHEMA IF NOT EXISTS dbl;
COMMENT ON SCHEMA dbl IS 'Vistas sobre dblink: una por tabla/vista remota de cada microservicio.';

-- ---------------------------------------------------------------------
-- 1. Servidores remotos (dblink_fdw) y mapeo de usuario
-- ---------------------------------------------------------------------
CREATE SERVER dbl_catalogo    FOREIGN DATA WRAPPER dblink_fdw OPTIONS (host 'ep-bitter-tooth-be0fr1wv.c-9.us-east-2.aws.neon.tech',    port '5432', dbname 'neondb', sslmode 'require');
CREATE SERVER dbl_compras     FOREIGN DATA WRAPPER dblink_fdw OPTIONS (host 'ep-misty-field-bdw9u24h.c-8.us-east-2.aws.neon.tech',     port '5432', dbname 'neondb', sslmode 'require');
CREATE SERVER dbl_inventarios FOREIGN DATA WRAPPER dblink_fdw OPTIONS (host 'ep-hidden-poetry-bet61m9d.c-9.us-east-2.aws.neon.tech', port '5432', dbname 'neondb', sslmode 'require');
CREATE SERVER dbl_ventas      FOREIGN DATA WRAPPER dblink_fdw OPTIONS (host 'ep-wandering-fire-bdztw9m0.c-8.us-east-2.aws.neon.tech',      port '5432', dbname 'neondb', sslmode 'require');
CREATE SERVER dbl_identidad   FOREIGN DATA WRAPPER dblink_fdw OPTIONS (host 'ep-misty-haze-bew8ujvc.c-9.us-east-2.aws.neon.tech',   port '5432', dbname 'neondb', sslmode 'require');

CREATE USER MAPPING FOR PUBLIC SERVER dbl_catalogo    OPTIONS (user 'reportes_ro', password 'clave_reportes');
CREATE USER MAPPING FOR PUBLIC SERVER dbl_compras     OPTIONS (user 'reportes_ro', password 'clave_reportes');
CREATE USER MAPPING FOR PUBLIC SERVER dbl_inventarios OPTIONS (user 'reportes_ro', password 'clave_reportes');
CREATE USER MAPPING FOR PUBLIC SERVER dbl_ventas      OPTIONS (user 'reportes_ro', password 'clave_reportes');
CREATE USER MAPPING FOR PUBLIC SERVER dbl_identidad   OPTIONS (user 'reportes_ro', password 'clave_reportes');

-- ---------------------------------------------------------------------
-- 2. CATÁLOGO Y TERCEROS
-- ---------------------------------------------------------------------
CREATE VIEW dbl.sedes AS
SELECT * FROM dblink('dbl_catalogo', $q$
    SELECT id_sede, nombre, ciudad, tipo_sede, estado FROM catalogo.sedes
$q$) AS t(id_sede integer, nombre text, ciudad text, tipo_sede text, estado text);

CREATE VIEW dbl.almacenes AS
SELECT * FROM dblink('dbl_catalogo', $q$
    SELECT id_almacen, id_sede, nombre, tipo_almacen, estado FROM catalogo.almacenes
$q$) AS t(id_almacen integer, id_sede integer, nombre text, tipo_almacen text, estado text);

-- costo_referencia_prom = promedio del costo de referencia de sus proveedores (base de la valorización)
CREATE VIEW dbl.productos AS
SELECT * FROM dblink('dbl_catalogo', $q$
    SELECT p.id_producto, p.sku, p.nombre, p.id_categoria, c.nombre AS categoria,
           p.unidad_medida, p.precio_lista, p.estado,
           (SELECT avg(pp.costo_referencia) FROM catalogo.producto_proveedor pp
             WHERE pp.id_producto = p.id_producto) AS costo_referencia_prom
    FROM catalogo.productos p
    JOIN catalogo.categorias c ON c.id_categoria = p.id_categoria
$q$) AS t(id_producto integer, sku text, nombre text, id_categoria integer, categoria text,
          unidad_medida text, precio_lista numeric, estado text, costo_referencia_prom numeric);

CREATE VIEW dbl.proveedores AS
SELECT * FROM dblink('dbl_catalogo', $q$
    SELECT id_proveedor, identificacion, razon_social, ciudad, estado FROM catalogo.proveedores
$q$) AS t(id_proveedor integer, identificacion text, razon_social text, ciudad text, estado text);

CREATE VIEW dbl.clientes AS
SELECT * FROM dblink('dbl_catalogo', $q$
    SELECT id_cliente, tipo_documento, num_documento, nombre_completo, estado FROM catalogo.clientes
$q$) AS t(id_cliente integer, tipo_documento text, num_documento text, nombre_completo text, estado text);

-- ---------------------------------------------------------------------
-- 3. COMPRAS Y ABASTECIMIENTO
-- ---------------------------------------------------------------------
CREATE VIEW dbl.ordenes_compra AS
SELECT * FROM dblink('dbl_compras', $q$
    SELECT id_orden_compra, id_proveedor, id_almacen_destino, id_empleado, fecha_orden, fecha_estimada, estado
    FROM compras.ordenes_compra
$q$) AS t(id_orden_compra integer, id_proveedor integer, id_almacen_destino integer, id_empleado integer,
          fecha_orden date, fecha_estimada date, estado text);

CREATE VIEW dbl.detalle_orden_compra AS
SELECT * FROM dblink('dbl_compras', $q$
    SELECT id_orden_compra, id_producto, cantidad_solicitada, costo_unitario FROM compras.detalle_orden_compra
$q$) AS t(id_orden_compra integer, id_producto integer, cantidad_solicitada integer, costo_unitario numeric);

CREATE VIEW dbl.recepciones_compra AS
SELECT * FROM dblink('dbl_compras', $q$
    SELECT id_recepcion, id_orden_compra, fecha_recepcion, estado FROM compras.recepciones_compra
$q$) AS t(id_recepcion integer, id_orden_compra integer, fecha_recepcion date, estado text);

CREATE VIEW dbl.detalle_recepcion AS
SELECT * FROM dblink('dbl_compras', $q$
    SELECT id_recepcion, id_producto, cantidad_recibida FROM compras.detalle_recepcion
$q$) AS t(id_recepcion integer, id_producto integer, cantidad_recibida integer);

-- ---------------------------------------------------------------------
-- 4. INVENTARIOS Y TRANSFERENCIAS (inventario: vista unificada de los 4 fragmentos)
-- ---------------------------------------------------------------------
CREATE VIEW dbl.inventarios AS
SELECT * FROM dblink('dbl_inventarios', $q$
    SELECT id_sede, id_almacen, id_producto, existencia_actual, stock_minimo, fecha_actualizacion
    FROM inventarios.vista_inventarios_consolidado
$q$) AS t(id_sede integer, id_almacen integer, id_producto integer, existencia_actual integer,
          stock_minimo integer, fecha_actualizacion date);

CREATE VIEW dbl.transferencias AS
SELECT * FROM dblink('dbl_inventarios', $q$
    SELECT id_transferencia, id_almacen_origen, id_almacen_destino, fecha_solicitud, fecha_despacho,
           fecha_recepcion, estado
    FROM inventarios.transferencias
$q$) AS t(id_transferencia integer, id_almacen_origen integer, id_almacen_destino integer,
          fecha_solicitud date, fecha_despacho date, fecha_recepcion date, estado text);

CREATE VIEW dbl.detalle_transferencia AS
SELECT * FROM dblink('dbl_inventarios', $q$
    SELECT id_transferencia, id_producto, cantidad_enviada, cantidad_recibida
    FROM inventarios.detalle_transferencia
$q$) AS t(id_transferencia integer, id_producto integer, cantidad_enviada integer, cantidad_recibida integer);

-- ---------------------------------------------------------------------
-- 5. VENTAS Y PAGOS (vistas unificadas de los 4 fragmentos por sede)
--    Los id_pedido / id_pago / id_devolucion son únicos en toda la unión
--    (rangos exclusivos por fragmento), así que se pueden cruzar sin id_sede.
-- ---------------------------------------------------------------------
CREATE VIEW dbl.pedidos AS
SELECT * FROM dblink('dbl_ventas', $q$
    SELECT id_pedido, id_sede, id_almacen, id_cliente, id_empleado, fecha_pedido, estado, total_registrado
    FROM ventas.vista_pedidos_consolidado
$q$) AS t(id_pedido integer, id_sede integer, id_almacen integer, id_cliente integer, id_empleado integer,
          fecha_pedido date, estado text, total_registrado numeric);

CREATE VIEW dbl.detalle_pedido AS
SELECT * FROM dblink('dbl_ventas', $q$
    SELECT id_pedido, id_producto, cantidad, precio_unitario FROM ventas.vista_detalle_pedido_consolidado
$q$) AS t(id_pedido integer, id_producto integer, cantidad integer, precio_unitario numeric);

CREATE VIEW dbl.pagos AS
SELECT * FROM dblink('dbl_ventas', $q$
    SELECT id_pago, id_pedido, fecha_pago, valor, medio_pago, estado FROM ventas.vista_pagos_consolidado
$q$) AS t(id_pago integer, id_pedido integer, fecha_pago date, valor numeric, medio_pago text, estado text);

CREATE VIEW dbl.devoluciones AS
SELECT * FROM dblink('dbl_ventas', $q$
    SELECT id_devolucion, id_pedido, fecha_solicitud, motivo, estado FROM ventas.vista_devoluciones_consolidado
$q$) AS t(id_devolucion integer, id_pedido integer, fecha_solicitud date, motivo text, estado text);

CREATE VIEW dbl.detalle_devolucion AS
SELECT * FROM dblink('dbl_ventas', $q$
    SELECT id_devolucion, id_producto, cantidad FROM ventas.vista_detalle_devolucion_consolidado
$q$) AS t(id_devolucion integer, id_producto integer, cantidad integer);

-- ---------------------------------------------------------------------
-- 6. IDENTIDAD Y ACCESOS (solo empleados; nunca usuarios / password_hash)
-- ---------------------------------------------------------------------
CREATE VIEW dbl.empleados AS
SELECT * FROM dblink('dbl_identidad', $q$
    SELECT id_empleado, id_sede, nombre_completo, cargo, estado FROM identidad.empleados
$q$) AS t(id_empleado integer, id_sede integer, nombre_completo text, cargo text, estado text);

-- ---------------------------------------------------------------------
-- 7. Prueba de conectividad: una fila por vista, todas deben responder
-- ---------------------------------------------------------------------
SELECT 'dbl.sedes' AS vista, count(*) AS filas FROM dbl.sedes
UNION ALL SELECT 'dbl.productos',            count(*) FROM dbl.productos
UNION ALL SELECT 'dbl.ordenes_compra',       count(*) FROM dbl.ordenes_compra
UNION ALL SELECT 'dbl.inventarios',          count(*) FROM dbl.inventarios
UNION ALL SELECT 'dbl.transferencias',       count(*) FROM dbl.transferencias
UNION ALL SELECT 'dbl.pedidos',              count(*) FROM dbl.pedidos
UNION ALL SELECT 'dbl.empleados',            count(*) FROM dbl.empleados;
