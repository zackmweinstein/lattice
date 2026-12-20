// Optional macOS smoke test with Node 22+ and Firefox. A private disposable
// profile and a local article fixture keep real libraries out of this test.
// Set LATTICE_TEST_HOST to a temporary -D TESTING helper to test the native
// handshake and SQLite write. Otherwise use a stub for the native reply.
import {mkdtempSync, mkdirSync, readFileSync, writeFileSync, cpSync, rmSync, lstatSync, realpathSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {fileURLToPath} from "node:url";
import {spawn, execFileSync} from "node:child_process";
import {createServer} from "node:http";
import {once} from "node:events";
import assert from "node:assert/strict";

const work = mkdtempSync(join(tmpdir(), "lattice-firefox-"));
const profile = join(work, "profile");
const dirs = ["Downloads", "Library", "Library/Application Support"].map(name => join(work, name));
const source = fileURLToPath(new URL("../../Firefox", import.meta.url));
const fixture = join(work, "extension");
const test = Promise.withResolvers();
const helper = process.env.LATTICE_TEST_HOST;
const probe = "org.lattice.test" + process.pid;
function registerHost() {
  const path = realpathSync(helper);
  assert.ok(path.startsWith("/private/tmp/Lattice-Test.") ||
    path.startsWith(realpathSync(tmpdir()) + "/Lattice-Test."), "Use a temporary Lattice-Test.*/Host binary");
  assert.ok(readFileSync(path).includes("LATTICE_TEST_HOME"), "Require a -D TESTING binary");
  cpSync(path, join(work, "Host"));
  const wrapper = join(work, "run-test-host");
  // Also set these in the child in case macOS omits the launch environment.
  writeFileSync(wrapper, `#!/bin/sh
cd "$(/usr/bin/dirname "$0")" || exit 1
export HOME="$PWD" CFFIXED_USER_HOME="$PWD" LATTICE_TEST_HOME="$PWD"
exec "$PWD/Host" "$@"
`, {mode:0o700});
  const dir = join(work, "Library/Application Support/Mozilla/NativeMessagingHosts");
  mkdirSync(dir, {recursive:true});
  for (const name of [probe, "org.lattice.citations"]) {
    writeFileSync(join(dir, name + ".json"), JSON.stringify({
      name, description:"Lattice disposable test", type:"stdio", path:wrapper,
      allowed_extensions:["capture@lattice.local"],
    }));
  }
}
let native;
const server = createServer(async (req, res) => {
  if (req.method === "POST") {
    let body = "";
    for await (const data of req) body += data;
    console.log(req.url, body);
    if (req.url === "/native") native = JSON.parse(body);
    if (req.url === "/status") test.resolve(body);
    res.end();
  } else {
    res.setHeader("content-type", "text/html");
    res.end('<!doctype html><title>Sample article</title>' +
      '<meta name="citation_title" content="A test paper">' +
      '<meta name="citation_doi" content="10.1103/example.111">' +
      '<meta name="citation_author" content="Alice Smith">' +
      '<meta name="citation_publication_date" content="2020/01/01">' +
      '<meta name="citation_journal_title" content="Example Journal">' +
      '<meta name="citation_firstpage" content="123456">');
  }
});
let firefox, socket, timeout;
try {
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const origin = "http://127.0.0.1:" + server.address().port;
  mkdirSync(profile);
  for (const dir of dirs) mkdirSync(dir);
  cpSync(source, fixture, {recursive: true});
  const read = name => readFileSync(join(fixture, name), "utf8");
  const write = (name, content) => writeFileSync(join(fixture, name), content);
  const manifest = JSON.parse(read("manifest.json"));
  manifest.host_permissions = ["http://127.0.0.1/*"];
  if (helper) registerHost();
  else manifest.permissions = manifest.permissions.filter(name => name !== "nativeMessaging");
  write("manifest.json", JSON.stringify(manifest));
  // Navigate to the real popup in an inactive tab to simulate the toolbar
  // click. The sole active tab is a static article served on loopback.
  let background = read("save.js");
  if (!helper) background = background.replace("browser.runtime.sendNativeMessage", "mockHost") + `
    async function mockHost(name, paper) {
      await fetch("${origin}/native", {method:"POST", body:JSON.stringify({name, paper})});
      return {ok: true, title: paper.title, action: "added"};
    }
  `;
  write("save.js", background + `
    browser.runtime.onInstalled.addListener(async () => {
      // Confirm Firefox uses this temporary home before trying the real name.
      if (${!!helper}) {
        try {
          const reply = await browser.runtime.sendNativeMessage("${probe}", {});
          if (reply.error !== "No paper title was found.") throw new Error(reply.error);
        } catch (error) {
          await fetch("${origin}/status", {method:"POST", body:"Isolated host unavailable. " + error.message});
          return;
        }
      }
      browser.tabs.create({active:false, url:browser.runtime.getURL("popup.html")});
    });
  `);
  write("popup.js", read("popup.js").replace("savePaper();", `
    savePaper().finally(() => fetch("${origin}/status", {method:"POST", body:document.body.innerText}));
  `));
  const binary = "/Applications/Firefox.app/Contents/MacOS/firefox";
  firefox = spawn(binary, ["--headless", "--no-remote", "--profile", profile,
    "--remote-debugging-port", "0", "about:blank"], {
    env: {...process.env, HOME:work, CFFIXED_USER_HOME:work, LATTICE_TEST_HOME:work, MOZ_CRASHREPORTER_DISABLE:"1"},
    stdio:["ignore","ignore","pipe"]
  });
  const ready = Promise.withResolvers();
  firefox.stderr.on("data", data => {
    const endpoint = data.toString().match(/WebDriver BiDi listening on (ws:\/\/127\.0\.0\.1:\d+)/);
    if (endpoint) ready.resolve(endpoint[1]);
  });
  firefox.on("exit", code => ready.reject(new Error("Firefox stopped with code " + code)));
  const deadline = new Promise((_, reject) => {
    timeout = setTimeout(() => reject(new Error("No Firefox result after 20 seconds")), 20000);
  });
  async function check() {
    socket = new WebSocket(await ready.promise + "/session");
    await once(socket, "open");
    let id = 0;
    async function call(method, params) {
      socket.send(JSON.stringify({id: ++id, method, params}));
      for (;;) {
        const [event] = await once(socket, "message");
        const reply = JSON.parse(event.data);
        if (reply.id !== id) continue;
        if (reply.error) throw new Error(reply.error + " " + reply.message);
        return reply.result;
      }
    }
    const {capabilities} = await call("session.new", {capabilities: {}});
    console.log("Firefox", capabilities.browserVersion);
    const {contexts: [{context}]} = await call("browsingContext.getTree", {});
    await call("browsingContext.navigate", {context, url: origin + "/paper", wait:"complete"});
    const install = path => call("webExtension.install", {extensionData:{type:"path", path}});
    // Check the unmodified add-on first, then exercise the fixture copy.
    const {extension} = await install(source);
    console.log("Installed", extension);
    assert.equal(extension, "capture@lattice.local");
    await call("webExtension.uninstall", {extension});
    await install(fixture);
    const status = await test.promise;
    assert.match(status, /Saved to Lattice/);
    assert.match(status, /A test paper/);
    if (helper) {
      const db = join(work, "Lattice/Library.sqlite");
      const rows = execFileSync("/usr/bin/sqlite3", ["-readonly", db,
        "SELECT title, authors, doi FROM papers JOIN capture ON papers.id = capture.paper;"],
        {encoding:"utf8"});
      assert.equal(rows.trim(), 'A test paper|["Alice Smith"]|10.1103/example.111');
      console.log("Firefox native messaging, SQLite record and pending selection verified.");
    } else {
      assert.equal(native.name, "org.lattice.citations");
      assert.equal(native.paper.doi, "10.1103/example.111");
      assert.deepEqual(native.paper.authors, ["Alice Smith"]);
    }
    await call("session.end", {});
  }
  await Promise.race([check(), deadline]);
} finally {
  clearTimeout(timeout);
  socket?.close();
  if (firefox?.exitCode === null && !firefox.signalCode) {
    firefox.kill();
    await once(firefox, "exit");
  }
  server.close();
  try {
    rmSync(work, {recursive:true, force:true});
  } catch (error) {
    // macOS can put a deny-delete ACL on standard home subfolders.
    // Only touch folders created above inside this test's temporary home.
    if (!["ENOTEMPTY", "EACCES", "EPERM"].includes(error.code)) throw error;
    for (const dir of dirs) {
      if (lstatSync(dir, {throwIfNoEntry:false})?.isDirectory()) execFileSync("/bin/chmod", ["-N", dir]);
    }
    rmSync(work, {recursive:true, force:true});
  }
}
