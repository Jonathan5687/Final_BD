# Entregable 1: Definición del Proyecto

## 1\. Descripción general del problema

Una empresa comercial en proceso de expansión cuenta actualmente con múltiples sedes de venta y un centro de distribución principal. Cada una de estas sedes gestiona de forma independiente su catálogo de productos, inventarios, pedidos, compras corporativas y transferencias de mercancía.

La organización enfrenta el desafío de descentralizar la gestión operativa para dar autonomía a cada área, pero al mismo tiempo necesita centralizar la información analítica para generar reportes consolidados institucionales. Para resolver esto, el proyecto consiste en el diseño e implementación de una solución de base de datos en PostgreSQL basada en una **arquitectura de microservicios**. Cada dominio de negocio será administrado por un microservicio con límites claros de responsabilidad, aplicando fragmentación de datos por sede donde sea necesario, y consolidando la información a través de vistas SQL especializadas para la toma de decisiones.

## 2\. Alcance del proyecto

El proyecto abarca el modelado conceptual, lógico y físico de la capa de datos. Se implementará en un motor de base de datos relacional (PostgreSQL) y contempla las siguientes condiciones mínimas:

* **Estructura Organizacional:** Creación de al menos cuatro (4) sedes (incluyendo una sede de distribución) y al menos cuatro (4) bodegas o almacenes asociados.  
* **Dominios de Datos (Microservicios):** El modelo estará segmentado en seis (6) esquemas lógicos:  
  1. Catálogo y Terceros  
  2. Compras y Abastecimiento  
  3. Inventarios y Transferencias  
  4. Ventas y Pagos  
  5. Identidad y Accesos  
  6. Reportes Corporativos  
* **Estrategia de Distribución:** Se aplicará fragmentación horizontal por sede a dos conjuntos operacionales principales: Inventarios y Pedidos de Venta.  
* **Volumetría y Pruebas:** Se generará data sintética coherente correspondiente a 4 meses de operación, incluyendo al menos 80 productos, 100 clientes, 300 pedidos de venta y 60 órdenes de compra, entre otros.  
* **Consultas y Análisis:** Se desarrollarán 10 vistas SQL de integración y 20 consultas avanzadas que involucren CTEs, funciones de ventana y operadores de conjuntos.

## 3\. Supuestos

* **Simulación de Arquitectura:** La arquitectura de microservicios se simulará utilizando una única instancia de PostgreSQL. La separación física y lógica de los microservicios se representará mediante **esquemas (schemas)** independientes.  
* **Integridad Referencial Cruzada:** No se crearán claves foráneas (Foreign Keys) físicas directas entre tablas que residan en esquemas diferentes, respetando el principio de independencia de los microservicios. La integridad se gestionará mediante identificadores compartidos a nivel de aplicación y se documentará en el modelo.  
* **Moneda y Tiempo:** Todas las transacciones monetarias se registrarán en una única moneda base y todos los registros de tiempo (timestamps) utilizarán un único huso horario para facilitar la consolidación.  
* **Reportes de Solo Lectura:** El esquema de "Reportes" no contendrá tablas propias de negocio; funcionará exclusivamente como una capa de lectura conformada por vistas que integran la información de los demás microservicios.

## 4\. Reglas de Negocio

Con base en los requerimientos específicos del sistema, se definen las siguientes reglas de negocio que deberán ser garantizadas por el motor de base de datos:

1. **Gestión de Sedes:** Toda operación transaccional (ventas, inventarios, asignación de empleados) debe estar vinculada obligatoriamente a un identificador único de sede.  
2. **Unicidad del Catálogo:** Todo producto registrado debe poseer un código SKU único, pertenecer a una categoría específica y tener un estado definido (activo/inactivo).  
3. **Control de Cantidades:** Las cantidades de existencias, ventas, compras y transferencias, así como los valores monetarios, no pueden ser negativos (se aplicarán restricciones `CHECK`).  
4. **Históricos Financieros:** Los valores unitarios de compra y venta deben quedar registrados y estáticos en el detalle de la transacción, independientemente de futuros cambios en el precio de lista del catálogo.  
5. **Reglas de Reabastecimiento:** Todo producto almacenado debe contar con un parámetro de "stock mínimo" por almacén. Si la existencia cae por debajo de este umbral o llega a cero, el sistema debe permitir identificarlo como una alerta de reabastecimiento.  
6. **Trazabilidad de Recepciones y Transferencias:**  
   * Las compras pueden recibirse de forma total o parcial.  
   * Las transferencias entre almacenes deben registrar tanto la cantidad despachada desde el origen como la cantidad efectivamente recibida en el destino, permitiendo evidenciar diferencias.  
7. **Restricciones de Devoluciones:** Las devoluciones deben estar estrictamente asociadas a un pedido de venta existente y registrar el motivo de la devolución.  
8. **Gestión de Accesos (Seguridad):**  
   * Las operaciones de modificación (INSERT, UPDATE, DELETE) están restringidas al dominio del microservicio correspondiente.  
   * Un rol operativo (ej. Vendedor) solo tiene permisos sobre las tablas de su esquema (Ventas) y operaciones de su sede.  
   * Los roles gerenciales y de auditoría tienen permisos de solo lectura sobre la capa de reportes consolidados, sin capacidad de modificación transaccional.