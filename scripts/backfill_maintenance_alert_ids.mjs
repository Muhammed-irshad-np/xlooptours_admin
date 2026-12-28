#!/usr/bin/env node
// One-time backfill for maintenance records saved before alert IDs and
// drivers were stored. On every vehicle it fills in, where missing:
//   - alertId        on services of a type that raises alerts (the derived
//                    ID the app already shows for them), and on extensions
//                    (the ID of the latest service of their type on or
//                    before them)
//   - closesAlertId  on those services (the alert of the latest service of
//                    their type on an earlier day)
//   - driverId / driverName on services, extensions and follow-up visits
//                    (the vehicle's tafweed holder on that date)
// Values already stored are never changed.
//
//   node scripts/backfill_maintenance_alert_ids.mjs --project xloop-tours-dev            # dry run
//   node scripts/backfill_maintenance_alert_ids.mjs --project xloop-tours-dev --apply    # write
//   node scripts/backfill_maintenance_alert_ids.mjs --selftest                           # check the ID formula
//
// Auth: uses `gcloud auth print-access-token` (Firestore REST API).
// Each vehicle is written with an updateTime precondition, so an edit made in
// the app meanwhile is never overwritten (that vehicle fails; re-run).
//
// The rules mirror lib/features/vehicle/domain/entities/maintenance_alert_id.dart;
// keep the two in step.

import { execSync } from 'node:child_process';

// ── Alert ID formula (same as MaintenanceAlertId) ───────────────────────────
const ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

function derive(seed) {
  let h = 0x811c9dc5;
  for (let i = 0; i < seed.length; i++) {
    h ^= seed.charCodeAt(i);
    h = Math.imul(h, 16777619) >>> 0;
  }
  let out = 'MA-';
  for (let i = 0; i < 6; i++) {
    out += ALPHABET[h & 31];
    h >>>= 5;
  }
  return out;
}

// A stored date string as Dart's DateTime.parse reads it: wall-clock fields,
// UTC when it carries a zone. Dates the app writes have no zone (local) or Z.
function parseDate(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?)?\s*(Z|[+-]\d{2}:?\d{2})?$/.exec(s ?? '');
  if (!m) return null;
  let [y, mo, d, h, mi, sec] = [m[1], m[2], m[3], m[4] ?? 0, m[5] ?? 0, m[6] ?? 0].map(Number);
  const ms = Number((m[7] ?? '0').padEnd(3, '0').slice(0, 3));
  const zone = m[8];
  let utc = false;
  if (zone) {
    utc = true;
    if (zone !== 'Z') {
      const sign = zone[0] === '-' ? -1 : 1;
      const [zh, zm] = zone.slice(1).replace(':', '').match(/(\d{2})(\d{2})/).slice(1).map(Number);
      const t = new Date(Date.UTC(y, mo - 1, d, h, mi, sec, ms) - sign * (zh * 60 + zm) * 60000);
      [y, mo, d, h, mi, sec] = [t.getUTCFullYear(), t.getUTCMonth() + 1, t.getUTCDate(), t.getUTCHours(), t.getUTCMinutes(), t.getUTCSeconds()];
    }
  }
  const two = (n) => String(n).padStart(2, '0');
  return {
    key: `${y}-${two(mo)}-${two(d)}T${two(h)}:${two(mi)}:${two(sec)}.${String(ms).padStart(3, '0')}${utc ? 'Z' : ''}`,
    day: y * 10000 + mo * 100 + d,
    // For ordering only: local dates are read as Saudi time (UTC+3), as the app does.
    instant: Date.UTC(y, mo - 1, d, h, mi, sec, ms) - (utc ? 0 : 3 * 3600000),
  };
}

const derivedId = (vehicleId, serviceType, dateStr, mileage) =>
  derive(`${vehicleId}|${(serviceType ?? '').toLowerCase().trim()}|${parseDate(dateStr).key}|${mileage}`);

function typeKey(t) {
  t = t.toLowerCase().trim();
  return ['engine oil', 'engine oil change', 'oil filter', 'engine oil & filter'].includes(t)
    ? 'engine oil & filter'
    : t;
}

// Vectors shared with test/features/vehicle/domain/maintenance_alert_id_test.dart.
const SELFTEST = [
  [['veh1', 'Engine Oil', '2026-11-01T00:00:00.000', 10000], 'MA-T9Q4GP'],
  [['veh1', 'Engine Oil', '2026-11-01T10:22:33.123456', 15000], 'MA-MFSMDP'],
  [['abc', 'Gear Oil', '2026-01-05T08:00:00.000Z', 0], 'MA-W97VEG'],
];
if (process.argv.includes('--selftest')) {
  for (const [args, want] of SELFTEST) {
    const got = derivedId(...args);
    console.log(`${got}  ${want === got ? 'ok' : `expected ${want}`}  ${JSON.stringify(args)}`);
  }
  process.exit(0);
}

// ── Firestore ───────────────────────────────────────────────────────────────
const args = process.argv.slice(2);
const project = args[args.indexOf('--project') + 1];
const apply = args.includes('--apply');
if (!args.includes('--project') || !project || project.startsWith('--')) {
  console.error('Usage: --project <firebase-project-id> [--apply] | --selftest');
  process.exit(1);
}

const token = execSync('gcloud auth print-access-token').toString().trim();
const root = `projects/${project}/databases/(default)/documents`;
const api = `https://firestore.googleapis.com/v1/${root}`;
const headers = { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' };

async function call(url, init = {}) {
  const res = await fetch(url, { headers, ...init });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`${res.status} ${JSON.stringify(body)}`);
  return body;
}

async function listAll(collection, fields) {
  const docs = [];
  let pageToken;
  do {
    const q = new URLSearchParams({ pageSize: '300' });
    for (const f of fields) q.append('mask.fieldPaths', f);
    if (pageToken) q.set('pageToken', pageToken);
    const page = await call(`${api}/${collection}?${q}`);
    docs.push(...(page.documents ?? []));
    pageToken = page.nextPageToken;
  } while (pageToken);
  return docs;
}

const str = (v) => v?.stringValue ?? null;
const int = (v) => (v?.integerValue != null ? Number(v.integerValue) : v?.doubleValue != null ? Math.trunc(v.doubleValue) : 0);
const arr = (v) => v?.arrayValue?.values ?? [];
const fieldsOf = (v) => v?.mapValue?.fields ?? null;
const sv = (s) => ({ stringValue: s });

// ── Reference data ──────────────────────────────────────────────────────────
const employees = new Map();
for (const d of await listAll('employees', ['fullName'])) {
  employees.set(d.name.split('/').pop(), (str(d.fields?.fullName) ?? '').trim() || null);
}

const alertKeys = new Set();
for (const d of await listAll('maintenance_types', ['name', 'triggerType'])) {
  const name = str(d.fields?.name);
  const trigger = str(d.fields?.triggerType) ?? 'odometer';
  if (name && trigger !== 'none') alertKeys.add(typeKey(name));
}

// Typed (legacy) maintenance fields, named as the alert checker names them.
const TYPED = {
  engineOil: 'Engine Oil', gearOil: 'Gear Oil', housingOil: 'Housing Oil', tyreChange: 'Tyre Change',
  batteryChange: 'Battery Change', brakePads: 'Brake Pads', airFilter: 'Air Filter', acService: 'AC Service',
  wheelAlignment: 'Wheel Alignment', sparkPlugs: 'Spark Plugs', coolantFlush: 'Coolant Flush',
  wiperBlades: 'Wiper Blades', timingBelt: 'Timing Belt', transmissionFluid: 'Transmission Fluid',
  brakeFluid: 'Brake Fluid', fuelFilter: 'Fuel Filter',
};

// ── Per vehicle ─────────────────────────────────────────────────────────────
function driverIdAt(tafweedHistory, tafweeds, dateStr) {
  const day = parseDate(dateStr)?.day;
  if (day == null) return null;
  const read = (v) => {
    const f = fieldsOf(v) ?? {};
    const issued = parseDate(str(f.issuedDate));
    const expiry = parseDate(str(f.expiryDate));
    return issued && expiry ? { driverId: str(f.driverId), issued, expiry } : null;
  };
  const latestIssued = (list, test) => {
    let best = null;
    for (const t of list) {
      if (!t || !t.driverId || !test(t)) continue;
      if (!best || t.issued.instant >= best.issued.instant) best = t;
    }
    return best;
  };
  const all = [...tafweedHistory, ...tafweeds].map(read);
  const covering = latestIssued(all, (t) => day >= t.issued.day && day <= t.expiry.day);
  if (covering) return covering.driverId;
  return latestIssued(tafweeds.map(read), (t) => day >= t.issued.day)?.driverId ?? null;
}

const report = [];
const writes = [];
const unknownDrivers = new Set();

for (const doc of await listAll('vehicles', ['plateNumber', 'maintenanceHistory', 'maintenance', 'tafweeds', 'tafweedHistory'])) {
  const vehicleId = doc.name.split('/').pop();
  const f = doc.fields ?? {};
  const plate = str(f.plateNumber) ?? vehicleId;
  const tafweeds = arr(f.tafweeds);
  const tafweedHistory = arr(f.tafweedHistory);
  const historyValues = arr(f.maintenanceHistory);
  const typedFields = fieldsOf(f.maintenance);

  const changes = [];
  const set = (recFields, name, value, label) => {
    if (value == null || str(recFields[name])) return false;
    recFields[name] = sv(value);
    changes.push(label);
    return true;
  };
  const stampDriver = (recFields, dateStr, what) => {
    if (str(recFields.driverName) || str(recFields.driverId)) return;
    const id = driverIdAt(tafweedHistory, tafweeds, dateStr);
    if (!id) return;
    const name = employees.get(id) ?? null;
    if (!name) unknownDrivers.add(id);
    set(recFields, 'driverId', id, null);
    if (name) set(recFields, 'driverName', name, null);
    changes.push(`${what} driver → ${name ?? `(unknown employee ${id})`}`);
  };

  // Records of the flat history, with what the rules need.
  const recs = historyValues
    .map((v, index) => {
      const rf = fieldsOf(v);
      if (!rf) return null;
      const type = str(rf.serviceType);
      const date = parseDate(str(rf.date));
      if (!type || !date) return { rf, index, skip: true };
      const isExt = type.startsWith('Extension:');
      return {
        rf, index, type, isExt, date, dateStr: str(rf.date), mileage: int(rf.mileage),
        key: typeKey(isExt ? type.slice('Extension:'.length) : type),
      };
    })
    .filter(Boolean);

  const latestService = (key, test) => {
    let best = null;
    for (const r of recs) {
      if (r.skip || r.isExt || r.key !== key || !test(r)) continue;
      if (!best || r.date.instant > best.date.instant || (r.date.instant === best.date.instant && r.mileage > best.mileage)) best = r;
    }
    return best;
  };
  const idOf = (r) => str(r.rf.alertId) || r.assignedId || derivedId(vehicleId, r.type, r.dateStr, r.mileage);
  const label = (r) => `${r.type} ${r.date.key.slice(0, 10)} ${r.mileage}km`;

  // 1. Services: alert ID, and the alert each older one closed.
  for (const r of recs) {
    if (r.skip || r.isExt || !alertKeys.has(r.key)) continue;
    const stored = str(r.rf.alertId);
    const derived = derivedId(vehicleId, r.type, r.dateStr, r.mileage);
    // New records (random ID) were linked when saved; older ones, including
    // ones whose derived ID was stored on extending, are worked out here.
    const older = !stored || stored === derived;
    if (!stored) {
      r.assignedId = derived;
      set(r.rf, 'alertId', derived, `${label(r)}: alertId ${derived}`);
    }
    if (older && !str(r.rf.closesAlertId)) {
      // From an earlier day: same-day lines are one visit (Engine Oil + Oil filter).
      const prev = latestService(r.key, (s) => s.date.day < r.date.day);
      r.closes = prev; // resolved after every service has its ID
    }
  }
  for (const r of recs) {
    if (r.closes) set(r.rf, 'closesAlertId', idOf(r.closes), `${label(r)}: closes ${idOf(r.closes)}`);
  }

  // 2. Extensions: the alert of the latest service of their type before them.
  for (const r of recs) {
    if (r.skip || !r.isExt || str(r.rf.alertId) || !alertKeys.has(r.key)) continue;
    const service = latestService(r.key, (s) => s.date.instant <= r.date.instant);
    if (service) set(r.rf, 'alertId', idOf(service), `${label(r)}: alertId ${idOf(service)}`);
  }

  // 3. Drivers on records and follow-up visits.
  for (const r of recs) {
    if (r.skip) continue;
    stampDriver(r.rf, r.dateStr, label(r));
    for (const c of arr(r.rf.followUpCompletions)) {
      const cf = fieldsOf(c);
      if (cf) stampDriver(cf, str(cf.date), `${label(r)} follow-up ${(str(cf.date) ?? '').slice(0, 10)}`);
    }
  }

  // 4. Typed fields: copy from the matching flat record, else work out alone.
  if (typedFields) {
    for (const [field, typeName] of Object.entries(TYPED)) {
      const rf = fieldsOf(typedFields[field]);
      if (!rf) continue;
      const dateStr = str(rf.date);
      const date = parseDate(dateStr);
      if (!date) continue;
      const mileage = int(rf.mileage);
      const key = typeKey(str(rf.serviceType) ?? typeName);
      const twin = recs.find((r) => !r.skip && !r.isExt && r.key === key && r.date.key === date.key && r.mileage === mileage);
      const tag = `typed ${field}`;
      if (twin) {
        for (const name of ['alertId', 'closesAlertId', 'driverId', 'driverName']) {
          set(rf, name, str(twin.rf[name]), null);
        }
      } else if (alertKeys.has(key)) {
        // As the alert checker reads a typed-only record: its own serviceType.
        set(rf, 'alertId', derivedId(vehicleId, str(rf.serviceType), dateStr, mileage), null);
      }
      stampDriver(rf, dateStr, tag);
    }
  }

  if (changes.length === 0) continue;
  report.push({ plate, changes });

  const updateFields = {};
  const mask = [];
  updateFields.maintenanceHistory = { arrayValue: { values: historyValues } };
  mask.push('maintenanceHistory');
  if (typedFields) {
    updateFields.maintenance = { mapValue: { fields: typedFields } };
    mask.push('maintenance');
  }
  writes.push({
    plate,
    write: {
      update: { name: doc.name, fields: updateFields },
      updateMask: { fieldPaths: mask },
      currentDocument: { updateTime: doc.updateTime },
    },
  });
}

// ── Report ──────────────────────────────────────────────────────────────────
console.log(`Project:          ${project}`);
console.log(`Alert types:      ${[...alertKeys].join(', ') || '(none)'}`);
console.log(`Vehicles to update: ${writes.length}`);
for (const { plate, changes } of report) {
  const lines = changes.filter(Boolean);
  console.log(`\n${plate}  (${lines.length} change${lines.length === 1 ? '' : 's'})`);
  for (const line of lines) console.log(`  ${line}`);
}
if (unknownDrivers.size) {
  console.log(`\nTafweed drivers not found in employees (driverId stored, no name): ${[...unknownDrivers].join(', ')}`);
}
if (writes.length === 0) process.exit(0);

if (!apply) {
  console.log('\nDry run only. Re-run with --apply to write.');
  process.exit(0);
}

// ── Write, one vehicle per commit so one conflict doesn't block the rest ────
let failed = 0;
for (const { plate, write } of writes) {
  try {
    await call(`${api}:commit`, { method: 'POST', body: JSON.stringify({ writes: [write] }) });
    console.log(`Wrote ${plate}`);
  } catch (e) {
    failed++;
    console.log(`FAILED ${plate}: ${e.message.slice(0, 200)}`);
  }
}
console.log(failed ? `\n${failed} vehicle(s) failed (edited meanwhile?). Re-run to retry them.` : '\nDone.');
