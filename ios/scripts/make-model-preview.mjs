// キャラの紹介に出す、動くモデル (VRM・Live2D) の軽いプレビュー (音のない透過の HEVC 動画) を作る。
// アニメーション GIF・WebP は同じ見た目で 10 倍ほど重いので使わない。
//   node ios/scripts/make-model-preview.mjs path/to/yui.vrm path/to/live2d-20261225/Yui.model3.json
// モデルの隣に、アプリが探す名前 (CharaModel.previewURL) で置く:
//   yui.vrm → yui.preview.mov / live2d-20261225/Yui.model3.json → live2d-20261225/preview.mov
// アプリと同じビューアを Chrome で開き、時計を 1 コマずつ進めて描くので、パソコンの速さで動きは変わらない。
// 要るもの: macOS、Google Chrome、ffmpeg (brew install ffmpeg)、Live2D は組み立て済みのビューア (ios/live2d-viewer/README.md)
import { execFile, spawn } from 'node:child_process';
import { link, mkdtemp, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { basename, dirname, extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

const run = promisify(execFile);
const chromePath = process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const appDirectory = resolve(dirname(fileURLToPath(import.meta.url)), '../Charalarm');

const size = 720;
const framesPerSecond = 24;
// 揺れものが落ち着くまで捨てる長さと、使う長さ。使うところを行って戻る形でつなぐので、1 周は約 2 倍になる
const warmUpSeconds = 1;
const seconds = 3;
const quality = 50;

const mimeTypes = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.json': 'application/json', '.png': 'image/png' };

function previewPath(modelPath) {
  return modelPath.endsWith('.vrm')
    ? modelPath.replace(/\.vrm$/, '.preview.mov')
    : join(dirname(modelPath), 'preview.mov');
}

/** /model/ 以下でモデルのフォルダ、それ以外でビューアを返す */
async function serve(viewerDirectory, modelDirectory) {
  const server = createServer(async (request, response) => {
    const path = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const [root, relative] = path.startsWith('/model/') ? [modelDirectory, path.slice('/model/'.length)] : [viewerDirectory, path];
    const file = join(root, relative);
    try {
      if (!file.startsWith(root + sep)) throw new Error('フォルダの外');
      const data = await readFile(file);
      response.writeHead(200, { 'Content-Type': mimeTypes[extname(file)] ?? 'application/octet-stream' }).end(data);
    } catch {
      response.writeHead(404).end();
    }
  });
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  return server;
}

/** ページの時計・乱数・requestAnimationFrame を差し替え、__step() で 1 コマずつ進められるようにする */
function installClock(frameMilliseconds) {
  let now = 0;
  let callbacks = [];
  let seed = 1;
  performance.now = () => now;
  Math.random = () => {
    seed = (seed * 16807) % 2147483647;
    return seed / 2147483647;
  };
  window.requestAnimationFrame = (callback) => callbacks.push(callback);
  const receive = ({ type, message }) => { window.__result = { type, message }; };
  window.webkit = { messageHandlers: { vrm: { postMessage: receive }, live2d: { postMessage: receive } } };
  window.__step = (capture) => {
    now += frameMilliseconds;
    const current = callbacks;
    callbacks = [];
    current.forEach((callback) => callback(now));
    // 描いた直後でないと、WebGL の絵は読めない
    return capture ? document.querySelector('canvas').toDataURL('image/png') : null;
  };
}

async function withPage(action) {
  const profile = await mkdtemp(join(tmpdir(), 'model-preview-chrome-'));
  const chrome = spawn(chromePath, [
    '--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--hide-scrollbars', 'about:blank',
  ], { stdio: ['ignore', 'ignore', 'pipe'] });
  // 起動できなかったときは exit が来ないので、どちらでも来る close を待つ
  const closed = new Promise((done) => chrome.once('close', done));
  try {
    const endpoint = await new Promise((done, reject) => {
      let log = '';
      chrome.once('error', reject);
      chrome.once('exit', () => reject(new Error(`Chrome が終わりました: ${log}`)));
      chrome.stderr.on('data', (data) => {
        log += data;
        const match = log.match(/ws:\/\/[^\s]+/);
        if (match) done(match[0]);
      });
    });
    const targets = await (await fetch(`http://${new URL(endpoint).host}/json`)).json();
    const socket = new WebSocket(targets.find((target) => target.type === 'page').webSocketDebuggerUrl);
    await new Promise((done, reject) => { socket.onopen = done; socket.onerror = reject; });
    const waiting = new Map();
    let lastID = 0;
    socket.onmessage = ({ data }) => {
      const { id, result, error } = JSON.parse(data);
      if (!waiting.has(id)) return;
      const { done, reject } = waiting.get(id);
      waiting.delete(id);
      if (error) reject(new Error(error.message)); else done(result);
    };
    const send = (method, params = {}) => new Promise((done, reject) => {
      waiting.set(++lastID, { done, reject });
      socket.send(JSON.stringify({ id: lastID, method, params }));
    });
    const evaluate = async (expression) => {
      const { result, exceptionDetails } = await send('Runtime.evaluate', { expression, returnByValue: true });
      if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
      return result.value;
    };
    return await action(send, evaluate);
  } finally {
    chrome.kill();
    await closed;
    await rm(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
  }
}

async function makePreview(modelPath) {
  const isVRM = modelPath.endsWith('.vrm');
  if (!isVRM && !modelPath.endsWith('.model3.json')) {
    throw new Error('.vrm か .model3.json を渡してください');
  }
  await stat(modelPath);
  const server = await serve(join(appDirectory, isVRM ? 'VRMViewer' : 'Live2DViewer'), dirname(modelPath));
  const work = await mkdtemp(join(tmpdir(), 'model-preview-'));
  try {
    const frames = await withPage(async (send, evaluate) => {
      await send('Page.enable');
      await send('Emulation.setDeviceMetricsOverride', { width: size, height: size, deviceScaleFactor: 1, mobile: false });
      await send('Page.addScriptToEvaluateOnNewDocument', { source: `(${installClock})(${1000 / framesPerSecond})` });
      const query = new URLSearchParams({ model: `/model/${basename(modelPath)}`, framing: 'bust' });
      await send('Page.navigate', { url: `http://127.0.0.1:${server.address().port}/index.html?${query}` });

      const deadline = Date.now() + 60_000;
      let result;
      while (!(result = await evaluate('window.__result'))) {
        if (Date.now() > deadline) throw new Error('モデルの読み込みが終わりません');
        await new Promise((done) => setTimeout(done, 100));
      }
      if (result.type !== 'loaded') throw new Error(result.message);

      for (let i = 0; i < warmUpSeconds * framesPerSecond; i++) await evaluate('__step(false)');
      const files = [];
      for (let i = 0; i < seconds * framesPerSecond; i++) {
        const dataURL = await evaluate('__step(true)');
        const file = join(work, `${String(i).padStart(3, '0')}.png`);
        await writeFile(file, Buffer.from(dataURL.split(',')[1], 'base64'));
        files.push(file);
      }
      return files;
    });
    // 行って戻る。両端のコマは 1 回だけ使う
    const loop = [...frames, ...frames.slice(1, -1).reverse()];
    await Promise.all(loop.map((file, i) => link(file, join(work, `loop-${String(i).padStart(3, '0')}.png`))));
    const output = previewPath(modelPath);
    // 透過の HEVC は、色に透明度を掛けた (premultiplied) 絵を渡す決まり。掛けないと輪郭に白や黒のふちが出る
    await run('ffmpeg', [
      '-v', 'error', '-y', '-framerate', String(framesPerSecond), '-i', join(work, 'loop-%03d.png'),
      '-vf', 'format=gbrap,premultiply=inplace=1,format=bgra',
      '-c:v', 'hevc_videotoolbox', '-allow_sw', '1', '-q:v', String(quality), '-alpha_quality', '0.5', '-tag:v', 'hvc1',
      '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', output,
    ]);
    console.log(`${output} (${Math.round((await stat(output)).size / 1024)} KB, ${loop.length} コマ)`);
  } finally {
    server.close();
    server.closeAllConnections();
    await rm(work, { recursive: true, force: true });
  }
}

const models = process.argv.slice(2).map((path) => resolve(path));
if (models.length === 0) {
  console.error('使い方: node make-model-preview.mjs <model.vrm | model3.json>...');
  process.exit(1);
}
const results = await Promise.allSettled(models.map(makePreview));
results.forEach((result, i) => {
  if (result.status === 'rejected') console.error(`${models[i]}: ${result.reason.message}`);
});
if (results.some((result) => result.status === 'rejected')) process.exit(1);
