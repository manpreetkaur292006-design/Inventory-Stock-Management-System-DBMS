import { useEffect, useState } from "react";

const API = "http://localhost:5000/api";
const inr = (v) =>
  "₹" + Number(v ?? 0).toLocaleString("en-IN", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const MONTHS = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"];

// ---------- talk to the backend ----------
async function api(path, token, body) {
  const res = await fetch(API + path, {
    method: body ? "POST" : "GET",
    headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || "Request failed");
  return data;
}

function useLoad(path, t) {
  const [data, setData] = useState(null);
  const [tick, setTick] = useState(0);
  useEffect(() => {
    if (!path) return;
    setData(null);
    api(path, t).then(setData).catch(() => setData([]));
  }, [path, t, tick]);
  return [data, () => setTick((x) => x + 1)];
}

// ---------- small reusable pieces ----------
function Table({ cols, rows }) {
  if (!rows) return <p className="muted">Loading…</p>;
  if (!Array.isArray(rows) || !rows.length) return <p className="muted">No records.</p>;
  return (
    <div className="tablewrap">
      <table>
        <thead><tr>{cols.map((c) => <th key={c[0]}>{c[1]}</th>)}</tr></thead>
        <tbody>
          {rows.map((r, i) => (
            <tr key={i}>{cols.map((c) => <td key={c[0]}>{c[2] ? c[2](r[c[0]], r) : r[c[0]]}</td>)}</tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const badge = (v) => <span className={`badge ${v === "LOW" ? "low" : "ok"}`}>{v}</span>;

function Stat({ label, value, warn }) {
  return (
    <div className={`card stat ${warn ? "warn" : ""}`}>
      <span className="muted">{label}</span>
      <strong>{value}</strong>
    </div>
  );
}

function Form({ title, fields, onSubmit, button }) {
  const init = Object.fromEntries(fields.map((f) => [f.name, f.value ?? ""]));
  const [v, setV] = useState(init);
  const set = (k, val) => setV({ ...v, [k]: val });
  return (
    <form className="card" onSubmit={(e) => { e.preventDefault(); onSubmit(v, () => setV(init)); }}>
      <h3>{title}</h3>
      <div className="grid">
        {fields.map((f) => (
          <label key={f.name}>{f.label}
            {f.options ? (
              <select value={v[f.name]} onChange={(e) => set(f.name, e.target.value)} required>
                <option value="">Select…</option>
                {f.options.map((o) => <option key={o[0]} value={o[0]}>{o[1]}</option>)}
              </select>
            ) : (
              <input type={f.type || "text"} step="any" value={v[f.name]}
                     onChange={(e) => set(f.name, e.target.value)} required />
            )}
          </label>
        ))}
      </div>
      <button className="btn">{button || "Save"}</button>
    </form>
  );
}

// ---------- pages ----------
function Login({ onLogin }) {
  const [u, setU] = useState("");
  const [p, setP] = useState("");
  const [err, setErr] = useState("");
  const go = (e) => {
    e.preventDefault();
    api("/login", null, { username: u, password: p }).then(onLogin).catch((x) => setErr(x.message));
  };
  return (
    <div className="login">
      <form className="card loginbox" onSubmit={go}>
        <div className="logo">📦</div>
        <h2>Inventory Stock Management</h2>
        <p className="muted">Sign in to continue</p>
        <input placeholder="Username" value={u} onChange={(e) => setU(e.target.value)} required />
        <input type="password" placeholder="Password" value={p} onChange={(e) => setP(e.target.value)} required />
        {err && <div className="toast err">{err}</div>}
        <button className="btn">Sign in</button>
        <p className="muted small">Demo: admin / admin123 &nbsp;•&nbsp; staff1 / staff123</p>
      </form>
    </div>
  );
}

function Dashboard({ t, admin }) {
  const [d] = useLoad("/dashboard", t);
  const [low] = useLoad("/low-stock", t);
  const x = d && !Array.isArray(d) ? d : {};
  return (
    <>
      <div className="cards">
        <Stat label="Total products" value={x.products?.n ?? "–"} />
        <Stat label="Low-stock items" value={x.low?.n ?? "–"} warn />
        {admin && <Stat label="Invoices this month" value={x.sales?.invoices ?? "–"} />}
        {admin && <Stat label="Sales this month" value={x.sales ? inr(x.sales.total) : "–"} />}
      </div>
      <div className="card">
        <h3>Items to reorder</h3>
        <Table rows={low} cols={[["sku","SKU"],["name","Product"],["current_stock","In stock"],["reorder_level","Reorder level"],["shortage","Shortage"]]} />
      </div>
    </>
  );
}

function Products({ t, admin, notify }) {
  const [rows, reload] = useLoad("/products", t);
  const [lk] = useLoad(admin ? "/lookups" : null, t);
  const run = (path, body, ok, done) =>
    api(path, t, body).then(() => { notify("ok", ok); done(); reload(); }).catch((e) => notify("err", e.message));
  const prodOpts = (Array.isArray(rows) ? rows : []).map((r) => [r.product_id, `${r.sku} – ${r.name}`]);
  const cols = [["sku","SKU"],["name","Product"],["category","Category"],["unit","Unit"],["gst_percent","GST %"],
                ["sell_price","Sell price", inr]];
  if (admin) cols.push(["cost_price","Cost price", inr], ["supplier","Supplier"]);
  return (
    <>
      {admin && (
        <div className="split">
          <Form title="Add product" button="Add product"
            fields={[
              { name: "sku", label: "SKU" }, { name: "name", label: "Name" },
              { name: "unit", label: "Unit", value: "pcs" },
              { name: "gst_percent", label: "GST %", type: "number" },
              { name: "reorder_level", label: "Reorder level", type: "number" },
              { name: "category_id", label: "Category", options: (lk?.categories || []).map((c) => [c.category_id, c.name]) },
              { name: "supplier_id", label: "Supplier", options: (lk?.suppliers || []).map((s) => [s.supplier_id, s.name]) },
              { name: "cost_price", label: "Cost price", type: "number" },
              { name: "sell_price", label: "Sell price", type: "number" },
            ]}
            onSubmit={(v, done) => run("/products", v, "Product added", done)} />
          <div>
            <Form title="Stock in (goods received)" button="Add stock"
              fields={[{ name: "product_id", label: "Product", options: prodOpts },
                       { name: "quantity", label: "Quantity", type: "number" }]}
              onSubmit={(v, done) => run("/stock-in", v, "Stock added", done)} />
            <Form title="Change price" button="Change price"
              fields={[{ name: "product_id", label: "Product", options: prodOpts },
                       { name: "cost_price", label: "New cost", type: "number" },
                       { name: "sell_price", label: "New sell price", type: "number" },
                       { name: "effective_date", label: "Effective from", type: "date" }]}
              onSubmit={(v, done) => run("/price", v, "Price changed", done)} />
          </div>
        </div>
      )}
      <div className="card"><h3>Products</h3><Table rows={rows} cols={cols} /></div>
    </>
  );
}

function Stock({ t }) {
  const [rows] = useLoad("/stock", t);
  return (
    <div className="card">
      <h3>Current stock</h3>
      <Table rows={rows} cols={[["sku","SKU"],["name","Product"],["category","Category"],["current_stock","In stock"],
                                ["reorder_level","Reorder level"],["status","Status", badge]]} />
    </div>
  );
}

function Invoices({ t, notify }) {
  const [list, reload] = useLoad("/invoices", t);
  const [prods] = useLoad("/products", t);
  const [customer, setCustomer] = useState("");
  const [lines, setLines] = useState([{ product_id: "", quantity: 1 }]);
  const [slip, setSlip] = useState(null);
  const setLine = (i, k, val) => setLines(lines.map((l, j) => (j === i ? { ...l, [k]: val } : l)));
  const view = (id) => api(`/invoice?id=${id}`, t).then(setSlip).catch((e) => notify("err", e.message));
  const create = (e) => {
    e.preventDefault();
    const items = lines.map((l) => ({ product_id: Number(l.product_id), quantity: Number(l.quantity) }));
    api("/invoices", t, { customer, items })
      .then((r) => {
        notify("ok", `Invoice #${r.invoice_id} created`);
        setCustomer(""); setLines([{ product_id: "", quantity: 1 }]); reload(); view(r.invoice_id);
      })
      .catch((x) => notify("err", x.message));
  };
  return (
    <>
      <form className="card" onSubmit={create}>
        <h3>New invoice</h3>
        <label>Customer name<input value={customer} onChange={(e) => setCustomer(e.target.value)} required /></label>
        {lines.map((l, i) => (
          <div className="line" key={i}>
            <select value={l.product_id} onChange={(e) => setLine(i, "product_id", e.target.value)} required>
              <option value="">Select product…</option>
              {(Array.isArray(prods) ? prods : []).map((p) => (
                <option key={p.product_id} value={p.product_id}>{p.sku} – {p.name} ({inr(p.sell_price)})</option>
              ))}
            </select>
            <input type="number" min="1" value={l.quantity} onChange={(e) => setLine(i, "quantity", e.target.value)} required />
            {lines.length > 1 && (
              <button type="button" className="btn ghost" onClick={() => setLines(lines.filter((_, j) => j !== i))}>✕</button>
            )}
          </div>
        ))}
        <div className="row">
          <button type="button" className="btn ghost" onClick={() => setLines([...lines, { product_id: "", quantity: 1 }])}>+ Add item</button>
          <button className="btn">Create invoice</button>
        </div>
      </form>

      {slip && slip.length > 0 && (
        <div className="card slip">
          <h3>Invoice #{slip[0].invoice_id} <span className="muted">{slip[0].invoice_date} • {slip[0].customer_name}</span></h3>
          <Table rows={slip} cols={[["product","Product"],["quantity","Qty"],["unit_price","Price", inr],["line_amount","Amount", inr],
                                    ["gst_percent","GST %"],["gst_amount","GST", inr],["line_total","Total", inr]]} />
          <div className="totals">
            <span>Subtotal {inr(slip[0].subtotal)}</span>
            <span>GST {inr(slip[0].gst_total)}</span>
            <strong>Grand total {inr(slip[0].grand_total)}</strong>
          </div>
        </div>
      )}

      <div className="card">
        <h3>Recent invoices</h3>
        <Table rows={list} cols={[["invoice_id","#"],["invoice_date","Date"],["customer_name","Customer"],["grand_total","Total", inr],
                                  ["invoice_id","", (v) => <button className="btn ghost sm" onClick={() => view(v)}>View</button>]]} />
      </div>
    </>
  );
}

function Reports({ t, admin, notify }) {
  const [m, setM] = useState(10);
  const [y, setY] = useState(2026);
  const [move] = useLoad(`/report/movement?month=${m}&year=${y}`, t);
  const [closing, reloadClosing] = useLoad(admin ? `/closing?month=${m}&year=${y}` : null, t);
  const runClosing = () =>
    api("/closing", t, { month: m, year: y })
      .then(() => { notify("ok", `Closing for ${MONTHS[m - 1]} ${y} done`); reloadClosing(); })
      .catch((e) => notify("err", e.message));
  return (
    <>
      <div className="card row">
        <label>Month
          <select value={m} onChange={(e) => setM(Number(e.target.value))}>
            {MONTHS.map((n, i) => <option key={n} value={i + 1}>{n}</option>)}
          </select>
        </label>
        <label>Year<input type="number" value={y} onChange={(e) => setY(Number(e.target.value))} /></label>
      </div>
      <div className="card">
        <h3>Monthly stock movement</h3>
        <Table rows={move} cols={[["sku","SKU"],["name","Product"],["total_in","In"],["total_out","Out"],["net_change","Net"]]} />
      </div>
      {admin && (
        <div className="card">
          <div className="row between">
            <h3>Monthly closing</h3>
            <button className="btn" onClick={runClosing}>Run closing for {MONTHS[m - 1]} {y}</button>
          </div>
          <Table rows={closing} cols={[["sku","SKU"],["name","Product"],["opening_qty","Opening"],["total_in","In"],["total_out","Out"],
                                       ["closing_qty","Closing"],["closing_value","Stock value", inr]]} />
        </div>
      )}
    </>
  );
}

function Mine({ t }) {
  const [rows] = useLoad("/my-transactions", t);
  return (
    <div className="card">
      <h3>My stock entries</h3>
      <Table rows={rows} cols={[["txn_date","Date"],["sku","SKU"],["product","Product"],["txn_type","Type"],["quantity","Qty"]]} />
    </div>
  );
}

function Audit({ t }) {
  const [rows] = useLoad("/audit", t);
  return (
    <div className="card">
      <h3>Audit log <span className="muted">(stored in MongoDB)</span></h3>
      <Table rows={rows} cols={[["ts","Time", (v) => new Date(v).toLocaleString()],["user","User"],["role","Role"],["action","Action"],
                                ["details","Details", (v) => <code>{JSON.stringify(v)}</code>]]} />
    </div>
  );
}

// ---------- app shell ----------
const NAV = {
  admin: [["dashboard","Dashboard"],["products","Products"],["stock","Stock"],["invoices","Invoices"],["reports","Reports"],["audit","Audit log"]],
  staff: [["dashboard","Dashboard"],["products","Products"],["stock","Stock"],["mine","My entries"],["reports","Reports"]],
};

export default function App() {
  const [auth, setAuth] = useState(() => JSON.parse(sessionStorage.getItem("auth") || "null"));
  const [page, setPage] = useState("dashboard");
  const [msg, setMsg] = useState(null);
  const notify = (type, text) => { setMsg({ type, text }); setTimeout(() => setMsg(null), 4000); };

  if (!auth) {
    return <Login onLogin={(a) => { sessionStorage.setItem("auth", JSON.stringify(a)); setAuth(a); }} />;
  }
  const t = auth.token;
  const admin = auth.user.role === "admin";
  const logout = () => { sessionStorage.removeItem("auth"); setAuth(null); setPage("dashboard"); };
  const title = NAV[auth.user.role].find((n) => n[0] === page)?.[1];

  return (
    <div className="app">
      <aside>
        <div className="brand">📦 Inventory</div>
        {NAV[auth.user.role].map(([id, label]) => (
          <button key={id} className={page === id ? "nav active" : "nav"} onClick={() => setPage(id)}>{label}</button>
        ))}
        <div className="who">
          <strong>{auth.user.username}</strong>
          <span className={`badge ${admin ? "ok" : "low"}`}>{auth.user.role}</span>
          <button className="btn ghost sm" onClick={logout}>Log out</button>
        </div>
      </aside>
      <main>
        <h1>{title}</h1>
        {msg && <div className={`toast ${msg.type}`}>{msg.text}</div>}
        {page === "dashboard" && <Dashboard t={t} admin={admin} />}
        {page === "products" && <Products t={t} admin={admin} notify={notify} />}
        {page === "stock" && <Stock t={t} />}
        {page === "invoices" && admin && <Invoices t={t} notify={notify} />}
        {page === "reports" && <Reports t={t} admin={admin} notify={notify} />}
        {page === "mine" && !admin && <Mine t={t} />}
        {page === "audit" && admin && <Audit t={t} />}
      </main>
    </div>
  );
}