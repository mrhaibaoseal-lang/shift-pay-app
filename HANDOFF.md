# HANDOFF — 打工薪水帳

## 2026-12-11：深連結（v3.1.1，分支 claude/shiftpay-deeplink）
- `shiftpay://pending`：先拉一次收件匣，再打開「AI 送來的班表」確認卡。只導航，不帶資料、不寫入、不確認、不刪除。
- 其他網址或格式不對：停在原畫面，不閃退。正在匯入手寫班表時不會把那個畫面關掉，改跳提示。
- `shiftpay-bridge/README.md` 寫了給 AI 的說明：寫入成功後在回覆最後附 `[打開打工薪水帳](shiftpay://pending)`。Worker 程式沒改。
- 之前的狀態：v3.1.0 已上 Feather，Worker 已部署，Claude 已連上。推播／自動開 App 使用者決定之後再說。

## 目前進度（2026-12-10）

分支 `claude/ai-bridge-shiftpay`（PR 等使用者同意後才合併）把 App 升到 **v3.1.0**，做了三件事：

1. **API 金鑰只存在手機 Keychain**
   - `PayrollSettings` 編碼時不再輸出 `apiKey` / `claudeApiKey`，所以 Documents、UserDefaults、App Group 的 `shiftpay_state.json`（練壯、Widget 會讀）和匯出備份都不含金鑰。
   - `SharedStoreSecrets.swift`：金鑰存在 Keychain（service `com.mrhaibaoseal.shiftpay.secrets`）。第一次開新版會把舊檔案裡的金鑰搬進 Keychain，讀回確認後重存一次，把舊檔案裡的金鑰洗掉。
   - Widget（App extension）不會讀也不會覆寫金鑰。
   - 匯入舊備份時，如果備份沒有金鑰，保留手機目前的金鑰。

2. **AI 收件匣（Cloudflare Worker：`shiftpay-bridge/`）**
   - 跟懶人待辦一樣的做法：Claude／Muse 用 MCP 工具把班表放進收件匣，App 打開時拉下來，並上傳一份快照給 AI 讀。
   - MCP 工具：`shiftpay_read`、`shiftpay_write_shifts`、`shiftpay_summary`、`shiftpay_inbox_status`。
   - Claude 和 Muse 各有自己的網址和 token，可分別換新或停用。重送 10 分鐘內同一批會去重。
   - 共用 D1 `lazytodo`，表名都用 `shiftpay_` 開頭，不碰懶人待辦的表。
   - 測試：`cd shiftpay-bridge && npm test`（8 個都過）。

3. **App 端確認流程與設定**
   - 有 AI 送來的班表時，底部出現紫色提示，點開是確認表單，可以逐天勾選、整批不要、或確認寫入。寫入走原本的 `vm.save()`，鬧鐘照原本方式重排，沒有第二個鬧鐘來源。
   - 設定頁新增「AI 助理連接（Claude／Muse）」卡片：貼上 Worker 網址和 `spa_` token，再分別產生 Claude、Muse 的連接網址。
   - 手寫班表照片匯入的寫入邏輯抽成 `vm.applyImportedRows`，照片匯入與 AI 匯入共用，行為不變。

另外新增 `.github/workflows/pr-check.yml`：PR 時只跑 Worker 測試和 Swift 編譯檢查，不發佈。

## 合併後要做的事

1. 合併到 main → `build-ipa.yml` 會打包 v3.1.0 並發佈到 Feather 私人來源。
2. Cloudflare → Workers → 建立 → 匯入 GitHub repo `shift-pay-app`，專案名 `shiftpay-bridge`，根目錄 `shiftpay-bridge`。
3. 打開 `https://<worker 網址>/setup`，拿到 `spa_` 開頭的 App token（只會顯示一次）。
4. App → 設定 → AI 助理連接：貼 Worker 網址和 token → 連接。
5. 在同一張卡片按「產生 Claude 連接網址」「產生 Muse 連接網址」，各自加到 Claude／Muse 的自訂連接器（驗證留空）。

## 注意

- 這個 repo 是公開的，預設名字 `PayrollSettings.myName` 寫的是一個看起來像真實姓名的名字（設定頁的提示文字也用同一個名字），這次沒改，要不要換成空字串由使用者決定。
- 有另一個打包加速 PR（#1）也改 `build-ipa.yml`，它改檔案上方，這次只改最下面的 release 標題與說明，兩者應該不衝突。

## 下一步

- 等 PR 的 Swift 編譯檢查過，使用者同意後合併、部署 Worker。
- 部署後用 Claude 實測一次：讀班表 → 寫一週班 → App 確認 → 檢查鬧鐘。
