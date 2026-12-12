# 打工薪水帳 × Claude／Muse 橋接（Cloudflare Worker）

讓 Claude 和 Muse 幫你把班表寫進打工薪水帳：你把班表（文字或照片）傳給 AI，它整理好先給你看，你說對了它才送出；送來的班表在 App 裡還要你勾選、按確認才會寫入，鬧鐘照舊由 App 自動排。

```
Claude／Muse ──(MCP 自訂連接器)──▶ Worker /mcp/<token> ──▶ D1 收件匣
                                                ▲            │
                         App 回前景：上傳快照 ──┘            ▼ App 回前景：拉取 → 「AI 送來的班表」等你確認 → ack
```

- **收件匣**：AI 送的每一批班表先放在 D1，App 打開時拉下來，放到「AI 送來的班表」確認卡。Worker 不會直接改任何東西。
- **快照（唯讀）**：App 每次打開都上傳一份：你在班表上的名字、班別代號提示、常用班別、前 62 天到後 120 天的班、上／這／下個月的薪水摘要、還在等你確認的批次。**沒有 API 金鑰**（Worker 也會拒收含金鑰的快照）。
- **token**：`/setup` 頁只產生 App token（`spa_`，只顯示一次）；Claude（`spc_`）和 Muse（`spm_`）的連接網址在 App 裡產生，可以各自停用或換新。D1 只存雜湊，repo 裡沒有任何 token。
- 和懶人待辦共用同一個 D1 資料庫 `lazytodo`，但資料表都以 `shiftpay_` 開頭、token 完全分開，兩邊互不影響。Worker 第一次收到請求時自動建表。

## AI 能用的工具（MCP）

| 工具 | 做什麼 |
|---|---|
| `shiftpay_read` | 讀快照：名字、班別、某段日期的班、月摘要、等確認的批次 |
| `shiftpay_write_shifts` | 送一批班表（最多 62 天）：`shifts`（date、start、end、breakMin、label、note）、`deletes`（要清掉的日期）、`replaceMonth`（整月以這批為準） |
| `shiftpay_summary` | 某個月的薪水摘要 |
| `shiftpay_inbox_status` | 還沒被 App 收走的批次 |

安全規則：AI 送的班表一律要你在 App 按確認；同樣內容 10 分鐘內重送只收一次；日期限今天前後 400 天；同一天只能一個班；同一天原本記的加班會保留。

**給 AI：** `shiftpay_write_shifts` 寫入成功後，回覆最後附上 [打開打工薪水帳](shiftpay://pending)，使用者點了會直接開到「AI 送來的班表」確認卡。這個連結只會打開畫面，不會寫入或確認任何東西（需要 App v3.1.1 以上）。

## Bark 推播（Muse 送班表時）

- Muse 用 `shiftpay_write_shifts` 送進一批班表 → 推「Muse 送來班表／12/15～12/21 共 5 天班，點這裡確認」，點了開 `shiftpay://pending`。Claude 送的不推（對話裡已經有連結）。
- 送來 12 小時 App 還沒收走 → 每小時的定時檢查催一次（同一批只催一次；台灣 0–8 點不催；超過 36 小時的不催）。
- 大標題「打工薪水帳」、圖示、分組、加密、頻率限制都由金魚腦的 Worker（`lazytodo-muse` 的 `PushHub`）處理；**金鑰不在這裡**。`wrangler.toml` 的 `[[services]] PUSH` 綁它，lazytodo-muse 要先部署 1.4.0 以上這支才部署得上去。程式在 `src/push.js`，推播失敗不影響寫入。

## 部署（第一次，約 5 分鐘）

1. Cloudflare 後台 → **Workers & Pages** → **Create** → **Import a repository**。
2. 選 `mrhaibaoseal-lang/shift-pay-app`。
3. 設定：
   - **Project name**：`shiftpay-bridge`（要跟 `wrangler.toml` 的 name 一樣）
   - **Root directory**（進階設定）：`shiftpay-bridge`
   - **Build command**：留空；**Deploy command**：`npx wrangler deploy`
4. 按 **Deploy**，記下網址（像 `https://shiftpay-bridge.你的子網域.workers.dev`）。
5. 瀏覽器打開 `網址/setup` → 按「產生 App token」→ 複製網址和 token（只顯示這一次）。

之後 main 有改到 `shiftpay-bridge/` 就會自動重新部署，token 不會變。

## 接到 App

打工薪水帳 → 設定 → **AI 助理連接** → 貼上網址和 App token → 連接。

## 接到 Claude

1. App 的「AI 助理連接」→ Claude「產生連接網址」→ 複製（只顯示這一次）。
2. Claude（網頁或 App）→ 設定 → **連接器** → **新增自訂連接器**：名稱 `打工薪水帳`，網址貼上，驗證留空。

## 接到 Muse

1. App 的「AI 助理連接」→ Muse「產生連接網址」→ 複製。
2. Muse → 設定 → **Connectors** → **Add custom connector**：網址貼上，驗證選 None。
   也可以填 `網址/mcp`，驗證選 Bearer token，貼 App 顯示的 Muse token。

## 在 Claude／Muse 裡可以這樣說

- （附照片）「這是下週班表，我叫 ○○，幫我放進打工薪水帳」
- 「12/20 我跟同事換班，改成 17:00–21:00」「12/24 那天不上班了」
- 「這個月預估薪水多少？」「下週我哪幾天上班？」

## 忘了 App token

Cloudflare → D1 → `lazytodo` → Console 執行 `DELETE FROM shiftpay_config;`，再打開 `/setup` 重新產生。App 要重新連接，Claude、Muse 的網址也要重新產生。

## 開發

```bash
cd shiftpay-bridge
npm test        # Node 22 內建 SQLite 模擬 D1
```

`src/index.js` 只能有 default export，程式寫在 `src/core.js`。

## App API（Bearer App token）

| 方法 | 路徑 | 說明 |
|---|---|---|
| GET | `/api/status` | `{ ok, version, pending, snapshotUpdatedAt, claudeConnected, museConnected }` |
| POST／DELETE | `/api/token/claude`、`/api/token/muse` | 產生（換新）／停用；POST 回 `{ token, mcpUrl, mcpBase }` |
| GET | `/api/inbox` | `{ batches: [{ id, source, createdAt, summary?, shifts, deletes, replaceMonth? }] }` |
| POST | `/api/ack` | `{ "ids": [...] }` |
| PUT | `/api/snapshot` | 上傳快照（最大 512 KB，不能含 apiKey） |
