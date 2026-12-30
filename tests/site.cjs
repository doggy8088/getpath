// Run against an isolated preview or the live Pages site in GitHub Actions.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { chromium, firefox, webkit } = require('playwright');

const origin = 'https://gp.gh.miniasp.com/';
const url = process.env.SITE_URL || 'http://127.0.0.1:4173/';
const issues = [];
const screenshots = 'screenshots';
fs.mkdirSync(screenshots, { recursive: true });

async function open(browser, settings = {}, setup) {
  const ctx = await browser.newContext({
    locale: 'zh-TW', viewport: {width: 1440, height: 900},
    reducedMotion: 'reduce', colorScheme: 'light', ...settings
  });
  const page = await ctx.newPage();
  page.setDefaultTimeout(10000);
  page.on('pageerror', e => issues.push(e.stack));
  page.on('console', msg => { if (msg.type() === 'error') issues.push(msg.text()); });
  page.on('response', response => {
    if (!response.ok() && response.status() !== 304) issues.push([response.url(), response.status()]);
  });
  page.on('request', req => {
    if (new URL(req.url()).origin !== new URL(url).origin) issues.push('Unexpected request: ' + req.url());
  });
  page.on('requestfailed', req => issues.push([browser.browserType().name(), req.url(), req.failure()]));
  if (setup) await page.addInitScript(setup);
  await page.goto(url, {waitUntil: 'networkidle'});
  assert.equal(page.url(), url);
  return page;
}

async function screen(page, name, fullPage = false) {
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: screenshots + '/' + name + '.jpg', type: 'jpeg', quality: 90, fullPage });
}

// Wait for the newly selected scene before reloading, resizing or closing the page.
async function backgroundReady(page) {
  const [actual, expected] = await page.evaluate(async () => {
    await new Promise(requestAnimationFrame);
    const source = getComputedStyle(document.querySelector('.landscape')).backgroundImage;
    const img = new Image();
    img.src = source.slice(5,-2);
    await img.decode();
    const time = document.documentElement.dataset.theme === 'dark' ? 'night' : 'day';
    return [img.src.split('/').pop(), 'trail-' + time + (innerWidth <= 760 ? '-mobile' : '') + '.webp'];
  });
  assert.equal(actual, expected);
}

async function metadata(page) {
  const data = await page.evaluate(() => {
    const doc = document;
    const meta = key => doc.querySelector('meta[property="' + key + '"],meta[name="' + key + '"]')?.content;
    return {
      canonical: doc.querySelector('link[rel=canonical]').href,
      og: meta('og:url'), image: meta('og:image'), twitter: meta('twitter:image'),
      width: meta('og:image:width'), height: meta('og:image:height'), type: meta('og:image:type'),
      app: JSON.parse(doc.querySelector('script[type="application/ld+json"]').textContent),
      owner: doc.querySelector('footer a[target=_blank]').outerHTML,
      credit: doc.querySelector('footer').innerText,
      hashes: [...doc.links].filter(a => a.origin === location.origin && a.hash).map(a => !!doc.getElementById(a.hash.slice(1))),
      documentLanguage: doc.documentElement.lang
    };
  });
  assert.equal(data.canonical, origin);
  assert.equal(data.og, origin);
  assert.equal(data.app.url, origin);
  assert.equal(data.image, origin + 'assets/getpath.jpg');
  assert.equal(data.twitter, data.image);
  assert.deepEqual([data.width, data.height, data.type], ['1200', '630', 'image/jpeg']);
  assert.equal(data.app.author.name, 'Will 保哥');
  assert.ok(data.app.author.sameAs.includes(data.app.author.url));
  assert.ok(data.owner.includes(data.app.author.url) && /noopener/.test(data.owner));
  for (const value of [data.credit, fs.readFileSync('LICENSE', 'utf8'), fs.readFileSync('README.md', 'utf8')]) {
    assert.ok(value.includes('© 2026 Will 保哥') || value.includes('© 2026 [Will 保哥]'), value.slice(0, 300));
  }
  assert.ok(data.hashes.every(Boolean));
  assert.equal(data.documentLanguage, 'zh-Hant-TW');
  assert.equal(fs.readFileSync('docs/CNAME','utf8'), new URL(origin).hostname + '\n');
  assert.equal(await page.locator('h1').count(), 1);
  const manifest = await (await fetch(url + 'site.webmanifest')).json();
  assert.equal(manifest.start_url, '/');
  assert.deepEqual(manifest.icons.map(icon => icon.sizes), ['192x192','512x512']);
  const resources = ['assets/site.js', 'assets/site.css', 'favicon.ico', 'favicon.svg', 'assets/getpath.jpg',
    'site.webmanifest', 'robots.txt', 'sitemap.xml', 'icons/apple-touch-icon.png',
    ...[16,32,48,192,512].map(size => 'icons/icon-' + size + '.png'),
    ...['day', 'night', 'day-mobile', 'night-mobile'].map(id => 'assets/trail-' + id + '.webp')];
  for (const name of resources) {
    const res = await fetch(url + name);
    assert.ok(res.ok, name);
    const bytes = Buffer.from(await res.arrayBuffer());
    const local = fs.readFileSync('docs/' + name);
    assert.ok(bytes.equals(local), 'Deployed file differs: ' + name);
    const mime = res.headers.get('content-type');
    if (name.endsWith('.js')) assert.match(mime, /javascript/);
    if (name.endsWith('.css')) assert.match(mime, /text\/css/);
    if (name.endsWith('.webp')) assert.match(mime, /image\/webp/);
    if (name.endsWith('.jpg')) assert.match(mime, /image\/jpeg/);
    if (name.endsWith('.ico')) {
      assert.equal(bytes.readUInt16LE(4), 3);
      assert.deepEqual([bytes[6], bytes[22], bytes[38]], [16,32,48]);
    }
    if (/\.(png|jpg|webp)$/.test(name)) {
      const size = await page.evaluate(async name => {
        const img = new Image();
        img.src = name;
        await img.decode();
        const canvas = document.createElement('canvas');
        const ctx = canvas.getContext('2d');
        ctx.drawImage(img,0,0);
        return [img.width,img.height,ctx.getImageData(0,0,1,1).data[3]];
      }, name);
      if (name.endsWith('.jpg')) assert.deepEqual(size.slice(0,2), [1200,630]);
      if (name.endsWith('.png')) {
        const expected = Number(name.match(/icon-(\d+)/)?.[1] || 180);
        assert.deepEqual(size.slice(0,2), [expected,expected]);
        if (expected === 512) assert.equal(size[2], 0);
      }
      console.log(name, size[0] + 'x' + size[1], bytes.length, 'bytes', mime);
    }
  }
}

async function layout(page, width, height) {
  await page.setViewportSize({width, height});
  await backgroundReady(page);
  const measurements = await page.evaluate(() => {
    const bounds = node => node.getBoundingClientRect();
    const nav = [...document.querySelectorAll('nav .menu a, .brand:first-child, .tools')].filter(el => el.closest('nav') && el.offsetWidth);
    return {
      overflow: document.documentElement.scrollWidth - innerWidth,
      short: [...document.querySelectorAll('button, summary, .primary, nav a')].filter(el => {
        const rect = bounds(el);
        return rect.width > 0 && (rect.width < 43 || rect.height < 43);
      }).map(el => el.outerHTML.slice(0,100)),
      navLines: Math.max(...nav.map(el => bounds(el).top + bounds(el).height/2)) -
        Math.min(...nav.map(el => bounds(el).top + bounds(el).height/2)),
      collision: bounds(document.querySelector('nav')).bottom > bounds(document.querySelector('h1')).top,
      background: getComputedStyle(document.querySelector('.landscape')).backgroundImage
    };
  });
  assert.ok(measurements.overflow <= 0, 'Horizontal scroll at ' + width);
  assert.ok(!measurements.collision && measurements.navLines < 4, JSON.stringify(measurements));
  assert.deepEqual(measurements.short, []);
  assert.equal(measurements.background.includes('mobile'), width <= 760);
}

async function accessibility(page) {
  await page.addScriptTag({path:require.resolve('axe-core/axe.min.js')});
  const results = await page.evaluate(async () => {
    const audit = await axe.run(document, { runOnly: {type:'tag', values:['wcag2a','wcag2aa','wcag21a','wcag21aa','wcag22aa']} });
    return audit.violations.map(v => ({id:v.id, nodes:v.nodes.map(n => [n.target,n.failureSummary])}));
  });
  if (results.length) issues.push(results);
}

async function visualTests(browser) {
  const page = await open(browser);
  for (const width of [320,360,375,390,430,540,541,640,760,761,768,820,980,981,1024,1200,1366,1440,1920,2560]) {
    await layout(page,width,width < 761 ? 844 : 900);
  }
  for (const [name,width,height] of [['desktop',1440,900],['phone',390,844],['tablet',820,1024],['small',320,640]]) {
    await layout(page,width,height);
    for (const mode of ['light','dark']) {
      if ((await page.locator('html').getAttribute('data-theme')) !== mode) await page.click('#theme');
      await page.evaluate(() => window.scrollTo(0,0));
      await backgroundReady(page);
      await screen(page, name + '-' + mode);
      if (name === 'desktop' || name === 'phone') {
        await screen(page, name + '-' + mode + '-full', true);
        await accessibility(page);
        for (const anchor of ['install','examples','faq']) {
          await page.locator('#' + anchor).evaluate(node => node.scrollIntoView());
          await screen(page,name + '-' + mode + '-' + anchor);
        }
      }
    }
  }
  await page.setViewportSize({width:640,height:720});
  await page.addStyleTag({content:'html {font-size:200%}'});
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
  await page.context().close();
}

async function preferences(browser) {
  for (const [system, tab] of [['MacIntel','mac'],['Linux x86_64','linux'],['Win32','windows']]) {
    const ctx = await browser.newContext({viewport: {width:390,height:844},hasTouch:true,isMobile:true,
      colorScheme:'dark', reducedMotion:'reduce', locale:'zh-TW'});
    const page = await ctx.newPage();
    await page.addInitScript((simulated) => {
      Object.defineProperty(navigator,'userAgentData',{value:undefined});
      Object.defineProperty(navigator,'platform',{value:simulated});
      localStorage.setItem('getpath-theme','invalid');
      document.addEventListener('readystatechange', () => {
        if (document.readyState === 'interactive') window.initialTheme = document.documentElement.dataset.theme;
      });
    },system);
    await page.goto(url,{waitUntil:'networkidle'});
    assert.equal(await page.evaluate(() => window.initialTheme),'dark');
    assert.equal(await page.evaluate(() => getComputedStyle(document.documentElement).scrollBehavior),'auto');
    assert.equal(await page.locator('[role=tab][aria-selected=true]').getAttribute('id'),tab);
    await page.tap('#menu-button');
    await page.tap('#menu a[href="#install"]');
    await page.tap('#gp');
    assert.ok(await page.isVisible('#alias-note'));
    await page.tap('#theme');
    await backgroundReady(page);
    assert.equal(await page.locator('html').getAttribute('data-theme'),'light');
    await page.emulateMedia({colorScheme:'light'});
    await page.emulateMedia({colorScheme:'dark'});
    assert.equal(await page.locator('html').getAttribute('data-theme'),'light');
    await page.locator('details').evaluateAll(details => details.forEach(el => el.open = true));
    await layout(page,390,844);
    if (tab === 'windows') {
      await accessibility(page);
      await page.locator('#install').evaluate(node => node.scrollIntoView());
      await screen(page,'windows-phone-install');
    }
    await ctx.close();
  }
}

async function checkCopiedCommand(page, section, expected) {
  await page.click(section + ' .copy');
  await page.waitForSelector(section + ' .copied');
  // Use a real paste gesture so the test also works without clipboard-read permission.
  await page.evaluate(() => {
    const target = document.createElement('textarea');
    target.id = 'paste-target';
    document.body.append(target);
    target.focus({preventScroll:true});
  });
  await page.keyboard.press('Control+v');
  await page.waitForFunction(() => document.querySelector('#paste-target').value.length > 0);
  assert.equal(await page.inputValue('#paste-target'), expected);
  await page.locator('#paste-target').evaluate(el => el.remove());
}

async function features(browser, name) {
  const chrome = name === 'chromium';
  const page = await open(browser, chrome ? {permissions:['clipboard-read','clipboard-write']} : {});
  if (chrome) await metadata(page);
  assert.equal(await page.locator('html').getAttribute('data-theme'), 'light');
  await page.click('#theme');
  await backgroundReady(page);
  await page.reload({waitUntil:'networkidle'});
  assert.equal(await page.locator('html').getAttribute('data-theme'),'dark');
  await page.click('#theme');
  await backgroundReady(page);
  await page.keyboard.press('Tab');
  assert.ok(await page.evaluate(() => document.activeElement.matches(':focus-visible')));
  await page.click('.primary');
  assert.equal(new URL(page.url()).hash, '#install');
  await page.click('#mac');
  await page.keyboard.press('ArrowRight');
  assert.equal(await page.locator('[role=tab][aria-selected=true]').getAttribute('id'), 'linux');
  await page.keyboard.press('End');
  assert.equal(await page.locator('[role=tab][aria-selected=true]').getAttribute('id'), 'windows');
  await page.keyboard.press('Home');
  assert.equal(await page.locator('[role=tab][aria-selected=true]').getAttribute('id'), 'mac');
  await page.keyboard.press('ArrowLeft');
  assert.equal(await page.locator('[role=tab][aria-selected=true]').getAttribute('id'), 'windows');
  for (const os of ['mac','windows','linux']) {
    await page.click('#' + os);
    const win = os === 'windows';
    for (const on of [false,true]) {
      await page.locator('#gp').setChecked(on);
      const first = 'git clone https://github.com/doggy8088/getpath.git';
      const expected = win
        ? first + '\nif ($LASTEXITCODE -eq 0) { .\\getpath\\install.ps1' + (on ? ' -WithGp' : '') + ' }'
        : first + ' &&\n  sh getpath/install.sh' + (on ? ' --with-gp' : '');
      assert.equal(await page.textContent('#install-command'), expected);
      assert.equal(await page.isVisible('#alias-note'),on);
      await checkCopiedCommand(page, '#install', expected);
    }
    const root = {mac:'/Users/mei/work',linux:'/home/mei/work',windows:'C:\\Users\\mei\\work'}[os];
    for (const scenario of ['file','folder','print','alias']) {
      await page.click('[data-case="' + scenario + '"]');
      const file = scenario === 'file' ? '會議紀錄 12 月.md' : 'README.md';
      assert.equal(await page.textContent('#example-result'), scenario === 'folder' ? root : root + (win?'\\':'/') + file);
      const command = { file:'getpath "會議紀錄 12 月.md"', folder:'getpath .', print:'getpath -n README.md', alias:'gp README.md' };
      assert.equal(await page.textContent('#example-command'), command[scenario]);
      await checkCopiedCommand(page, '#examples', command[scenario]);
    }
  }
  for (const question of await page.locator('summary').all()) {
    await question.focus();
    await page.keyboard.press('Enter');
    assert.equal(await question.evaluate(el => el.parentElement.open),true);
    await page.keyboard.press('Space');
    assert.equal(await question.evaluate(el => el.parentElement.open),false);
  }
  await page.setViewportSize({width:390,height:844});
  await backgroundReady(page);
  await page.click('#menu-button');
  assert.ok(await page.isVisible('#menu'));
  await page.keyboard.press('Escape');
  assert.equal(await page.isVisible('#menu'),false);
  await page.click('#menu-button');
  await page.click('#menu a[href="#examples"]');
  assert.equal(new URL(page.url()).hash,'#examples');
  assert.equal(await page.isVisible('#menu'),false);
  await page.locator('footer a[target]').focus();
  await page.keyboard.press('Tab');
  await page.keyboard.press('Shift+Tab');
  assert.ok(await page.locator('footer a[target]').evaluate(el => el === document.activeElement && getComputedStyle(el).outlineStyle !== 'none'));
  await page.context().close();
  console.log(name, 'interactive checks passed');
}

async function recovery(browser) {
  const page = await open(browser,{colorScheme:'dark'},() => {
    Object.defineProperty(window,'localStorage',{get(){throw new DOMException('Blocked','SecurityError')}});
    Object.defineProperty(navigator,'clipboard',{configurable:true,value:{writeText:async () => { throw new DOMException('Denied','NotAllowedError'); }}});
  });
  assert.equal(await page.locator('html').getAttribute('data-theme'),'dark');
  await page.emulateMedia({colorScheme:'light'});
  await page.waitForSelector('html[data-theme=light]');
  await backgroundReady(page);
  await page.click('#theme');
  await backgroundReady(page);
  assert.match(await page.textContent('#status'),/儲存/);
  await page.click('#install .copy');
  await page.waitForSelector('#status:not(:empty)');
  assert.match(await page.textContent('#status'),/已選取/);
  assert.equal(await page.evaluate(() => window.getSelection().toString()),await page.textContent('#install-command'));
  await page.evaluate(() => {
    Object.defineProperty(navigator,'clipboard',{value:undefined});
    document.execCommand = () => false;
  });
  await page.click('#examples .copy');
  assert.match(await page.textContent('#status'),/已選取/);
  assert.equal(await page.evaluate(() => window.getSelection().toString()),await page.textContent('#example-command'));
  await page.context().close();
  const fallback = await open(browser,{permissions:['clipboard-read','clipboard-write']},() => {
    const clipboard = navigator.clipboard;
    window.readCopiedText = () => clipboard.readText();
    Object.defineProperty(navigator,'clipboard',{value:undefined});
  });
  await fallback.click('#install .copy');
  assert.equal(await fallback.evaluate(() => window.readCopiedText()),await fallback.textContent('#install-command'));
  await fallback.context().close();
}

(async () => {
  for (const engine of [chromium,firefox,webkit]) {
    const browser = await engine.launch();
    try {
      if (engine === chromium) await visualTests(browser);
      await features(browser,engine.name());
      if (engine === chromium) {
        await recovery(browser);
        await preferences(browser);
      }
    } catch (error) {
      issues.push(engine.name() + ': ' + error.stack);
    } finally {
      await browser.close();
    }
  }
  if (issues.length) {
    console.error(JSON.stringify(issues,null,2));
    process.exitCode = 1;
  } else {
    console.log('Responsive layout, keyboard, clipboard, themes, network, metadata and accessibility passed on ' + url);
  }
})();
