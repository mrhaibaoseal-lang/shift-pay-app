import { test, beforeEach } from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";
import { resetSchemaFlagForTests, taipeiDay } from "../src/core.js";
import { describeBatch, buildPush, remindPending, PUSH } from "../src/push.js";
import { fakeD1 } from "./d1.js";

const BASE = "https://shiftpay.example.workers.dev";
let env, sent, waits;

function fakePush(status = 200) {
  return {
    fetch: async (url, init) => {
      sent.push(JSON.parse(init.body));
      return new Response("{}", { status });
    },
  };
}

beforeEach(() => {
  resetSchemaFlagForTests();
  sent = [];
  waits = [];
  env = { DB: fakeD1(), PUSH: fakePush() };
});

const ctx = { waitUntil: (p) => waits.push(p) };
const call = (path, init = {}) => worker.fetch(new Request(BASE + path, init), env, ctx);
const auth = (t) => ({ authorization: `Bearer ${t}` });
const flush = () => Promise.all(waits.splice(0));

async function tokens() {
  const page = await (await call("/setup", { method: "POST" })).text();
  const app = page.match(/spa_[0-9a-f]+/)[0];
  const tok = async (who) => (await (await call(`/api/token/${who}`, { method: "POST", headers: auth(app) })).json()).token;
  return { app, claude: await tok("claude"), muse: await tok("muse") };
}

const today = taipeiDay(Date.now());
const ym = today.slice(0, 7);
const day = (d) => `${ym}-${String(d).padStart(2, "0")}`;

const write = (token, args) =>
  call("/mcp", {
    method: "POST",
    headers: { "content-type": "application/json", ...auth(token) },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "shiftpay_write_shifts", arguments: args } }),
  });

const twoDays = { shifts: [{ date: day(15), start: "10:30", end: "21:00" }, { date: day(16), start: "17:00", end: "21:00" }] };

test("文字：天數和日期範圍", () => {
  assert.equal(describeBatch({ shifts: [{ date: "2026-12-15" }, { date: "2026-12-21" }], deletes: [] }), "12/15～12/21 共 2 天班");
  assert.equal(describeBatch({ shifts: [{ date: "2026-12-05" }], deletes: ["2026-12-06"] }), "12/5 1 天班、清掉 1 天");
  const m = buildPush("new", { shifts: [{ date: "2026-12-15" }], deletes: [] });
  assert.equal(m.title, "打工薪水帳");
  assert.equal(m.group, "打工薪水帳");
  assert.equal(m.url, "shiftpay://pending");
  assert.match(buildPush("remind", { shifts: [{ date: "2026-12-15" }] }).body, /還沒確認/);
});

test("Muse 送班表會推一次，重送同一批不再推", async () => {
  const t = await tokens();
  await write(t.muse, twoDays);
  await flush();
  assert.equal(sent.length, 1);
  assert.equal(sent[0].url, "shiftpay://pending");
  assert.match(sent[0].body, /共 2 天班/);
  await write(t.muse, twoDays);
  await flush();
  assert.equal(sent.length, 1);
});

test("Claude 送的不推", async () => {
  const t = await tokens();
  await write(t.claude, twoDays);
  await flush();
  assert.equal(sent.length, 0);
});

test("沒接推播（沒有 PUSH）照常寫入、不推", async () => {
  delete env.PUSH;
  const t = await tokens();
  const r = await (await write(t.muse, twoDays)).json();
  await flush();
  assert.ok(!r.result.isError);
  assert.equal(sent.length, 0);
});

test("推播失敗不影響寫入", async () => {
  env.PUSH = { fetch: async () => { throw new Error("down"); } };
  const t = await tokens();
  const r = await (await write(t.muse, twoDays)).json();
  await flush();
  assert.ok(!r.result.isError);
  assert.match(r.result.content[0].text, /已送到打工薪水帳/);
});

test("12 小時沒確認催一次；確認過的、太舊的、Claude 的不催", async () => {
  const t = await tokens();
  await write(t.muse, twoDays);
  await write(t.muse, { shifts: [{ date: day(20), start: "10:30", end: "21:00" }] });
  await write(t.claude, { shifts: [{ date: day(22), start: "10:30", end: "21:00" }] });
  await flush();
  sent = [];
  const rows = env.DB.raw.prepare("SELECT id, source FROM shiftpay_inbox ORDER BY created_at").all();
  const [a, b] = rows.filter((r) => r.source === "muse");
  // a 確認過
  await call("/api/ack", { method: "POST", headers: { ...auth(t.app), "content-type": "application/json" }, body: JSON.stringify({ ids: [a.id] }) });

  const now = Date.now();
  assert.equal((await remindPending(env, now + 60 * 60 * 1000)).reminded, 0); // 才 1 小時
  assert.equal((await remindPending(env, now + PUSH.remindAfterMs + 60000)).reminded, 1);
  assert.equal(sent.length, 1);
  assert.match(sent[0].body, /還沒確認/);
  assert.match(sent[0].body, /\/20 1 天班/);
  assert.equal((await remindPending(env, now + PUSH.remindAfterMs + 2 * 3600000)).reminded, 0); // 只催一次
  assert.ok(b);
});

test("太舊的批次不催", async () => {
  const t = await tokens();
  await write(t.muse, twoDays);
  await flush();
  sent = [];
  assert.equal((await remindPending(env, Date.now() + PUSH.remindWithinMs + 60000)).reminded, 0);
  assert.equal(sent.length, 0);
});

test("排程入口可以跑", async () => {
  const w = [];
  await worker.scheduled({}, env, { waitUntil: (p) => w.push(p) });
  await Promise.all(w);
});
