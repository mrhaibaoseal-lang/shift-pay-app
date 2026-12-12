// Bark 推播（只在 Muse 送班表時）
//
// 金鑰 BARK_KEY 不放在這裡：它只放在金魚腦（lazy-todo）的 Worker，各 App 共用。
// 這支 Worker 透過 service binding（env.PUSH）把要推的內容交給金魚腦，金魚腦再送到 Bark。
// 沒有 env.PUSH（還沒接上）時什麼都不推，寫入班表照常成功。
//
// 推什麼：
//   - new：Muse 用 shiftpay_write_shifts 送進一批班表的當下。
//   - remind：那一批送來 12 小時後 App 還沒收走（acked_at 還是空的），催一次。
// 同一批、同一種只推一次（shiftpay_push_log 的主鍵擋住），推播失敗不影響寫入。

export const PUSH = {
  title: "打工薪水帳",
  group: "打工薪水帳",
  url: "shiftpay://pending",
  remindAfterMs: 12 * 60 * 60 * 1000,
  // 超過這麼久的批次就不催了（例如推播接上之前就送來的舊批次）
  remindWithinMs: 36 * 60 * 60 * 1000,
};

export const PUSH_SCHEMA = [
  `CREATE TABLE IF NOT EXISTS shiftpay_push_log (
     batch_id TEXT NOT NULL,
     kind TEXT NOT NULL,
     sent_at INTEGER NOT NULL,
     ok INTEGER NOT NULL DEFAULT 0,
     PRIMARY KEY (batch_id, kind)
   )`,
];

/** 「12/15～12/21 共 5 天班」這種一句話；只有清掉的日期時說清掉幾天。 */
export function describeBatch(batch) {
  const shifts = Array.isArray(batch?.shifts) ? batch.shifts : [];
  const deletes = Array.isArray(batch?.deletes) ? batch.deletes : [];
  const md = (d) => `${+d.slice(5, 7)}/${+d.slice(8, 10)}`;
  const parts = [];
  if (shifts.length) {
    const a = shifts[0].date, b = shifts[shifts.length - 1].date;
    parts.push(a === b ? `${md(a)} 1 天班` : `${md(a)}～${md(b)} 共 ${shifts.length} 天班`);
  }
  if (deletes.length) parts.push(`清掉 ${deletes.length} 天`);
  return parts.join("、");
}

export function buildPush(kind, batch) {
  const what = describeBatch(batch);
  const body =
    kind === "remind"
      ? `Muse 送來的班表（${what}）還沒確認，點這裡打開確認。`
      : `Muse 送來班表：${what}，點這裡確認。`;
  return { title: PUSH.title, body, group: PUSH.group, url: PUSH.url };
}

/**
 * 交給金魚腦送出。回傳 { sent: true } / { skipped: "no-binding" } / { error }。
 * TODO：金魚腦的共用推播入口格式還沒定，定好後只改這個函式（路徑、欄位名稱、icon）。
 */
export async function sendPush(env, msg) {
  if (!env?.PUSH || typeof env.PUSH.fetch !== "function") return { skipped: "no-binding" };
  const payload = { app: "shiftpay", ...msg };
  if (env.PUSH_ICON_URL) payload.icon = env.PUSH_ICON_URL;
  try {
    const res = await env.PUSH.fetch("https://push.internal/send", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    return res.ok ? { sent: true } : { error: `HTTP ${res.status}` };
  } catch (e) {
    return { error: String(e?.message || e) };
  }
}

/** 先佔位（同一批同一種只會成功佔一次），佔到才送。 */
async function pushOnce(env, batchId, kind, batch, now) {
  if (!env?.PUSH) return { skipped: "no-binding" };
  const db = env.DB;
  const claim = await db
    .prepare("INSERT OR IGNORE INTO shiftpay_push_log (batch_id, kind, sent_at) VALUES (?, ?, ?)")
    .bind(batchId, kind, now)
    .run();
  if (!claim.meta || claim.meta.changes !== 1) return { skipped: "already" };
  const r = await sendPush(env, buildPush(kind, batch));
  if (r.sent) await db.prepare("UPDATE shiftpay_push_log SET ok = 1 WHERE batch_id = ? AND kind = ?").bind(batchId, kind).run();
  else console.error(`shiftpay push ${kind} ${batchId} failed: ${r.error || r.skipped}`);
  return r;
}

/** Muse 送進新的一批之後呼叫。其他來源（Claude 已經在對話裡給了連結）不推。 */
export async function notifyNewBatch(env, source, batchId, batch, now = Date.now()) {
  if (source !== "muse" || !batchId) return { skipped: "not-muse" };
  try {
    return await pushOnce(env, batchId, "new", batch, now);
  } catch (e) {
    console.error(`shiftpay push new failed: ${e?.message || e}`);
    return { error: String(e?.message || e) };
  }
}

/** 定時（每小時）：Muse 送來超過 12 小時、App 還沒收走的批次，催一次。 */
export async function remindPending(env, now = Date.now()) {
  if (!env?.PUSH) return { skipped: "no-binding", reminded: 0 };
  const { results } = await env.DB
    .prepare(
      `SELECT id, payload FROM shiftpay_inbox
       WHERE acked_at IS NULL AND source = 'muse' AND created_at <= ? AND created_at > ?
       ORDER BY created_at ASC LIMIT 20`,
    )
    .bind(now - PUSH.remindAfterMs, now - PUSH.remindWithinMs)
    .all();
  let reminded = 0;
  for (const r of results || []) {
    let batch = {};
    try { batch = JSON.parse(r.payload || "{}") || {}; } catch {}
    const out = await pushOnce(env, r.id, "remind", batch, now);
    if (out.sent) reminded++;
  }
  return { reminded };
}
