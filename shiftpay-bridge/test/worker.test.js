import { test, beforeEach } from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";
import { validateBatch, normalizeDate, normalizeTime, readView, resetSchemaFlagForTests, TOOLS, taipeiDay } from "../src/core.js";
import { fakeD1 } from "./d1.js";

const BASE = "https://shiftpay.example.workers.dev";
let env;

beforeEach(() => {
  resetSchemaFlagForTests();
  env = { DB: fakeD1() };
});

const call = (path, init = {}) => worker.fetch(new Request(BASE + path, init), env);
const auth = (t) => ({ authorization: `Bearer ${t}` });

async function setup() {
  const page = await (await call("/setup", { method: "POST" })).text();
  return page.match(/spa_[0-9a-f]+/)[0];
}

async function makeToken(app, who) {
  const r = await (await call(`/api/token/${who}`, { method: "POST", headers: auth(app) })).json();
  return r;
}

const rpc = (token, body, path = "/mcp") =>
  call(path, {
    method: "POST",
    headers: { "content-type": "application/json", ...(token ? auth(token) : {}) },
    body: JSON.stringify(body),
  });

const tool = async (token, name, args, path) =>
  (await (await rpc(token, { jsonrpc: "2.0", id: 9, method: "tools/call", params: { name, arguments: args } }, path)).json()).result;

const today = taipeiDay(Date.now());
const ym = today.slice(0, 7);
const day = (d) => `${ym}-${String(d).padStart(2, "0")}`;

test("setup 只能做一次，token 不存明碼", async () => {
  const app = await setup();
  assert.match(app, /^spa_/);
  const again = await (await call("/setup", { method: "POST" })).text();
  assert.doesNotMatch(again, /spa_[0-9a-f]{10}/);
  const rows = env.DB.raw.prepare("SELECT value FROM shiftpay_config").all();
  for (const r of rows) assert.ok(!r.value.includes(app));
});

test("Claude／Muse token 由 App 產生，可以分別停用", async () => {
  const app = await setup();
  const claude = await makeToken(app, "claude");
  const muse = await makeToken(app, "muse");
  assert.match(claude.token, /^spc_/);
  assert.match(muse.token, /^spm_/);
  assert.equal(claude.mcpUrl, `${BASE}/mcp/${claude.token}`);
  assert.equal((await rpc(null, { jsonrpc: "2.0", id: 1, method: "ping" }, `/mcp/${claude.token}`)).status, 200);
  assert.equal((await rpc(muse.token, { jsonrpc: "2.0", id: 1, method: "ping" })).status, 200);

  const st = await (await call("/api/status", { headers: auth(app) })).json();
  assert.equal(st.claudeConnected, true);
  assert.equal(st.museConnected, true);

  await call("/api/token/claude", { method: "DELETE", headers: auth(app) });
  assert.equal((await rpc(claude.token, { jsonrpc: "2.0", id: 1, method: "ping" })).status, 401);
  assert.equal((await rpc(muse.token, { jsonrpc: "2.0", id: 1, method: "ping" })).status, 200);

  // 換新的：舊的失效
  const muse2 = await makeToken(app, "muse");
  assert.equal((await rpc(muse.token, { jsonrpc: "2.0", id: 1, method: "ping" })).status, 401);
  assert.equal((await rpc(muse2.token, { jsonrpc: "2.0", id: 1, method: "ping" })).status, 200);
});

test("沒 token 或拿錯 token 都進不去", async () => {
  const app = await setup();
  const { token: claude } = await makeToken(app, "claude");
  assert.equal((await call("/api/inbox")).status, 401);
  assert.equal((await call("/api/inbox", { headers: auth(claude) })).status, 401);
  assert.equal((await call("/api/token/claude", { method: "POST", headers: auth(claude) })).status, 401);
  assert.equal((await rpc(app, { jsonrpc: "2.0", id: 1, method: "tools/list" })).status, 401);
  assert.equal((await rpc(null, { jsonrpc: "2.0", id: 1, method: "tools/list" })).status, 401);
});

test("MCP initialize / tools/list / 通知", async () => {
  const app = await setup();
  const { token } = await makeToken(app, "claude");
  const init = await (await rpc(token, { jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-03-26" } })).json();
  assert.equal(init.result.protocolVersion, "2025-03-26");
  assert.equal((await rpc(token, { jsonrpc: "2.0", method: "notifications/initialized" })).status, 202);
  const list = await (await rpc(token, { jsonrpc: "2.0", id: 2, method: "tools/list" })).json();
  assert.deepEqual(list.result.tools.map((t) => t.name), TOOLS.map((t) => t.name));
});

test("AI 送班表 → App 拉取（帶來源）→ ack 後不再出現；重送只收一次", async () => {
  const app = await setup();
  const { token: claude } = await makeToken(app, "claude");
  const { token: muse } = await makeToken(app, "muse");
  const args = {
    shifts: [
      { date: day(12), start: "16:30", end: "21:00", label: "晚班" },
      { date: day(10), start: "10:30", end: "21:00", breakMin: 120, note: "A" },
    ],
    deletes: [day(11)],
    summary: "照片班表",
  };
  const r = await tool(claude, "shiftpay_write_shifts", args);
  assert.ok(!r.isError, r.content[0].text);
  assert.match(r.content[0].text, /按確認/);

  const again = await tool(claude, "shiftpay_write_shifts", { ...args, summary: "換句話說" });
  assert.match(again.content[0].text, /已經送過/);

  await tool(muse, "shiftpay_write_shifts", { shifts: [{ date: day(13), start: "9:00", end: "1300" }] });

  const inbox = await (await call("/api/inbox", { headers: auth(app) })).json();
  assert.equal(inbox.batches.length, 2);
  const [b1, b2] = inbox.batches;
  assert.equal(b1.source, "claude");
  assert.deepEqual(b1.shifts.map((s) => s.date), [day(10), day(12)]); // 依日期排序
  assert.equal(b1.shifts[0].breakMin, 120);
  assert.deepEqual(b1.deletes, [day(11)]);
  assert.equal(b1.summary, "照片班表");
  assert.equal(b2.source, "muse");
  assert.deepEqual(b2.shifts[0], { date: day(13), start: "09:00", end: "13:00" });

  const status = await tool(claude, "shiftpay_inbox_status", {});
  assert.match(status.content[0].text, /"pending":2/);

  const ack = await (await call("/api/ack", { method: "POST", headers: { ...auth(app), "content-type": "application/json" }, body: JSON.stringify({ ids: [b1.id, b2.id] }) })).json();
  assert.equal(ack.acked, 2);
  assert.equal((await (await call("/api/inbox", { headers: auth(app) })).json()).batches.length, 0);
});

test("檢查：日期、時間、重複日、replaceMonth", () => {
  assert.equal(normalizeDate("2026-2-30"), null);
  assert.equal(normalizeDate("2028-2-29"), "2028-02-29");
  assert.equal(normalizeTime("9:05"), "09:05");
  assert.equal(normalizeTime("2400"), null);
  const t = "2026-12-10";
  assert.match(validateBatch({}, t).error, /都是空的/);
  assert.match(validateBatch({ shifts: [{ date: "2026-12-11", start: "10:00", end: "10:00" }] }, t).error, /一樣/);
  assert.match(validateBatch({ shifts: [{ date: "2026-12-11", start: "10:00", end: "12:00" }, { date: "2026-12-11", start: "13:00", end: "15:00" }] }, t).error, /兩次/);
  assert.match(validateBatch({ shifts: [{ date: "2026-12-11", start: "10:00", end: "12:00" }], deletes: ["2026-12-11"] }, t).error, /同時/);
  assert.match(validateBatch({ shifts: [{ date: "2030-01-01", start: "10:00", end: "12:00" }] }, t).error, /太遠/);
  assert.match(validateBatch({ shifts: [{ date: "2026-12-11", start: "10:00", end: "12:00", breakMin: 30.5 }] }, t).error, /breakMin/);
  assert.match(validateBatch({ replaceMonth: "2026-12", shifts: [{ date: "2027-01-02", start: "10:00", end: "12:00" }] }, t).error, /不在/);
  assert.match(validateBatch({ replaceMonth: "2026-12", shifts: [{ date: "2026-12-02", start: "10:00", end: "12:00" }], deletes: ["2026-12-03"] }, t).error, /deletes/);
  const ok = validateBatch({ replaceMonth: "2026-12", shifts: [{ date: "2026-12-02", start: "22:00", end: "06:00", label: "大夜班" }] }, t);
  assert.equal(ok.batch.replaceMonth, "2026-12");
  assert.equal(ok.batch.shifts[0].end, "06:00");
});

test("快照：App 上傳、AI 讀（可指定區間）、不收含金鑰的快照、月摘要", async () => {
  const app = await setup();
  const { token } = await makeToken(app, "claude");
  assert.match((await tool(token, "shiftpay_read", {})).content[0].text, /還沒上傳/);

  const snap = {
    generatedAt: "2026-12-10T10:00:00Z",
    today: "2026-12-10",
    employeeName: "小明",
    stamps: [{ id: "s1", name: "整天班", start: "10:30", end: "21:00", breakMin: 120 }],
    shifts: [
      { date: "2026-11-01", start: "10:30", end: "21:00" },
      { date: "2026-12-12", start: "16:30", end: "21:00" },
      { date: "2027-03-01", start: "16:30", end: "21:00" },
    ],
    months: [{ month: "2026-12", totalPay: 12000, shiftDays: 8 }],
    awaitingConfirm: [],
  };
  const bad = await call("/api/snapshot", { method: "PUT", headers: auth(app), body: JSON.stringify({ ...snap, settings: { apiKey: "x" } }) });
  assert.equal(bad.status, 400);
  const put = await call("/api/snapshot", { method: "PUT", headers: auth(app), body: JSON.stringify(snap) });
  assert.equal(put.status, 200);

  const read = JSON.parse((await tool(token, "shiftpay_read", {})).content[0].text);
  assert.equal(read.employeeName, "小明");
  assert.deepEqual(read.shifts.map((s) => s.date), ["2026-12-12"]);
  const wide = JSON.parse((await tool(token, "shiftpay_read", { from: "2026-10-01", to: "2027-12-31" })).content[0].text);
  assert.equal(wide.shifts.length, 3);

  const sum = JSON.parse((await tool(token, "shiftpay_summary", { month: "2026-12" })).content[0].text);
  assert.equal(sum.totalPay, 12000);
  assert.ok((await tool(token, "shiftpay_summary", { month: "2025-01" })).isError);
});

test("readView 預設區間是 7 天前到 60 天後", () => {
  const v = readView({ today: "2026-12-10", shifts: [{ date: "2026-12-02" }, { date: "2026-12-03" }, { date: "2027-02-08" }, { date: "2027-02-09" }] }, {}, 0);
  assert.deepEqual(v.shifts.map((s) => s.date), ["2026-12-03", "2027-02-08"]);
});
