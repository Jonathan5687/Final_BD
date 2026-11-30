-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - VISTAS DE USO LOCAL
-- Script 12a: Vistas del microservicio INVENTARIOS Y TRANSFERENCIAS
--   Proyecto Neon : bd-inventarios          Esquema : inventarios
--   Ejecutar en   : la base de datos del proyecto bd-inventarios (después de 03 y 10)
--
-- Son vistas de USO LOCAL: solo usan datos de este servicio, por eso devuelven
-- identificadores (id_producto, id_almacen...) y no nombres: los nombres viven en
-- Catálogo y Terceros. El servicio Reportes las consume por postgres_fdw y les
-- agrega los nombres (ver 13_vistas_reportes.sql). Así el cálculo se hace en el
-- servicio dueño del dato y por la red solo viaja el resultado.
-- =====================================================================

DROP VIEW IF EXISTS inventarios.vista_stock_critico_local;
DROP VIEW IF EXISTS inventarios.vista_transferencias_en_transito_local;

-- ---------------------------------------------------------------------
-- Existencia en cero o por debajo del stock mínimo (reúne los 4 fragmentos)
--   faltante = unidades que hacen falta para llegar al mínimo
--   Incluye todos los almacenes; el filtro por tipo de almacén y por estado
--   del producto se aplica en Reportes, que sí conoce el catálogo.
-- ---------------------------------------------------------------------
CREATE VIEW inventarios.vista_stock_critico_local AS
SELECT i.id_sede,
       i.id_almacen,
       i.id_producto,
       i.existencia_actual,
       i.stock_minimo,
       i.stock_minimo - i.existencia_actual AS faltante,
       CASE WHEN i.existencia_actual = 0 THEN 'SIN_EXISTENCIA' ELSE 'BAJO_MINIMO' END AS nivel_alerta,
       i.fecha_actualizacion,
       i.fragmento
FROM   inventarios.vista_inventarios_consolidado i
WHERE  i.existencia_actual = 0
   OR  i.existencia_actual < i.stock_minimo;

-- ---------------------------------------------------------------------
-- Traslados despachados y aún no recibidos, una fila por producto.
--   (equivale a estado = 'EN_TRANSITO' por el CHECK ck_transf_estado_fechas)
--   Los días transcurridos se calculan en Reportes con la fecha de corte.
-- ---------------------------------------------------------------------
CREATE VIEW inventarios.vista_transferencias_en_transito_local AS
SELECT t.id_transferencia,
       t.id_almacen_origen,
       t.id_almacen_destino,
       t.fecha_solicitud,
       t.fecha_despacho,
       d.id_producto,
       d.cantidad_enviada
FROM   inventarios.transferencias t
JOIN   inventarios.detalle_transferencia d ON d.id_transferencia = t.id_transferencia
WHERE  t.fecha_despacho IS NOT NULL
  AND  t.fecha_recepcion IS NULL;

COMMENT ON VIEW inventarios.vista_stock_critico_local IS
  'Uso local. Existencia = 0 o < stock mínimo, 4 fragmentos de inventarios. Solo ids; Reportes agrega nombres.';
COMMENT ON VIEW inventarios.vista_transferencias_en_transito_local IS
  'Uso local. Transferencias despachadas y no recibidas, una fila por producto. Solo ids.';

-- Permiso de lectura para el servicio Reportes (el rol reportes_ro viene del script 03)
GRANT SELECT ON inventarios.vista_stock_critico_local,
                inventarios.vista_transferencias_en_transito_local TO reportes_ro;
