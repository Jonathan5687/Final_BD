import os
from functools import wraps
from flask import Flask, jsonify, request
from flask_cors import CORS
from db import query_db
from queries import REPORTES_SQL

app = Flask(__name__)
CORS(
    app,
    resources={r"/api/*": {"origins": "*"}},
    methods=["GET", "POST", "PUT", "DELETE", "OPTIONS"],
    allow_headers=["Content-Type", "Authorization", "X-User-Role", "X-User-Sede"],
)

SEDE_TABLA_INV = {
    "1": "inventarios.sede_norte_inventarios",
    "2": "inventarios.sede_sur_inventarios",
    "3": "inventarios.sede_centro_inventarios",
    "4": "inventarios.sede_distribucion_inventarios",
}

SEDE_TABLA_VENTAS = {
    "1": "ventas.sede_norte_pedidos_venta",
    "2": "ventas.sede_sur_pedidos_venta",
    "3": "ventas.sede_centro_pedidos_venta",
    "4": "ventas.sede_distribucion_pedidos_venta",
}

# Matriz de permisos por rol (basada en identidad.usuarios.rol)
PERMISOS_POR_ROL = {
    "ADMINISTRADOR": {
        "modulos": ["reportes", "catalogo", "compras", "inventarios", "ventas", "identidad"],
        "puede_crear_producto": True,
        "acceso_todas_sedes": True,

        "reportes": list(range(1, 31)),
    },
    "AUDITOR": {
        "modulos": ["reportes", "catalogo", "compras", "inventarios", "ventas", "identidad"],
        "puede_crear_producto": False,
        "acceso_todas_sedes": True,
        "reportes": list(range(1, 31)),
    },
    "VENDEDOR": {
        "modulos": ["ventas", "catalogo", "inventarios"],
        "puede_crear_producto": False,
        "acceso_todas_sedes": False,
        "reportes": [],
    },
    "COMPRADOR": {
        "modulos": ["compras", "catalogo", "inventarios", "reportes"],
        "puede_crear_producto": True,
        "acceso_todas_sedes": True,
        "reportes": [1, 2, 11, 12, 16, 21, 22, 28],
    },
    "BODEGUERO": {
        "modulos": ["inventarios", "catalogo", "compras", "reportes"],
        "puede_crear_producto": False,
        "acceso_todas_sedes": False,
        "reportes": [1, 2, 3, 13, 14, 15, 16, 18, 21, 22, 23, 29],
    },
}

def obtener_politica(rol_raw: str) -> dict:
    rol = (rol_raw or "").strip().upper()
    if rol in PERMISOS_POR_ROL:
        return PERMISOS_POR_ROL[rol]
    if "ADMIN" in rol:
        return PERMISOS_POR_ROL["ADMINISTRADOR"]
    if "AUDIT" in rol:
        return PERMISOS_POR_ROL["AUDITOR"]
    if "VEND" in rol or "COMERCIAL" in rol:
        return PERMISOS_POR_ROL["VENDEDOR"]
    if "COMPR" in rol or "ABAST" in rol:
        return PERMISOS_POR_ROL["COMPRADOR"]
    if "BODEG" in rol or "ALMAC" in rol or "INVENT" in rol:
        return PERMISOS_POR_ROL["BODEGUERO"]
    return {"modulos": ["catalogo"], "puede_crear_producto": False, "acceso_todas_sedes": False, "reportes": []}

def requiere_modulo(modulo: str, escritura: bool = False):
    def decorator(fn):
        @wraps(fn)
        def wrapper(*args, **kwargs):
            rol = request.headers.get("X-User-Role", "")
            politica = obtener_politica(rol)
            if modulo not in politica["modulos"]:
                return jsonify({"error": f"Acceso denegado: el rol '{rol}' no tiene permiso en {modulo}."}), 403
            if escritura and not politica["puede_crear_producto"]:
                return jsonify({"error": f"Acción denegada: el rol '{rol}' es de solo lectura."}), 403
            return fn(*args, **kwargs)
        return wrapper
    return decorator

@app.get("/api/health")
def health():
    return jsonify({"status": "ok", "arquitectura": "6 Microservicios Neon + dblink + RBAC"})


# MICROSERVICIO 5: IDENTIDAD Y ACCESOS



@app.post("/api/auth/login")
def login():
    try:
        data = request.get_json() or {}
        username = data.get("username", "").strip()
        user = query_db(
            "identidad",
            """
            SELECT u.id_usuario, u.nombre_usuario, u.rol, u.estado,
                   e.id_empleado, e.id_sede, e.nombre_completo, e.cargo
            FROM identidad.usuarios u
            JOIN identidad.empleados e ON e.id_empleado = u.id_empleado
            WHERE u.nombre_usuario = %s AND u.estado = 'ACTIVO'
            """,
            (username,),
            fetch_one=True
        )
        if not user:
            return jsonify({"error": "Usuario no encontrado o inactivo"}), 401

        try:
            query_db(
                "identidad",
                "INSERT INTO identidad.auditoria_accesos (id_usuario, accion, objeto_consultado) VALUES (%s, 'LOGIN', 'API_GATEWAY')",
                (user["id_usuario"],)
            )
        except Exception:
            pass

        politica = obtener_politica(user["rol"])
        return jsonify({"user": user, "permisos": politica})
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.get("/api/identidad/usuarios")
def get_usuarios():
    rows = query_db(
        "identidad",
        """
        SELECT u.id_usuario, u.nombre_usuario, u.rol, u.estado, e.nombre_completo, e.id_sede, e.cargo
        FROM identidad.usuarios u
        JOIN identidad.empleados e ON e.id_empleado = u.id_empleado
        ORDER BY u.id_usuario
        """
    )
    return jsonify(rows)

@app.get("/api/identidad/empleados")
@requiere_modulo("identidad")
def get_empleados():
    rows = query_db(
        "identidad",
        "SELECT id_empleado, id_sede, num_documento, nombre_completo, cargo, correo, estado FROM identidad.empleados ORDER BY id_empleado"
    )
    return jsonify(rows)


# MICROSERVICIO 1: CATÁLOGO Y TERCEROS

@app.get("/api/catalogo/productos")
@requiere_modulo("catalogo")
def get_productos():
    sql = """
        SELECT p.*, c.nombre AS categoria
        FROM catalogo.productos p
        JOIN catalogo.categorias c ON c.id_categoria = p.id_categoria
        ORDER BY p.id_producto DESC
    """
    return jsonify(query_db("catalogo", sql))

@app.post("/api/catalogo/productos")
@requiere_modulo("catalogo", escritura=True)
def create_producto():
    d = request.get_json() or {}
    try:
        precio = float(d["precio_lista"])
        costo = float(d["costo_referencia_prom"]) if d.get("costo_referencia_prom") else round(precio * 0.65, 2)

        nuevo = query_db(
            "catalogo",
            """
            INSERT INTO catalogo.productos
                (sku, nombre, id_categoria, unidad_medida, precio_lista, estado)
            VALUES (%s, %s, %s, %s, %s, %s)
            RETURNING *
            """,
            (
                d["sku"].strip().upper(),
                d["nombre"].strip(),
                int(d["id_categoria"]),
                d["unidad_medida"].strip().upper(),
                precio,
                d.get("estado", "ACTIVO"),
            ),
            fetch_one=True
        )

        # Si se indicó stock inicial > 0, registrar también en bd-inventarios para la sede del usuario
        stock_inicial = int(d.get("stock_inicial") or 0)
        sede_usuario = str(request.headers.get("X-User-Sede") or "1")
        if stock_inicial > 0 and sede_usuario in SEDE_TABLA_INV:
            almacen = query_db(
                "catalogo",
                "SELECT id_almacen FROM catalogo.almacenes WHERE id_sede = %s AND estado = 'ACTIVO' ORDER BY id_almacen LIMIT 1",
                (int(sede_usuario),),
                fetch_one=True
            )
            if almacen:
                tabla_inv = SEDE_TABLA_INV[sede_usuario]
                query_db(
                    "inventarios",
                    f"""
                    INSERT INTO {tabla_inv} (id_sede, id_almacen, id_producto, existencia_actual, stock_minimo)
                    VALUES (%s, %s, %s, %s, %s)
                    """,
                    (int(sede_usuario), almacen["id_almacen"], nuevo["id_producto"], stock_inicial, max(5, stock_inicial // 3))
                )

        return jsonify({
            "mensaje": f"Producto {nuevo['sku']} guardado correctamente en Neon (bd-catalogo).",
            "producto": nuevo
        }), 201
    except Exception as e:
        return jsonify({"error": str(e)}), 400



# MICROSERVICIO 2: COMPRAS Y ABASTECIMIENTO


@app.get("/api/compras/ordenes")
@requiere_modulo("compras")
def get_ordenes_compra():
    return jsonify(query_db("compras", "SELECT * FROM compras.ordenes_compra ORDER BY id_orden_compra DESC"))




# MICROSERVICIO 3: INVENTARIOS (Fragmentado por sede)


@app.get("/api/inventarios")
@requiere_modulo("inventarios")
def get_inventarios():
    politica = obtener_politica(request.headers.get("X-User-Role", ""))
    sede_req = request.args.get("sede")
    sede_usr = request.headers.get("X-User-Sede", "")

    # Si no tiene acceso a todas las sedes, forzar únicamente su sede asignada
    sede = sede_req if politica["acceso_todas_sedes"] else sede_usr
    tabla = SEDE_TABLA_INV.get(str(sede), "inventarios.vista_inventarios_consolidado")
    rows = query_db("inventarios", f"SELECT * FROM {tabla} ORDER BY id_sede, id_almacen, id_producto DESC")
    return jsonify({"fuente": tabla, "datos": rows})


# MICROSERVICIO 4: VENTAS Y PAGOS (Fragmentado por sede)




@app.get("/api/ventas/pedidos")
@requiere_modulo("ventas")
def get_pedidos():
    politica = obtener_politica(request.headers.get("X-User-Role", ""))
    sede_req = request.args.get("sede")
    sede_usr = request.headers.get("X-User-Sede", "")

    sede = sede_req if politica["acceso_todas_sedes"] else sede_usr
    tabla = SEDE_TABLA_VENTAS.get(str(sede), "ventas.vista_pedidos_consolidado")
    rows = query_db("ventas", f"SELECT * FROM {tabla} ORDER BY fecha_pedido DESC, id_pedido DESC LIMIT 100")
    return jsonify({"fuente": tabla, "datos": rows})



# MICROSERVICIO 6: REPORTES CORPORATIVOS (dblink)



@app.get("/api/reportes")
@requiere_modulo("reportes")
def list_reportes():
    politica = obtener_politica(request.headers.get("X-User-Role", ""))
    permitidos = set(politica["reportes"])
    catalogo = [
        {"id": k, "titulo": v["titulo"], "categoria": v["categoria"]}
        for k, v in REPORTES_SQL.items()
        if k in permitidos
    ]
    return jsonify(catalogo)

@app.get("/api/reportes/<int:reporte_id>")
@requiere_modulo("reportes")
def run_reporte(reporte_id: int):
    politica = obtener_politica(request.headers.get("X-User-Role", ""))
    if reporte_id not in politica["reportes"]:
        return jsonify({"error": "No tienes permisos para ejecutar este reporte."}), 403

    rep = REPORTES_SQL.get(reporte_id)
    if not rep:
        return jsonify({"error": "Reporte no encontrado (use 1 a 30)"}), 404
    try:
        rows = query_db("reportes", rep["sql"])
        return jsonify({
            "id": reporte_id,
            "titulo": rep["titulo"],
            "categoria": rep["categoria"],
            "total_filas": len(rows),
            "datos": rows
        })
    except Exception as e:
        return jsonify({"error": str(e)}), 500

if __name__ == "__main__":
    port = int(os.getenv("PORT", 5000))
    app.run(host="0.0.0.0", port=port, debug=True)