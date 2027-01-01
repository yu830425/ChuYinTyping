# 豬排注音輸入法（iPadOS）

> 專案代號與識別字保持 `ChuYinTyping`（Xcode target／Bundle ID／CI 產物名稱），對外顯示名稱為「豬排注音輸入法」。

支援外接鍵盤的繁體中文注音輸入法：操作方式接近**微軟新注音**（打注音、空白鍵選字、Enter 上屏整句、方向鍵回頭重選詞段），詞庫與詞頻參考**小麥輸入法 McBopomofo**（MIT 授權，見 `LICENSES/`）。

## 功能

- **外接鍵盤優先**：藍牙/USB 硬體鍵盤以大千鍵位輸入；偵測到實體鍵盤時自動隱藏螢幕鍵盤、只留候選列（觸控、滑鼠、觸控板與鍵盤可混用）。iPadOS 需將硬體鍵盤 layout 設為 **ABC（美式）**：設定 > 一般 > 鍵盤 > 硬體鍵盤。
- **微軟新注音式組字**：連續輸入不需空格，聲調鍵結束音節，下一音節的聲母/介母/母韻會自動切分一聲；空白鍵把目前詞組的第一候選放進編輯區，Enter 一次上屏整句，← 可回到前一個詞段重選，Esc 取消。
- **候選窗**：↓ 或 Tab 開啟，每頁 9 個，數字鍵 1–9 選字、←/→ 換頁、↑/↓ 移動；候選列也可點選。
- **詞庫詞頻**：內建 174,894 筆字詞（136,419 種讀音），由 McBopomofo 的 `BPMFBase.txt`＋`BPMFMappings.txt` 字詞與 `phrase.occ` 出現次數（詞頻）轉換，候選依詞頻排序；用過的字詞會依動態學習加權（候選列「重設學習」可清除）。
- **符號**：按 `` ` `` 後接任意鍵輸入全形標點，如 `` `, `` → ，、`` `. `` → 。
- **中英切換**：單按 Shift 鍵（放開時切換；Shift 按下到放開之間只要按了其他鍵就不切換，所以 Shift+字母、Shift+空白鍵、Shift+Tab 等組合鍵不會誤切換，英文模式下照常打出大寫與上檔符號）（或候選列「中/EN」）。
- **不用「完全存取」**：`RequestsOpenAccess = false`，不連網、不送出輸入內容；學習詞頻只存在輸入法擴充自己的 UserDefaults。密碼欄位不會顯示組字預覽。
- 無外接鍵盤時顯示完整的大千螢幕鍵盤（與硬體鍵位共用同一引擎）。

## 建置（需要 Mac + Xcode）

開發環境在 Windows 無法編譯 iOS，因此本專案以完整原始碼交付，請在 Mac 上：

1. 用 Xcode 15+ 開啟 `ChuYinTyping.xcodeproj`。
2. 選取專案 > 兩個 target（ChuYinTypingApp、ChuYinTypingKeyboard）> Signing & Capabilities，設定你的 Team（Automatic）。如 Bundle ID 衝突，將 `com.chuyintyping.app` 改為你自己的字首，鍵盤的 `com.chuyintyping.app.keyboard` 必須保持「App ID + .keyboard」關係。
3. 連接 iPad（或開 iPad 模擬器）按 Run；主 App 開啟後依畫面指示加入鍵盤。
4. iPad 上：設定 > 一般 > 鍵盤 > 鍵盤 > 加入新鍵盤… > 「豬排注音輸入法」。**不需要開啟「允許完全存取」**。
5. 在任何文字欄位長按地球鍵選「豬排注音輸入法」；接上外接鍵盤後可直接盲打，並到設定 > 一般 > 鍵盤 > 硬體鍵盤 把 layout 選成 ABC。

> 模擬器測試：Xcode > I/O > Keyboard > Connect Hardware Keyboard，鍵位與實機相同。

**GitHub Actions（免 Mac 驗證編譯）**：push 到 `main` 會觸發 `.github/workflows/build.yml`（macos-15、Xcode 16.2、`generic/platform=iOS` 未簽名建置，GitHub runner 無預裝模擬器執行環境故不用模擬器目的地）。建置成功後，run 頁面下方 Artifacts 會提供 `ChuYinTyping-unsigned-app`（未簽名 `.app`，含鍵盤 appex），僅供檢視/驗證，**不能直接安裝到實機**；要裝到 iPad 請在 Mac 以你的 Team 簽名建置（步驟同上）。

## 操作對照（微軟新注音風格）

| 按鍵 | 行為 |
|---|---|
| 大千注音鍵＋聲調 | 輸入音節（6→ˊ、3→ˇ、4→ˋ、7→輕聲˙；一聲在下一音節起始或選字時自動成立） |
| 空白鍵 Space | 選第一候選為一個詞段（連續打字接續下一詞）；組字區為空時送出空格；候選窗開時確認所選候選 |
| Enter | 整句上屏；候選窗開啟時確認候選後整句上屏 |
| ↓ / Tab | 開啟候選窗（Tab 在未組字時交給 App 做焦點移動） |
| ↑ / ↓（窗內） | 上下移動候選 |
| ← / →（窗內） | 上一頁 / 下一頁 |
| ←（窗關、組字區末） | 回到上一個詞段並開啟其候選窗，可一路往左重選；→ 可往右回到末段 |
| 數字 1–9（窗內） | 選擇該頁第 n 個候選（窗關時數字是大千注音/聲調鍵） |
| Backspace | 依序：關候選窗→離開詞段編輯游標→刪注音字元→刪音節→把上一詞段退回待選區；皆無時刪 App 文字 |
| Esc | 關候選窗；再按取消整個組字 |
| 單按 Shift（放開時） | 中文 / 英文模式切換；Shift+其他鍵不切換，維持該組合鍵原有功能 |
| `` ` ``＋鍵 | 全形符號（見 `Shared/Punctuation.swift`） |

## 大千鍵位（微軟標準）

| 類別 | 對照 |
|---|---|
| 聲母 | 1ㄅ qㄆ aㄇ zㄈ　2ㄉ wㄊ sㄋ xㄌ　eㄍ dㄎ cㄏ　rㄐ fㄑ vㄒ　5ㄓ tㄔ gㄕ bㄖ　yㄗ hㄘ nㄙ |
| 介母 | uㄧ jㄨ mㄩ |
| 韻母 | 8ㄚ iㄛ kㄜ ,ㄝ　9ㄞ oㄟ lㄠ .ㄡ　0ㄢ pㄣ ;ㄤ /ㄥ　-ㄦ |
| 聲調 | 空白鍵=一聲、6=二聲ˊ、3=三聲ˇ、4=四聲ˋ、7=輕聲˙ |

## 專案結構

```
ChuYinTypingApp/     主 App（說明頁＋試打欄位）
KeyboardExtension/   鍵盤擴充（KeyboardViewController、候選列、螢幕鍵盤）
Shared/              引擎：ZhuyinLayout（大千對照）、Bopomofo（音節切分）、
                     InputEngine（微軟新注音狀態機）、DictionaryStore（詞頻/學習）、Punctuation
Resources/           dictionary.tsv（5.9 MB，McBopomofo 來源轉換）
Tools/               build_dictionary.py（重建詞庫）
LICENSES/            McBopomofo MIT 授權全文與來源說明
```

## 詞庫來源與重建

`Resources/dictionary.tsv` 由 `Tools/build_dictionary.py` 自 McBopomofo（MIT）`BPMFBase.txt`（單字讀音）、`BPMFMappings.txt`（詞組讀音）與 `phrase.occ`（詞頻）合併產生，格式為 `字詞<TAB>讀音<TAB>詞頻`，同一讀音內依詞頻降冪排序；移除注音符號本身與不在注音表內的讀音。在 Mac 或任何有 Python 3 的環境執行：

```
python3 Tools/build_dictionary.py
```

即可重新下載來源並產生詞庫（常數見腳本頂端）。授權全文見 `LICENSES/McBopomofo-MIT.txt`，來源說明見 `LICENSES/NOTICE.md`。

## 已知限制（v1）

- 只有大千排列；倚天26、許氏、IBM 等排列可在 `Shared/ZhuyinLayout.swift` 增加對照。
- 學習詞頻存於鍵盤擴充本機，不與主 App 共用（未啟用 App Group／完全存取）；需跨裝置同步或 App 內管理學習詞彙時要另開 App Group 並改 `RequestsOpenAccess`。
- 部分第三方 App 不理會 marked text 預覽，此時以鍵盤候選列的組字區為準，上屏結果相同。
- 編譯已驗證、真機未驗證：GitHub Actions（macOS runner，Xcode 16.2）可完整建置 App＋鍵盤擴充並產出未簽名 `.app`；尚未在真實 iPad/外接鍵盤上實測觸感與各 App 的 marked text 相容性，首次上機前請依「建置」章節以你的 Team 簽名安裝測試。詞庫查找與音節切分另有 Python 對照驗證（我→我、中文→中文、台灣→台灣、輸入法→輸入法）。
