import { useEffect, useState } from "react";
import { api, setSessionUser } from "./api";

const TODOS_LOS_MODULOS = [
  { id: "reportes", label: "6. Reportes (dblink)" },
  { id: "catalogo", label: "1. Catálogo" },
  { id: "compras", label: "2. Compras" },
  { id: "inventarios", label: "3. Inventarios" },
  { id: "ventas", label: "4. Ventas y Pagos" },
  { id: "identidad", label: "5. Identidad" },
];

function DynamicTable({ rows }) {
  if (!rows || rows.length === 0) {
    return <p style={{ color: "#94a3b8", padding: "1rem" }}>Sin registros para mostrar.</p>;
  }
  const cols = Object.keys(rows[0]);
  return (
    <div className="table-container">
      <table>
        <thead>
          <tr>
            {cols.map((c) => (
              <th key={c}>{c.toUpperCase()}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row, idx) => (
            <tr key={idx}>
              {cols.map((c) => (
                <td key={c}>{row[c] !== null && row[c] !== undefined ? String(row[c]) : "—"}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export default function App() {
  const [user, setUser] = useState(null);
  const [permisos, setPermisos] = useState(null);
  const [usernameInput, setUsernameInput] = useState("");
  const [usuariosDemo, setUsuariosDemo] = useState([]);
  const [modulo, setModulo] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [exito, setExito] = useState("");

  const [sedeFiltro, setSedeFiltro] = useState("");
  const [fuenteTabla, setFuenteTabla] = useState("");
  const [datosTabla, setDatosTabla] = useState([]);

  const [nuevoProd, setNuevoProd] = useState({
    sku: "",
    nombre: "",
    id_categoria: 1,
    unidad_medida: "UNIDAD",
    precio_lista: "",
    stock_inicial: 0,
  });

  const [listaReportes, setListaReportes] = useState([]);
  const [reporteSel, setReporteSel] = useState(null);
  const [reporteActual, setReporteActual] = useState(null);

  useEffect(() => {
    api.getUsuarios()
      .then((list) => {
        setUsuariosDemo(list);
        if (list.length > 0) setUsernameInput(list[0].nombre_usuario);
      })
      .catch(() => {});
  }, []);

  const cargarReporte = async (id) => {
    setError("");
    setLoading(true);
    setReporteSel(id);
    try {
      const data = await api.ejecutarReporte(id);
      setReporteActual(data);
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  };

  const cargarModulo = async (mod, sedeParam, polActual = permisos) => {
    setModulo(mod);
    setError("");
    setExito("");
    setLoading(true);
    setFuenteTabla("");
    const sedeUsar = polActual?.acceso_todas_sedes ? sedeParam : String(user?.id_sede || "");

    try {
      if (mod === "catalogo") {
        setDatosTabla(await api.getProductos());
      } else if (mod === "compras") {
        setDatosTabla(await api.getOrdenesCompra());
      } else if (mod === "inventarios") {
        const res = await api.getInventarios(sedeUsar);
        setFuenteTabla(res.fuente);
        setDatosTabla(res.datos);
      } else if (mod === "ventas") {
        const res = await api.getPedidos(sedeUsar);
        setFuenteTabla(res.fuente);
        setDatosTabla(res.datos);
      } else if (mod === "identidad") {
        setDatosTabla(await api.getEmpleados());
      } else if (mod === "reportes") {
        const reps = await api.getListaReportes();
        setListaReportes(reps);
        if (reps.length > 0) {
          const inicial = reps.find((r) => r.id === 20)?.id || reps[0].id;
          await cargarReporte(inicial);
        }
      }
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  };

  const handleLogin = async (e) => {
    e.preventDefault();
    setError("");
    setLoading(true);
    try {
      const res = await api.login(usernameInput);
      setSessionUser(res.user);
      setUser(res.user);
      setPermisos(res.permisos);

      const sedeInicial = res.permisos.acceso_todas_sedes ? "" : String(res.user.id_sede);
      setSedeFiltro(sedeInicial);

      const primerModulo = res.permisos.modulos[0] || "catalogo";
      await cargarModulo(primerModulo, sedeInicial, res.permisos);
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  };

  const handleLogout = () => {
    setSessionUser(null);
    setUser(null);
    setPermisos(null);
    setDatosTabla([]);
    setReporteActual(null);
    setError("");
    setExito("");
  };

  const handleCrearProducto = async (e) => {
    e.preventDefault();
    setError("");
    setExito("");
    try {
      const resp = await api.createProducto({
        ...nuevoProd,
        id_categoria: Number(nuevoProd.id_categoria),
        precio_lista: Number(nuevoProd.precio_lista),
        stock_inicial: Number(nuevoProd.stock_inicial || 0),
      });
      setNuevoProd({
        sku: "",
        nombre: "",
        id_categoria: 1,
        unidad_medida: "UNIDAD",
        precio_lista: "",
        stock_inicial: 0,
      });
      await cargarModulo("catalogo", sedeFiltro);
      setExito(resp.mensaje || "Producto registrado en la base de datos Neon.");
    } catch (err) {
      setError(err.message);
    }
  };

  if (!user || !permisos) {
    return (
      <div className="login-wrapper">
        <form className="card login-card" onSubmit={handleLogin}>
          <span className="badge">6 Microservicios Neon + dblink</span>
          <h2 style={{ margin: "0.75rem 0 0.25rem" }}>ERP Distribuido UD</h2>
          <p style={{ color: "#94a3b8", fontSize: "0.9rem", marginBottom: "1.25rem" }}>
            Control de acceso basado en roles (<code>ms-identidad</code>)
          </p>

          {error && <div className="alert-error">{error}</div>}

          <label style={{ display: "block", fontSize: "0.85rem", marginBottom: "0.4rem" }}>
            Selecciona un usuario para probar sus permisos
          </label>
          {usuariosDemo.length > 0 ? (
            <select
              style={{ width: "100%", marginBottom: "1rem" }}
              value={usernameInput}
              onChange={(e) => setUsernameInput(e.target.value)}
            >
              {usuariosDemo.map((u) => (
                <option key={u.id_usuario} value={u.nombre_usuario}>
                  {u.nombre_usuario} — {u.rol} (Sede {u.id_sede})
                </option>
              ))}
            </select>
          ) : (
            <input
              style={{ width: "100%", marginBottom: "1rem" }}
              placeholder="Usuario"
              value={usernameInput}
              onChange={(e) => setUsernameInput(e.target.value)}
              required
            />
          )}

          <button className="btn" style={{ width: "100%" }} disabled={loading}>
            {loading ? "Validando credenciales..." : "Ingresar al Sistema"}
          </button>
        </form>
      </div>
    );
  }

  const modulosPermitidos = TODOS_LOS_MODULOS.filter((m) => permisos.modulos.includes(m.id));

  return (
    <div className="layout">
      <aside className="sidebar">
        <div style={{ padding: "0.5rem 0.75rem 1rem", borderBottom: "1px solid #334155" }}>
          <strong>ERP Microservicios</strong>
          <div style={{ fontSize: "0.8rem", color: "#94a3b8", marginTop: "0.25rem" }}>
            {user.nombre_completo}
          </div>
          <span className="badge" style={{ display: "inline-block", marginTop: "0.4rem" }}>
            {user.rol}
          </span>
        </div>

        {modulosPermitidos.map((m) => (
          <button
            key={m.id}
            className={`nav-btn ${modulo === m.id ? "active" : ""}`}
            onClick={() => cargarModulo(m.id, sedeFiltro)}
          >
            <span>{m.label}</span>
          </button>
        ))}

        <button className="btn btn-secondary" style={{ marginTop: "auto" }} onClick={handleLogout}>
          Cerrar sesión
        </button>
      </aside>

      <main className="main">
        <div className="topbar">
          <div>
            <h1 style={{ fontSize: "1.4rem", textTransform: "capitalize" }}>
              Microservicio: {modulo}
            </h1>
            {fuenteTabla && (
              <small style={{ color: "#10b981" }}>
                Tabla / Vista consultada: <strong>{fuenteTabla}</strong>
              </small>
            )}
          </div>
          <span className="badge">
            Sede {user.id_sede} • {permisos.acceso_todas_sedes ? "Vista Global" : "Restringido a Sede"}
          </span>
        </div>

        {error && <div className="alert-error">{error}</div>}
        {exito && (
          <div
            style={{
              background: "rgba(16, 185, 129, 0.15)",
              border: "1px solid #10b981",
              color: "#6ee7b7",
              padding: "0.75rem",
              borderRadius: "8px",
              marginBottom: "1rem",
            }}
          >
            {exito}
          </div>
        )}

        {/* MÓDULO 6: REPORTES PERMITIDOS POR ROL */}
        {modulo === "reportes" && (
          <div className="card">
            <div className="controls">
              <select
                style={{ flex: 1, minWidth: "280px" }}
                value={reporteSel || ""}
                onChange={(e) => cargarReporte(Number(e.target.value))}
              >
                {listaReportes.map((r) => (
                  <option key={r.id} value={r.id}>
                    [{r.categoria}] {r.titulo}
                  </option>
                ))}
              </select>
              <button className="btn" onClick={() => cargarReporte(reporteSel)} disabled={loading}>
                {loading ? "Consultando dblink..." : "Ejecutar Consulta"}
              </button>
            </div>

            {reporteActual && (
              <>
                <div style={{ marginBottom: "0.75rem", color: "#94a3b8", fontSize: "0.9rem" }}>
                  Mostrando <strong>{reporteActual.total_filas}</strong> registros desde{" "}
                  <code>ms-reportes (esquema dbl)</code>
                </div>
                <DynamicTable rows={reporteActual.datos} />
              </>
            )}
          </div>
        )}

        {/* MÓDULO 1: CATÁLOGO (Escritura habilitada solo para roles con permiso) */}
        {modulo === "catalogo" && (
          <div className="card">
            {permisos.puede_crear_producto ? (
              <>
                <h3 style={{ marginBottom: "0.75rem", fontSize: "1rem" }}>
                  Registrar Producto en <code>bd-catalogo</code> (y stock inicial en Sede {user.id_sede})
                </h3>
                <form className="grid-form" onSubmit={handleCrearProducto}>
                  <input
                    placeholder="SKU (ej. SKU-901)"
                    value={nuevoProd.sku}
                    onChange={(e) => setNuevoProd({ ...nuevoProd, sku: e.target.value })}
                    required
                  />
                  <input
                    placeholder="Nombre del producto"
                    value={nuevoProd.nombre}
                    onChange={(e) => setNuevoProd({ ...nuevoProd, nombre: e.target.value })}
                    required
                  />
                  <input
                    type="number"
                    min="1"
                    max="10"
                    placeholder="ID Categoría (1-5)"
                    value={nuevoProd.id_categoria}
                    onChange={(e) => setNuevoProd({ ...nuevoProd, id_categoria: e.target.value })}
                    required
                  />
                  <input
                    placeholder="Unidad (UNIDAD, CAJA...)"
                    value={nuevoProd.unidad_medida}
                    onChange={(e) => setNuevoProd({ ...nuevoProd, unidad_medida: e.target.value })}
                    required
                  />
                  <input
                    type="number"
                    step="0.01"
                    placeholder="Precio lista (> 0)"
                    value={nuevoProd.precio_lista}
                    onChange={(e) => setNuevoProd({ ...nuevoProd, precio_lista: e.target.value })}
                    required
                  />
                  <input
                    type="number"
                    min="0"
                    placeholder="Stock inicial sede (0 = solo catálogo)"
                    value={nuevoProd.stock_inicial}
                    onChange={(e) => setNuevoProd({ ...nuevoProd, stock_inicial: e.target.value })}
                  />
                  <button className="btn" type="submit">Guardar en Neon</button>
                </form>
              </>
            ) : (
              <p style={{ color: "#94a3b8", marginBottom: "1rem", fontSize: "0.9rem" }}>
                Modo consulta: tu rol (<strong>{user.rol}</strong>) no tiene permisos para crear productos.
              </p>
            )}
            <DynamicTable rows={datosTabla} />
          </div>
        )}

        {/* MÓDULOS 3 Y 4: FRAGMENTACIÓN HORIZONTAL POR SEDE */}
        {(modulo === "inventarios" || modulo === "ventas") && (
          <div className="card">
            <div className="controls">
              <label>Fragmento horizontal por sede:</label>
              <select
                value={sedeFiltro}
                disabled={!permisos.acceso_todas_sedes}
                onChange={(e) => {
                  setSedeFiltro(e.target.value);
                  cargarModulo(modulo, e.target.value);
                }}
              >
                {permisos.acceso_todas_sedes && (
                  <option value="">Vista Consolidada (UNION ALL 4 sedes)</option>
                )}
                <option value="1">Fragmento Sede 1 - Norte</option>
                <option value="2">Fragmento Sede 2 - Sur</option>
                <option value="3">Fragmento Sede 3 - Centro</option>
                <option value="4">Fragmento Sede 4 - Distribución</option>
              </select>
            </div>
            {loading ? <p>Cargando fragmento...</p> : <DynamicTable rows={datosTabla} />}
          </div>
        )}

        {/* MÓDULOS 2 Y 5: COMPRAS E IDENTIDAD */}
        {(modulo === "compras" || modulo === "identidad") && (
          <div className="card">
            {loading ? <p>Cargando datos...</p> : <DynamicTable rows={datosTabla} />}
          </div>
        )}
      </main>
    </div>
  );
}