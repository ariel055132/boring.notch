# 縮小 fork 對上游檔案的改動

- 版本：**r1**，2026-12-22。
- 狀態：**已實作**，2026-12-23。使用者於 2026-12-22 核准 r1 的完整範圍，結果見[文末](#實作結果2026-12-23)。
- 規劃分支：`codex/reduce-fork-footprint`，基準為 `main` 的 `1691959`。
- 實作分支：`codex/refactor-fork-footprint`，從規劃分支開出。
- 類別圖：[原始碼](fork-footprint-class-diagram.mmd)、[圖片](fork-footprint-class-diagram.png)。

## 目的

天氣、AI 用量和 AirPods 電量的程式碼有一部分寫在上游的檔案裡。上游 `dev` 已大幅改寫同一批檔案，合併時會互相衝突。這次把這些程式碼搬到自己的檔案，上游檔案只留下少量接線。

**App 的功能、畫面和更新頻率都不變。**

## 範圍

| 要做 | 不做 |
|---|---|
| 背景更新的啟動、停止、睡眠、喚醒集中管理 | 合併 Claude 與 Codex 的重複程式碼（後續步驟） |
| 用量與電量的 XPC 方法移到獨立檔案 | 拆分 `SettingsView`、`MusicManager` 等上游大檔 |
| 自訂分頁的名稱、圖示、畫面集中定義 | 合併上游 `dev` 或 2.8 |
| 為新的接線補上檢查 | 修正歌詞殘留與多螢幕監聽器的 bug |

## 設計

### 1. 背景更新

現在 `AppDelegate` 在啟動、停止、喚醒三處各列一次四個 manager，另外還處理電量的設定開關與睡眠。

- `BackgroundUpdating` 協定定義四個動作：啟動、停止、喚醒後更新、睡眠前暫停。睡眠前暫停預設不做事，只有電量需要。
- `BackgroundServices` 持有服務清單，並負責監聽系統睡眠與喚醒。`AppDelegate` 只呼叫 `start()` 和 `stop()`。
- 天氣、Codex、Claude 三個 manager 以 `extension` 遵循協定，喚醒時呼叫既有的 `loadIfNeeded()`。
- 電量多一層 `DeviceBatteryBackgroundService`，因為它要看 `showDeviceBatteries` 設定。這些判斷不放進 `DeviceBatteryManager`，既有測試才不會受使用者設定影響。

### 2. XPC 方法

- `ProbeXPCProtocol` 放用量與電量的四個方法，由兩個 target 共用。上游的 `BoringNotchXPCHelperProtocol` 改為繼承它，兩份 protocol 檔各只剩一處改動。
- App 端與 helper 端的實作各移到一個 `extension` 檔，方法名稱與呼叫方式不變。
- Swift 的 `extension` 不能存放資料，所以等待中的電量請求改由 `PendingDeviceBatteryRequests` 保管。
- 其他檔案要能使用連線，因此 `XPCHelperClient` 的 `ensureRemoteService()` 由 `private` 改為 internal，`connection` 與 `remoteService` 改為外部唯讀。

### 3. 分頁定義

- `NotchViews` 只多一個 `extra(ExtraPage)`，取代 `weather` 和 `codexUsage`。
- `ExtraPage` 定義自訂分頁的名稱與圖示，`ExtraPageView` 決定顯示哪個畫面，兩者放在同一個檔案。
- 日後新增分頁只改這個檔案。現在要改 `generic.swift`、`TabSelectionView`、`BoringHeader`、`ContentView` 四個上游檔案。

目前分頁沒有存到磁碟，改 enum 不會影響既有使用者資料。

## 檔案異動

新增 `boringNotch/ForkFeatures/`，以 Xcode 同步資料夾加入 App target。之後放進去的檔案會自動編入，不必逐一修改 `project.pbxproj`。

| 檔案 | 異動 |
|---|---|
| `boringNotch/ForkFeatures/BackgroundServices.swift` | 新增：`BackgroundUpdating`、`BackgroundServices`、三個 manager 的 extension |
| `boringNotch/ForkFeatures/DeviceBatteryBackgroundService.swift` | 新增 |
| `boringNotch/ForkFeatures/XPCHelperClient+Probes.swift` | 新增：App 端四個方法與 `PendingDeviceBatteryRequests` |
| `boringNotch/ForkFeatures/ExtraPage.swift` | 新增：`ExtraPage`、`ExtraPageView` |
| `boringNotch/ForkFeatures/ProbeXPCProtocol.swift` | 新增：同時加入 helper target |
| `BoringNotchXPCHelper/BoringNotchXPCHelper+Probes.swift` | 新增：helper 端四個方法 |
| `Tests/BackgroundServicesChecks.swift`、`scripts/check-background-services.sh` | 新增 |
| [boringNotchApp.swift](../boringNotch/boringNotchApp.swift) | 移除四個 manager 的接線，改用 `BackgroundServices` |
| [XPCHelperClient.swift](../boringNotch/XPCHelperClient/XPCHelperClient.swift)、[BoringNotchXPCHelper.swift](../BoringNotchXPCHelper/BoringNotchXPCHelper.swift) | 移出四個方法 |
| [App protocol](../boringNotch/XPCHelperClient/BoringNotchXPCHelperProtocol.swift)、[helper protocol](../BoringNotchXPCHelper/BoringNotchXPCHelperProtocol.swift) | 改為繼承 `ProbeXPCProtocol` |
| [generic.swift](../boringNotch/enums/generic.swift)、[TabSelectionView.swift](../boringNotch/components/Tabs/TabSelectionView.swift)、[BoringHeader.swift](../boringNotch/components/Notch/BoringHeader.swift)、[ContentView.swift](../boringNotch/ContentView.swift) | 改用 `ExtraPage` |
| [project.pbxproj](../boringNotch.xcodeproj/project.pbxproj)、[CODEBASE_MAP.md](../CODEBASE_MAP.md) | 加入新檔案；更新索引 |

## 必須保持的行為

- 四個 manager 維持在 `applicationDidFinishLaunching` 才啟動，不因新增屬性而提早建立。
- 睡眠時只暫停電量，而且要在通知當下同步停止。喚醒後，天氣與用量仍受原有的更新間隔限制。
- 關閉電量設定時清除舊讀值；睡眠與結束 App 時不清除。
- 電量請求的 18 秒期限、取消、晚到回覆，以及共用連線不中斷，都與現在相同。
- 背景更新不會觸發 Keychain 或定位授權視窗。

## 實作順序

每一步都要能建置並通過檢查，各自一個 commit。

1. 背景更新：協定、`BackgroundServices`、電量服務，再替換 `AppDelegate` 的接線。
2. XPC：共用 protocol、helper 端、App 端。
3. 分頁：`ExtraPage`，再替換四個上游檔案。
4. 更新 `CODEBASE_MAP.md`，重新量測衝突。

## 驗收

- Debug 建置成功，沒有新的 Swift 警告。
- 既有五組離線檢查全部通過（2026-12-22 基準為 681 項）。其中 `check-concurrency.sh` 會用真實的 anonymous XPC 連線，可驗證 protocol 繼承後仍能往返。
- 新檢查涵蓋：啟動與停止、睡眠只影響電量、喚醒更新、停止後不再回應通知、電量設定開關、分頁順序與圖示。
- `boringNotchApp.swift` 不再出現 `WeatherManager`、`CodexUsageManager`、`ClaudeUsageManager`、`DeviceBatteryManager`。
- 實際開啟 App，確認四個分頁、隱藏分頁列時的兩個捷徑按鈕，以及 AirPods 電量開關。
- 重新模擬合併上游 `dev`，與下表比較。

| 檔案 | 目前衝突段數 | 我方行數 |
|---|---:|---:|
| `boringNotchApp.swift` | 5 | 243 |
| `XPCHelperClient.swift` | 13 | 211 |
| `BoringNotchXPCHelper.swift` | 3 | 61 |
| `ContentView.swift` | 9 | 69 |
| `BoringHeader.swift` | 1 | 9 |
| `generic.swift` | 1 | 1 |
| `TabSelectionView.swift` | 0 | 0 |
| 合計 | 32 | 594 |

基準為上游 `dev` 的 `cb387f4`。

## 限制與風險

- **衝突檔案的數量可能不會變少。** 這些檔案還有 Swift 6 與外接螢幕的修改，合併時仍會衝突。這次減少的是每個檔案要處理的內容。
- `NSXPCInterface` 能否讀到父協定的方法，實作第 2 步時會先驗證。上游 `dev` 的 `BoringNotchXPCAppDelegate` 已採用相同做法。
- `project.pbxproj` 仍需手動加入一個資料夾和一個共用檔案。

## 實作結果（2026-12-23）

與 r1 不同的地方：`ProbeXPCProtocol.swift` 原訂放在 `BoringNotchXPCHelper/`，改放 `boringNotch/ForkFeatures/`。原位置必須修改 `project.pbxproj` 中 helper 的那一行，會多出兩段合併衝突。類別、方法與關係都沒有改變。

### 測試

| 項目 | 結果 |
|---|---|
| Debug 建置 | 成功，沒有 Swift 警告 |
| 既有離線檢查 | 681 項全部通過，與基準相同 |
| 新增的背景服務與分頁檢查 | 23 項全部通過 |
| 真實 helper 類別的 anonymous XPC | 四個方法與一個上游方法都能往返 |
| 新舊版標頭截圖 | 16 種組合逐像素相同（四個分頁、分頁列顯示／隱藏、電量開／關） |
| 新舊版天氣與 AI Usage 頁截圖 | 只有左上角動畫線條不同 |
| 模擬滑鼠點擊 | 四個分頁與隱藏分頁列時的兩個捷徑按鈕都能切到正確頁面 |
| 啟動與結束 App | 正常，結束代碼 0；使用獨立設定且移除 helper 的複本 |

尚未驗證：實體 AirPods 的電量讀取、真實的睡眠與喚醒，以及正式簽署版的 App 與 helper 連線。

### 合併上游 `dev` 的衝突

| 檔案 | 段數：前 → 後 | 我方行數：前 → 後 |
|---|---:|---:|
| `boringNotchApp.swift` | 5 → 5 | 243 → 227 |
| `XPCHelperClient.swift` | 13 → 13 | 211 → 112 |
| `BoringNotchXPCHelper.swift` | 3 → 3 | 61 → 21 |
| `ContentView.swift` | 9 → 9 | 69 → 67 |
| `BoringHeader.swift` | 1 → 1 | 9 → 8 |
| `generic.swift` | 1 → 1 | 1 → 1 |
| `TabSelectionView.swift` | 0 → 0 | 0 → 0 |
| 合計 | 32 → 32 | 594 → 436 |

衝突行數少了 27%，段數沒有減少。剩下的衝突主要來自 Swift 6 與外接螢幕的修改，不是這次搬走的功能。
