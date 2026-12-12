# HANDOFF — 打工薪水帳

## 2026-12-12：Bark 推播——Muse 送班表時推（shiftpay-bridge 1.1.0）
使用者決定：
1. 金鑰只放金魚腦，薪水帳透過金魚腦的共用推播入口送，shiftpay-bridge 不放 `BARK_KEY`。
2. **只有 Muse 送的班表才推**；送來 12 小時沒確認催一次（同一批只催一次）。
3. 月底結算、缺下期班表：**不做**。
4. 沒設鬧鐘：先不做。
5. 「Bark 的都直接上線」：Bark 相關的 Worker 不用逐個問就可以部署（其他 Worker 照舊先問）。

做法：
- 入口格式照 lazy-todo-ios `HANDOFF.md`「其他 App 怎麼接」：`wrangler.toml` 綁 `[[services]] PUSH → lazytodo-muse / PushHub`，呼叫 `env.PUSH.notify({ app: "shiftpay", title, body, open: "shiftpay://pending", id: "shiftpay-pending" })`，回 `{ status, ok, message }`。大標題（打工薪水帳）、圖示（feather-source 按顯示名稱對）、加密、頻率都是金魚腦處理，這裡不給 `name`、`icon`。
- `src/push.js`：`buildPush`（新批次「Muse 送來班表／12/15～12/21 共 5 天班，點這裡確認。」；催「班表還沒確認／…」）、`notifyNewBatch`（只 muse）、`remindPending`（12 小時後、36 小時內、台灣 0–8 點不催、只催一次）。D1 表 `shiftpay_push_log`（主鍵 batch_id＋kind，先佔位再送；`ok` 記有沒有成功）。推播失敗或被限流只記 log，不影響寫入、也不重試。
- `core.js` 寫入成功後用 `ctx.waitUntil` 推；`scheduled` 入口；`wrangler.toml` 每小時 cron。
- 測試 `test/push.test.js`，全部 18 項通過。App **沒改**，不用重新打包。
- 部署順序：lazytodo-muse 1.4.0（lazy-todo-ios PR #42）先上線，shiftpay-bridge 才部署得上去（service binding 綁不到會部署失敗）。
- 實機要使用者測：叫 Muse 送一批班表 → 應收到 Bark → 點了開到確認卡。這個雲端環境連不到 workers.dev，沒辦法自己測。
- **狀態（12-12）**：PR #7 已合併（`3d4e995`），Cloudflare「Workers Builds: shiftpay-bridge」在 main 上**成功**（代表 lazytodo-muse 的 PushHub 綁得到）。那次合併因為改到 `build-ipa.yml` 觸發了重新打包，App 沒改，所以我在編譯階段就取消了，Feather 上仍是 V3.2.2。
- 注意：之後改 `.github/workflows/build-ipa.yml` 本身還是會觸發打包（paths-ignore 只排除 `shiftpay-bridge/**`、文件）。

---

## 2026-12-12：Bark 推播規劃（只規劃，還沒寫程式）
背景：App 用 FlareStore 簽名，沒有遠端推播。Bark（iPhone App）收 Worker 發的推播，點了可以開網址或 App 連結。`BARK_KEY` 放在金魚腦（lazy-todo）的 Worker，各 App 共用；「打包好了」由 Feather 來源統一推。固定時間的提醒用本機通知，不算 Bark。

**判斷原則**：Worker 手上的資料（快照）只在使用者打開 App 時才更新，所以「拿快照算一個數字，在固定時間推」跟 App 自己排本機通知效果一樣，而本機通知不用網路、不用金鑰。只有「App 外面發生的事」才值得走 Bark。

| # | 功能 | 誰觸發 | 資料從哪來 | 點了開哪裡 | 建議 |
|---|---|---|---|---|---|
| 1 | 班表待確認：「Muse 送來 5 天班表，等你確認」 | `shiftpay_write_shifts` 寫入收件匣成功的當下 | D1 收件匣那一批（天數、`summary`） | `shiftpay://pending`（已有，v3.1.1 起） | **先做，走 Bark** |
| 1b | 還沒確認的催一次：送來 12 小時還沒被 App 收走 | Worker 定時（cron，每小時看一次） | D1 收件匣 `acked_at IS NULL` | `shiftpay://pending` | 跟 1 一起做，同一則只催一次 |
| 2 | 月底薪水結算：「12 月 22 天班、預估 $38,xxx，1 月發」 | 每月最後一天晚上 | App 打開時自己算 | 帳單分頁 | **用本機通知**（App 每次打開重排，數字跟 Bark 一樣新） |
| 3 | 快月底還沒下期班表：「下個月還沒有班，拍班表給我」 | 每月 25 日左右 | App 自己看下個月有沒有班 | 排班分頁（或直接開匯入） | **用本機通知**；打開 App 補了班就自動取消 |
| 4 | 有班那天沒設起床鬧鐘 | — | 打工薪水帳已經不排鬧鐘，鬧鐘在「起床 App」，兩邊互相看不到 | — | **先不做**，等起床 App 能回報它排了哪些鬧鐘 |

**補的點子（看使用者要不要）**
- 發薪日當天：「今天發薪，預估 $xx」→ 本機通知即可。
- 太久沒開 App（例如 7 天，快照太舊）：Worker 推「打開一下打工薪水帳更新班表」→ 要 Bark，但有點煩，建議不做。

**要改的地方（做 1／1b 時）**
- App：**不用改**。`shiftpay://pending` 已經會切到排班、拉收件匣、打開確認卡。
- `shiftpay-bridge` Worker：寫入成功後送推播；`wrangler.toml` 加 `[triggers] crons` 給 1b；D1 加一張 `shiftpay_push_log`（批次 id、推了什麼、時間），同一批不重推；推播失敗不能讓寫入失敗。
- 推播怎麼送（要先決定）：(a) 呼叫金魚腦 Worker 的共用推播入口（同一個 Cloudflare 帳號可用 service binding，不經網路、不用金鑰）；(b) 在 shiftpay-bridge 也放一份 `BARK_KEY`（secret）。建議 (a)，金鑰只放一個地方，但要等金魚腦那邊把入口做好、定好格式（標題、內文、`url`、分組 `group=打工薪水帳`）。
- 做 2、3 時：App 的 `AlarmNotificationService` 另排兩則本機通知，加兩個開關，放在設定分頁或鬧鐘分頁的「前一晚提醒」旁邊；點通知開分頁要加通知點擊處理（或加 `shiftpay://bill`、`shiftpay://schedule` 路由）。

**要使用者決定**
1. 推播走金魚腦的共用入口（建議），還是 shiftpay-bridge 自己放一份金鑰？
2. 班表待確認：每次 AI 送都推，還是只有 Muse 送的才推（Claude 在對話裡已經給了連結）？要不要 12 小時後催一次？
3. 月底結算、沒下期班表要不要做成本機通知？提醒日（25 號？）和時間（晚上 9 點？）？
4. 第 4 項（沒設鬧鐘）等起床 App 做好再談，可以嗎？

**建議順序**：1＋1b（只改 Worker，不用重新打包 App）→ 2、3 本機通知（要出新版 App）→ 4 等起床 App。

---

## 2026-12-11：排班頁「下一個班」卡片（v3.2.2，build 322）
使用者裝 3.2.1 後反應：沒點日期時月曆下面一大塊空白。改成沒選日期時顯示「下一個班」卡片。草稿：`docs/design/shiftpay-next-shift.png`（原始碼 `.html`，300px 寬，同樣 ×`AD.k`）。

- 程式：`Views/Schedule/ScheduleNextShiftCard.swift`。
- 規則：今天的班還沒下班就算今天那班（跨夜班當天都算），否則找之後最近一班；請假不計薪跳過；永遠從今天往後找，跟看哪個月無關；不限天數（小工具用的 `upcomingSchedule` 只找 30 天，沒改它）。
- 內容：「下一個班」＋橘色「今天／明天／N 天後」；色點（早藍晚橘整綠，同月曆細線）＋「12/12 週六 · 整天」（班別名字去掉最後的「班」）；「10:30–21:00 · 休 2 小時 · 8.5 小時 · $1,751」（工時、金額用 `computeMonth` 那天的 row，跟當日資訊列一樣；沒休息省略）。
- 沒有班：「接下來還沒排班」灰字，高度不變，不能點。
- 點卡片：選取那天（看別月時先跳到那個月）→ 換成當日資訊列；再點同一天收起，回到下一個班。
- 被擋住的問題：分頁列（和連續蓋章提示條）是浮在畫面上的，所以排班頁捲動區用 `safeAreaInset(edge: .bottom)` 預留 80（連續蓋章 135），可見範圍停在分頁列上緣；選了日期會自動捲到當日資訊列（連續蓋章時不捲）。
- 模擬器截圖多兩張：`schedule-no-next.png`（`SHIFTPAY_DEMO=empty`）、`schedule-next-month.png`（`SHIFTPAY_MONTH_OFFSET=1`）。
- 分支：舊分支名的 PR 已合併、不能強推，改用新分支 `claude/next-shift-*`。
- **狀態**：PR #6 已合併（squash `07a9e49`），IPA 已打包，release「打工薪水帳 V3.2.2 (iOS 27 原生版)」已發佈到 Feather 來源（2026-12-11 16:23 UTC）。
- CI 注意：GitHub 的 Mac 機器偶爾會卡住（開模擬器卡 30 分鐘、compile-app 跑 15 分鐘被取消，都沒有程式錯誤），用 `rerun-failed-jobs` 重跑就過。Cloudflare「Workers Builds」在 PR 分支一定失敗、main 上正常，不用理。

### 下一步
- 使用者手機上看：沒選日期時的「下一個班」卡片、點卡片跳到那天、看別月時仍顯示真正的下一班、選日期後當日資訊列不被分頁列擋住。
- 起床 App 支援後，在鬧鐘分頁加「送到起床 App」按鈕。

---

## 2026-12-11：排班分頁照草稿重排（v3.2.1，build 321，PR #5）
v3.2.0 是照文字描述做的，跟草稿差很多，使用者不滿意。這次**以草稿為準**：`docs/design/shiftpay-a-draft.png`（原始碼 `shiftpay-a-draft.html`）。之後改排班畫面一律拿這張圖對照，不要自己發揮。

- **尺寸換算**：草稿是 250px 寬的手機示意圖，全部數字 ×390/250（`AD.k`，在 `Views/Schedule/ScheduleTabView.swift`）。例：金額 28px → 44pt、日期數字 11px → 17pt、格高 30px → 47pt。想整體調大調小只改 `AD.k`。排班分頁用 `AD`，不用 `SP`（其他分頁還是 `SP`）。
- **順序**：標題列（月份＋小藍膠囊「匯入」；看別月才出現「回本月」小字）→ 薪水卡 → 早／晚／整膠囊 → 月曆（週一開頭、彩色細線、今天藍框）→ 點日期才出現的當日資訊列（編輯、清除這天、連續蓋章）。
- 排班分頁不顯示「打工薪水帳」標題和月份切換列（`ShiftPayApp.swift`）；帳單分頁仍有月份切換列，鬧鐘、設定不變。
- 一開始不選日期（`selectedDateKey == ""`）；再點同一天收起；換月清掉選取。沒選日期點膠囊會提示先點日期。
- 細線顏色：早藍、晚橘、整綠（看班別名字），其他班別用班別顏色，請假不計薪灰色。v3.2.0 月曆上的加班黃點、代班青框拿掉了（草稿沒有），改在當日資訊列顯示。
- 選取中的日期用很淡的底色（草稿沒畫選取狀態）。
- 草稿外的部分也用同一套（`AD`）：當日資訊列、清除這天／連續蓋章膠囊、連續蓋章時下方提示條（`MainRootViewComponents.swift`）、編輯這天畫面（`DayEditor*.swift` 用 `.font(.ad(...))`、卡片 #2C2C2E 圓角 25、選項膠囊）。AI 班表紫色提示、toast 是全 App 共用，沒改。
- **實機對照**：`docs/design/actual/`（CI 自動 commit 回 PR 分支）。v3.2.1 對照結果：主畫面跟草稿順序、比例一致；模擬器時薪是預設值，所以金額不是 206 的數字。
- **模擬器截圖**：`pr-check.yml` 的 `ui-screenshot` job 在模擬器跑 App，產出四張（沒選日期／選 12 號／連續蓋章中／編輯畫面），存 artifact 並 commit 到 PR 分支 `docs/design/actual/`（artifact 下載網址被雲端工作環境網路擋，所以改 commit）。示範資料只在 Debug＋模擬器（`SHIFTPAY_DEMO=1`、`SHIFTPAY_SELECT=日`、`SHIFTPAY_EDIT=日`、`SHIFTPAY_ARM=full`），正式 IPA 不含。

### 下一步
- 使用者手機上對照草稿看排班分頁；尺寸若覺得太大／太小，調 `AD.k`。
- 起床 App 支援後，在鬧鐘分頁加「送到起床 App」按鈕。

---

## 2026-12-11：介面翻新（v3.2.0，分支 claude/wizardly-hopper-if6ytu）
使用者選定「A 卡片月曆」風格。**只改畫面**：資料格式、薪資計算、班表匯入（AI 送班表／拍照）、同步都沒動。時薪（使用者手機上是 206）、全勤獎金 500、5 種班別與時間都沒改。

- **統一樣式**：`ios/ShiftPayApp/Views/Theme/Theme.swift`。四級字級 `.font(.sp(.hero|.title|.body|.caption, 粗細))`（34／17／15／12）；卡片圓角 `SP.cardRadius`＝20、小塊 `SP.innerRadius`＝12、內距 16；卡片用 `.spCard()`。新畫面不要再寫 `.system(size:)`、不要用 emoji，用 SF Symbols。
- **排班**：上方月曆，每天格子一個小色塊（早／晚／整，其他班別取第一個字；黃點＝有加班；青框＝代班）。點日期選取，下面是那天的班別卡片。
  - 快速蓋章只剩「早／晚／整」三顆，平日、假日自動套對的時間（`ShiftPayViewModel+QuickStamp.swift`）。**週六、週日算假日**（App 沒有國定假日資料）。底下仍用原本 5 個班別印章（s1～s5，依名稱／id 找）。
  - 「連續蓋章」開關：打開後點早／晚／整是「拿起章」，再一直點月曆日期蓋；橡皮擦同理。
  - 「編輯」開原本的 DayEditorSheet（時間、休息、加班、請假、備註）。
- **帳單**：頂部大數字＝本月預估薪資；下面工時、班數、獎金三張摘要卡；對帳單長圖／複製明細；每班明細。
- **鬧鐘**：打工薪水帳**不再自己響鈴**。移除 AlarmKit 起床鬧鐘、連環起床通知、貪睡按鈕、測試響鈴、開系統時鐘。分頁改成顯示「下一班幾點起床」＋接下來 14 班各自的起床時間，可調「上班前幾分鐘起床」。
  - 每次開 App 與每次存檔都會呼叫 `LegacyWakeAlarmCleanup.cancelAll()`，把舊版排好的系統鬧鐘取消（否則更新後舊鬧鐘還會響）。
  - 「前一晚提醒」（一般通知）保留，開關在鬧鐘分頁；不再看 `autoScheduleNotifications`。
  - **送到起床 App 的按鈕還沒做**（起床 App 那邊還不支援，之後另一個工作會加）。鬧鐘分頁底下可以放那顆按鈕。
  - `ReminderSettings.wakeEnabled`、`wakeAlarmGapMin`、`autoScheduleNotifications` 欄位保留（資料格式不動），只是畫面不用了。
- **設定**：分組清單卡片（薪資與全勤／班別／AI 辨識／AI 助理連接／動態島與小工具／備份）。「管理班別」從排班頁搬到設定；動態島與小工具卡片從鬧鐘頁搬到設定。
- 其他：AI 供應商名稱、各種 toast／標題的 emoji 拿掉（`rawValue` 不變）。AI prompt、小工具、Live Activity 文字、ICS／行事曆匯出沒動。
- 版號 3.2.0（build 320）。

### 下一步
- 手機上看：排班（點日期、早晚整、連續蓋章）、帳單、鬧鐘（起床時間對不對、舊鬧鐘有沒有消失）、設定。
- 起床 App 支援後，在鬧鐘分頁加「送到起床 App」按鈕。
- 沒有 CLAUDE.md（要不要寫，等使用者看過內容再決定）。

---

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
