-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - VISTAS DE USO LOCAL
-- Script 12b: Vistas del microservicio VENTAS Y PAGOS
--   Proyecto Neon : bd-ventas               Esquema : ventas
--   Ejecutar en   : la base de datos del proyecto bd-ventas (después de 04 y 11)
--
-- Vista de USO LOCAL: solo usa datos de Ventas y devuelve ids (id_cliente,
-- id_empleado, id_sede...). Reportes la consume por postgres_fdw y le agrega
-- el nombre del cliente y de la sede (ver 13_vistas_reportes.sql).
-- =====================================================================

DROP VIEW IF EXISTS ventas.vista_saldos_pedidos_local;

-- ---------------------------------------------------------------------
-- Estado de pago de cada pedido (reúne los 4 fragmentos de pedidos y de pagos)
--
-- Definición acordada de "pago confirmado": solo los pagos en estado FINAL.
--   pagos_confirmados          = suma de pagos FINAL
--   abonos_parciales           = suma de pagos PARCIAL (no se consideran confirmados)
--   saldo_por_pagar            = total_registrado - pagos_confirmados   (definición acordada)
--   saldo_considerando_abonos  = total_registrado - (confirmados + abonos)  (informativo)
-- Un pedido pagado en cuotas (PARCIAL + FINAL) tiene saldo_por_pagar > 0 pero
-- saldo_considerando_abonos = 0; la diferencia entre ambas columnas lo hace visible.
-- ---------------------------------------------------------------------
CREATE VIEW ventas.vista_saldos_pedidos_local AS
WITH pagos AS (
    SELECT id_pedido,
           sum(valor) FILTER (WHERE estado = 'FINAL')   AS pagos_confirmados,
           sum(valor) FILTER (WHERE estado = 'PARCIAL') AS abonos_parciales,
           count(*)                                     AS num_pagos,
           max(fecha_pago)                              AS fecha_ultimo_pago
    FROM   ventas.vista_pagos_consolidado
    GROUP  BY id_pedido
)
SELECT p.id_pedido,
       p.id_sede,
       p.fragmento,
       p.id_cliente,
       p.id_empleado,
       p.fecha_pedido,
       p.estado AS estado_pedido,
       p.total_registrado,
       COALESCE(g.pagos_confirmados, 0) AS pagos_confirmados,
       COALESCE(g.abonos_parciales, 0)  AS abonos_parciales,
       p.total_registrado - COALESCE(g.pagos_confirmados, 0) AS saldo_por_pagar,
       p.total_registrado - COALESCE(g.pagos_confirmados, 0) - COALESCE(g.abonos_parciales, 0) AS saldo_considerando_abonos,
       COALESCE(g.num_pagos, 0) AS num_pagos,
       g.fecha_ultimo_pago
FROM   ventas.vista_pedidos_consolidado p
LEFT   JOIN pagos g ON g.id_pedido = p.id_pedido;

COMMENT ON VIEW ventas.vista_saldos_pedidos_local IS
  'Uso local. Pagos confirmados (solo FINAL) y saldo por pedido, 4 fragmentos de ventas. Solo ids; Reportes agrega nombres.';

-- Permiso de lectura para el servicio Reportes (el rol reportes_ro viene del script 04)
GRANT SELECT ON ventas.vista_saldos_pedidos_local TO reportes_ro;
