const API_URL = import.meta.env.VITE_API_URL || "http://localhost:5000";

let sessionHeaders = {};

export function setSessionUser(user) {
  if (!user) {
    sessionHeaders = {};
  } else {
    sessionHeaders = {
      "X-User-Role": user.rol || "",
      "X-User-Sede": String(user.id_sede || ""),
    };
  }
}

async function request(path, options = {}) {
  const res = await fetch(`${API_URL}${path}`, {
    ...options,
    headers: {
      "Content-Type": "application/json",
      ...sessionHeaders,
      ...(options.headers || {}),
    },
  });
  const data = await res.json();
  if (!res.ok) {
    throw new Error(data.error || "Error en la petición al servidor");
  }
  return data;
}

export const api = {
  login: (username) =>
    request("/api/auth/login", {
      method: "POST",
      body: JSON.stringify({ username }),
    }),
  getUsuarios: () => request("/api/identidad/usuarios"),
  getEmpleados: () => request("/api/identidad/empleados"),
  getProductos: () => request("/api/catalogo/productos"),
  createProducto: (prod) =>
    request("/api/catalogo/productos", {
      method: "POST",
      body: JSON.stringify(prod),
    }),
  getOrdenesCompra: () => request("/api/compras/ordenes"),
  getInventarios: (sede = "") =>
    request(`/api/inventarios${sede ? `?sede=${sede}` : ""}`),
  getPedidos: (sede = "") =>
    request(`/api/ventas/pedidos${sede ? `?sede=${sede}` : ""}`),
  getListaReportes: () => request("/api/reportes"),
  ejecutarReporte: (id) => request(`/api/reportes/${id}`),
};