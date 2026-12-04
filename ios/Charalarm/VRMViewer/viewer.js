// キャラの VRM を表示する。Swift (VRMWebView) から ?model=<URL>&framing=<bust|full> で開く。
// 読み込みの結果は webkit.messageHandlers.vrm に { type: "loaded" | "error", message } で返す。
// 表情は Swift から setExpression('happy') のように変える。
// 口パクは声を流すときに startSpeaking([口の開き具合...], コマ数/秒)、止めるときに stopSpeaking() を呼ぶ。
// 口パク・表情の動き方はモデルごとに違うので、設定 (下の defaultSettings の形) で変えられる (#366)。
// ?settings=<JSON> か configure({...}) で渡し、書いていない項目はモデルを見て決めるか既定値を使う。
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { VRMLoaderPlugin, VRMUtils } from '@pixiv/three-vrm';
import { limitTextureSize } from './texture-limit.js';

const params = new URLSearchParams(location.search);
const modelURL = params.get('model');
const framing = params.get('framing') ?? 'bust';

// 口パク・表情の設定の既定値 (結衣に合わせた値)。null の項目は読み込んだモデルを見て決める
const defaultSettings = {
  // 口パクに使う表情の名前。null ならモデルの aa → oh → ou → ih → ee のうち中身があるもの
  mouthExpression: null,
  // 口の開き具合の上限
  mouthMaxOpen: 0.9,
  // 口の開く・閉じる速さ (閉じるのを少しゆっくりにして、パクパクしすぎないようにする)
  mouthOpenSpeed: 30,
  mouthCloseSpeed: 18,
  // ふだんの微笑みの口の表情の名前 (前から順に、モデルにあるものを使う) と強さ
  smileExpressions: ['微笑み・口', 'リラックス・口'],
  smileWeight: 0.6,
  // 話しているあいだ表情を弱める割合。null なら、表情が口の動きを打ち消す (overrideMouth) モデルだけ 0.7
  speakingEmotionDamping: null,
};
let settings = { ...defaultSettings, ...readSettingsParam() };
// モデルを見て決めた値 (settings で null の項目に使う)
let autoSettings = { mouthExpression: 'aa', speakingEmotionDamping: 0.7 };

function readSettingsParam() {
  try {
    return JSON.parse(params.get('settings') ?? '{}') ?? {};
  } catch {
    return {};
  }
}

// 設定を変える。書いた項目だけ変わる
window.configure = (partial) => {
  settings = { ...settings, ...(partial ?? {}) };
};

function setting(name) {
  return settings[name] ?? autoSettings[name] ?? defaultSettings[name];
}

// 中身 (モーフなど) がある表情か。名前だけあって何も動かない表情がある (しおりの aa)
function hasBinds(expressions, name) {
  const expression = expressions?.getExpression(name);
  return Boolean(expression && expression.binds.length > 0);
}

// 読み込んだモデルを見て、書いていない項目を決める (手持ちの VRM でも、数字を決めずにそれなりに動くように)
function detectSettings(loadedVRM) {
  const expressions = loadedVRM.expressionManager;
  const mouthExpression = ['aa', 'oh', 'ou', 'ih', 'ee'].find((name) => hasBinds(expressions, name)) ?? null;
  const blocksMouth = (expressions?.expressions ?? [])
    .some((expression) => emotions.includes(expression.expressionName) && expression.overrideMouth !== 'none');
  return { mouthExpression, speakingEmotionDamping: blocksMouth ? 0.7 : 0 };
}

function post(type, message = '') {
  window.webkit?.messageHandlers?.vrm?.postMessage({ type, message });
}

const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.outputColorSpace = THREE.SRGBColorSpace;
document.body.appendChild(renderer.domElement);
// メモリが足りないなどで WebGL の描画が失われたら、Swift に知らせる (黒いままにせず、ログで原因を見分けられるように)
renderer.domElement.addEventListener('webglcontextlost', () => {
  post('error', 'WebGL のコンテキストが失われました');
});

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(30, window.innerWidth / window.innerHeight, 0.1, 20);

const light = new THREE.DirectionalLight(0xffffff, Math.PI);
light.position.set(0.5, 1.5, 2).normalize();
scene.add(light);
scene.add(new THREE.AmbientLight(0xffffff, 0.6));

let vrm = null;
const clock = new THREE.Clock();

// 頭の高さに合わせてカメラを置く。bust は胸から上、full は全身
function frameCamera() {
  const head = vrm.humanoid.getNormalizedBoneNode('head');
  const headY = head ? head.getWorldPosition(new THREE.Vector3()).y : 1.4;
  if (framing === 'full') {
    camera.position.set(0, headY * 0.55, 4.2);
    camera.lookAt(0, headY * 0.5, 0);
  } else {
    camera.position.set(0, headY - 0.05, 1.3);
    camera.lookAt(0, headY - 0.12, 0);
  }
}

// T ポーズのままにならないよう腕を下ろす (VRM 1.0 の正規化ボーン。キャラは +Z を向く)
function restPose() {
  const bone = (name) => vrm.humanoid.getNormalizedBoneNode(name);
  bone('leftUpperArm')?.rotation.set(0, 0, -1.2);
  bone('rightUpperArm')?.rotation.set(0, 0, 1.2);
  bone('leftLowerArm')?.rotation.set(0, -0.15, 0);
  bone('rightLowerArm')?.rotation.set(0, 0.15, 0);
}

// 呼吸と、表情があればまばたき
let nextBlink = 2;
// いまのまばたきの強さ (0〜1)。表情を出しているときも目を閉じられるよう、updateEmotion で使う
let blinkValue = 0;
function idle(elapsed) {
  const chest = vrm.humanoid.getNormalizedBoneNode('chest') ?? vrm.humanoid.getNormalizedBoneNode('spine');
  if (chest) chest.rotation.x = Math.sin(elapsed * 1.6) * 0.015;
  const neck = vrm.humanoid.getNormalizedBoneNode('neck');
  if (neck) neck.rotation.y = Math.sin(elapsed * 0.5) * 0.04;

  const expressions = vrm.expressionManager;
  if (expressions?.getExpression('blink')) {
    const t = elapsed - nextBlink;
    blinkValue = t > 0 && t < 0.15 ? Math.sin((t / 0.15) * Math.PI) : 0;
    expressions.setValue('blink', blinkValue);
    if (t >= 0.15) nextBlink = elapsed + 2 + Math.random() * 3;
  }
}

// 会話の返事に合わせた表情。neutral はどれも出さない。急に変わらないよう少しずつ切り替える
const emotions = ['happy', 'angry', 'sad', 'relaxed', 'surprised'];
let emotion = 'neutral';
window.setExpression = (name) => {
  emotion = name;
};

// 真顔に見えないよう、ふだんも口元を少し微笑ませる (モデルにある口だけの表情)。怒り・悲しみ・驚きと笑顔のときは足さない。
// 口の表情の名前はモデルで違うので、設定の名前を前から順に見て、見つかったものを使う (結衣は「微笑み・口」がない)
const smilingEmotions = ['neutral', 'relaxed'];

// 表情の強さ。まばたきの一瞬だけ弱めて出すので、もとの強さはここに持つ
const emotionWeights = {};

function updateEmotion(delta) {
  const expressions = vrm.expressionManager;
  if (!expressions) return;
  const rate = Math.min(1, delta * 6);
  const ease = (name, target) => {
    if (!expressions.getExpression(name)) return;
    const value = expressions.getValue(name) ?? 0;
    expressions.setValue(name, value + (target - value) * rate);
  };
  // 笑顔などの表情は、モデルの設定 (overrideBlink: blend) で、出しているあいだまばたきを弱める。
  // 表情を出したままだと目を閉じなくなるので、まばたきの一瞬だけ表情を弱め、目を閉じてから元の表情に戻す
  for (const name of emotions) {
    if (!expressions.getExpression(name)) continue;
    const weight = emotionWeights[name] ?? 0;
    emotionWeights[name] = weight + ((name === emotion ? 1 : 0) - weight) * rate;
    // 笑顔などは口の動きも弱める (overrideMouth) ので、話しているあいだは弱める
    expressions.setValue(name, emotionWeights[name] * (1 - blinkValue) * (1 - speakingValue * setting('speakingEmotionDamping')));
  }
  const smileExpression = setting('smileExpressions').find((name) => expressions.getExpression(name));
  // 微笑みの口は口の動きを打ち消すので、話しているあいだは出さない
  const smileWeight = smilingEmotions.includes(emotion) ? setting('smileWeight') : 0;
  if (smileExpression) ease(smileExpression, smileWeight * (1 - speakingValue));
}

// 口パク。Swift が声から作った口の開き具合を、流し始めた時刻から順に使う。母音の形は出さず「あ」の口で開け閉めする
let mouthTrack = null;
let mouthStartedAt = 0;
// いまの口の開き具合 (0〜1)
let mouthValue = 0;
// 話しているあいだ 1 に近づく。微笑みの口や表情は口の動きを打ち消す (overrideMouth) ので、話しているあいだは弱める
let speakingValue = 0;
window.startSpeaking = (levels, framesPerSecond) => {
  mouthTrack = { levels, framesPerSecond };
  mouthStartedAt = performance.now();
};
window.stopSpeaking = () => {
  mouthTrack = null;
};

function updateMouth(delta) {
  const expressions = vrm.expressionManager;
  const mouthExpression = setting('mouthExpression');
  // 口の形の表情がないモデルは口パクしない
  if (!mouthExpression || !expressions?.getExpression(mouthExpression)) return;
  let target = 0;
  if (mouthTrack) {
    const frame = Math.floor(((performance.now() - mouthStartedAt) / 1000) * mouthTrack.framesPerSecond);
    if (frame < mouthTrack.levels.length) {
      target = mouthTrack.levels[frame];
    } else {
      mouthTrack = null;
    }
  }
  // 閉じるときは開くときより少しゆっくりにして、パクパクしすぎないようにする
  const rate = Math.min(1, delta * (target > mouthValue ? setting('mouthOpenSpeed') : setting('mouthCloseSpeed')));
  mouthValue += (target - mouthValue) * rate;
  // 文と文のあいだで微笑みに戻りきらないよう、話し終えてからはゆっくり戻す
  const speakingTarget = mouthTrack ? 1 : 0;
  speakingValue += (speakingTarget - speakingValue) * Math.min(1, delta * (speakingTarget > speakingValue ? 10 : 2));
  expressions.setValue(mouthExpression, mouthValue * setting('mouthMaxOpen'));
}

function animate() {
  requestAnimationFrame(animate);
  const delta = Math.min(clock.getDelta(), 0.1);
  if (vrm) {
    idle(clock.elapsedTime);
    updateMouth(delta);
    updateEmotion(delta);
    vrm.update(delta);
  }
  renderer.render(scene, camera);
}

window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
});

if (!modelURL) {
  post('error', 'model が指定されていません');
} else {
  const loader = new GLTFLoader();
  loader.register((parser) => new VRMLoaderPlugin(parser));
  loader.loadAsync(modelURL)
    .then(async (gltf) => {
      const loadedVRM = gltf.userData.vrm;
      if (!loadedVRM) {
        post('error', 'VRM ではありません');
        return;
      }
      // 大きいモデルや端末内の旧キャッシュも、初回の描画前に 2K 以下にする。
      const textures = await gltf.parser.getDependencies('texture');
      limitTextureSize(textures, Math.min(2048, renderer.capabilities.maxTextureSize));
      vrm = loadedVRM;
      autoSettings = detectSettings(loadedVRM);
      VRMUtils.removeUnnecessaryVertices(gltf.scene);
      VRMUtils.combineSkeletons(gltf.scene);
      VRMUtils.rotateVRM0(vrm);
      vrm.scene.traverse((object) => { object.frustumCulled = false; });
      scene.add(vrm.scene);
      restPose();
      vrm.update(0);
      frameCamera();
      post('loaded');
    })
    .catch((error) => {
      vrm = null;
      post('error', String(error?.message ?? error));
    });
}

animate();
