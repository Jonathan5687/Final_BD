-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - Universidad Distrital Francisco José de Caldas
-- MICROSERVICIO 6: REPORTES CORPORATIVOS  -  LAS 20 CONSULTAS
--   Ejecutar en : bd-reportes, DESPUÉS de 07_dblink_fuentes.sql
--
-- Todas las lecturas a otros servicios pasan por dblink (vistas del esquema `dbl`).
--
-- Convenciones y supuestos (valen para todas las consultas):
--   * Venta confirmada   = pedido en estado EN_CAMINO o ENTREGADO. ESPERA es un
--                          pedido en standby por falta de existencias.
--   * Pedido pendiente   = pedido que aún no está ENTREGADO (ESPERA o EN_CAMINO).
--   * Pagos acumulados   = suma de todos los pagos registrados al pedido; el
--                          diccionario solo distingue FINAL / PARCIAL, ambos
--                          son dinero recibido.
--   * Valorización       = existencia x costo de referencia promedio de los
--                          proveedores del producto (si no tiene, precio_lista).
--   * Parámetros         = CTE `params` al inicio de cada consulta; cámbielos allí.
--   * Sedes              = 1 Norte | 2 Sur | 3 Centro | 4 Distribución | 5 Administrativa
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Inventario por producto y sede, con valorización estimada
-- ---------------------------------------------------------------------
SELECT p.sku,
       p.nombre                                  AS producto,
       p.categoria,
       s.nombre                                  AS sede,
       a.nombre                                  AS almacen,
       i.existencia_actual                       AS existencia,
       i.stock_minimo,
       round(COALESCE(p.costo_referencia_prom, p.precio_lista), 2)              AS costo_unitario_estimado,
       round(i.existencia_actual * COALESCE(p.costo_referencia_prom, p.precio_lista), 2) AS valorizacion_estimada
FROM dbl.inventarios i
JOIN dbl.productos   p ON p.id_producto = i.id_producto
JOIN dbl.almacenes   a ON a.id_almacen  = i.id_almacen
JOIN dbl.sedes       s ON s.id_sede     = i.id_sede
ORDER BY p.categoria, p.nombre, s.nombre, a.nombre;


-- ---------------------------------------------------------------------
-- 2. Alertas de reabastecimiento: existencia = 0 o < stock mínimo,
--    ordenadas por nivel de faltante
-- ---------------------------------------------------------------------
SELECT s.nombre                                   AS sede,
       a.nombre                                   AS almacen,
       p.sku,
       p.nombre                                   AS producto,
       i.existencia_actual                        AS existencia,
       i.stock_minimo,
       GREATEST(i.stock_minimo - i.existencia_actual, 0)                       AS faltante,
       round(100.0 * i.existencia_actual / NULLIF(i.stock_minimo, 0), 1)       AS pct_cobertura,
       CASE WHEN i.existencia_actual = 0                          THEN 'AGOTADO'
            WHEN i.existencia_actual < 0.5 * i.stock_minimo       THEN 'CRITICO'
            ELSE 'BAJO' END                       AS nivel_alerta
FROM dbl.inventarios i
JOIN dbl.productos p ON p.id_producto = i.id_producto
JOIN dbl.almacenes a ON a.id_almacen  = i.id_almacen
JOIN dbl.sedes     s ON s.id_sede     = i.id_sede
WHERE i.existencia_actual = 0
   OR i.existencia_actual < i.stock_minimo
ORDER BY faltante DESC, pct_cobertura NULLS FIRST, s.nombre, p.nombre;


-- ---------------------------------------------------------------------
-- 3. Productos activos sin registro de inventario en una o más sedes
--    (se evalúan las sedes activas que manejan inventario: no administrativas)
-- ---------------------------------------------------------------------
WITH sedes_inv AS (
    SELECT id_sede, nombre FROM dbl.sedes
    WHERE estado = 'ACTIVA' AND tipo_sede <> 'ADMINISTRATIVA'
),
faltantes AS (
    SELECT p.id_producto, p.sku, p.nombre AS producto, p.categoria,
           s.id_sede, s.nombre AS sede
    FROM dbl.productos p
    CROSS JOIN sedes_inv s
    WHERE p.estado = 'ACTIVO'
      AND NOT EXISTS (SELECT 1 FROM dbl.inventarios i
                      WHERE i.id_producto = p.id_producto AND i.id_sede = s.id_sede)
)
SELECT sku, producto, categoria,
       count(*)                          AS sedes_sin_registro,
       string_agg(sede, ', ' ORDER BY sede) AS sedes_donde_falta
FROM faltantes
GROUP BY id_producto, sku, producto, categoria
ORDER BY sedes_sin_registro DESC, producto;


-- ---------------------------------------------------------------------
-- 4. Los 5 productos más vendidos de cada sede y periodo (mes)
--    DENSE_RANK por unidades: los empates comparten puesto y pueden dar >5 filas
-- ---------------------------------------------------------------------
WITH ventas AS (
    SELECT p.id_sede,
           date_trunc('month', p.fecha_pedido)::date  AS periodo,
           d.id_producto,
           sum(d.cantidad)                            AS unidades,
           sum(d.cantidad * d.precio_unitario)        AS importe
    FROM dbl.pedidos p
    JOIN dbl.detalle_pedido d ON d.id_pedido = p.id_pedido
    WHERE p.estado IN ('EN_CAMINO', 'ENTREGADO')
    GROUP BY p.id_sede, date_trunc('month', p.fecha_pedido), d.id_producto
),
ranking AS (
    SELECT v.*,
           DENSE_RANK() OVER (PARTITION BY v.id_sede, v.periodo
                              ORDER BY v.unidades DESC) AS puesto
    FROM ventas v
)
SELECT s.nombre AS sede, r.periodo, r.puesto, pr.sku, pr.nombre AS producto,
       r.unidades, round(r.importe, 2) AS importe
FROM ranking r
JOIN dbl.sedes     s  ON s.id_sede      = r.id_sede
JOIN dbl.productos pr ON pr.id_producto = r.id_producto
WHERE r.puesto <= 5
ORDER BY s.nombre, r.periodo, r.puesto, pr.nombre;


-- ---------------------------------------------------------------------
-- 5. Ventas mensuales por sede y variación frente al mes anterior (LAG)
-- ---------------------------------------------------------------------
WITH mensual AS (
    SELECT id_sede,
           date_trunc('month', fecha_pedido)::date AS mes,
           count(*)                                AS pedidos,
           sum(total_registrado)                   AS vendido
    FROM dbl.pedidos
    WHERE estado IN ('EN_CAMINO', 'ENTREGADO')
    GROUP BY id_sede, date_trunc('month', fecha_pedido)
)
SELECT s.nombre AS sede, m.mes, m.pedidos, m.vendido,
       LAG(m.vendido) OVER w                                        AS mes_anterior,
       m.vendido - LAG(m.vendido) OVER w                            AS variacion,
       round(100.0 * (m.vendido - LAG(m.vendido) OVER w)
                   / NULLIF(LAG(m.vendido) OVER w, 0), 2)           AS variacion_pct
FROM mensual m
JOIN dbl.sedes s ON s.id_sede = m.id_sede
WINDOW w AS (PARTITION BY m.id_sede ORDER BY m.mes)
ORDER BY s.nombre, m.mes;


-- ---------------------------------------------------------------------
-- 6. Clientes con compras en al menos dos sedes
-- ---------------------------------------------------------------------
SELECT c.id_cliente, c.nombre_completo, c.num_documento,
       count(DISTINCT p.id_sede)                      AS sedes_visitadas,
       string_agg(DISTINCT s.nombre, ', ' ORDER BY s.nombre) AS sedes,
       count(*)                                       AS pedidos,
       sum(p.total_registrado)                        AS total_comprado
FROM dbl.pedidos p
JOIN dbl.clientes c ON c.id_cliente = p.id_cliente
JOIN dbl.sedes    s ON s.id_sede    = p.id_sede
WHERE p.estado IN ('EN_CAMINO', 'ENTREGADO')
GROUP BY c.id_cliente, c.nombre_completo, c.num_documento
HAVING count(DISTINCT p.id_sede) >= 2
ORDER BY sedes_visitadas DESC, total_comprado DESC;


-- ---------------------------------------------------------------------
-- 7. Pedidos con pagos pendientes: total, pagado acumulado y saldo
-- ---------------------------------------------------------------------
WITH pagado AS (
    SELECT id_pedido, sum(valor) AS pagado, count(*) AS num_pagos, max(fecha_pago) AS ultimo_pago
    FROM dbl.pagos
    GROUP BY id_pedido
)
SELECT p.id_pedido, c.nombre_completo AS cliente, s.nombre AS sede, p.fecha_pedido, p.estado AS estado_pedido,
       p.total_registrado                         AS valor_total,
       COALESCE(g.pagado, 0)                      AS pagos_acumulados,
       COALESCE(g.num_pagos, 0)                   AS num_pagos,
       p.total_registrado - COALESCE(g.pagado, 0) AS saldo_por_pagar
FROM dbl.pedidos p
JOIN dbl.clientes c ON c.id_cliente = p.id_cliente
JOIN dbl.sedes    s ON s.id_sede    = p.id_sede
LEFT JOIN pagado  g ON g.id_pedido  = p.id_pedido
WHERE p.total_registrado - COALESCE(g.pagado, 0) > 0
ORDER BY saldo_por_pagar DESC, p.id_pedido;


-- ---------------------------------------------------------------------
-- 8. Pedidos con tres o más productos distintos: unidades e importe
--    (se contrasta el total registrado con la suma de las líneas)
-- ---------------------------------------------------------------------
SELECT p.id_pedido, s.nombre AS sede, p.fecha_pedido, p.estado,
       count(DISTINCT d.id_producto)              AS productos_distintos,
       sum(d.cantidad)                            AS unidades,
       p.total_registrado                         AS importe_registrado,
       sum(d.cantidad * d.precio_unitario)        AS importe_lineas,
       p.total_registrado - sum(d.cantidad * d.precio_unitario) AS diferencia
FROM dbl.pedidos p
JOIN dbl.detalle_pedido d ON d.id_pedido = p.id_pedido
JOIN dbl.sedes          s ON s.id_sede   = p.id_sede
GROUP BY p.id_pedido, s.nombre, p.fecha_pedido, p.estado, p.total_registrado
HAVING count(DISTINCT d.id_producto) >= 3
ORDER BY productos_distintos DESC, importe_registrado DESC;


-- ---------------------------------------------------------------------
-- 9. Pedidos pendientes con antigüedad superior a un umbral
-- ---------------------------------------------------------------------
WITH params AS (SELECT CURRENT_DATE AS fecha_consulta, 30 AS umbral_dias)
SELECT p.id_pedido, s.nombre AS sede, c.nombre_completo AS cliente, p.fecha_pedido, p.estado,
       (pr.fecha_consulta - p.fecha_pedido) AS dias_antiguedad,
       p.total_registrado
FROM dbl.pedidos p
CROSS JOIN params pr
JOIN dbl.sedes    s ON s.id_sede    = p.id_sede
JOIN dbl.clientes c ON c.id_cliente = p.id_cliente
WHERE p.estado <> 'ENTREGADO'
  AND pr.fecha_consulta - p.fecha_pedido > pr.umbral_dias
ORDER BY dias_antiguedad DESC, p.id_pedido;


-- ---------------------------------------------------------------------
-- 10. Demanda frente al inventario: líneas de pedidos en ESPERA cuya cantidad
--     supera la existencia del producto en el almacén del pedido
--     (ESPERA = esperando existencias; EN_CAMINO ya fue empacado)
-- ---------------------------------------------------------------------
SELECT p.id_pedido, s.nombre AS sede, a.nombre AS almacen, pr.sku, pr.nombre AS producto,
       d.cantidad                                   AS cantidad_pedida,
       COALESCE(i.existencia_actual, 0)             AS existencia_almacen,
       d.cantidad - COALESCE(i.existencia_actual, 0) AS deficit,
       CASE WHEN i.id_producto IS NULL THEN 'SIN REGISTRO DE INVENTARIO' ELSE 'EXISTENCIA INSUFICIENTE' END AS causa,
       sum(d.cantidad) OVER (PARTITION BY p.id_almacen, d.id_producto) AS demanda_total_pendiente_almacen
FROM dbl.pedidos p
JOIN dbl.detalle_pedido d  ON d.id_pedido = p.id_pedido
JOIN dbl.productos pr      ON pr.id_producto = d.id_producto
JOIN dbl.almacenes a       ON a.id_almacen = p.id_almacen
JOIN dbl.sedes s           ON s.id_sede = p.id_sede
LEFT JOIN dbl.inventarios i ON i.id_almacen = p.id_almacen AND i.id_producto = d.id_producto
WHERE p.estado = 'ESPERA'
  AND d.cantidad > COALESCE(i.existencia_actual, 0)
ORDER BY deficit DESC, p.id_pedido;


-- ---------------------------------------------------------------------
-- 11. Cumplimiento de proveedores
--     Orden recibida = tiene su recepción COMPLETA; fecha de entrega = esa fecha.
--     En plazo = entrega <= fecha estimada. Las canceladas no cuentan.
-- ---------------------------------------------------------------------
WITH entrega AS (
    SELECT id_orden_compra, max(fecha_recepcion) AS fecha_entrega
    FROM dbl.recepciones_compra
    WHERE estado = 'COMPLETA'
    GROUP BY id_orden_compra
),
ordenes AS (
    SELECT o.id_proveedor, o.id_orden_compra,
           e.fecha_entrega IS NOT NULL                              AS recibida,
           GREATEST(e.fecha_entrega - o.fecha_estimada, 0)          AS dias_retraso
    FROM dbl.ordenes_compra o
    LEFT JOIN entrega e ON e.id_orden_compra = o.id_orden_compra
    WHERE o.estado <> 'CANCELADA'
)
SELECT pr.razon_social AS proveedor,
       count(*)                                              AS total_ordenes,
       count(*) FILTER (WHERE o.recibida)                    AS ordenes_recibidas,
       count(*) FILTER (WHERE o.recibida AND o.dias_retraso = 0) AS recibidas_en_plazo,
       round(100.0 * count(*) FILTER (WHERE o.recibida AND o.dias_retraso = 0)
                   / NULLIF(count(*) FILTER (WHERE o.recibida), 0), 1) AS pct_cumplimiento,
       round(avg(o.dias_retraso) FILTER (WHERE o.recibida), 2)          AS prom_dias_retraso,
       round(avg(o.dias_retraso) FILTER (WHERE o.recibida AND o.dias_retraso > 0), 2) AS prom_retraso_solo_tardias
FROM ordenes o
JOIN dbl.proveedores pr ON pr.id_proveedor = o.id_proveedor
GROUP BY pr.id_proveedor, pr.razon_social
ORDER BY prom_dias_retraso DESC NULLS LAST, proveedor;


-- ---------------------------------------------------------------------
-- 12. Compras pendientes de recibir: solicitado vs recibido por orden y producto
-- ---------------------------------------------------------------------
WITH recibido AS (
    SELECT r.id_orden_compra, dr.id_producto, sum(dr.cantidad_recibida) AS recibida
    FROM dbl.recepciones_compra r
    JOIN dbl.detalle_recepcion dr ON dr.id_recepcion = r.id_recepcion
    GROUP BY r.id_orden_compra, dr.id_producto
)
SELECT o.id_orden_compra, pv.razon_social AS proveedor, o.estado AS estado_orden,
       o.fecha_orden, o.fecha_estimada,
       pr.sku, pr.nombre AS producto,
       d.cantidad_solicitada,
       COALESCE(rc.recibida, 0)                                   AS cantidad_recibida,
       d.cantidad_solicitada - COALESCE(rc.recibida, 0)           AS cantidad_pendiente,
       round(100.0 * COALESCE(rc.recibida, 0) / d.cantidad_solicitada, 1) AS pct_recibido,
       EXISTS (SELECT 1 FROM dbl.recepciones_compra r
               WHERE r.id_orden_compra = o.id_orden_compra)       AS con_recepcion_parcial
FROM dbl.ordenes_compra o
JOIN dbl.detalle_orden_compra d ON d.id_orden_compra = o.id_orden_compra
JOIN dbl.productos   pr ON pr.id_producto  = d.id_producto
JOIN dbl.proveedores pv ON pv.id_proveedor = o.id_proveedor
LEFT JOIN recibido   rc ON rc.id_orden_compra = o.id_orden_compra AND rc.id_producto = d.id_producto
WHERE o.estado <> 'CANCELADA'
  AND d.cantidad_solicitada > COALESCE(rc.recibida, 0)
ORDER BY o.fecha_estimada, o.id_orden_compra, pr.nombre;


-- ---------------------------------------------------------------------
-- 13. Transferencias en tránsito (despachadas y no recibidas)
-- ---------------------------------------------------------------------
WITH params AS (SELECT CURRENT_DATE AS fecha_consulta)
SELECT t.id_transferencia,
       ao.nombre || ' (' || so.nombre || ')'   AS origen,
       ad.nombre || ' (' || sd.nombre || ')'   AS destino,
       t.fecha_despacho,
       pa.fecha_consulta - t.fecha_despacho    AS dias_transcurridos,
       count(*)                                AS productos,
       sum(dt.cantidad_enviada)                AS unidades,
       string_agg(p.nombre || ' x' || dt.cantidad_enviada, '; ' ORDER BY p.nombre) AS detalle
FROM dbl.transferencias t
CROSS JOIN params pa
JOIN dbl.detalle_transferencia dt ON dt.id_transferencia = t.id_transferencia
JOIN dbl.productos p  ON p.id_producto = dt.id_producto
JOIN dbl.almacenes ao ON ao.id_almacen = t.id_almacen_origen
JOIN dbl.sedes     so ON so.id_sede    = ao.id_sede
JOIN dbl.almacenes ad ON ad.id_almacen = t.id_almacen_destino
JOIN dbl.sedes     sd ON sd.id_sede    = ad.id_sede
WHERE t.fecha_despacho IS NOT NULL
  AND t.fecha_recepcion IS NULL
GROUP BY t.id_transferencia, ao.nombre, so.nombre, ad.nombre, sd.nombre, t.fecha_despacho, pa.fecha_consulta
ORDER BY dias_transcurridos DESC;


-- ---------------------------------------------------------------------
-- 14. Diferencias entre lo enviado y lo recibido, por producto
-- ---------------------------------------------------------------------
SELECT t.id_transferencia, t.fecha_recepcion,
       ao.nombre AS almacen_origen, ad.nombre AS almacen_destino,
       p.sku, p.nombre AS producto,
       dt.cantidad_enviada, dt.cantidad_recibida,
       dt.cantidad_recibida - dt.cantidad_enviada AS diferencia,
       round(100.0 * (dt.cantidad_enviada - dt.cantidad_recibida) / dt.cantidad_enviada, 1) AS pct_perdida
FROM dbl.transferencias t
JOIN dbl.detalle_transferencia dt ON dt.id_transferencia = t.id_transferencia
JOIN dbl.productos p  ON p.id_producto = dt.id_producto
JOIN dbl.almacenes ao ON ao.id_almacen = t.id_almacen_origen
JOIN dbl.almacenes ad ON ad.id_almacen = t.id_almacen_destino
WHERE dt.cantidad_recibida IS NOT NULL
  AND dt.cantidad_recibida <> dt.cantidad_enviada
ORDER BY pct_perdida DESC, t.id_transferencia;


-- ---------------------------------------------------------------------
-- 15. Redistribución: mismo producto con excedente sobre el stock mínimo en una
--     sede y faltante en otra (no se consideran almacenes de devoluciones)
-- ---------------------------------------------------------------------
WITH inv AS (
    SELECT i.id_sede, i.id_almacen, i.id_producto, i.existencia_actual, i.stock_minimo
    FROM dbl.inventarios i
    JOIN dbl.almacenes a ON a.id_almacen = i.id_almacen
    WHERE a.tipo_almacen <> 'DEVOLUCIONES' AND a.estado = 'ACTIVO'
),
excedente AS (
    SELECT *, existencia_actual - stock_minimo AS sobrante FROM inv
    WHERE existencia_actual > stock_minimo
),
faltante AS (
    SELECT *, stock_minimo - existencia_actual AS falta FROM inv
    WHERE existencia_actual < stock_minimo
)
SELECT p.sku, p.nombre AS producto,
       so.nombre AS sede_con_excedente, ao.nombre AS almacen_origen, e.sobrante,
       sd.nombre AS sede_con_faltante,  ad.nombre AS almacen_destino, f.falta,
       LEAST(e.sobrante, f.falta) AS cantidad_sugerida
FROM excedente e
JOIN faltante  f  ON f.id_producto = e.id_producto AND f.id_sede <> e.id_sede
JOIN dbl.productos p ON p.id_producto = e.id_producto
JOIN dbl.sedes     so ON so.id_sede   = e.id_sede
JOIN dbl.sedes     sd ON sd.id_sede   = f.id_sede
JOIN dbl.almacenes ao ON ao.id_almacen = e.id_almacen
JOIN dbl.almacenes ad ON ad.id_almacen = f.id_almacen
ORDER BY cantidad_sugerida DESC, p.nombre, so.nombre, sd.nombre;


-- ---------------------------------------------------------------------
-- 16. Productos de baja rotación: con existencia > 0 y sin ventas confirmadas
--     en los últimos N días
-- ---------------------------------------------------------------------
WITH params AS (SELECT CURRENT_DATE AS fecha_consulta, 90 AS dias),
stock AS (
    SELECT id_producto, sum(existencia_actual) AS existencia_total
    FROM dbl.inventarios
    GROUP BY id_producto
    HAVING sum(existencia_actual) > 0
),
ultima AS (
    SELECT d.id_producto, max(p.fecha_pedido) AS ultima_venta
    FROM dbl.pedidos p
    JOIN dbl.detalle_pedido d ON d.id_pedido = p.id_pedido
    WHERE p.estado IN ('EN_CAMINO', 'ENTREGADO')
    GROUP BY d.id_producto
)
SELECT pr.sku, pr.nombre AS producto, pr.categoria, pr.estado AS estado_producto,
       s.existencia_total,
       round(s.existencia_total * COALESCE(pr.costo_referencia_prom, pr.precio_lista), 2) AS valor_inmovilizado,
       u.ultima_venta,
       COALESCE((pa.fecha_consulta - u.ultima_venta)::text, 'nunca vendido') AS dias_sin_venta
FROM stock s
CROSS JOIN params pa
JOIN dbl.productos pr ON pr.id_producto = s.id_producto
LEFT JOIN ultima u    ON u.id_producto  = s.id_producto
WHERE u.ultima_venta IS NULL
   OR u.ultima_venta < pa.fecha_consulta - pa.dias
ORDER BY valor_inmovilizado DESC;


-- ---------------------------------------------------------------------
-- 17. Devoluciones por producto y categoría en un periodo
--     Vendidas = ventas confirmadas del periodo; devueltas = devoluciones
--     solicitadas en el periodo que no fueron RECHAZADAS.
--     ROLLUP agrega un subtotal por categoría y el total general.
-- ---------------------------------------------------------------------
WITH params AS (SELECT CURRENT_DATE - 180 AS desde, CURRENT_DATE AS hasta),
vendido AS (
    SELECT d.id_producto, sum(d.cantidad) AS vendidas
    FROM dbl.pedidos p
    JOIN dbl.detalle_pedido d ON d.id_pedido = p.id_pedido
    CROSS JOIN params pa
    WHERE p.estado IN ('EN_CAMINO', 'ENTREGADO')
      AND p.fecha_pedido BETWEEN pa.desde AND pa.hasta
    GROUP BY d.id_producto
),
devuelto AS (
    SELECT dd.id_producto, sum(dd.cantidad) AS devueltas
    FROM dbl.devoluciones v
    JOIN dbl.detalle_devolucion dd ON dd.id_devolucion = v.id_devolucion
    CROSS JOIN params pa
    WHERE v.estado <> 'RECHAZADO'
      AND v.fecha_solicitud BETWEEN pa.desde AND pa.hasta
    GROUP BY dd.id_producto
),
base AS (
    SELECT p.categoria, p.nombre AS producto, vt.vendidas, COALESCE(dv.devueltas, 0) AS devueltas
    FROM vendido vt
    JOIN dbl.productos p ON p.id_producto = vt.id_producto
    LEFT JOIN devuelto dv ON dv.id_producto = vt.id_producto
)
SELECT COALESCE(categoria, 'TOTAL GENERAL')                       AS categoria,
       CASE WHEN GROUPING(producto) = 1 THEN '-- subtotal --' ELSE producto END AS producto,
       sum(vendidas)                                              AS cantidad_vendida,
       sum(devueltas)                                             AS cantidad_devuelta,
       round(100.0 * sum(devueltas) / NULLIF(sum(vendidas), 0), 2) AS pct_devolucion
FROM base
GROUP BY ROLLUP (categoria, producto)
ORDER BY GROUPING(categoria), categoria, GROUPING(producto),
         round(100.0 * sum(devueltas) / NULLIF(sum(vendidas), 0), 2) DESC NULLS LAST, producto;


-- ---------------------------------------------------------------------
-- 18. Comparación de surtido entre dos sedes con EXCEPT / INTERSECT
--     "Existe en la sede" = tiene existencia > 0 en algún almacén de la sede.
--     Cambie sede_a / sede_b en params (1 Norte, 2 Sur, 3 Centro, 4 Distribución).
-- ---------------------------------------------------------------------
WITH params AS (SELECT 1 AS sede_a, 3 AS sede_b),
surtido AS (
    SELECT id_sede, id_producto
    FROM dbl.inventarios
    WHERE existencia_actual > 0
    GROUP BY id_sede, id_producto
),
comparacion AS (
    SELECT id_producto, 'SOLO EN SEDE A' AS resultado FROM (
        SELECT id_producto FROM surtido WHERE id_sede = (SELECT sede_a FROM params)
        EXCEPT
        SELECT id_producto FROM surtido WHERE id_sede = (SELECT sede_b FROM params)) x
    UNION ALL
    SELECT id_producto, 'SOLO EN SEDE B' FROM (
        SELECT id_producto FROM surtido WHERE id_sede = (SELECT sede_b FROM params)
        EXCEPT
        SELECT id_producto FROM surtido WHERE id_sede = (SELECT sede_a FROM params)) y
    UNION ALL
    SELECT id_producto, 'COMUN A AMBAS' FROM (
        SELECT id_producto FROM surtido WHERE id_sede = (SELECT sede_a FROM params)
        INTERSECT
        SELECT id_producto FROM surtido WHERE id_sede = (SELECT sede_b FROM params)) z
)
SELECT c.resultado, p.sku, p.nombre AS producto, p.categoria, p.estado
FROM comparacion c
JOIN dbl.productos p ON p.id_producto = c.id_producto
ORDER BY c.resultado, p.categoria, p.nombre;


-- ---------------------------------------------------------------------
-- 19. Clasificación de vendedores por sede (RANK por total vendido)
-- ---------------------------------------------------------------------
WITH por_empleado AS (
    SELECT id_sede, id_empleado, count(*) AS pedidos, sum(total_registrado) AS total_vendido
    FROM dbl.pedidos
    WHERE estado IN ('EN_CAMINO', 'ENTREGADO')
    GROUP BY id_sede, id_empleado
)
SELECT s.nombre AS sede,
       RANK() OVER (PARTITION BY pe.id_sede ORDER BY pe.total_vendido DESC) AS puesto,
       e.nombre_completo AS vendedor, e.cargo,
       pe.pedidos, pe.total_vendido
FROM por_empleado pe
JOIN dbl.sedes     s ON s.id_sede     = pe.id_sede
JOIN dbl.empleados e ON e.id_empleado = pe.id_empleado
ORDER BY s.nombre, puesto;


-- ---------------------------------------------------------------------
-- 20. Consolidado corporativo por sede
--     Cada medida se agrega por separado en su propia CTE (a nivel sede) y
--     recién entonces se unen: así no se multiplican filas entre pedidos,
--     líneas, órdenes y transferencias.
-- ---------------------------------------------------------------------
WITH almacen_sede AS (
    SELECT id_almacen, id_sede FROM dbl.almacenes
),
inventario AS (
    SELECT i.id_sede,
           count(DISTINCT i.id_producto) FILTER (WHERE p.estado = 'ACTIVO') AS productos_activos,
           sum(i.existencia_actual)                                          AS unidades_inventario
    FROM dbl.inventarios i
    JOIN dbl.productos p ON p.id_producto = i.id_producto
    GROUP BY i.id_sede
),
ventas AS (
    SELECT id_sede,
           count(*)          FILTER (WHERE estado IN ('EN_CAMINO', 'ENTREGADO')) AS pedidos_confirmados,
           sum(total_registrado) FILTER (WHERE estado IN ('EN_CAMINO', 'ENTREGADO')) AS ventas,
           count(*)          FILTER (WHERE estado <> 'ENTREGADO')               AS pedidos_pendientes
    FROM dbl.pedidos
    GROUP BY id_sede
),
valor_orden AS (
    SELECT id_orden_compra, sum(cantidad_solicitada * costo_unitario) AS valor
    FROM dbl.detalle_orden_compra
    GROUP BY id_orden_compra
),
compras AS (
    SELECT a.id_sede,
           count(*)                                          AS ordenes_compra,
           count(*) FILTER (WHERE o.estado IN ('PENDIENTE', 'PARCIAL')) AS ordenes_abiertas,
           sum(vo.valor)                                     AS valor_compras
    FROM dbl.ordenes_compra o
    JOIN almacen_sede a ON a.id_almacen = o.id_almacen_destino
    LEFT JOIN valor_orden vo ON vo.id_orden_compra = o.id_orden_compra
    WHERE o.estado <> 'CANCELADA'
    GROUP BY a.id_sede
),
movimientos AS (
    SELECT a.id_sede, 1 AS salida, 0 AS entrada, 0 AS por_recibir
    FROM dbl.transferencias t JOIN almacen_sede a ON a.id_almacen = t.id_almacen_origen
    UNION ALL
    SELECT a.id_sede, 0, 1, (t.fecha_despacho IS NOT NULL AND t.fecha_recepcion IS NULL)::int
    FROM dbl.transferencias t JOIN almacen_sede a ON a.id_almacen = t.id_almacen_destino
),
transf AS (
    SELECT id_sede, sum(salida) AS transferencias_salida, sum(entrada) AS transferencias_entrada,
           sum(por_recibir) AS en_transito_por_recibir
    FROM movimientos
    GROUP BY id_sede
)
SELECT s.id_sede, s.nombre AS sede, s.tipo_sede,
       COALESCE(i.productos_activos, 0)       AS productos_activos,
       COALESCE(i.unidades_inventario, 0)     AS unidades_inventario,
       COALESCE(v.pedidos_confirmados, 0)     AS pedidos_confirmados,
       COALESCE(v.ventas, 0)                  AS ventas,
       COALESCE(v.pedidos_pendientes, 0)      AS pedidos_pendientes,
       COALESCE(c.ordenes_compra, 0)          AS ordenes_compra,
       COALESCE(c.ordenes_abiertas, 0)        AS ordenes_abiertas,
       COALESCE(c.valor_compras, 0)           AS valor_compras,
       COALESCE(t.transferencias_salida, 0)   AS transferencias_salida,
       COALESCE(t.transferencias_entrada, 0)  AS transferencias_entrada,
       COALESCE(t.en_transito_por_recibir, 0) AS en_transito_por_recibir
FROM dbl.sedes s
LEFT JOIN inventario i ON i.id_sede = s.id_sede
LEFT JOIN ventas     v ON v.id_sede = s.id_sede
LEFT JOIN compras    c ON c.id_sede = s.id_sede
LEFT JOIN transf     t ON t.id_sede = s.id_sede
ORDER BY s.id_sede;
