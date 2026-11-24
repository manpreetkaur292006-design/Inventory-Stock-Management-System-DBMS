require('dotenv').config();
const http = require('http');
const crypto = require('crypto');
const mysql = require('mysql2/promise');
const { MongoClient } = require('mongodb');

const PORT = process.env.PORT || 5000;

// ---------- MySQL: one connection pool per MySQL account ----------
// The DATABASE decides what each account may do (RBAC from 06_security.sql)
function makePool(user, password) {
  return mysql.createPool({
    host: process.env.DB_HOST || 'localhost',
    user,
    password,
    database: 'inventory_db',
    dateStrings: true,
    decimalNumbers: true,
    connectionLimit: 5,
  });
}
const pools = {
  login: makePool(process.env.LOGIN_USER, process.env.LOGIN_PASS), // can only run sp_login
  admin: makePool(process.env.ADMIN_USER, process.env.ADMIN_PASS), // admin_role
  staff: makePool(process.env.STAFF_USER, process.env.STAFF_PASS), // staff_role (read-only)
};

// ---------- MongoDB: audit logs and invoice snapshots ----------
let mongoDb = null;
(async () => {
  try {
    const client = new MongoClient(process.env.MONGO_URL || 'mongodb://localhost:27017', {
      serverSelectionTimeoutMS: 3000,
    });
    await client.connect();
    mongoDb = client.db('inventory_logs');
    console.log('MongoDB connected');
  } catch (e) {
    console.log('MongoDB not available (app still works):', e.message);
  }
})();

async function audit(user, action, details) {
  if (!mongoDb) return;
  try {
    await mongoDb.collection('audit_logs').insertOne({
      ts: new Date(),
      user: user.username,
      role: user.role,
      action,
      details,
    });
  } catch (e) {
    /* logging must never break the app */
  }
}

// ---------- tiny session store: token -> user ----------
const sessions = new Map();
function getUser(req) {
  const h = req.headers['authorization'] || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : null;
  return token ? sessions.get(token) : null;
}

// ---------- helpers ----------
function send(res, status, data) {
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  });
  res.end(status === 204 ? '' : JSON.stringify(data));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', (chunk) => {
      raw += chunk;
      if (raw.length > 1e6) req.destroy();
    });
    req.on('end', () => {
      try {
        resolve(raw ? JSON.parse(raw) : {});
      } catch (e) {
        reject(Object.assign(new Error('Invalid JSON'), { status: 400 }));
      }
    });
  });
}

// ---------- the server ----------
const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') return send(res, 204, {});

  const url = new URL(req.url, 'http://localhost');
  const path = url.pathname;
  const q = url.searchParams;
  const route = `${req.method} ${path}`;

  try {
    // ----- public routes -----
    if (route === 'GET /api/health') {
      return send(res, 200, { ok: true, mongo: !!mongoDb });
    }

    if (route === 'POST /api/login') {
      const { username, password } = await readBody(req);
      const [rows] = await pools.login.query('CALL sp_login(?, ?)', [username || '', password || '']);
      const found = rows[0][0];
      if (!found) return send(res, 401, { error: 'Wrong username or password' });
      const token = crypto.randomBytes(24).toString('hex');
      sessions.set(token, found);
      await audit(found, 'LOGIN', {});
      return send(res, 200, { token, user: found });
    }

    // ----- everything below needs a logged-in user -----
    const user = getUser(req);
    if (!user) return send(res, 401, { error: 'Please log in' });

    const isAdmin = user.role === 'admin';
    const db = isAdmin ? pools.admin : pools.staff; // the DB enforces the real permissions
    const adminOnly = () => {
      if (!isAdmin) throw Object.assign(new Error('Admin access required'), { status: 403 });
    };

    // ----- both roles -----
    if (route === 'GET /api/dashboard') {
      const out = {};
      if (isAdmin) {
        [[out.products]] = await db.query('SELECT COUNT(*) AS n FROM product');
        [[out.sales]] = await db.query(
          `SELECT COUNT(*) AS invoices, COALESCE(SUM(grand_total),0) AS total
             FROM invoice WHERE invoice_date >= DATE_FORMAT(CURDATE(), '%Y-%m-01')`
        );
      } else {
        [[out.products]] = await db.query('SELECT COUNT(*) AS n FROM v_product_catalog');
      }
      [[out.low]] = await db.query('SELECT COUNT(*) AS n FROM v_low_stock');
      return send(res, 200, out);
    }

    if (route === 'GET /api/stock') {
      const [rows] = await db.query('SELECT * FROM v_current_stock ORDER BY sku');
      return send(res, 200, rows);
    }

    if (route === 'GET /api/low-stock') {
      const [rows] = await db.query('SELECT * FROM v_low_stock ORDER BY shortage DESC');
      return send(res, 200, rows);
    }

    if (route === 'GET /api/products') {
      const sql = isAdmin
        ? `SELECT p.product_id, p.sku, p.name, c.name AS category, s.name AS supplier, p.unit,
                  p.gst_percent, p.reorder_level, pp.cost_price, pp.sell_price
             FROM product p
             JOIN category c ON c.category_id = p.category_id
             JOIN supplier s ON s.supplier_id = p.supplier_id
             LEFT JOIN product_price pp ON pp.product_id = p.product_id
                  AND CURDATE() BETWEEN pp.valid_from AND COALESCE(pp.valid_to, '9999-12-31')
            ORDER BY p.sku`
        : 'SELECT * FROM v_product_catalog ORDER BY sku';
      const [rows] = await db.query(sql);
      return send(res, 200, rows);
    }

    if (route === 'GET /api/report/movement') {
      const [rows] = await db.query('CALL sp_monthly_movement(?, ?)', [
        Number(q.get('month')),
        Number(q.get('year')),
      ]);
      return send(res, 200, rows[0]);
    }

    // ----- staff only: own records -----
    if (route === 'GET /api/my-transactions') {
      const [rows] = await db.query('SELECT * FROM v_my_transactions ORDER BY txn_date DESC');
      return send(res, 200, rows);
    }

    // ----- admin only -----
    if (route === 'GET /api/lookups') {
      adminOnly();
      const [categories] = await db.query('SELECT category_id, name FROM category ORDER BY name');
      const [suppliers] = await db.query('SELECT supplier_id, name FROM supplier ORDER BY name');
      return send(res, 200, { categories, suppliers });
    }

    if (route === 'GET /api/invoices') {
      adminOnly();
      const [rows] = await db.query(
        `SELECT invoice_id, customer_name, invoice_date, subtotal, gst_total, grand_total
           FROM invoice ORDER BY invoice_id DESC LIMIT 50`
      );
      return send(res, 200, rows);
    }

    if (route === 'GET /api/invoice') {
      adminOnly();
      const [rows] = await db.query('CALL sp_invoice_slip(?)', [Number(q.get('id'))]);
      return send(res, 200, rows[0]);
    }

    if (route === 'POST /api/invoices') {
      adminOnly();
      const { customer, items } = await readBody(req);
      if (!customer || !Array.isArray(items) || items.length === 0) {
        return send(res, 400, { error: 'Customer name and at least one item are required' });
      }
      const [rows] = await db.query('CALL sp_create_invoice(?, ?, ?)', [
        customer,
        user.user_id,
        JSON.stringify(items),
      ]);
      const invoiceId = rows[0][0].invoice_id;
      await audit(user, 'CREATE_INVOICE', { invoiceId, customer, items });
      // keep a JSON copy of the bill in MongoDB
      if (mongoDb) {
        try {
          const [slip] = await db.query('CALL sp_invoice_slip(?)', [invoiceId]);
          await mongoDb.collection('invoice_snapshots').insertOne({
            invoice_id: invoiceId,
            created_at: new Date(),
            created_by: user.username,
            lines: slip[0],
          });
        } catch (e) {
          /* snapshot is optional */
        }
      }
      return send(res, 200, { invoice_id: invoiceId });
    }

    if (route === 'POST /api/stock-in') {
      adminOnly();
      const { product_id, quantity } = await readBody(req);
      const [rows] = await db.query('CALL sp_stock_in(?, ?, ?)', [
        Number(product_id),
        Number(quantity),
        user.user_id,
      ]);
      await audit(user, 'STOCK_IN', { product_id, quantity });
      return send(res, 200, rows[0][0]);
    }

    if (route === 'POST /api/products') {
      adminOnly();
      const b = await readBody(req);
      const [rows] = await db.query('CALL sp_add_product(?,?,?,?,?,?,?,?,?)', [
        b.sku, b.name, b.unit || 'pcs', Number(b.gst_percent), Number(b.reorder_level),
        Number(b.category_id), Number(b.supplier_id), Number(b.cost_price), Number(b.sell_price),
      ]);
      await audit(user, 'ADD_PRODUCT', b);
      return send(res, 200, rows[0][0]);
    }

    if (route === 'POST /api/price') {
      adminOnly();
      const b = await readBody(req);
      const [rows] = await db.query('CALL sp_change_price(?,?,?,?)', [
        Number(b.product_id), Number(b.cost_price), Number(b.sell_price), b.effective_date,
      ]);
      await audit(user, 'CHANGE_PRICE', b);
      return send(res, 200, rows[0]);
    }

    if (route === 'POST /api/closing') {
      adminOnly();
      const { month, year } = await readBody(req);
      const [rows] = await db.query('CALL sp_monthly_closing(?, ?)', [Number(month), Number(year)]);
      await audit(user, 'MONTHLY_CLOSING', { month, year });
      return send(res, 200, rows[0]);
    }

    if (route === 'GET /api/closing') {
      adminOnly();
      const [rows] = await db.query(
        `SELECT mc.*, p.sku, p.name FROM monthly_closing mc
           JOIN product p ON p.product_id = mc.product_id
          WHERE mc.month = ? AND mc.year = ? ORDER BY p.sku`,
        [Number(q.get('month')), Number(q.get('year'))]
      );
      return send(res, 200, rows);
    }

    if (route === 'GET /api/audit') {
      adminOnly();
      if (!mongoDb) return send(res, 200, []);
      const logs = await mongoDb.collection('audit_logs').find().sort({ ts: -1 }).limit(50).toArray();
      return send(res, 200, logs);
    }

    return send(res, 404, { error: 'Route not found' });
  } catch (err) {
    // MySQL permission errors -> 403, everything else -> 400 with the DB's own message
    const status = err.status || ([1142, 1370, 1044, 1045].includes(err.errno) ? 403 : 400);
    return send(res, status, { error: err.sqlMessage || err.message });
  }
});

server.listen(PORT, () => console.log(`Backend running on http://localhost:${PORT}`));