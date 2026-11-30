-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - VISTAS CORPORATIVAS
-- Script 13: 10 vistas obligatorias del microservicio REPORTES CORPORATIVOS
--   Proyecto Neon : bd-reportes             Esquema : reportes
--   Ejecutar en   : la base de datos del proyecto bd-reportes, DESPUÉS de
--                   06_reportes.sql y de 12a, 12b y 12c (vistas locales).
--
-- Todas son de SOLO LECTURA y de consulta CONSOLIDADA: leen a los demás
-- servicios por postgres_fdw (esquemas ext_*). Cada vista indica en una
-- columna (fragmento_origen / procedencia) y en su COMMENT de dónde salen
-- los datos. El esquema reportes contiene únicamente vistas.
--
-- Vistas:  0 parametros_reporte (fecha de corte y umbrales)
--          1 vista_inventario_por_sede        6 vista_saldos_pendientes
--          2 vista_alertas_reabastecimiento   7 vista_compras_pendientes
--          3 vista_productos_sin_inventario   8 vista_transferencias_en_transito
--          4 vista_ventas_mensuales_por_sede  9 vista_devoluciones_por_producto
--          5 vista_pedidos_pendientes        10 vista_reporte_corporativo
--
-- Se puede ejecutar varias veces: borra y recrea las vistas.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Limpieza (primero las vistas que dependen de otras, al final los parámetros)
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS reportes.vista_reporte_corporativo;
DROP VIEW IF EXISTS reportes.vista_devoluciones_por_producto;
DROP VIEW IF EXISTS reportes.vista_transferencias_en_transito;
DROP VIEW IF EXISTS reportes.vista_compras_pendientes;
DROP VIEW IF EXISTS reportes.vista_saldos_pendientes;
DROP VIEW IF EXISTS reportes.vista_pedidos_pendientes;
DROP VIEW IF EXISTS reportes.vista_ventas_mensuales_por_sede;
DROP VIEW IF EXISTS reportes.vista_productos_sin_inventario;
DROP VIEW IF EXISTS reportes.vista_alertas_reabastecimiento;
DROP VIEW IF EXISTS reportes.vista_inventario_por_sede;
DROP VIEW IF EXISTS reportes.parametros_reporte;

-- ---------------------------------------------------------------------
-- 1. Importar las vistas locales de los servicios (12a, 12b, 12c)
-- ---------------------------------------------------------------------
DROP FOREIGN TABLE IF EXISTS ext_inventarios.vista_stock_critico_local;
DROP FOREIGN TABLE IF EXISTS ext_inventarios.vista_transferencias_en_transito_local;
DROP FOREIGN TABLE IF EXISTS ext_ventas.vista_saldos_pedidos_local;
DROP FOREIGN TABLE IF EXISTS ext_compras.vista_avance_recepcion_local;

IMPORT FOREIGN SCHEMA inventarios
    LIMIT TO (vista_stock_critico_local, vista_transferencias_en_transito_local)
    FROM SERVER srv_inventarios INTO ext_inventarios;
IMPORT FOREIGN SCHEMA ventas
    LIMIT TO (vista_saldos_pedidos_local)
    FROM SERVER srv_ventas INTO ext_ventas;
IMPORT FOREIGN SCHEMA compras
    LIMIT TO (vista_avance_recepcion_local)
    FROM SERVER srv_compras INTO ext_compras;

-- ---------------------------------------------------------------------
-- 2. Parámetros de los reportes
--    fecha_corte: "hoy" para medir antigüedad y días en tránsito. 
-- ---------------------------------------------------------------------
CREATE VIEW reportes.parametros_reporte AS
SELECT DATE CURRENT_DATE AS fecha_corte,
       30                AS umbral_pedido_antiguo_dias;

-- =====================================================================
-- 1. vista_inventario_por_sede
--    Producto, categoría, sede, almacén, existencia, stock mínimo y valorización
--    estimada (existencia x precio de lista vigente).
-- =====================================================================
CREATE VIEW reportes.vista_inventario_por_sede AS
SELECT s.id_sede,
       s.nombre                    AS sede,
       a.id_almacen,
       a.nombre                    AS almacen,
       a.tipo_almacen,
       p.id_producto,
       p.sku,
       p.nombre                    AS producto,
       c.nombre                    AS categoria,
       p.estado                    AS estado_producto,
       i.existencia_actual,
       i.stock_minimo,
       p.precio_lista,
       round(i.existencia_actual * p.precio_lista, 2) AS valorizacion_estimada,
       i.fecha_actualizacion,
       'inventarios.' || i.fragmento || '_inventarios' AS fragmento_origen
FROM   ext_inventarios.vista_inventarios_consolidado i
JOIN   ext_catalogo.sedes      s ON s.id_sede      = i.id_sede
JOIN   ext_catalogo.almacenes  a ON a.id_almacen   = i.id_almacen
JOIN   ext_catalogo.productos  p ON p.id_producto  = i.id_producto
JOIN   ext_catalogo.categorias c ON c.id_categoria = p.id_categoria;

-- =====================================================================
-- 2. vista_alertas_reabastecimiento
--    Existencia en cero o inferior al stock mínimo, con el faltante para llegar al mínimo.
--    Reglas: no se alertan productos DESCONTINUADOS (no se reponen) ni el almacén de
--    DEVOLUCIONES (guarda mercancía pendiente de revisión, no stock de venta).
-- =====================================================================
CREATE VIEW reportes.vista_alertas_reabastecimiento AS
SELECT s.id_sede,
       s.nombre                    AS sede,
       a.id_almacen,
       a.nombre                    AS almacen,
       p.id_producto,
       p.sku,
       p.nombre                    AS producto,
       c.nombre                    AS categoria,
       k.existencia_actual,
       k.stock_minimo,
       k.faltante,
       round(100.0 * k.existencia_actual / NULLIF(k.stock_minimo, 0), 1) AS pct_del_minimo,
       k.nivel_alerta,
       k.fecha_actualizacion,
       'inventarios.' || k.fragmento || '_inventarios' AS fragmento_origen
FROM   ext_inventarios.vista_stock_critico_local k
JOIN   ext_catalogo.sedes      s ON s.id_sede      = k.id_sede
JOIN   ext_catalogo.almacenes  a ON a.id_almacen   = k.id_almacen
JOIN   ext_catalogo.productos  p ON p.id_producto  = k.id_producto
JOIN   ext_catalogo.categorias c ON c.id_categoria = p.id_categoria
WHERE  p.estado = 'ACTIVO'
  AND  a.tipo_almacen <> 'DEVOLUCIONES';

-- =====================================================================
-- 3. vista_productos_sin_inventario
--    Pares (sede, producto activo) sin ningún registro de inventario en esa sede.
--    Solo sedes ACTIVAS que manejan inventario (se excluyen las ADMINISTRATIVAS).
-- =====================================================================
CREATE VIEW reportes.vista_productos_sin_inventario AS
SELECT s.id_sede,
       s.nombre                    AS sede,
       p.id_producto,
       p.sku,
       p.nombre                    AS producto,
       c.nombre                    AS categoria,
       p.precio_lista
FROM   ext_catalogo.sedes s
CROSS  JOIN ext_catalogo.productos p
JOIN   ext_catalogo.categorias c ON c.id_categoria = p.id_categoria
WHERE  s.estado = 'ACTIVA'
  AND  s.tipo_sede <> 'ADMINISTRATIVA'
  AND  p.estado = 'ACTIVO'
  AND  NOT EXISTS (SELECT 1
                   FROM   ext_inventarios.vista_inventarios_consolidado i
                   WHERE  i.id_sede     = s.id_sede
                     AND  i.id_producto = p.id_producto);

-- =====================================================================
-- 4. vista_ventas_mensuales_por_sede
--    Ventas por sede y mes (todos los pedidos, sin importar su estado) y variación frente al
--    mes anterior con LAG(). El primer mes de cada sede no tiene comparación (NULL).
--    El último mes puede estar incompleto (los datos llegan hasta el 14-nov-2026).
-- =====================================================================
CREATE VIEW reportes.vista_ventas_mensuales_por_sede AS
WITH mensual AS (
    SELECT p.id_sede,
           date_trunc('month', p.fecha_pedido)::date AS mes,
           count(*)                                  AS pedidos,
           sum(p.total_registrado)                   AS ventas
    FROM   ext_ventas.vista_pedidos_consolidado p
    GROUP  BY p.id_sede, date_trunc('month', p.fecha_pedido)
)
SELECT m.id_sede,
       s.nombre                              AS sede,
       m.mes,
       to_char(m.mes, 'YYYY-MM')             AS periodo,
       m.pedidos,
       m.ventas,
       LAG(m.ventas) OVER w                  AS ventas_mes_anterior,
       m.ventas - LAG(m.ventas) OVER w       AS variacion_absoluta,
       round(100.0 * (m.ventas - LAG(m.ventas) OVER w) / NULLIF(LAG(m.ventas) OVER w, 0), 1) AS variacion_pct,
       'ventas.vista_pedidos_consolidado (4 fragmentos)' AS procedencia
FROM   mensual m
JOIN   ext_catalogo.sedes s ON s.id_sede = m.id_sede
WINDOW w AS (PARTITION BY m.id_sede ORDER BY m.mes);

-- =====================================================================
-- 5. vista_pedidos_pendientes
--    Pedidos en estado ESPERA con su antigüedad respecto de la fecha de corte.
--    es_antiguo = antigüedad mayor al umbral de parametros_reporte (30 días).
-- =====================================================================
CREATE VIEW reportes.vista_pedidos_pendientes AS
SELECT p.id_pedido,
       s.id_sede,
       s.nombre                    AS sede,
       cl.id_cliente,
       cl.nombre_completo          AS cliente,
       e.id_empleado,
       e.nombre_completo           AS vendedor,
       p.fecha_pedido,
       par.fecha_corte - p.fecha_pedido AS dias_antiguedad,
       (par.fecha_corte - p.fecha_pedido) > par.umbral_pedido_antiguo_dias AS es_antiguo,
       p.total_registrado,
       'ventas.' || p.fragmento || '_pedidos_venta' AS fragmento_origen
FROM   ext_ventas.vista_pedidos_consolidado p
CROSS  JOIN reportes.parametros_reporte par
JOIN   ext_catalogo.sedes     s  ON s.id_sede     = p.id_sede
JOIN   ext_catalogo.clientes  cl ON cl.id_cliente = p.id_cliente
JOIN   ext_identidad.empleados e ON e.id_empleado = p.id_empleado
WHERE  p.estado = 'ESPERA';

-- =====================================================================
-- 6. vista_saldos_pendientes
--    Pedidos con saldo por pagar. Pago confirmado = solo estado FINAL (definición acordada).
--    saldo_considerando_abonos muestra el saldo si también se cuentan los abonos PARCIAL.
-- =====================================================================
CREATE VIEW reportes.vista_saldos_pendientes AS
SELECT v.id_pedido,
       s.id_sede,
       s.nombre                    AS sede,
       cl.id_cliente,
       cl.nombre_completo          AS cliente,
       v.fecha_pedido,
       v.estado_pedido,
       v.total_registrado,
       v.pagos_confirmados,
       v.abonos_parciales,
       v.saldo_por_pagar,
       v.saldo_considerando_abonos,
       v.num_pagos,
       v.fecha_ultimo_pago,
       'ventas.' || v.fragmento || '_pedidos_venta / _pagos' AS fragmento_origen
FROM   ext_ventas.vista_saldos_pedidos_local v
JOIN   ext_catalogo.sedes    s  ON s.id_sede     = v.id_sede
JOIN   ext_catalogo.clientes cl ON cl.id_cliente = v.id_cliente
WHERE  v.saldo_por_pagar > 0;

-- =====================================================================
-- 7. vista_compras_pendientes
--    Solicitado vs recibido por orden y producto, solo lo que falta por recibir en órdenes
--    PENDIENTE o PARCIAL (se excluyen las CANCELADAS). dias_de_retraso = días pasados
--    de la fecha estimada a la fecha de corte (0 si aún está en plazo).
-- =====================================================================
CREATE VIEW reportes.vista_compras_pendientes AS
SELECT v.id_orden_compra,
       v.estado_orden,
       v.fecha_orden,
       v.fecha_estimada,
       pr.id_proveedor,
       pr.razon_social             AS proveedor,
       s.id_sede                   AS id_sede_destino,
       s.nombre                    AS sede_destino,
       a.id_almacen                AS id_almacen_destino,
       a.nombre                    AS almacen_destino,
       p.id_producto,
       p.sku,
       p.nombre                    AS producto,
       v.cantidad_solicitada,
       v.cantidad_recibida,
       v.cantidad_pendiente,
       v.costo_unitario,
       round(v.cantidad_pendiente * v.costo_unitario, 2) AS valor_pendiente,
       GREATEST(par.fecha_corte - v.fecha_estimada, 0)   AS dias_de_retraso,
       'compras.ordenes_compra / detalle_recepcion' AS procedencia
FROM   ext_compras.vista_avance_recepcion_local v
CROSS  JOIN reportes.parametros_reporte par
JOIN   ext_catalogo.proveedores pr ON pr.id_proveedor = v.id_proveedor
JOIN   ext_catalogo.almacenes   a  ON a.id_almacen    = v.id_almacen_destino
JOIN   ext_catalogo.sedes       s  ON s.id_sede       = a.id_sede
JOIN   ext_catalogo.productos   p  ON p.id_producto   = v.id_producto
WHERE  v.estado_orden IN ('PENDIENTE', 'PARCIAL')
  AND  v.cantidad_pendiente > 0;

-- =====================================================================
-- 8. vista_transferencias_en_transito
--    Traslados despachados y no recibidos: origen, destino, producto y días transcurridos
--    desde el despacho hasta la fecha de corte. Una fila por producto trasladado.
-- =====================================================================
CREATE VIEW reportes.vista_transferencias_en_transito AS
SELECT t.id_transferencia,
       so.nombre                   AS sede_origen,
       ao.nombre                   AS almacen_origen,
       sd.nombre                   AS sede_destino,
       ad.nombre                   AS almacen_destino,
       t.fecha_solicitud,
       t.fecha_despacho,
       par.fecha_corte - t.fecha_despacho AS dias_en_transito,
       p.id_producto,
       p.sku,
       p.nombre                    AS producto,
       t.cantidad_enviada,
       'inventarios.transferencias / detalle_transferencia' AS procedencia
FROM   ext_inventarios.vista_transferencias_en_transito_local t
CROSS  JOIN reportes.parametros_reporte par
JOIN   ext_catalogo.almacenes ao ON ao.id_almacen  = t.id_almacen_origen
JOIN   ext_catalogo.sedes     so ON so.id_sede     = ao.id_sede
JOIN   ext_catalogo.almacenes ad ON ad.id_almacen  = t.id_almacen_destino
JOIN   ext_catalogo.sedes     sd ON sd.id_sede     = ad.id_sede
JOIN   ext_catalogo.productos p  ON p.id_producto  = t.id_producto;

-- =====================================================================
-- 9. vista_devoluciones_por_producto
--    Por producto vendido: unidades vendidas, unidades devueltas solicitadas (cualquier
--    estado), unidades de devoluciones ACEPTADAS y porcentaje de devolución sobre lo vendido.
-- =====================================================================
CREATE VIEW reportes.vista_devoluciones_por_producto AS
WITH vendido AS (
    SELECT d.id_producto, sum(d.cantidad) AS unidades_vendidas
    FROM   ext_ventas.vista_detalle_pedido_consolidado d
    GROUP  BY d.id_producto
),
devuelto AS (
    SELECT x.id_producto,
           count(DISTINCT x.id_devolucion)                         AS num_devoluciones,
           sum(x.cantidad)                                         AS unidades_devueltas,
           COALESCE(sum(x.cantidad) FILTER (WHERE v.estado = 'ACEPTADO'), 0) AS unidades_aceptadas
    FROM   ext_ventas.vista_detalle_devolucion_consolidado x
    JOIN   ext_ventas.vista_devoluciones_consolidado v ON v.id_devolucion = x.id_devolucion
    GROUP  BY x.id_producto
)
SELECT p.id_producto,
       p.sku,
       p.nombre                    AS producto,
       c.nombre                    AS categoria,
       ve.unidades_vendidas,
       COALESCE(de.num_devoluciones, 0)  AS num_devoluciones,
       COALESCE(de.unidades_devueltas, 0) AS unidades_devueltas,
       COALESCE(de.unidades_aceptadas, 0) AS unidades_aceptadas,
       round(100.0 * COALESCE(de.unidades_devueltas, 0) / ve.unidades_vendidas, 2) AS pct_devolucion,
       'ventas.vista_detalle_pedido_consolidado / vista_detalle_devolucion_consolidado' AS procedencia
FROM   vendido ve
JOIN   ext_catalogo.productos  p ON p.id_producto  = ve.id_producto
JOIN   ext_catalogo.categorias c ON c.id_categoria = p.id_categoria
LEFT   JOIN devuelto de ON de.id_producto = ve.id_producto;

-- =====================================================================
-- 10. vista_reporte_corporativo
--     Una fila por sede con productos activos, unidades en inventario, ventas, pedidos
--     pendientes, compras y transferencias. Cada indicador se calcula en su propio CTE
--     agregado POR SEDE y luego se unen (1 fila por sede en cada uno): así un pedido con
--     varias líneas o una orden con varios productos no multiplica los totales.
--     - productos_activos: productos ACTIVOS con registro de inventario en la sede.
--     - unidades_en_inventario: suma de todos los almacenes de la sede.
--     - ventas / pedidos: todos los pedidos; pendientes = estado ESPERA.
--     - compras: órdenes con destino a un almacén de la sede, sin las CANCELADAS.
--     - transferencias: salientes (origen en la sede) y entrantes (destino en la sede).
-- =====================================================================
CREATE VIEW reportes.vista_reporte_corporativo AS
WITH inv AS (
    SELECT i.id_sede,
           count(DISTINCT i.id_producto) FILTER (WHERE p.estado = 'ACTIVO') AS productos_activos,
           sum(i.existencia_actual)                                         AS unidades_en_inventario
    FROM   ext_inventarios.vista_inventarios_consolidado i
    JOIN   ext_catalogo.productos p ON p.id_producto = i.id_producto
    GROUP  BY i.id_sede
),
ven AS (
    SELECT p.id_sede,
           count(*)                                                      AS pedidos,
           sum(p.total_registrado)                                       AS ventas,
           count(*) FILTER (WHERE p.estado = 'ESPERA')                   AS pedidos_pendientes,
           COALESCE(sum(p.total_registrado) FILTER (WHERE p.estado = 'ESPERA'), 0) AS valor_pedidos_pendientes
    FROM   ext_ventas.vista_pedidos_consolidado p
    GROUP  BY p.id_sede
),
com AS (
    SELECT a.id_sede,
           count(DISTINCT o.id_orden_compra)                AS ordenes_compra,
           sum(d.cantidad_solicitada * d.costo_unitario)    AS valor_compras
    FROM   ext_compras.ordenes_compra o
    JOIN   ext_compras.detalle_orden_compra d ON d.id_orden_compra = o.id_orden_compra
    JOIN   ext_catalogo.almacenes a           ON a.id_almacen      = o.id_almacen_destino
    WHERE  o.estado <> 'CANCELADA'
    GROUP  BY a.id_sede
),
sal AS (
    SELECT a.id_sede, count(*) AS transferencias_salientes
    FROM   ext_inventarios.transferencias t
    JOIN   ext_catalogo.almacenes a ON a.id_almacen = t.id_almacen_origen
    GROUP  BY a.id_sede
),
ent AS (
    SELECT a.id_sede, count(*) AS transferencias_entrantes
    FROM   ext_inventarios.transferencias t
    JOIN   ext_catalogo.almacenes a ON a.id_almacen = t.id_almacen_destino
    GROUP  BY a.id_sede
)
SELECT s.id_sede,
       s.nombre                                        AS sede,
       s.tipo_sede,
       COALESCE(inv.productos_activos, 0)              AS productos_activos,
       COALESCE(inv.unidades_en_inventario, 0)         AS unidades_en_inventario,
       COALESCE(ven.pedidos, 0)                        AS pedidos,
       COALESCE(ven.ventas, 0)                         AS ventas,
       COALESCE(ven.pedidos_pendientes, 0)             AS pedidos_pendientes,
       COALESCE(ven.valor_pedidos_pendientes, 0)       AS valor_pedidos_pendientes,
       COALESCE(com.ordenes_compra, 0)                 AS ordenes_compra,
       COALESCE(com.valor_compras, 0)                  AS valor_compras,
       COALESCE(sal.transferencias_salientes, 0)       AS transferencias_salientes,
       COALESCE(ent.transferencias_entrantes, 0)       AS transferencias_entrantes,
       'catalogo (sedes, productos, almacenes) + inventarios (4 fragmentos, transferencias) + ventas (4 fragmentos) + compras' AS procedencia
FROM   ext_catalogo.sedes s
LEFT   JOIN inv ON inv.id_sede = s.id_sede
LEFT   JOIN ven ON ven.id_sede = s.id_sede
LEFT   JOIN com ON com.id_sede = s.id_sede
LEFT   JOIN sal ON sal.id_sede = s.id_sede
LEFT   JOIN ent ON ent.id_sede = s.id_sede;

-- ---------------------------------------------------------------------
-- Comentarios: responsable lógico y procedencia de cada vista
-- ---------------------------------------------------------------------
COMMENT ON SCHEMA reportes IS 'Microservicio Reportes Corporativos: solo vistas de lectura sobre los demás servicios (ext_*).';
COMMENT ON VIEW reportes.parametros_reporte IS 'Fecha de corte y umbrales de los reportes (única fila).';
COMMENT ON VIEW reportes.vista_inventario_por_sede IS 'Consolidada. Procedencia: inventarios (4 fragmentos por sede) + catalogo (sedes, almacenes, productos, categorias).';
COMMENT ON VIEW reportes.vista_alertas_reabastecimiento IS 'Consolidada. Procedencia: inventarios.vista_stock_critico_local (4 fragmentos) + catalogo. Excluye descontinuados y almacén de devoluciones.';
COMMENT ON VIEW reportes.vista_productos_sin_inventario IS 'Consolidada. Procedencia: catalogo (sedes, productos) contrastado con inventarios (4 fragmentos).';
COMMENT ON VIEW reportes.vista_ventas_mensuales_por_sede IS 'Consolidada. Procedencia: ventas.vista_pedidos_consolidado (4 fragmentos) + catalogo.sedes. Usa LAG().';
COMMENT ON VIEW reportes.vista_pedidos_pendientes IS 'Consolidada. Procedencia: ventas (4 fragmentos de pedidos) + catalogo (sedes, clientes) + identidad (empleados).';
COMMENT ON VIEW reportes.vista_saldos_pendientes IS 'Consolidada. Procedencia: ventas.vista_saldos_pedidos_local (pedidos y pagos, 4 fragmentos) + catalogo. Pago confirmado = FINAL.';
COMMENT ON VIEW reportes.vista_compras_pendientes IS 'Consolidada. Procedencia: compras.vista_avance_recepcion_local + catalogo (proveedores, almacenes, sedes, productos).';
COMMENT ON VIEW reportes.vista_transferencias_en_transito IS 'Consolidada. Procedencia: inventarios.vista_transferencias_en_transito_local + catalogo (almacenes, sedes, productos).';
COMMENT ON VIEW reportes.vista_devoluciones_por_producto IS 'Consolidada. Procedencia: ventas (detalle de pedidos y de devoluciones, 4 fragmentos) + catalogo (productos, categorias).';
COMMENT ON VIEW reportes.vista_reporte_corporativo IS 'Consolidada. Una fila por sede; CTE por indicador para no duplicar conteos. Procedencia: catalogo + inventarios + ventas + compras.';
