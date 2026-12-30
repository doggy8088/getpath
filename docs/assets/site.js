'use strict';

const byId = (id) => document.getElementById(id);
const themeToggle = byId('theme');
const systemTheme = window.matchMedia('(prefers-color-scheme: dark)');
let explicitTheme = false;
try {
  explicitTheme = ['light', 'dark'].includes(localStorage.getItem('getpath-theme'));
} catch {
  // The page still works when storage is disabled.
}

function setTheme(theme) {
  const dark = theme === 'dark';
  document.documentElement.dataset.theme = theme;
  document.querySelector('meta[name="theme-color"]').content = dark ? '#02092c' : '#7ed2ff';
  themeToggle.setAttribute('aria-pressed', String(dark));
  themeToggle.title = dark ? '切換淺色模式' : '切換深色模式';
}
setTheme(document.documentElement.dataset.theme);
systemTheme.addEventListener('change', ({ matches }) => {
  if (!explicitTheme) setTheme(matches ? 'dark' : 'light');
});
themeToggle.addEventListener('click', () => {
  const choice = document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark';
  setTheme(choice);
  explicitTheme = true;
  try {
    localStorage.setItem('getpath-theme', choice);
  } catch {
    announce('已切換配色。瀏覽器停用儲存功能，重新整理後會跟隨系統設定。');
  }
});

const menuButton = byId('menu-button');
function setMenu(open) {
  menuButton.setAttribute('aria-expanded', String(open));
  menuButton.setAttribute('aria-label', open ? '關閉選單' : '開啟選單');
}
menuButton.addEventListener('click', () => setMenu(menuButton.getAttribute('aria-expanded') !== 'true'));
document.addEventListener('click', (event) => {
  if (!menuButton.contains(event.target)) setMenu(false);
});
document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape' && menuButton.getAttribute('aria-expanded') === 'true') {
    setMenu(false);
    menuButton.focus();
  }
});
document.querySelector('nav').addEventListener('focusout', (event) => {
  if (!event.currentTarget.contains(event.relatedTarget)) setMenu(false);
});
window.matchMedia('(max-width: 760px)').addEventListener('change', () => setMenu(false));

const platforms = {
  mac: {
    shell: 'macOS · Shell', directory: '/Users/mei/work',
    note: '預設安裝到 ~/.local/bin，使用 macOS 內建的 pbcopy。'
  },
  linux: {
    shell: 'Linux · Shell', directory: '/home/mei/work',
    note: 'WSL 和 Git Bash 也用這組指令。Linux 的 Wayland 桌面使用 wl-copy，X11 使用 xclip 或 xsel。'
  },
  windows: {
    shell: 'PowerShell', directory: 'C:\\Users\\mei\\work',
    note: '適用於 Windows PowerShell 5.1 和 PowerShell 7，預設加入使用者的 PATH。'
  }
};
const scenarios = {
  file: ['getpath "會議紀錄 12 月.md"', '會議紀錄 12 月.md', '檔名含空白時要加上引號。剪貼簿會收到完整路徑，不會多出換行。'],
  folder: ['getpath .', '', '一個點代表目前的資料夾。改成兩個點就能取得上一層的路徑。'],
  print: ['getpath -n README.md', 'README.md', '加上 -n 或 --no-copy，只顯示路徑，保留剪貼簿原本的內容。'],
  alias: ['gp README.md', 'README.md', '安裝 gp 別名後，這行指令和 getpath README.md 的作用相同。']
};
const platformTabs = [...document.querySelectorAll('[role="tab"]')];
const choices = [...document.querySelectorAll('[data-case]')];
const shortcut = byId('gp');
const detected = navigator.userAgentData?.platform || navigator.platform || '';
let platform = /^Win/i.test(detected) ? 'windows' : /^Linux/i.test(detected) ? 'linux' : 'mac';
let example = 'file';

function installationCommand(platform, includeGp) {
  const clone = 'git clone https://github.com/doggy8088/getpath.git';
  if (platform === 'windows') {
    return clone + '\nif ($LASTEXITCODE -eq 0) { .\\getpath\\install.ps1' + (includeGp ? ' -WithGp' : '') + ' }';
  }
  return clone + ' &&\n  sh getpath/install.sh' + (includeGp ? ' --with-gp' : '');
}

function renderInstallation() {
  for (const tab of platformTabs) {
    tab.setAttribute('aria-selected', String(tab.id === platform));
    tab.tabIndex = tab.id === platform ? 0 : -1;
  }
  byId('commands').setAttribute('aria-labelledby', platform);
  byId('shell-name').textContent = platforms[platform].shell;
  // Allow narrow screens to break at the repository owner without changing the command.
  const command = installationCommand(platform, shortcut.checked);
  const owner = command.indexOf('doggy8088/');
  byId('install-command').replaceChildren(command.slice(0, owner), document.createElement('wbr'), command.slice(owner));
  byId('install-note').textContent = platforms[platform].note;
  byId('alias-note').hidden = !shortcut.checked;
  byId('alias-note').textContent = platform === 'windows'
    ? '這會把 PowerShell 內建的 gp 從 Get-ItemProperty 改成 getpath，並更新個人設定檔。'
    : '先用 type gp 檢查是否已有同名別名，例如 git push。';
}

function renderExample() {
  const [command, file, note] = scenarios[example];
  const { directory } = platforms[platform];
  const separator = platform === 'windows' ? '\\' : '/';
  for (const choice of choices) {
    choice.setAttribute('aria-pressed', String(choice.dataset.case === example));
  }
  byId('working-dir').textContent = platform === 'windows' ? 'PowerShell · work' : '~/work';
  document.querySelector('.prompt').textContent = platform === 'windows' ? 'PS> ' : '$ ';
  byId('example-command').textContent = command;
  byId('example-result').textContent = directory + (file ? separator + file : '');
  byId('example-note').textContent = note;
}
function switchPlatform(tab) {
  platform = tab.id;
  renderInstallation();
  renderExample();
  clearFeedback();
}
platformTabs.forEach((tab, index) => {
  tab.addEventListener('click', () => switchPlatform(tab));
  tab.addEventListener('keydown', (event) => {
    const count = platformTabs.length;
    const offsets = { ArrowLeft: (index + count - 1) % count, ArrowRight: (index + 1) % count, Home: 0, End: count - 1 };
    if (!Object.hasOwn(offsets, event.key)) return;
    event.preventDefault();
    const selected = platformTabs[offsets[event.key]];
    selected.focus();
    switchPlatform(selected);
  });
});
shortcut.addEventListener('change', () => {
  clearFeedback();
  renderInstallation();
});
for (const choice of choices) {
  choice.addEventListener('click', () => {
    clearFeedback();
    example = choice.dataset.case;
    renderExample();
  });
}
renderInstallation();
renderExample();

let timer;
let copyAttempt = 0;
function clearFeedback() {
  ++copyAttempt;
  clearTimeout(timer);
  byId('status').textContent = '';
  for (const button of document.querySelectorAll('.copy.copied')) {
    button.classList.remove('copied');
    button.querySelector('use').setAttribute('href', '#copy-icon');
    button.querySelector('span').textContent = '複製指令';
  }
}
function announce(message, duration = 3200) {
  clearTimeout(timer);
  byId('status').textContent = message;
  timer = setTimeout(clearFeedback, duration);
}

function selectText(code) {
  const range = document.createRange();
  range.selectNodeContents(code);
  const selection = window.getSelection();
  selection.removeAllRanges();
  selection.addRange(range);
  return selection;
}
async function copyCode(button) {
  clearFeedback();
  const attempt = copyAttempt;
  const code = byId(button.dataset.target);
  try {
    if (navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(code.textContent);
    } else {
      const selection = selectText(code);
      if (!document.execCommand('copy')) throw new Error('Copy command unavailable');
      selection.removeAllRanges();
    }
  } catch {
    if (attempt !== copyAttempt) return;
    selectText(code);
    announce('瀏覽器無法自動複製。已選取指令，請按 Ctrl+C、⌘C 或長按複製。', 7000);
    return;
  }
  if (attempt !== copyAttempt) return;
  button.classList.add('copied');
  button.querySelector('use').setAttribute('href', '#check-icon');
  button.querySelector('span').textContent = '已複製';
  announce(button.dataset.target === 'install-command' ? '已複製安裝指令' : '已複製範例指令', 2200);
}
for (const button of document.querySelectorAll('.copy')) {
  button.addEventListener('click', () => copyCode(button));
}
