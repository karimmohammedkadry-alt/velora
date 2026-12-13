import express from 'express';
import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import dotenv from 'dotenv';

dotenv.config();

const PORT = Number(process.env.PORT) || 3000;
const IS_PROD = process.env.NODE_ENV === 'production';
const SESSION_SECRET =
  process.env.SESSION_SECRET || crypto.randomBytes(32).toString('hex');

const DATA_DIR = path.resolve(process.cwd(), 'data');
const STORE_PATH = path.resolve(DATA_DIR, 'velora-store.json');

interface AdminRecord {
  name: string;
  email: string;
  salt: string;
  hash: string;
}

interface ProductRecord {
  id: string;
  sku: string;
  name: string;
  category: 'هوديز' | 'سويتبانتس';
  color: string;
  collection: string;
  price: number;
  cost: number;
  reorderPoint: number;
  sizes: Record<'S' | 'M' | 'L' | 'XL' | 'XXL', number>;
  updatedAt: string;
}

interface SaleLineRecord {
  productId: string;
  productName: string;
  sku: string;
  category: 'هوديز' | 'سويتبانتس';
  size: 'S' | 'M' | 'L' | 'XL' | 'XXL';
  quantity: number;
  unitPrice: number;
  unitCost: number;
}

interface InvoiceRecord {
  id: string;
  dateISO: string;
  customerName: string;
  paymentMethod: string;
  status: 'مكتمل' | 'مرتجع';
  discountPercent: number;
  totalAmount: number;
  items: SaleLineRecord[];
  notes?: string;
}

interface StoreData {
  admin: AdminRecord | null;
  products: ProductRecord[];
  invoices: InvoiceRecord[];
}

const VALID_CATEGORIES = new Set(['هوديز', 'سويتبانتس']);
const VALID_SIZES = ['S', 'M', 'L', 'XL', 'XXL'] as const;

function ensureStore(): StoreData {
  try {
    if (!fs.existsSync(DATA_DIR)) {
      fs.mkdirSync(DATA_DIR, { recursive: true });
    }
    if (!fs.existsSync(STORE_PATH)) {
      const empty: StoreData = { admin: null, products: [], invoices: [] };
      fs.writeFileSync(STORE_PATH, JSON.stringify(empty, null, 2), 'utf-8');
      return empty;
    }
    const raw = fs.readFileSync(STORE_PATH, 'utf-8');
    const parsed = JSON.parse(raw) as Partial<StoreData>;
    return {
      admin: parsed.admin ?? null,
      products: Array.isArray(parsed.products) ? parsed.products : [],
      invoices: Array.isArray(parsed.invoices) ? parsed.invoices : [],
    };
  } catch {
    return { admin: null, products: [], invoices: [] };
  }
}

let store: StoreData = ensureStore();

function saveStore(): void {
  if (!fs.existsSync(DATA_DIR)) {
    fs.mkdirSync(DATA_DIR, { recursive: true });
  }
  fs.writeFileSync(STORE_PATH, JSON.stringify(store, null, 2), 'utf-8');
}

function hashPassword(password: string, saltHex?: string): { salt: string; hash: string } {
  const salt = saltHex || crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return { salt, hash: derived };
}

function verifyScrypt(password: string, salt: string, expectedHash: string): boolean {
  const { hash } = hashPassword(password, salt);
  const a = Buffer.from(hash, 'hex');
  const b = Buffer.from(expectedHash, 'hex');
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

function verifyPlainSecret(input: string, expected: string): boolean {
  const a = crypto.createHash('sha256').update(input).digest();
  const b = crypto.createHash('sha256').update(expected).digest();
  return crypto.timingSafeEqual(a, b);
}

interface SessionPayload {
  email: string;
  name: string;
  exp: number;
}

function signToken(payload: SessionPayload): string {
  const encoded = Buffer.from(JSON.stringify(payload), 'utf-8').toString('base64url');
  const sig = crypto
    .createHmac('sha256', SESSION_SECRET)
    .update(encoded)
    .digest('base64url');
  return `${encoded}.${sig}`;
}

function verifyToken(token: string): SessionPayload | null {
  const parts = token.split('.');
  if (parts.length !== 2) return null;
  const [encoded, sig] = parts;
  if (!encoded || !sig) return null;
  const expectedSig = crypto
    .createHmac('sha256', SESSION_SECRET)
    .update(encoded)
    .digest('base64url');
  const a = Buffer.from(sig);
  const b = Buffer.from(expectedSig);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
    return null;
  }
  try {
    const parsed = JSON.parse(
      Buffer.from(encoded, 'base64url').toString('utf-8')
    ) as SessionPayload;
    if (!parsed.exp || Date.now() > parsed.exp) return null;
    return parsed;
  } catch {
    return null;
  }
}

interface AuthedRequest extends express.Request {
  user?: { email: string; name: string };
}

function requireAuth(
  req: AuthedRequest,
  res: express.Response,
  next: express.NextFunction
): void {
  const authHeader = req.headers.authorization || '';
  if (!authHeader.startsWith('Bearer ')) {
    res.status(401).json({ error: 'يرجى تسجيل الدخول للمتابعة' });
    return;
  }
  const token = authHeader.slice(7).trim();
  const payload = verifyToken(token);
  if (!payload) {
    res.status(401).json({ error: 'انتهت صلاحية الجلسة، يرجى تسجيل الدخول مرة أخرى' });
    return;
  }
  req.user = { email: payload.email, name: payload.name };
  next();
}

function getEnvPasscode(): string {
  return (process.env.VELORA_ADMIN_PASSCODE || '').trim();
}

async function startServer() {
  const app = express();
  app.use(express.json({ limit: '1mb' }));

  // The legacy JSON API is intentionally disabled. Dashboard authentication and read access now use Supabase.
  app.use('/api', (_req, res) => {
    res.status(410).json({ error: 'تم إيقاف API المحلي القديم. استخدم Supabase.' });
  });

  // Auth status
  app.get('/api/auth/status', (_req, res) => {
    const envPasscode = getEnvPasscode();
    const envPasscodeConfigured = envPasscode.length > 0;
    const setupRequired = !envPasscodeConfigured && !store.admin;
    res.json({ setupRequired, envPasscodeConfigured });
  });

  // First-run admin setup
  app.post('/api/auth/setup', (req, res) => {
    const envPasscode = getEnvPasscode();
    if (envPasscode.length > 0 || store.admin) {
      res.status(403).json({ error: 'تم إعداد حساب الإدارة مسبقاً' });
      return;
    }

    const name = String(req.body?.name || '').trim();
    const email = String(req.body?.email || '').trim().toLowerCase();
    const password = String(req.body?.password || '');

    if (!name || name.length < 2) {
      res.status(400).json({ error: 'يرجى إدخال اسم المسؤول' });
      return;
    }
    if (!email || !email.includes('@')) {
      res.status(400).json({ error: 'يرجى إدخال بريد إلكتروني صحيح' });
      return;
    }
    if (password.length < 6) {
      res.status(400).json({ error: 'كلمة المرور يجب أن تكون 6 أحرف على الأقل' });
      return;
    }

    const { salt, hash } = hashPassword(password);
    store.admin = { name, email, salt, hash };
    saveStore();

    const token = signToken({
      email,
      name,
      exp: Date.now() + 1000 * 60 * 60 * 24 * 7,
    });
    res.status(201).json({ token, user: { name, email } });
  });

  // Login
  app.post('/api/auth/login', (req, res) => {
    const envPasscode = getEnvPasscode();
    const email = String(req.body?.email || '').trim().toLowerCase();
    const password = String(req.body?.password || '');

    if (envPasscode.length > 0) {
      if (!verifyPlainSecret(password, envPasscode)) {
        res.status(401).json({ error: 'بيانات الدخول غير صحيحة' });
        return;
      }
      const displayEmail = email || 'admin@velora.store';
      const token = signToken({
        email: displayEmail,
        name: 'مدير المتجر',
        exp: Date.now() + 1000 * 60 * 60 * 24 * 7,
      });
      res.json({ token, user: { name: 'مدير المتجر', email: displayEmail } });
      return;
    }

    if (!store.admin) {
      res.status(400).json({ error: 'يرجى إعداد حساب الإدارة أولاً' });
      return;
    }

    if (
      email !== store.admin.email ||
      !verifyScrypt(password, store.admin.salt, store.admin.hash)
    ) {
      res.status(401).json({ error: 'البريد الإلكتروني أو كلمة المرور غير صحيحة' });
      return;
    }

    const token = signToken({
      email: store.admin.email,
      name: store.admin.name,
      exp: Date.now() + 1000 * 60 * 60 * 24 * 7,
    });
    res.json({
      token,
      user: { name: store.admin.name, email: store.admin.email },
    });
  });

  app.get('/api/auth/me', requireAuth, (req: AuthedRequest, res) => {
    res.json({ user: req.user });
  });

  // Protected Store Data
  app.get('/api/store', requireAuth, (_req, res) => {
    res.json({
      products: store.products,
      invoices: store.invoices,
    });
  });

  // Create Product
  app.post('/api/products', requireAuth, (req, res) => {
    const body = req.body || {};
    const name = String(body.name || '').trim();
    const sku = String(body.sku || '').trim().toUpperCase();
    const category = String(body.category || '').trim();
    const color = String(body.color || 'أسود').trim();
    const collection = String(body.collection || 'أساسي').trim();
    const price = Number(body.price);
    const cost = Number(body.cost);
    const reorderPoint = Math.max(1, Number(body.reorderPoint) || 3);

    if (!name || !sku || !VALID_CATEGORIES.has(category)) {
      res.status(400).json({ error: 'بيانات الصنف غير مكتملة أو الفئة غير صالحة' });
      return;
    }
    if (!Number.isFinite(price) || price <= 0 || !Number.isFinite(cost) || cost < 0) {
      res.status(400).json({ error: 'يرجى إدخال سعر بيع وتكلفة صحيحين' });
      return;
    }

    const sizes = { S: 0, M: 0, L: 0, XL: 0, XXL: 0 };
    for (const sz of VALID_SIZES) {
      const val = Number(body.sizes?.[sz] ?? 0);
      sizes[sz] = Number.isFinite(val) && val >= 0 ? Math.floor(val) : 0;
    }

    const product: ProductRecord = {
      id: `prd-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
      sku,
      name,
      category: category as 'هوديز' | 'سويتبانتس',
      color,
      collection,
      price,
      cost,
      reorderPoint,
      sizes,
      updatedAt: new Date().toISOString(),
    };

    store.products = [product, ...store.products];
    saveStore();
    res.status(201).json({ product });
  });

  // Update Product
  app.put('/api/products/:id', requireAuth, (req, res) => {
    const { id } = req.params;
    const idx = store.products.findIndex((p) => p.id === id);
    if (idx === -1) {
      res.status(404).json({ error: 'الصنف غير موجود' });
      return;
    }

    const body = req.body || {};
    const name = String(body.name || '').trim();
    const sku = String(body.sku || '').trim().toUpperCase();
    const category = String(body.category || '').trim();
    const color = String(body.color || 'أسود').trim();
    const collection = String(body.collection || 'أساسي').trim();
    const price = Number(body.price);
    const cost = Number(body.cost);
    const reorderPoint = Math.max(1, Number(body.reorderPoint) || 3);

    if (!name || !sku || !VALID_CATEGORIES.has(category)) {
      res.status(400).json({ error: 'بيانات الصنف غير مكتملة' });
      return;
    }
    if (!Number.isFinite(price) || price <= 0 || !Number.isFinite(cost) || cost < 0) {
      res.status(400).json({ error: 'السعر أو التكلفة غير صالحة' });
      return;
    }

    const sizes = { S: 0, M: 0, L: 0, XL: 0, XXL: 0 };
    for (const sz of VALID_SIZES) {
      const val = Number(body.sizes?.[sz] ?? 0);
      sizes[sz] = Number.isFinite(val) && val >= 0 ? Math.floor(val) : 0;
    }

    const updated: ProductRecord = {
      ...store.products[idx],
      sku,
      name,
      category: category as 'هوديز' | 'سويتبانتس',
      color,
      collection,
      price,
      cost,
      reorderPoint,
      sizes,
      updatedAt: new Date().toISOString(),
    };
    store.products[idx] = updated;
    saveStore();
    res.json({ product: updated });
  });

  // Quick size adjust
  app.patch('/api/products/:id/size', requireAuth, (req, res) => {
    const { id } = req.params;
    const size = req.body?.size as 'S' | 'M' | 'L' | 'XL' | 'XXL';
    const delta = Number(req.body?.delta);
    if (!VALID_SIZES.includes(size) || !Number.isFinite(delta)) {
      res.status(400).json({ error: 'معاملات تعديل المقاس غير صالحة' });
      return;
    }
    const idx = store.products.findIndex((p) => p.id === id);
    if (idx === -1) {
      res.status(404).json({ error: 'الصنف غير موجود' });
      return;
    }
    const current = store.products[idx].sizes[size] || 0;
    store.products[idx].sizes[size] = Math.max(0, current + Math.trunc(delta));
    store.products[idx].updatedAt = new Date().toISOString();
    saveStore();
    res.json({ product: store.products[idx] });
  });

  // Restock multiple sizes
  app.patch('/api/products/:id/restock', requireAuth, (req, res) => {
    const { id } = req.params;
    const additions = req.body?.additions || {};
    const idx = store.products.findIndex((p) => p.id === id);
    if (idx === -1) {
      res.status(404).json({ error: 'الصنف غير موجود' });
      return;
    }
    for (const sz of VALID_SIZES) {
      const add = Number(additions[sz] || 0);
      if (Number.isFinite(add) && add > 0) {
        store.products[idx].sizes[sz] =
          (store.products[idx].sizes[sz] || 0) + Math.floor(add);
      }
    }
    store.products[idx].updatedAt = new Date().toISOString();
    saveStore();
    res.json({ product: store.products[idx] });
  });

  // Delete product
  app.delete('/api/products/:id', requireAuth, (req, res) => {
    const { id } = req.params;
    store.products = store.products.filter((p) => p.id !== id);
    saveStore();
    res.json({ ok: true });
  });

  // Create Sale Invoice (atomic stock deduction)
  app.post('/api/invoices', requireAuth, (req, res) => {
    const body = req.body || {};
    const rawItems = Array.isArray(body.items) ? body.items : [];
    if (rawItems.length === 0) {
      res.status(400).json({ error: 'يجب إضافة صنف واحد على الأقل' });
      return;
    }

    const discountPercent = Math.min(50, Math.max(0, Number(body.discountPercent) || 0));
    const customerName = String(body.customerName || '').trim() || 'عميل مباشر';
    const paymentMethod = String(body.paymentMethod || 'كاش').trim();
    const notes = String(body.notes || '').trim() || undefined;

    // Validate stock availability cumulatively across items
    const requiredByKey = new Map<string, number>();
    const validatedItems: SaleLineRecord[] = [];

    for (const raw of rawItems) {
      const productId = String(raw.productId || '');
      const size = raw.size as 'S' | 'M' | 'L' | 'XL' | 'XXL';
      const quantity = Math.floor(Number(raw.quantity));
      const prod = store.products.find((p) => p.id === productId);
      if (!prod || !VALID_SIZES.includes(size) || !Number.isFinite(quantity) || quantity <= 0) {
        res.status(400).json({ error: 'تفاصيل الصنف أو المقاس غير صالحة' });
        return;
      }
      const key = `${productId}:${size}`;
      const nextReq = (requiredByKey.get(key) || 0) + quantity;
      if (nextReq > (prod.sizes[size] || 0)) {
        res.status(400).json({
          error: `الكمية المطلوبة من "${prod.name}" مقاس (${size}) تتجاوز الرصيد المتاح`,
        });
        return;
      }
      requiredByKey.set(key, nextReq);
      validatedItems.push({
        productId: prod.id,
        productName: prod.name,
        sku: prod.sku,
        category: prod.category,
        size,
        quantity,
        unitPrice: prod.price,
        unitCost: prod.cost,
      });
    }

    // Deduct stock
    for (const item of validatedItems) {
      const prod = store.products.find((p) => p.id === item.productId);
      if (prod) {
        prod.sizes[item.size] = Math.max(0, (prod.sizes[item.size] || 0) - item.quantity);
        prod.updatedAt = new Date().toISOString();
      }
    }

    const subtotal = validatedItems.reduce(
      (s, i) => s + i.unitPrice * i.quantity,
      0
    );
    const totalAmount = Math.round(subtotal * (1 - discountPercent / 100));
    const invoiceNum = 1001 + store.invoices.length;

    const invoice: InvoiceRecord = {
      id: `VLR-${invoiceNum}`,
      dateISO: new Date().toISOString(),
      customerName,
      paymentMethod,
      status: 'مكتمل',
      discountPercent,
      totalAmount,
      items: validatedItems,
      notes,
    };

    store.invoices = [invoice, ...store.invoices];
    saveStore();
    res.status(201).json({ invoice, products: store.products });
  });

  // Return Invoice (atomic stock restoration)
  app.post('/api/invoices/:id/return', requireAuth, (req, res) => {
    const { id } = req.params;
    const inv = store.invoices.find((i) => i.id === id);
    if (!inv) {
      res.status(404).json({ error: 'الفاتورة غير موجودة' });
      return;
    }
    if (inv.status === 'مرتجع') {
      res.status(400).json({ error: 'الفاتورة مسجلة كمرتجع بالفعل' });
      return;
    }

    inv.status = 'مرتجع';
    for (const item of inv.items) {
      const prod = store.products.find((p) => p.id === item.productId);
      if (prod) {
        prod.sizes[item.size] = (prod.sizes[item.size] || 0) + item.quantity;
        prod.updatedAt = new Date().toISOString();
      }
    }
    saveStore();
    res.json({ invoice: inv, products: store.products });
  });

  // Reset all products and invoices to zero
  app.post('/api/store/reset', requireAuth, (_req, res) => {
    store.products = [];
    store.invoices = [];
    saveStore();
    res.json({ products: [], invoices: [] });
  });

  // Serve the complete workspace so Store, Dashboard, and the launcher share one origin.
  // The API and dashboard data remain rooted in the Dashboard working directory.
  const workspaceRoot = path.resolve(process.cwd(), '..');
  app.use(express.static(workspaceRoot, { index: false, fallthrough: true }));
  app.get('*', (req, res) => {
    if (req.path.startsWith('/api/')) {
      res.status(404).json({ error: 'المسار غير موجود' });
      return;
    }
    res.sendFile(path.join(workspaceRoot, 'index.html'));
  });

  app.listen(PORT, '0.0.0.0', () => {
    console.log(`Velora server running on http://0.0.0.0:${PORT}`);
  });
}

startServer();
