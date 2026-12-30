# getpath

在終端機輸入 `getpath` 和檔名，就能**印出絕對路徑並複製到剪貼簿**。檔案和資料夾都適用，貼上時不會多一個換行。

[前往 getpath 網站](https://gp.gh.miniasp.com/)選擇作業系統，複製安裝指令或查看使用範例。

例如，你在 `/Users/mei/work` 裡執行以下指令。

```sh
getpath "會議紀錄 12 月.md"
```

終端機會顯示 `/Users/mei/work/會議紀錄 12 月.md`。切換到編輯器就能直接貼上這段路徑。

* * *

## 安裝

先用 Git 下載專案，或[下載 ZIP 檔](https://github.com/doggy8088/getpath/archive/refs/heads/main.zip)後解壓縮，在專案目錄開啟終端機。

```sh
git clone https://github.com/doggy8088/getpath.git
cd getpath
```

### macOS、Linux、WSL 與 Git Bash

```sh
sh install.sh
```

預設安裝到 `~/.local/bin/getpath`，不需要 `sudo`。安裝程式不會修改 Shell 設定檔。如果終端機找不到 `getpath`，先執行下面這行，再把同一行加到常用的 Shell 設定檔，例如 `~/.zshrc` 或 `~/.bashrc`。

```sh
export PATH="$HOME/.local/bin:$PATH"
```

若要指定安裝目錄，請提供絕對路徑，例如 `sh install.sh --bin-dir "$HOME/bin"`。從舊版 macOS 腳本升級時，請先備份原檔，確認要取代後再執行 `sh install.sh --force`。

### Windows PowerShell 5.1 與 PowerShell 7

在允許執行本機指令碼的 PowerShell 視窗執行以下指令。

```powershell
.\install.ps1
```

預設安裝到 `$env:LOCALAPPDATA\Programs\getpath`，並把該目錄加入目前工作階段與使用者的 `PATH`。若指定 `-InstallDir "$HOME\bin"`，請自行管理該目錄的 `PATH`。

如果 PowerShell 阻擋了指令碼，可用 `Get-ExecutionPolicy -List` 查看[執行原則](https://learn.microsoft.com/zh-tw/powershell/module/microsoft.powershell.core/about/about_execution_policies)。請遵循組織的設定。

### 安裝時選擇 gp 別名

兩個安裝程式都會詢問是否啟用 `gp`。輸入 `y` 後，就能用 `gp README.md` 代替 `getpath README.md`。**直接按 Enter 或未連接互動式終端機時，會保留現有設定。**

- Shell 版在安裝目錄建立指向 `getpath` 的 `gp`，不會覆寫同名檔案。請先執行 `type gp` 確認。有些 Shell 外掛把 `gp` 設成 `git push`，其優先順序高於安裝目錄中的指令。
- PowerShell 的 [gp 原本指向 Get-ItemProperty](https://learn.microsoft.com/zh-tw/powershell/module/microsoft.powershell.management/get-itemproperty)。同意後，安裝程式會在目前工作階段及 `$PROFILE.CurrentUserAllHosts` 設定別名。之後請用完整的 `Get-ItemProperty` 指令讀取屬性。若 `gp` 已指向其他自訂指令，安裝程式會保留它。

在自動化腳本中可直接指定是否安裝別名，省略互動提示。

| 環境 | 安裝 gp | 保留現有設定 |
| --- | --- | --- |
| Shell | `sh install.sh --with-gp` | `sh install.sh --no-gp` |
| PowerShell | `.\install.ps1 -WithGp` | `.\install.ps1 -NoGp` |

* * *

## 使用方式

安裝後，在專案目錄執行 `getpath --no-copy README.md`，確認印出的路徑指向這份文件。

| 指令 | 用途 |
| --- | --- |
| `getpath .` | 複製目前資料夾的路徑。 |
| `getpath ..` | 複製上一層資料夾的路徑。 |
| `getpath "資料 [1].csv"` | 複製檔案路徑。檔名含空白或中括號時請加引號。 |
| `getpath -n README.md` | 只印出路徑，等同 `--no-copy`。適合在 SSH 或腳本裡使用。 |
| `getpath ./--help` | 取得名稱恰好是 `--help` 的檔案路徑。 |
| `getpath --help` | 顯示指令說明。 |

一次接受一個已存在的路徑。Shell 版會解析上層目錄的符號連結，保留最後一層的連結名稱。PowerShell 版使用 [Resolve-Path -LiteralPath](https://learn.microsoft.com/zh-tw/powershell/module/microsoft.powershell.management/resolve-path)，只接受檔案系統路徑。

### 剪貼簿

**預設優先使用作業系統內建的剪貼簿工具。** 安裝程式不會額外下載套件。Linux 會依桌面環境尋找可用的工具。

| 環境 | 使用的工具 |
| --- | --- |
| macOS | 系統內建的 `pbcopy`。 |
| Windows PowerShell | [Set-Clipboard](https://learn.microsoft.com/zh-tw/powershell/module/microsoft.powershell.management/set-clipboard) 會複製文字。 |
| WSL、Git Bash | 透過 `powershell.exe` 呼叫 `Set-Clipboard`。若失敗，會嘗試以 `iconv` 轉碼後交給 [clip.exe](https://learn.microsoft.com/zh-tw/windows-server/administration/windows-commands/clip)。保留 Shell 看到的路徑格式，例如 `/mnt/c/work`。 |
| Linux 搭配 Wayland | 使用 [wl-copy](https://manpages.debian.org/bookworm/wl-clipboard/wl-copy.1.en.html)，由 `wl-clipboard` 套件提供。 |
| Linux 搭配 X11 | 先嘗試 [xclip](https://manpages.debian.org/bookworm/xclip/xclip.1.en.html)，失敗再嘗試 [xsel](https://manpages.debian.org/bookworm/xsel/xsel.1x.en.html)。 |

Linux 可用 `echo "$XDG_SESSION_TYPE"` 確認桌面類型。Ubuntu 和 Debian 的 Wayland 使用者可執行 `sudo apt install wl-clipboard`，X11 使用者可執行 `sudo apt install xclip`。

**沒有可用的剪貼簿時，仍會印出路徑。** 警告會寫到標準錯誤，不會混入標準輸出。加上 `--no-copy` 即可略過複製，也不會出現警告。

| 結束碼 | 意義 |
| --- | --- |
| `0` | 已印出路徑或使用說明。路徑有效但複製失敗時也回傳 `0`。 |
| `1` | 找不到路徑或無法解析。 |
| `2` | 未提供路徑、路徑為空字串或參數數量不符。 |

* * *

## 更新與移除

用 Git 安裝時，回到專案目錄執行 `git pull --ff-only`，再執行一次安裝指令。從 ZIP 檔安裝時，請下載新版並解壓縮後重新安裝。

| 環境 | 移除指令 |
| --- | --- |
| macOS、Linux、WSL、Git Bash | `sh install.sh --uninstall` |
| Windows PowerShell | `.\install.ps1 -Uninstall` |

若安裝時指定了目錄，移除時也要傳入相同的 `--bin-dir` 或 `-InstallDir`。請在原本的 PowerShell 版本執行移除，讓安裝程式一併清除它加入的 `gp` 設定。

* * *

## 常用開發指令

在專案根目錄執行 `make` 或 `make help` 即可查看指令。這些捷徑使用 GNU Make、`sh` 與 `awk`。一般安裝可以直接用前面的安裝程式，不需要 Make。

Windows 的 Git Bash 建議搭配 [MSYS2 版 GNU Make](https://packages.msys2.org/packages/make)，部分原生 Windows 版 `make.exe` 會把中文檔名轉成問號。原生 PowerShell 版請用 `install.ps1` 安裝。

| 指令 | 用途 |
| --- | --- |
| `make install` | 安裝 Shell 版，互動詢問是否啟用 `gp`。指定 `GP=yes` 或 `GP=no` 可略過詢問。 |
| `make uninstall` | 移除 Shell 版。若安裝時指定 `BIN_DIR="$HOME/bin"`，移除時也要指定相同目錄。 |
| `make run FILE="會議紀錄 12 月.md"` | 直接執行專案內的腳本，印出並複製路徑。省略 `FILE` 時使用目前目錄。 |
| `make dev` | 用 Python 3 在 <http://127.0.0.1:4173/> 預覽網站。可指定 `PORT=8080` 或 `PYTHON=python`，按 Ctrl+C 停止。 |
| `make build` | 用 Git 將目前提交的兩版 CLI、安裝程式、README 和授權打包成 `dist/getpath-cli.zip`，不含未提交的變更。 |
| `make clean` | 只刪除上述 ZIP 檔。 |
| `make lint` | 用 [ShellCheck](https://www.shellcheck.net/)、[actionlint](https://github.com/rhysd/actionlint)、[markdown-fixer](https://github.com/doggy8088/markdown-fixer) 和 [mhtml](https://github.com/doggy8088/mhtml) 檢查程式與文件。 |
| `make fmt` | 用 `markdown-fixer` 修正 `README.md`、`AGENTS.md` 和 `CLAUDE.md` 的格式。 |

* * *

## 測試

**測試在 GitHub Actions 的隔離環境執行。** 使用已登入且有權啟動工作流程的 [GitHub CLI](https://cli.github.com/)，在 Git 儲存庫內執行以下指令。預設測試遠端 `main`，可用 `make test REF=分支名稱` 指定已推送的分支。Make 會印出該次執行的連結、等待結束，測試失敗時回傳非零結束碼。

| 指令 | 測試範圍 |
| --- | --- |
| `make test` | 跨平台 CLI、安裝提示、別名衝突、更新、移除、剪貼簿、網站預覽與原始碼檢查。 |
| `make test-site` | 只執行網站預覽與原始碼檢查。 |
| `make test-live` | 執行跨平台測試，另從公開儲存庫與 ZIP 安裝，並比對正式網站和指定提交的網站檔案。 |

也可開啟 GitHub Actions 的[跨平台測試](https://github.com/doggy8088/getpath/actions/workflows/test.yml)，選擇 **Run workflow**。

### 網站與部署

網站使用原生 HTML、CSS 與 JavaScript，不需要建置。原始檔位於 `docs/`，GitHub Pages 從 `main` 的 `/docs` 發布到 [gp.gh.miniasp.com](https://gp.gh.miniasp.com/)。自訂網域記錄在 `docs/CNAME`。

GitHub Actions 在隔離的執行器中以 `python3 -m http.server 4173 --bind 127.0.0.1 --directory docs` 啟動預覽，並用 Playwright 測試 Chromium、Firefox 與 WebKit。選用正式站檢查時，還會檢查 DNS、HTTPS 轉址與已部署的檔案。網站只示範指令，無法讀取訪客電腦上的絕對路徑。

* * *

## 授權

© 2026 [Will 保哥](https://blog.miniasp.com/)。本專案採用 [MIT 授權](LICENSE)。
