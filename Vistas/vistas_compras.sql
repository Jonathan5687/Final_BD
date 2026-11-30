-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - VISTAS DE USO LOCAL
-- Script 12c: Vistas del microservicio COMPRAS Y ABASTECIMIENTO
--   Proyecto Neon : bd-compras              Esquema : compras
--   Ejecutar en   : la base de datos del proyecto bd-compras (después de 02 y 09)
--
-- Vista de USO LOCAL: solo usa datos de Compras y devuelve ids (id_proveedor,
-- id_producto, id_almacen_destino). Reportes la consume por postgres_fdw y le
-- agrega nombres de proveedor, producto, almacén y sede (ver 13_vistas_reportes.sql).
-- =====================================================================

DROP VIEW IF EXISTS compras.vista_avance_recepcion_local;

-- ---------------------------------------------------------------------
-- Avance de recepción: una fila por orden y producto, con lo solicitado,
-- lo recibido (suma de todas las recepciones de la orden) y lo pendiente.
-- Un producto de la orden que aún no se recibió tiene cantidad_recibida = 0
-- (LEFT JOIN: no desaparece de la vista).
-- ---------------------------------------------------------------------
CREATE VIEW compras.vista_avance_recepcion_local AS
WITH recibido AS (
    SELECT r.id_orden_compra,
           dr.id_producto,
           sum(dr.cantidad_recibida) AS cantidad_recibida,
           count(*)                  AS num_recepciones,
           max(r.fecha_recepcion)    AS fecha_ultima_recepcion
    FROM   compras.recepciones_compra r
    JOIN   compras.detalle_recepcion dr ON dr.id_recepcion = r.id_recepcion
    GROUP  BY r.id_orden_compra, dr.id_producto
)
SELECT o.id_orden_compra,
       o.id_proveedor,
       o.id_almacen_destino,
       o.id_empleado,
       o.fecha_orden,
       o.fecha_estimada,
       o.estado AS estado_orden,
       d.id_producto,
       d.cantidad_solicitada,
       d.costo_unitario,
       COALESCE(x.cantidad_recibida, 0)                         AS cantidad_recibida,
       d.cantidad_solicitada - COALESCE(x.cantidad_recibida, 0) AS cantidad_pendiente,
       COALESCE(x.num_recepciones, 0)                           AS num_recepciones,
       x.fecha_ultima_recepcion
FROM   compras.ordenes_compra o
JOIN   compras.detalle_orden_compra d ON d.id_orden_compra = o.id_orden_compra
LEFT   JOIN recibido x ON x.id_orden_compra = d.id_orden_compra
                      AND x.id_producto     = d.id_producto;

COMMENT ON VIEW compras.vista_avance_recepcion_local IS
  'Uso local. Solicitado vs recibido por orden y producto. Solo ids; Reportes agrega nombres.';

-- Permiso de lectura para el servicio Reportes (el rol reportes_ro viene del script 02)
GRANT SELECT ON compras.vista_avance_recepcion_local TO reportes_ro;
