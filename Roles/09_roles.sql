-- =====================================================================
-- PROYECTO FINAL BASES DE DATOS - Universidad Distrital Francisco José de Caldas
-- ROLES Y PERMISOS DE LA PLATAFORMA (6 roles de negocio)
--
-- Cada microservicio vive en su propia base (un proyecto Neon cada una), y los
-- roles son por servidor. Por eso este archivo tiene 7 secciones:
--
--     [COMUN]            ejecutar en LAS 6 BASES, primero (crea los roles, es idempotente)
--     [BD bd-catalogo]   ejecutar en bd-catalogo      (después de 01)
--     [BD bd-compras]    ejecutar en bd-compras       (después de 02)
--     [BD bd-inventarios]ejecutar en bd-inventarios   (después de 03)
--     [BD bd-ventas]     ejecutar en bd-ventas        (después de 04)
--     [BD bd-identidad]  ejecutar en bd-identidad     (después de 05)
--     [BD bd-reportes]   ejecutar en bd-reportes      (después de 07)
--
-- Ejecutar con el dueño de la base (el rol por defecto de Neon).
--
-- MODELO
--   Roles funcionales (NOLOGIN, son "grupos"; a ellos se asigna a las personas):
--     rol_administrador | rol_gerencia | rol_responsable_inventario
--     rol_responsable_compras | rol_vendedor | rol_auditor
--
--   Roles de autorización por sede (NOLOGIN). Las tablas de inventario y de ventas
--   están fragmentadas por sede, así que "sedes autorizadas" se resuelve dando a
--   cada persona, además de su rol funcional, el rol de cada sede que puede operar:
--     aut_inv_norte | aut_inv_sur | aut_inv_centro | aut_inv_distribucion
--     aut_ventas_norte | aut_ventas_sur | aut_ventas_centro | aut_ventas_distribucion
--
--   Ejemplos (al final de este archivo hay una plantilla de usuarios):
--     vendedora de la Sede Norte      -> rol_vendedor + aut_ventas_norte
--     almacenista de Sur y Centro     -> rol_responsable_inventario + aut_inv_sur + aut_inv_centro
--
--   Funcional                    Qué puede hacer
--   ---------------------------  ---------------------------------------------------------
--   rol_administrador            Crea esquemas y roles (CREATEROLE), administra permisos
--                                (WITH GRANT OPTION) y consulta todo, incluidos reportes.
--   rol_gerencia                 Solo SELECT: consolidados, vistas por sede y reportes.
--   rol_responsable_inventario   SELECT/INSERT/UPDATE en transferencias y, por sede
--                                autorizada, en su fragmento de inventario. Lee catálogo.
--   rol_responsable_compras      SELECT/INSERT/UPDATE en órdenes y recepciones de compra.
--                                Lee proveedores y productos del catálogo.
--   rol_vendedor                 SELECT/INSERT en pedidos, detalle y pagos de SU sede
--                                (fragmento aut_ventas_*). Sin acceso a otros servicios.
--   rol_auditor                  Solo SELECT en todo, y en usuarios sin password_hash.
--
-- Nadie recibe DELETE salvo el administrador: los registros se anulan por estado.
-- Limitación conocida: transferencias no está fragmentada y el mapa almacén->sede
-- vive en otro servicio, por lo que su autorización es por rol, no por sede.
-- =====================================================================


-- >>> [COMUN] -- ejecutar en cada base ---------------------------------
DO $$
DECLARE r text;
BEGIN
    FOREACH r IN ARRAY ARRAY[
        'rol_gerencia', 'rol_responsable_inventario', 'rol_responsable_compras',
        'rol_vendedor', 'rol_auditor',
        'aut_inv_norte', 'aut_inv_sur', 'aut_inv_centro', 'aut_inv_distribucion',
        'aut_ventas_norte', 'aut_ventas_sur', 'aut_ventas_centro', 'aut_ventas_distribucion']
    LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', r);
        END IF;
    END LOOP;
    -- El administrador es el único con CREATEROLE: crea usuarios y administra permisos
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rol_administrador') THEN
        CREATE ROLE rol_administrador NOLOGIN CREATEROLE;
    END IF;

    -- Conexión a la base actual; solo el administrador puede crear esquemas
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO rol_administrador, rol_gerencia, rol_responsable_inventario, '
                   'rol_responsable_compras, rol_vendedor, rol_auditor', current_database());
    EXECUTE format('GRANT CREATE ON DATABASE %I TO rol_administrador', current_database());
END
$$;


-- >>> [BD bd-catalogo] -------------------------------------------------
-- Solo lectura para todos salvo el administrador. El vendedor no recibe nada:
-- no gestiona tablas de otros servicios.
GRANT USAGE ON SCHEMA catalogo TO rol_administrador, rol_gerencia, rol_auditor,
                                  rol_responsable_inventario, rol_responsable_compras;

GRANT ALL ON SCHEMA catalogo                  TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL TABLES    IN SCHEMA catalogo TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL SEQUENCES IN SCHEMA catalogo TO rol_administrador WITH GRANT OPTION;
ALTER DEFAULT PRIVILEGES IN SCHEMA catalogo GRANT ALL ON TABLES    TO rol_administrador;
ALTER DEFAULT PRIVILEGES IN SCHEMA catalogo GRANT ALL ON SEQUENCES TO rol_administrador;

GRANT SELECT ON ALL TABLES IN SCHEMA catalogo TO rol_gerencia, rol_auditor;

GRANT SELECT ON catalogo.sedes, catalogo.almacenes, catalogo.categorias, catalogo.productos
      TO rol_responsable_inventario;
GRANT SELECT ON catalogo.sedes, catalogo.almacenes, catalogo.categorias, catalogo.productos,
                catalogo.proveedores, catalogo.producto_proveedor
      TO rol_responsable_compras;


-- >>> [BD bd-compras] --------------------------------------------------
GRANT USAGE ON SCHEMA compras TO rol_administrador, rol_gerencia, rol_auditor, rol_responsable_compras;

GRANT ALL ON SCHEMA compras                  TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL TABLES    IN SCHEMA compras TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL SEQUENCES IN SCHEMA compras TO rol_administrador WITH GRANT OPTION;
ALTER DEFAULT PRIVILEGES IN SCHEMA compras GRANT ALL ON TABLES    TO rol_administrador;
ALTER DEFAULT PRIVILEGES IN SCHEMA compras GRANT ALL ON SEQUENCES TO rol_administrador;

GRANT SELECT ON ALL TABLES IN SCHEMA compras TO rol_gerencia, rol_auditor;

-- Gestiona órdenes y recepciones (sin DELETE: una orden se anula con estado CANCELADA)
GRANT SELECT, INSERT, UPDATE ON compras.ordenes_compra, compras.detalle_orden_compra,
                                compras.recepciones_compra, compras.detalle_recepcion
      TO rol_responsable_compras;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA compras TO rol_responsable_compras;


-- >>> [BD bd-inventarios] ----------------------------------------------
GRANT USAGE ON SCHEMA inventarios TO rol_administrador, rol_gerencia, rol_auditor, rol_responsable_inventario,
    aut_inv_norte, aut_inv_sur, aut_inv_centro, aut_inv_distribucion;

GRANT ALL ON SCHEMA inventarios                  TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL TABLES    IN SCHEMA inventarios TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL SEQUENCES IN SCHEMA inventarios TO rol_administrador WITH GRANT OPTION;
ALTER DEFAULT PRIVILEGES IN SCHEMA inventarios GRANT ALL ON TABLES    TO rol_administrador;
ALTER DEFAULT PRIVILEGES IN SCHEMA inventarios GRANT ALL ON SEQUENCES TO rol_administrador;

-- Gerencia y auditor: todo el inventario (incluye la vista consolidada), solo lectura
GRANT SELECT ON ALL TABLES IN SCHEMA inventarios TO rol_gerencia, rol_auditor;

-- Responsable de inventario: transferencias (compartidas) ...
GRANT SELECT, INSERT, UPDATE ON inventarios.transferencias, inventarios.detalle_transferencia
      TO rol_responsable_inventario;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA inventarios TO rol_responsable_inventario;

-- ... e inventario únicamente de las sedes autorizadas (un rol por fragmento)
GRANT SELECT, INSERT, UPDATE ON inventarios.sede_norte_inventarios        TO aut_inv_norte;
GRANT SELECT, INSERT, UPDATE ON inventarios.sede_sur_inventarios          TO aut_inv_sur;
GRANT SELECT, INSERT, UPDATE ON inventarios.sede_centro_inventarios       TO aut_inv_centro;
GRANT SELECT, INSERT, UPDATE ON inventarios.sede_distribucion_inventarios TO aut_inv_distribucion;


-- >>> [BD bd-ventas] ---------------------------------------------------
GRANT USAGE ON SCHEMA ventas TO rol_administrador, rol_gerencia, rol_auditor, rol_vendedor,
    aut_ventas_norte, aut_ventas_sur, aut_ventas_centro, aut_ventas_distribucion;

GRANT ALL ON SCHEMA ventas                  TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL TABLES    IN SCHEMA ventas TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL SEQUENCES IN SCHEMA ventas TO rol_administrador WITH GRANT OPTION;
ALTER DEFAULT PRIVILEGES IN SCHEMA ventas GRANT ALL ON TABLES    TO rol_administrador;
ALTER DEFAULT PRIVILEGES IN SCHEMA ventas GRANT ALL ON SEQUENCES TO rol_administrador;

-- Gerencia y auditor: los 4 fragmentos y las vistas consolidadas, solo lectura
GRANT SELECT ON ALL TABLES IN SCHEMA ventas TO rol_gerencia, rol_auditor;

-- Vendedor: registra y consulta pedidos, detalle y pagos de SU sede (fragmento autorizado)
GRANT SELECT, INSERT ON ventas.sede_norte_pedidos_venta, ventas.sede_norte_detalle_pedido, ventas.sede_norte_pagos
      TO aut_ventas_norte;
GRANT SELECT, INSERT ON ventas.sede_sur_pedidos_venta, ventas.sede_sur_detalle_pedido, ventas.sede_sur_pagos
      TO aut_ventas_sur;
GRANT SELECT, INSERT ON ventas.sede_centro_pedidos_venta, ventas.sede_centro_detalle_pedido, ventas.sede_centro_pagos
      TO aut_ventas_centro;
GRANT SELECT, INSERT ON ventas.sede_distribucion_pedidos_venta, ventas.sede_distribucion_detalle_pedido, ventas.sede_distribucion_pagos
      TO aut_ventas_distribucion;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA ventas
      TO aut_ventas_norte, aut_ventas_sur, aut_ventas_centro, aut_ventas_distribucion;


-- >>> [BD bd-identidad] ------------------------------------------------
GRANT USAGE ON SCHEMA identidad TO rol_administrador, rol_gerencia, rol_auditor;

GRANT ALL ON SCHEMA identidad                  TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL TABLES    IN SCHEMA identidad TO rol_administrador WITH GRANT OPTION;
GRANT ALL ON ALL SEQUENCES IN SCHEMA identidad TO rol_administrador WITH GRANT OPTION;
ALTER DEFAULT PRIVILEGES IN SCHEMA identidad GRANT ALL ON TABLES    TO rol_administrador;
ALTER DEFAULT PRIVILEGES IN SCHEMA identidad GRANT ALL ON SEQUENCES TO rol_administrador;

-- Gerencia: nombres y sedes de empleados (para leer resultados por vendedor)
GRANT SELECT ON identidad.empleados TO rol_gerencia;

-- Auditor: empleados, bitácora y usuarios SIN password_hash
GRANT SELECT ON identidad.empleados, identidad.auditoria_accesos TO rol_auditor;
GRANT SELECT (id_usuario, id_empleado, nombre_usuario, rol, estado, fecha_creacion)
      ON identidad.usuarios TO rol_auditor;


-- >>> [BD bd-reportes] -------------------------------------------------
-- dblink() se ejecuta con los privilegios de quien consulta (no del dueño de la
-- vista), así que cada rol de reportes necesita EXECUTE sobre dblink(text,text) y
-- USAGE sobre los servidores dbl_*. Se retira EXECUTE a PUBLIC para que los demás
-- roles (vendedor, compras, inventario) no puedan usarlo.
-- Alcance real: toda conexión remota entra como reportes_ro, que es de solo
-- lectura y no ve identidad.usuarios; dblink_exec / dblink_connect_u quedan solo
-- para el administrador.
DO $$
DECLARE f regprocedure;
BEGIN
    FOR f IN SELECT p.oid::regprocedure FROM pg_proc p
             JOIN pg_depend d ON d.objid = p.oid AND d.deptype = 'e'
             JOIN pg_extension e ON e.oid = d.refobjid AND e.extname = 'dblink'
    LOOP
        EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC', f);
    END LOOP;
END
$$;
GRANT EXECUTE ON FUNCTION dblink(text, text) TO rol_administrador, rol_gerencia, rol_auditor;
GRANT EXECUTE ON FUNCTION dblink_exec(text, text) TO rol_administrador;

GRANT USAGE ON SCHEMA reportes, dbl TO rol_administrador, rol_gerencia, rol_auditor;
GRANT SELECT ON ALL TABLES IN SCHEMA reportes TO rol_administrador, rol_gerencia, rol_auditor;
GRANT SELECT ON ALL TABLES IN SCHEMA dbl      TO rol_administrador, rol_gerencia, rol_auditor;
ALTER DEFAULT PRIVILEGES IN SCHEMA reportes GRANT SELECT ON TABLES TO rol_administrador, rol_gerencia, rol_auditor;
ALTER DEFAULT PRIVILEGES IN SCHEMA dbl      GRANT SELECT ON TABLES TO rol_administrador, rol_gerencia, rol_auditor;

GRANT USAGE ON FOREIGN SERVER dbl_catalogo, dbl_compras, dbl_inventarios, dbl_ventas, dbl_identidad
      TO rol_administrador, rol_gerencia, rol_auditor;
GRANT ALL ON SCHEMA reportes, dbl TO rol_administrador WITH GRANT OPTION;


-- =====================================================================
-- PLANTILLA DE USUARIOS (descomentar, cambiar claves y ejecutar en cada base
-- donde la persona necesite entrar). Solo el administrador debería ejecutarlo.
-- =====================================================================
-- CREATE USER ana_admin    PASSWORD 'CAMBIAR' IN ROLE rol_administrador;
-- CREATE USER gabriel_gcia PASSWORD 'CAMBIAR' IN ROLE rol_gerencia;
-- CREATE USER laura_inv    PASSWORD 'CAMBIAR' IN ROLE rol_responsable_inventario, aut_inv_norte, aut_inv_sur;
-- CREATE USER pedro_compra PASSWORD 'CAMBIAR' IN ROLE rol_responsable_compras;
-- CREATE USER sofia_vta    PASSWORD 'CAMBIAR' IN ROLE rol_vendedor, aut_ventas_norte;
-- CREATE USER aldo_audit   PASSWORD 'CAMBIAR' IN ROLE rol_auditor;
-- Retirar el acceso a una sede:  REVOKE aut_ventas_norte FROM sofia_vta;
