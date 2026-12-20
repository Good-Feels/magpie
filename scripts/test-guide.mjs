#!/usr/bin/env node
// Run "npm install --prefix .build/site-tests --ignore-scripts playwright-core@1.56.1" first.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {execFileSync} from "node:child_process";
import {createServer} from "node:http";
import {readFile, mkdir, writeFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {platform, release} from "node:os";
import {fileURLToPath} from "node:url";
import {join, resolve, extname, sep} from "node:path";
const root = fileURLToPath(new URL("../", import.meta.url));
const require = createRequire(join(root, ".build/site-tests/package.json"));
const {chromium} = require("playwright-core");
const docs = join(root, "docs");
const dir = join(root, "test-results", new Date().toISOString().replace(/\D/g,"").slice(0,14) + "-guide");
await mkdir(dir, {recursive:true});
const report = {platform: platform() + " " + release(), revision: execFileSync("git", ["rev-parse","HEAD"], {cwd: root,encoding:"utf8"}).trim(), hashes:{}, scenarios:[]};
for (const name of ["scripts/test-guide.mjs","docs/index.html","docs/styles.css","docs/guide.html","docs/guide.js","docs/guide.css","docs/privacy.html"]) {
  report.hashes[name] = createHash("sha256").update(await readFile(join(root,name))).digest("hex");
}
const mime = {".js":"text/javascript",".css":"text/css",".html":"text/html",".png":"image/png",".webp":"image/webp"};
const server = createServer(async (req,res) => {
  try {
    const path = new URL(req.url,"http://localhost").pathname;
    if (!path.startsWith("/magpie/")) throw Error();
    const file = resolve(docs, path.slice(8) || "index.html");
    if (!file.startsWith(docs + sep) || !mime[extname(file)]) throw Error();
    const bytes = await readFile(file);
    res.writeHead(200, {"Content-Type":mime[extname(file)]});
    res.end(bytes);
  } catch { res.writeHead(404); res.end(); }
});
await new Promise((ok, reject) => server.once("error",reject).listen(0,"127.0.0.1",ok));
const base = process.argv[2] || "http://127.0.0.1:" + server.address().port + "/magpie/";
report.base = base;
let browser;
try {
  browser = await chromium.launch({channel:"chrome",headless:true,timeout:20000});
  report.browser = "Google Chrome " + browser.version();
  for (const width of [1440,390,320]) {
    const scenario = {id:"MAG-WEB-" + width,status:"failed"};
    report.scenarios.push(scenario);
    const page = await browser.newPage({viewport:{width,height:940},reducedMotion:"reduce"});
    page.setDefaultTimeout(8000);
    const errors = [];
    page.on("pageerror", err => errors.push(err.message));
    await page.goto(base, {waitUntil:"domcontentloaded"});
    await page.getByRole("link",{name:"User guide",exact:true}).click();
    await page.getByRole("heading",{name:"How to use Magpie"}).waitFor();
    assert.match(await page.locator(".edition").innerText(), /1\.0\.23.*⌃⌘V/);
    assert.equal(await page.getByText(/test build/i).count(),0);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({path:join(dir,width+".png")});
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), "horizontal overflow at " + width);
    const input = page.getByRole("combobox",{name:"Search sample clips"});
    const result = page.getByRole("status");
    await input.fill("STUDIO");
    assert.equal(await page.getByRole("option").count(),1);
    await input.press("Enter");
    assert.equal(await result.textContent(),"Sample paste → 24 Birch Street, Suite 5");
    await input.fill("trail");
    await input.press("Meta+Enter");
    assert.equal(await result.textContent(),"Sample copy → https://example.org/maps/48");
    await input.fill("no-match");
    await input.press("Enter");
    assert.ok(await page.getByText(/No matches/).isVisible());
    assert.equal(await input.getAttribute("aria-activedescendant"), null);
    await input.press("Escape");
    await input.press("ArrowUp");
    assert.equal(await input.getAttribute("aria-activedescendant"),"address");
    await input.press("ArrowDown");
    assert.equal(await input.getAttribute("aria-activedescendant"),"trail");
    await page.getByRole("option",{name:/north entrance/}).click();
    assert.equal(await result.textContent(),"Sample copy → Meet at the north entrance");
    await page.getByRole("button",{name:"Reset"}).click();
    assert.equal(await page.getByRole("option").count(),3);
    const nav = page.getByRole("navigation",{name:"In this guide"});
    assert.equal(await nav.getByRole("link").count(),7);
    for (const link of await nav.getByRole("link").all()) {
      const href = await link.getAttribute("href");
      await link.click();
      assert.ok(page.url().endsWith(href));
      assert.equal(await page.locator(href+" h2").count(),1);
    }
    await page.getByText("Which version am I using?").click();
    assert.ok(await page.getByText(/The GitHub edition/).isVisible());
    const help = page.locator("#help");
    assert.equal(await help.getByRole("link",{name:"open a GitHub issue"}).getAttribute("href"),
      "https://github.com/Good-Feels/magpie/issues");
    assert.ok((await help.getByRole("link",{name:"hello@getgoodfeels.com"}).getAttribute("href")).startsWith("mailto:hello@getgoodfeels.com"));
    await help.getByRole("link",{name:"Mac App Store privacy policy"}).click();
    await page.getByRole("heading",{name:"Privacy policy",exact:true}).waitFor();
    assert.ok(page.url().endsWith("/privacy.html"));
    assert.equal(await page.locator("#sharing h3").count(),3);
    assert.match(await page.locator("#delete").innerText(),/Clear All History/);
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), "privacy overflow at " + width);
    await page.screenshot({path:join(dir,width+"-privacy.png")});
    await page.getByRole("link",{name:"Support",exact:true}).click();
    assert.ok(page.url().endsWith("guide.html#help"));
    await page.getByRole("link",{name:"Magpie home"}).first().click();
    assert.equal(page.url(),base);
    assert.deepEqual(errors,[]);
    scenario.status = "passed";
    await page.close();
  }
} catch (error) {
  report.error = error.message.slice(0,550);
  throw error;
} finally {
  await browser?.close();
  server.close();
  await writeFile(join(dir,"results.json"), JSON.stringify(report,null,2));
  console.log(dir, report.browser, report.scenarios);
}
