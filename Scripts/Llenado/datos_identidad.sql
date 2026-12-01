-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - DATOS DE PRUEBA
-- Script 08: Identidad y Accesos
--   Proyecto Neon : bd-identidad      Esquema : identidad
--   Ejecutar DESPUÉS del script de creación correspondiente.
--   Generado por generar_datos.py (semilla 20261115): reproducible.
--   Fecha de corte de las consultas: 2026-11-15 | registros: 2026-07-01 a 2026-11-14
-- ATENCIÓN: los password_hash son MARCADORES de prueba con forma de bcrypt; no corresponden
--   a contraseñas reales. Para autenticación real habría que generar hashes con pgcrypto/bcrypt.
-- Para recargar: TRUNCATE identidad.auditoria_accesos, identidad.usuarios, identidad.empleados RESTART IDENTITY CASCADE;
-- Los ids compartidos entre servicios (FKL) coinciden entre los 5 scripts de datos.
-- Es atómico: si algo falla, no se carga nada (BEGIN/COMMIT).
-- =====================================================================

BEGIN;

-- Empleados (1-3 Norte, 5-7 Sur, 9-11 Centro, 13-14 vendedores mayoristas; el 11 está inactivo)
INSERT INTO identidad.empleados (id_empleado, id_sede, num_documento, nombre_completo, cargo, correo, estado) VALUES
    (1, 1, '50296993', 'Marta Lucía Beltrán', 'Vendedor de mostrador', 'marta.beltran@comercial.example.com', 'ACTIVO'),
    (2, 1, '50984243', 'Jhon Fredy Cárdenas', 'Vendedor de mostrador', 'jhon.cardenas@comercial.example.com', 'ACTIVO'),
    (3, 1, '33752285', 'Paola Andrea Reyes', 'Vendedor de mostrador', 'paola.reyes@comercial.example.com', 'ACTIVO'),
    (4, 1, '38023051', 'Héctor Manuel Sosa', 'Jefe de inventario', 'hector.sosa@comercial.example.com', 'ACTIVO'),
    (5, 2, '19455619', 'Luisa Fernanda Ochoa', 'Vendedor de mostrador', 'luisa.ochoa@comercial.example.com', 'ACTIVO'),
    (6, 2, '60691818', 'Wilson Alberto Peña', 'Vendedor de mostrador', 'wilson.pena@comercial.example.com', 'ACTIVO'),
    (7, 2, '66749518', 'Gloria Estela Mejía', 'Vendedor de mostrador', 'gloria.mejia@comercial.example.com', 'ACTIVO'),
    (8, 2, '62815414', 'Rafael Ernesto Cano', 'Jefe de inventario', 'rafael.cano@comercial.example.com', 'ACTIVO'),
    (9, 3, '35937676', 'Sandra Milena Vega', 'Vendedor de mostrador', 'sandra.vega@comercial.example.com', 'ACTIVO'),
    (10, 3, '55781801', 'Édgar Mauricio Lara', 'Vendedor de mostrador', 'edgar.lara@comercial.example.com', 'ACTIVO'),
    (11, 3, '88072414', 'Yesid Orlando Pulido', 'Vendedor de mostrador', 'yesid.pulido@comercial.example.com', 'INACTIVO'),
    (12, 3, '77656211', 'Claudia Patricia Roa', 'Jefe de inventario', 'claudia.roa@comercial.example.com', 'ACTIVO'),
    (13, 4, '57064807', 'Fabio Nelson Cruz', 'Vendedor mayorista', 'fabio.cruz@comercial.example.com', 'ACTIVO'),
    (14, 4, '63716401', 'Adriana María Solano', 'Vendedor mayorista', 'adriana.solano@comercial.example.com', 'ACTIVO'),
    (15, 4, '54119273', 'Germán Darío Lemus', 'Jefe de bodega', 'german.lemus@comercial.example.com', 'ACTIVO'),
    (16, 4, '96112555', 'Ingrid Johana Trujillo', 'Comprador', 'ingrid.trujillo@comercial.example.com', 'ACTIVO'),
    (17, 4, '35048374', 'Álvaro José Barrera', 'Comprador', 'alvaro.barrera@comercial.example.com', 'ACTIVO'),
    (18, 4, '56327836', 'Beatriz Elena Camargo', 'Gerente general', 'beatriz.camargo@comercial.example.com', 'ACTIVO'),
    (19, 4, '91610679', 'Tomás Eduardo Ibáñez', 'Auditor interno', 'tomas.ibanez@comercial.example.com', 'ACTIVO'),
    (20, 4, '30761433', 'Natalia Carolina Zapata', 'Administrador de sistemas', 'natalia.zapata@comercial.example.com', 'ACTIVO');

-- Usuarios (uno bloqueado, uno inactivo)
INSERT INTO identidad.usuarios (id_usuario, id_empleado, nombre_usuario, password_hash, rol, estado, fecha_creacion) VALUES
    (1, 1, 'mbeltran', '$2b$12$PRUEBAMBELTRAN0123456789abcdefghijklmnopqrstuvwxyzABC', 'VENDEDOR', 'ACTIVO', '2026-06-02'),
    (2, 2, 'jcardenas', '$2b$12$PRUEBAJCARDENAS0123456789abcdefghijklmnopqrstuvwxyzAB', 'VENDEDOR', 'INACTIVO', '2026-06-03'),
    (3, 5, 'lochoa', '$2b$12$PRUEBALOCHOA0123456789abcdefghijklmnopqrstuvwxyzABCDE', 'VENDEDOR', 'ACTIVO', '2026-06-04'),
    (4, 9, 'svega', '$2b$12$PRUEBASVEGA0123456789abcdefghijklmnopqrstuvwxyzABCDEF', 'VENDEDOR', 'BLOQUEADO', '2026-06-05'),
    (5, 13, 'fcruz', '$2b$12$PRUEBAFCRUZ0123456789abcdefghijklmnopqrstuvwxyzABCDEF', 'VENDEDOR', 'ACTIVO', '2026-06-06'),
    (6, 4, 'hsosa', '$2b$12$PRUEBAHSOSA0123456789abcdefghijklmnopqrstuvwxyzABCDEF', 'ALMACENISTA', 'ACTIVO', '2026-06-07'),
    (7, 8, 'rcano', '$2b$12$PRUEBARCANO0123456789abcdefghijklmnopqrstuvwxyzABCDEF', 'ALMACENISTA', 'ACTIVO', '2026-06-08'),
    (8, 12, 'croa', '$2b$12$PRUEBACROA0123456789abcdefghijklmnopqrstuvwxyzABCDEFG', 'ALMACENISTA', 'ACTIVO', '2026-06-09'),
    (9, 15, 'glemus', '$2b$12$PRUEBAGLEMUS0123456789abcdefghijklmnopqrstuvwxyzABCDE', 'ALMACENISTA', 'ACTIVO', '2026-06-10'),
    (10, 16, 'itrujillo', '$2b$12$PRUEBAITRUJILLO0123456789abcdefghijklmnopqrstuvwxyzAB', 'COMPRADOR', 'ACTIVO', '2026-06-11'),
    (11, 17, 'abarrera', '$2b$12$PRUEBAABARRERA0123456789abcdefghijklmnopqrstuvwxyzABC', 'COMPRADOR', 'ACTIVO', '2026-06-12'),
    (12, 18, 'bcamargo', '$2b$12$PRUEBABCAMARGO0123456789abcdefghijklmnopqrstuvwxyzABC', 'GERENCIA', 'ACTIVO', '2026-06-13'),
    (13, 19, 'tibanez', '$2b$12$PRUEBATIBANEZ0123456789abcdefghijklmnopqrstuvwxyzABCD', 'AUDITOR', 'ACTIVO', '2026-06-14'),
    (14, 20, 'nzapata', '$2b$12$PRUEBANZAPATA0123456789abcdefghijklmnopqrstuvwxyzABCD', 'ADMINISTRADOR', 'ACTIVO', '2026-06-15');

-- Auditoría de accesos
INSERT INTO identidad.auditoria_accesos (id_auditoria, id_usuario, fecha_hora, accion, objeto_consultado) VALUES
    (1, 2, '2026-07-01 14:53:28', 'CONSULTA', 'ventas.pedidos_venta'),
    (2, 14, '2026-07-07 10:03:38', 'CONSULTA', 'catalogo.productos'),
    (3, 10, '2026-07-07 11:07:10', 'CONSULTA', 'compras.recepciones_compra'),
    (4, 6, '2026-07-08 14:01:55', 'CONSULTA', 'inventarios.inventarios'),
    (5, 1, '2026-07-10 14:46:23', 'MODIFICACION', 'ventas.pedidos_venta'),
    (6, 2, '2026-07-11 16:54:22', 'INICIO_SESION', 'sistema'),
    (7, 9, '2026-07-17 16:58:52', 'CONSULTA', 'inventarios.transferencias'),
    (8, 11, '2026-07-19 07:07:07', 'CONSULTA', 'compras.ordenes_compra'),
    (9, 2, '2026-07-19 17:51:44', 'MODIFICACION', 'ventas.pedidos_venta'),
    (10, 10, '2026-07-21 17:15:33', 'MODIFICACION', 'compras.ordenes_compra'),
    (11, 9, '2026-07-24 15:40:42', 'MODIFICACION', 'inventarios.transferencias'),
    (12, 8, '2026-07-25 09:41:46', 'INICIO_SESION', 'sistema'),
    (13, 5, '2026-07-30 09:28:53', 'MODIFICACION', 'ventas.detalle_pedido'),
    (14, 8, '2026-07-30 13:04:25', 'INICIO_SESION', 'sistema'),
    (15, 10, '2026-07-30 14:06:02', 'CREACION', 'compras.ordenes_compra'),
    (16, 14, '2026-07-30 15:44:26', 'ELIMINACION', 'catalogo.productos'),
    (17, 10, '2026-08-02 17:16:15', 'CREACION', 'compras.ordenes_compra'),
    (18, 7, '2026-08-03 13:48:45', 'CIERRE_SESION', 'sistema'),
    (19, 1, '2026-08-04 10:44:32', 'CONSULTA', 'ventas.detalle_pedido'),
    (20, 7, '2026-08-04 17:50:56', 'INICIO_SESION', 'sistema'),
    (21, 9, '2026-08-06 15:49:38', 'CONSULTA', 'inventarios.inventarios'),
    (22, 11, '2026-08-11 16:38:56', 'CREACION', 'compras.ordenes_compra'),
    (23, 5, '2026-08-12 11:11:17', 'CONSULTA', 'ventas.pedidos_venta'),
    (24, 4, '2026-08-13 07:36:41', 'CONSULTA', 'ventas.pagos'),
    (25, 11, '2026-08-13 16:44:56', 'CREACION', 'compras.recepciones_compra'),
    (26, 13, '2026-08-16 17:02:21', 'CIERRE_SESION', 'sistema'),
    (27, 4, '2026-08-17 16:47:43', 'INICIO_SESION', 'sistema'),
    (28, 4, '2026-08-27 14:18:52', 'CONSULTA', 'ventas.detalle_pedido'),
    (29, 8, '2026-08-29 09:17:12', 'CONSULTA', 'inventarios.transferencias'),
    (30, 1, '2026-09-01 08:52:19', 'CIERRE_SESION', 'sistema'),
    (31, 7, '2026-09-01 12:14:33', 'CIERRE_SESION', 'sistema'),
    (32, 10, '2026-09-02 09:28:24', 'INICIO_SESION', 'sistema'),
    (33, 2, '2026-09-03 14:49:00', 'CONSULTA', 'ventas.pagos'),
    (34, 8, '2026-09-05 10:27:48', 'CONSULTA', 'inventarios.inventarios'),
    (35, 8, '2026-09-05 17:31:47', 'CONSULTA', 'inventarios.transferencias'),
    (36, 7, '2026-09-07 09:28:06', 'INICIO_SESION', 'sistema'),
    (37, 4, '2026-09-07 15:40:26', 'MODIFICACION', 'ventas.pagos'),
    (38, 5, '2026-09-10 10:08:30', 'MODIFICACION', 'ventas.pedidos_venta'),
    (39, 14, '2026-09-14 15:13:11', 'CONSULTA', 'catalogo.productos'),
    (40, 5, '2026-09-18 17:58:08', 'CONSULTA', 'ventas.pagos');

INSERT INTO identidad.auditoria_accesos (id_auditoria, id_usuario, fecha_hora, accion, objeto_consultado) VALUES
    (41, 8, '2026-09-19 07:32:01', 'MODIFICACION', 'inventarios.inventarios'),
    (42, 1, '2026-09-19 13:28:34', 'CONSULTA', 'ventas.pagos'),
    (43, 11, '2026-09-19 14:04:29', 'CIERRE_SESION', 'sistema'),
    (44, 1, '2026-09-19 15:02:55', 'INICIO_SESION', 'sistema'),
    (45, 2, '2026-09-20 12:01:36', 'CONSULTA', 'ventas.detalle_pedido'),
    (46, 10, '2026-09-26 10:11:13', 'CIERRE_SESION', 'sistema'),
    (47, 1, '2026-09-27 08:14:21', 'CONSULTA', 'ventas.detalle_pedido'),
    (48, 13, '2026-09-27 11:45:51', 'CIERRE_SESION', 'sistema'),
    (49, 7, '2026-09-28 10:49:53', 'INICIO_SESION', 'sistema'),
    (50, 5, '2026-09-29 12:03:09', 'CONSULTA', 'ventas.pagos'),
    (51, 1, '2026-09-29 14:54:06', 'CIERRE_SESION', 'sistema'),
    (52, 10, '2026-09-30 09:20:58', 'CONSULTA', 'compras.ordenes_compra'),
    (53, 10, '2026-10-01 13:04:35', 'CREACION', 'compras.ordenes_compra'),
    (54, 13, '2026-10-02 07:54:45', 'INICIO_SESION', 'sistema'),
    (55, 12, '2026-10-02 09:00:18', 'INICIO_SESION', 'sistema'),
    (56, 9, '2026-10-05 10:07:25', 'CONSULTA', 'inventarios.transferencias'),
    (57, 1, '2026-10-06 15:31:36', 'CONSULTA', 'ventas.pedidos_venta'),
    (58, 12, '2026-10-11 09:48:43', 'CONSULTA', 'reportes.vista_reporte_corporativo'),
    (59, 3, '2026-10-13 15:44:50', 'CONSULTA', 'ventas.pedidos_venta'),
    (60, 4, '2026-10-13 17:15:24', 'INICIO_SESION', 'sistema'),
    (61, 4, '2026-10-17 09:51:34', 'MODIFICACION', 'ventas.detalle_pedido'),
    (62, 7, '2026-10-18 16:23:02', 'CONSULTA', 'inventarios.inventarios'),
    (63, 12, '2026-10-19 07:24:36', 'CONSULTA', 'reportes.vista_reporte_corporativo'),
    (64, 6, '2026-10-22 16:36:54', 'CONSULTA', 'inventarios.inventarios'),
    (65, 9, '2026-10-25 09:48:31', 'CONSULTA', 'inventarios.transferencias'),
    (66, 3, '2026-10-29 13:22:09', 'MODIFICACION', 'ventas.pedidos_venta'),
    (67, 12, '2026-10-31 17:39:32', 'CONSULTA', 'reportes.vista_reporte_corporativo'),
    (68, 1, '2026-11-01 07:26:18', 'MODIFICACION', 'ventas.pagos'),
    (69, 7, '2026-11-02 12:11:36', 'INICIO_SESION', 'sistema'),
    (70, 14, '2026-11-03 16:36:18', 'CONSULTA', 'identidad.usuarios'),
    (71, 5, '2026-11-04 10:45:08', 'INICIO_SESION', 'sistema'),
    (72, 7, '2026-11-05 11:50:23', 'INICIO_SESION', 'sistema'),
    (73, 11, '2026-11-06 14:59:33', 'MODIFICACION', 'compras.ordenes_compra'),
    (74, 12, '2026-11-07 16:14:29', 'INICIO_SESION', 'sistema'),
    (75, 4, '2026-11-09 13:38:52', 'INICIO_SESION', 'sistema'),
    (76, 11, '2026-11-10 09:51:42', 'CONSULTA', 'compras.ordenes_compra'),
    (77, 4, '2026-11-12 16:19:30', 'CONSULTA', 'ventas.pagos'),
    (78, 10, '2026-11-13 09:40:47', 'CREACION', 'compras.ordenes_compra'),
    (79, 6, '2026-11-13 12:00:36', 'CIERRE_SESION', 'sistema'),
    (80, 7, '2026-11-13 14:00:00', 'CONSULTA', 'inventarios.transferencias');

-- Deja las secuencias IDENTITY después del mayor id cargado (para futuros INSERT sin id)
DO $$
DECLARE r record; v bigint;
BEGIN
  FOR r IN SELECT c.table_schema AS s, c.table_name AS t, c.column_name AS col
           FROM information_schema.columns c
           WHERE c.table_schema = 'identidad' AND c.is_identity = 'YES'
  LOOP
    EXECUTE format('SELECT max(%I) FROM %I.%I', r.col, r.s, r.t) INTO v;
    IF v IS NOT NULL THEN
      PERFORM setval(pg_get_serial_sequence(format('%I.%I', r.s, r.t), r.col), v, true);
    END IF;
  END LOOP;
END $$;

COMMIT;
