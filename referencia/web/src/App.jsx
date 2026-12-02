import { useCallback, useEffect, useState } from "react";
import "./App.css";

const nuevoViaje = {
  conductor_id: "",
  vehiculo_id: "",
  origen: "",
  destino: "",
  tarifa: "",
  medio_pago: "Efectivo",
};

const moneda = new Intl.NumberFormat("es-CO", {
  style: "currency",
  currency: "COP",
  maximumFractionDigits: 0,
});

async function consultar(url, opciones) {
  const respuesta = await fetch(url, opciones);
  const cuerpo = await respuesta.json();
  if (!respuesta.ok) {
    throw new Error(typeof cuerpo.detail === "string" ? cuerpo.detail : "No se pudo completar la solicitud.");
  }
  return cuerpo;
}

export default function App() {
  const [resumen, setResumen] = useState(null);
  const [conductores, setConductores] = useState([]);
  const [vehiculos, setVehiculos] = useState([]);
  const [viajes, setViajes] = useState([]);
  const [version, setVersion] = useState("…");
  const [formulario, setFormulario] = useState(nuevoViaje);
  const [mensaje, setMensaje] = useState("");
  const [error, setError] = useState("");
  const [guardando, setGuardando] = useState(false);

  const cargar = useCallback(async () => {
    const [datosResumen, datosConductores, datosVehiculos, datosViajes, datosVersion] = await Promise.all([
      consultar("/api/cooperativa/resumen"),
      consultar("/api/conductores"),
      consultar("/api/vehiculos"),
      consultar("/api/viajes"),
      consultar("/api/version"),
    ]);
    setResumen(datosResumen);
    setConductores(datosConductores);
    setVehiculos(datosVehiculos);
    setViajes(datosViajes);
    setVersion(datosVersion.version);
  }, []);

  useEffect(() => {
    cargar().catch((e) => setError(e.message));
  }, [cargar]);

  async function registrarViaje(evento) {
    evento.preventDefault();
    setError("");
    setMensaje("");
    setGuardando(true);
    try {
      await consultar("/api/viajes", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          ...formulario,
          conductor_id: Number(formulario.conductor_id),
          vehiculo_id: Number(formulario.vehiculo_id),
          tarifa: Number(formulario.tarifa),
        }),
      });
      setFormulario(nuevoViaje);
      setMensaje("Viaje registrado y agregado a los ingresos.");
      await cargar();
    } catch (e) {
      setError(e.message);
    } finally {
      setGuardando(false);
    }
  }

  const campo = (nombre) => ({
    value: formulario[nombre],
    onChange: (evento) => setFormulario({ ...formulario, [nombre]: evento.target.value }),
    required: true,
  });

  return (
    <main className="app-shell">
      <header className="topbar">
        <a className="brand" href="#inicio" aria-label="Cooperativa de taxis, inicio">
          <span className="brand-mark">C</span>
          <span>Rueda<span className="brand-light">Coop</span></span>
        </a>
        <div className="topbar-meta">
          <span className="live-indicator"><i /> Operación activa</span>
          <span className="version-tag">Versión {version}</span>
        </div>
      </header>

      <section className="welcome" id="inicio">
        <div>
          <p className="eyebrow">COOPERATIVA DE TAXIS · CENTRO DE OPERACIONES</p>
          <h1>Todo el equipo,<br /><span>en movimiento.</span></h1>
          <p className="welcome-copy">Control de conductores, vehículos, viajes e ingresos de la jornada.</p>
        </div>
        <div className="welcome-mark" aria-hidden="true"><span>↗</span><b>TAXI</b></div>
      </section>

      {error && <div className="notice notice-error" role="alert">{error}</div>}
      {mensaje && <div className="notice notice-success" role="status">{mensaje}</div>}

      <section className="stats-grid" aria-label="Resumen de la jornada">
        <article className="stat-card stat-highlight">
          <span className="stat-icon">↗</span>
          <span className="stat-label">Ingresos de hoy</span>
          <strong>{moneda.format(resumen?.ingresos_hoy ?? 0)}</strong>
          <small>Recaudo registrado</small>
        </article>
        <article className="stat-card">
          <span className="stat-icon">⌖</span>
          <span className="stat-label">Viajes de hoy</span>
          <strong>{resumen?.viajes_hoy ?? "—"}</strong>
          <small>Servicios registrados</small>
        </article>
        <article className="stat-card">
          <span className="stat-icon">♙</span>
          <span className="stat-label">Conductores activos</span>
          <strong>{resumen?.conductores_activos ?? "—"}</strong>
          <small>Listos para atender</small>
        </article>
        <article className="stat-card">
          <span className="stat-icon">▰</span>
          <span className="stat-label">Vehículos disponibles</span>
          <strong>{resumen?.vehiculos_disponibles ?? "—"}</strong>
          <small>En espera de servicio</small>
        </article>
      </section>

      <section className="workspace-grid">
        <article className="panel trip-form-panel">
          <div className="panel-heading">
            <div><p className="eyebrow">NUEVO SERVICIO</p><h2>Registrar viaje</h2></div>
            <span className="panel-symbol">＋</span>
          </div>
          <form className="trip-form" onSubmit={registrarViaje}>
            <label>Conductor
              <select {...campo("conductor_id")}>
                <option value="">Selecciona un conductor</option>
                {conductores.filter((c) => c.activo).map((c) => <option key={c.id} value={c.id}>{c.nombre} · {c.licencia}</option>)}
              </select>
            </label>
            <label>Vehículo
              <select {...campo("vehiculo_id")}>
                <option value="">Selecciona un vehículo</option>
                {vehiculos.filter((v) => v.estado === "Disponible").map((v) => <option key={v.id} value={v.id}>{v.placa} · {v.marca} {v.modelo}</option>)}
              </select>
            </label>
            <div className="form-row">
              <label>Origen<input placeholder="Punto de recogida" maxLength="120" {...campo("origen")} /></label>
              <label>Destino<input placeholder="Destino del viaje" maxLength="120" {...campo("destino")} /></label>
            </div>
            <div className="form-row">
              <label>Tarifa (COP)<input type="number" min="1" step="500" placeholder="18000" {...campo("tarifa")} /></label>
              <label>Medio de pago
                <select {...campo("medio_pago")}>
                  <option>Efectivo</option><option>Tarjeta</option><option>Transferencia</option>
                </select>
              </label>
            </div>
            <button className="primary-button" type="submit" disabled={guardando || !conductores.length || !vehiculos.length}>
              {guardando ? "Guardando…" : "Registrar viaje"}<span>→</span>
            </button>
          </form>
        </article>

        <article className="panel trips-panel">
          <div className="panel-heading">
            <div><p className="eyebrow">SEGUIMIENTO</p><h2>Viajes recientes</h2></div>
            <span className="count-pill">{viajes.length} registros</span>
          </div>
          <div className="table-wrap">
            <table className="data-table">
              <thead><tr><th>Servicio</th><th>Ruta</th><th>Estado</th><th>Ingreso</th></tr></thead>
              <tbody>
                {viajes.slice(0, 8).map((v) => (
                  <tr key={v.id}>
                    <td><strong>{v.conductor}</strong><small>{v.placa} · {new Date(v.fecha).toLocaleTimeString("es-CO", { hour: "2-digit", minute: "2-digit" })}</small></td>
                    <td><span className="route-text">{v.origen}<b> → </b>{v.destino}</span><small>{v.medio_pago || "Sin recaudo"}</small></td>
                    <td><span className={`status-badge ${v.estado === "Completado" ? "status-done" : v.estado === "En curso" ? "status-live" : "status-cancelled"}`}>{v.estado}</span></td>
                    <td className="money-cell">{moneda.format(v.ingreso)}</td>
                  </tr>
                ))}
                {!viajes.length && <tr><td className="empty-row" colSpan="4">Todavía no hay viajes registrados.</td></tr>}
              </tbody>
            </table>
          </div>
        </article>
      </section>

      <section className="fleet-section">
        <div className="section-title"><div><p className="eyebrow">RECURSOS DE LA COOPERATIVA</p><h2>Conductores y flota</h2></div><span>{conductores.length} conductores · {vehiculos.length} vehículos</span></div>
        <div className="fleet-grid">
          <article className="panel fleet-panel">
            <h3>Conductores</h3>
            <div className="driver-list">
              {conductores.map((c) => (
                <div className="driver-row" key={c.id}>
                  <span className={`avatar ${c.activo ? "avatar-active" : "avatar-inactive"}`}>{c.nombre.split(" ").map((p) => p[0]).slice(0, 2).join("")}</span>
                  <div className="driver-info"><strong>{c.nombre}</strong><small>{c.licencia}</small></div>
                  <span className={`availability ${c.activo ? "available" : "unavailable"}`}>{c.activo ? "Activo" : "Inactivo"}</span>
                </div>
              ))}
            </div>
          </article>
          <article className="panel fleet-panel">
            <h3>Vehículos</h3>
            <div className="vehicle-list">
              {vehiculos.map((v) => (
                <div className="vehicle-row" key={v.id}>
                  <span className="vehicle-icon">▰</span>
                  <div className="vehicle-info"><strong>{v.placa}</strong><small>{v.marca} {v.modelo} · {v.anio}</small></div>
                  <span className={`availability ${v.estado === "Disponible" ? "available" : v.estado === "En servicio" ? "on-trip" : "unavailable"}`}>{v.estado}</span>
                </div>
              ))}
            </div>
          </article>
        </div>
      </section>

      <footer className="footer"><span>RuedaCoop · Gestión de transporte</span><span>Operación segura, servicio cercano.</span></footer>
    </main>
  );
}
