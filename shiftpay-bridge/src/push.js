// Bark 推播（只在 Muse 送班表時）
//
// 金鑰不放在這裡：只放在金魚腦（lazytodo-muse）的 Worker，各 App 共用，它也負責加密。
// 這支 Worker 透過 service binding（env.PUSH → lazytodo-muse 的 PushHub）把要推的內容交給它。
// 沒有 env.PUSH（還沒接上）時什麼都不推，寫入班表照常成功。
//
// 推什麼：
//   - new：Muse 用 shiftpay_write_shifts 送進一批班表的當下。
//   - remind：那一批送來 12 小時後 App 還沒收走（acked_at 還是空的），催一次。
// 同一批、同一種只推一次（shiftpay_push_log 的主鍵擋住），推播失敗不影響寫入。

export const PUSH = {
  app: "shiftpay",
  open: "shiftpay://pending",
  // 同一個 id 新的蓋掉舊的：通知中心只留最新一則「等你確認」
  id: "shiftpay-pending",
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

/**
 * 金魚腦 PushHub.notify 的格式（lazy-todo-ios HANDOFF「其他 App 怎麼接」）：
 * 大標題（name）預設「打工薪水帳」、圖示金魚腦按 App 顯示名稱自動對上，這裡不用給。
 * title＝副標題（這則要講什麼），body＝細節。
 */
export function buildPush(kind, batch) {
  const what = describeBatch(batch);
  return kind === "remind"
    ? { app: PUSH.app, title: "班表還沒確認", body: `Muse 12 小時前送來的班表（${what}）還沒確認，點這裡打開。`, open: PUSH.open, id: PUSH.id }
    : { app: PUSH.app, title: "Muse 送來班表", body: `${what}，點這裡確認。`, open: PUSH.open, id: PUSH.id };
}

/**
 * 交給金魚腦（service binding PUSH → lazytodo-muse 的 PushHub）送出。
 * notify 不會丟例外，回 { status: sent|duplicate|limited|off|invalid|failed, ok, message }。
 * 沒綁（env.PUSH 不存在）時回 { skipped: "no-binding" }。
 */
export async function sendPush(env, msg) {
  if (!env?.PUSH || typeof env.PUSH.notify !== "function") return { skipped: "no-binding" };
  try {
    const r = await env.PUSH.notify(msg);
    if (r?.ok) return { sent: true, status: r.status };
    return { error: `${r?.status || "failed"}: ${r?.message || ""}` };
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

/** 定時（每小時）：Muse 送來超過 12 小時、App 還沒收走的批次，催一次（台灣 0–8 點不催）。 */
export function isQuietHour(now) {
  const h = new Date(now + 8 * 3600000).getUTCHours(); // 台灣時間
  return h < 8;
}

export async function remindPending(env, now = Date.now()) {
  if (!env?.PUSH) return { skipped: "no-binding", reminded: 0 };
  // 半夜（台灣 0–8 點）不催，等早上 8 點那次（36 小時內都還會催）
  if (isQuietHour(now)) return { skipped: "quiet", reminded: 0 };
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
