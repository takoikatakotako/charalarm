// キャラの Live2D のモデルを表示する。Swift (Live2DWebView) から ?model=<model3.json のパス>&framing=<bust|full> で開く。
// &hiddenBottom=<pt> は、ビューの下のほうで画面の外にはみ出している高さ。渡すと、絵の下の端が画面の中に見えないように大きさを合わせる。
// 読み込みの結果は webkit.messageHandlers.live2d に { type: "loaded" | "error", message } で返す。
// 3D (VRMViewer/viewer.js) と同じ呼び方にしている:
//   表情は setExpression('happy') のように 3D の表情の名前で変える (モデルの表情に読み替える)。
//   口パクは startSpeaking([口の開き具合...], コマ数/秒) で始め、stopSpeaking() で止める。
// Cubism SDK for Web の Framework を使う。Framework と Cubism Core は規約で公開リポジトリに置けないので、
// build.sh で SDK の zip から組み立てて Live2DViewer/lib/ に置く。
import { CubismFramework, LogLevel, Option } from '../sdk/Framework/src/live2dcubismframework';
import { CubismModelSettingJson } from '../sdk/Framework/src/cubismmodelsettingjson';
import { ICubismModelSetting } from '../sdk/Framework/src/icubismmodelsetting';
import { CubismUserModel } from '../sdk/Framework/src/model/cubismusermodel';
import { CubismMatrix44 } from '../sdk/Framework/src/math/cubismmatrix44';
import { ACubismMotion } from '../sdk/Framework/src/motion/acubismmotion';
import { CubismMotion } from '../sdk/Framework/src/motion/cubismmotion';
import { CubismEyeBlink } from '../sdk/Framework/src/effect/cubismeyeblink';
import { BreathParameterData, CubismBreath } from '../sdk/Framework/src/effect/cubismbreath';
import { CubismDefaultParameterId } from '../sdk/Framework/src/cubismdefaultparameterid';
import { CubismIdHandle } from '../sdk/Framework/src/id/cubismid';
import { CubismWebGLOffscreenManager } from '../sdk/Framework/src/rendering/cubismoffscreenmanager';

const params = new URLSearchParams(location.search);
const modelPath = params.get('model') ?? '';
const framing = params.get('framing') ?? 'bust';
const hiddenBottom = Number(params.get('hiddenBottom') ?? 0);
const shaderPath = './lib/Shaders/WebGL/';

// 3D の表情の名前 → モデルの表情の名前 (exp3.json のファイル名の「名前.表情.exp3.json」の表情のところ)。前から順に、モデルにあるものを使う
const expressionNames: Record<string, string[]> = {
  happy: ['smile', 'happy'],
  relaxed: ['smile', 'shy'],
  angry: ['angry'],
  sad: ['sad', 'gloom'],
  surprised: ['surprised'],
};

function post(type: string, message = ''): void {
  (window as any).webkit?.messageHandlers?.live2d?.postMessage({ type, message });
}

function fail(message: string): void {
  console.error(message);
  post('error', message);
}

async function fetchBuffer(path: string): Promise<ArrayBuffer> {
  const response = await fetch(path);
  if (!response.ok) {
    throw new Error(`${path} を読めません (${response.status})`);
  }
  return response.arrayBuffer();
}

function loadImage(path: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => resolve(image);
    image.onerror = () => reject(new Error(`${path} を読めません`));
    image.src = path;
  });
}

/** 口の開き具合を、声に合わせて送る */
class MouthTrack {
  private levels: number[] = [];
  private framesPerSecond = 30;
  private startedAt = 0;
  private value = 0;

  start(levels: number[], framesPerSecond: number): void {
    this.levels = levels;
    this.framesPerSecond = framesPerSecond;
    this.startedAt = performance.now();
  }

  stop(): void {
    this.levels = [];
  }

  /** いまの口の開き具合 (0〜1)。開くのは速く、閉じるのは少しゆっくり */
  update(deltaTimeSeconds: number): number {
    const frame = Math.floor(((performance.now() - this.startedAt) / 1000) * this.framesPerSecond);
    const target = frame < this.levels.length ? this.levels[frame] : 0;
    const speed = target > this.value ? 30 : 18;
    this.value += (target - this.value) * Math.min(1, speed * deltaTimeSeconds);
    return this.value;
  }
}

class Live2DModel extends CubismUserModel {
  private directory = '';
  private setting: ICubismModelSetting | null = null;
  private expressionsByName = new Map<string, ACubismMotion>();
  private idleMotions: CubismMotion[] = [];
  private eyeBlinkIds: CubismIdHandle[] = [];
  private lipSyncIds: CubismIdHandle[] = [];
  readonly mouth = new MouthTrack();

  async load(path: string, gl: WebGL2RenderingContext, width: number, height: number): Promise<void> {
    this.directory = path.substring(0, path.lastIndexOf('/') + 1);
    const settingBuffer = await fetchBuffer(path);
    const setting = new CubismModelSettingJson(settingBuffer, settingBuffer.byteLength);
    this.setting = setting;

    this.loadModel(await fetchBuffer(this.directory + setting.getModelFileName()));
    if (!this.getModel()) {
      throw new Error('moc3 を読めません');
    }

    for (let i = 0; i < setting.getExpressionCount(); i++) {
      const fileName = setting.getExpressionFileName(i);
      const buffer = await fetchBuffer(this.directory + fileName);
      const expression = this.loadExpression(buffer, buffer.byteLength, setting.getExpressionName(i));
      // 名前は「Smile」「笑顔」などモデルで違うので、ファイル名 (Yui.smile.exp3.json の smile) でも引けるようにする
      const key = fileName.replace(/\.exp3\.json$/i, '').split('.').pop()?.toLowerCase() ?? '';
      this.expressionsByName.set(key, expression);
      this.expressionsByName.set(setting.getExpressionName(i).toLowerCase(), expression);
    }

    if (setting.getPhysicsFileName() !== '') {
      const buffer = await fetchBuffer(this.directory + setting.getPhysicsFileName());
      this.loadPhysics(buffer, buffer.byteLength);
    }
    if (setting.getPoseFileName() !== '') {
      const buffer = await fetchBuffer(this.directory + setting.getPoseFileName());
      this.loadPose(buffer, buffer.byteLength);
    }

    for (let i = 0; i < setting.getEyeBlinkParameterCount(); i++) {
      this.eyeBlinkIds.push(setting.getEyeBlinkParameterId(i));
    }
    for (let i = 0; i < setting.getLipSyncParameterCount(); i++) {
      this.lipSyncIds.push(setting.getLipSyncParameterId(i));
    }
    if (this.eyeBlinkIds.length > 0) {
      this._eyeBlink = CubismEyeBlink.create(setting);
    }
    const ids = CubismFramework.getIdManager();
    this._breath = CubismBreath.create();
    this._breath.setParameters([
      new BreathParameterData(ids.getId(CubismDefaultParameterId.ParamAngleX), 0.0, 4.0, 6.5345, 0.5),
      new BreathParameterData(ids.getId(CubismDefaultParameterId.ParamAngleY), 0.0, 2.0, 3.5345, 0.5),
      new BreathParameterData(ids.getId(CubismDefaultParameterId.ParamBodyAngleX), 0.0, 1.5, 15.5345, 0.5),
      new BreathParameterData(ids.getId(CubismDefaultParameterId.ParamBreath), 0.5, 0.5, 3.2345, 1),
    ]);

    // 待機のモーションだけをくり返す (まばたきは CubismEyeBlink、口は口パクで動かす)
    for (let i = 0; i < setting.getMotionCount('Idle'); i++) {
      const buffer = await fetchBuffer(this.directory + setting.getMotionFileName('Idle', i));
      const motion = this.loadMotion(buffer, buffer.byteLength, `Idle_${i}`, undefined, undefined, setting, 'Idle', i);
      if (motion) {
        motion.setEffectIds(this.eyeBlinkIds, this.lipSyncIds);
        this.idleMotions.push(motion);
      }
    }

    const layout = new Map<string, number>();
    setting.getLayoutMap(layout);
    this._modelMatrix.setupFromLayout(layout);
    this.getModel().saveParameters();

    this.createRenderer(width, height);
    const renderer = this.getRenderer();
    renderer.startUp(gl);
    renderer.loadShaders(shaderPath);
    renderer.setIsPremultipliedAlpha(true);
    for (let i = 0; i < setting.getTextureCount(); i++) {
      const image = await loadImage(this.directory + setting.getTextureFileName(i));
      renderer.bindTexture(i, createTexture(gl, image));
    }
  }

  setExpression(name: string): void {
    if (!this._expressionManager) return;
    const expression = (expressionNames[name] ?? [])
      .map((key) => this.expressionsByName.get(key))
      .find((found) => found);
    if (expression) {
      this._expressionManager.startMotion(expression, false);
    } else {
      // neutral や、モデルにない表情は、表情を外す
      this._expressionManager.stopAllMotions();
    }
  }

  update(deltaTimeSeconds: number): void {
    const model = this.getModel();
    model.loadParameters();
    if (this._motionManager.isFinished() && this.idleMotions.length > 0) {
      const motion = this.idleMotions[Math.floor(Math.random() * this.idleMotions.length)];
      this._motionManager.startMotionPriority(motion, false, 1);
    }
    const motionUpdated = this._motionManager.updateMotion(model, deltaTimeSeconds);
    model.saveParameters();

    if (!motionUpdated) {
      this._eyeBlink?.updateParameters(model, deltaTimeSeconds);
    }
    this._expressionManager?.updateMotion(model, deltaTimeSeconds);
    this._breath?.updateParameters(model, deltaTimeSeconds);
    this._physics?.evaluate(model, deltaTimeSeconds);
    const mouth = this.mouth.update(deltaTimeSeconds);
    for (const id of this.lipSyncIds) {
      model.setParameterValueById(id, mouth);
    }
    this._pose?.updateParameters(model, deltaTimeSeconds);
    model.update();
  }

  draw(projection: CubismMatrix44, framebuffer: WebGLFramebuffer | null, width: number, height: number): void {
    projection.multiplyByMatrix(this._modelMatrix);
    const renderer = this.getRenderer();
    renderer.setMvpMatrix(projection);
    renderer.setRenderState(framebuffer as WebGLFramebuffer, [0, 0, width, height]);
    renderer.drawModel(shaderPath);
  }
}

function createTexture(gl: WebGL2RenderingContext, image: HTMLImageElement): WebGLTexture {
  const texture = gl.createTexture() as WebGLTexture;
  gl.bindTexture(gl.TEXTURE_2D, texture);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, 1);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
  gl.generateMipmap(gl.TEXTURE_2D);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return texture;
}

async function main(): Promise<void> {
  if (typeof (window as any).Live2DCubismCore === 'undefined') {
    fail('Cubism Core がアプリに入っていません');
    return;
  }
  const option = new Option();
  option.logFunction = (message: string) => console.log(message);
  option.loggingLevel = LogLevel.LogLevel_Warning;
  CubismFramework.startUp(option);
  CubismFramework.initialize();

  const canvas = document.getElementById('stage') as HTMLCanvasElement;
  const resize = (): void => {
    const ratio = Math.min(window.devicePixelRatio, 2);
    canvas.width = Math.round(canvas.clientWidth * ratio);
    canvas.height = Math.round(canvas.clientHeight * ratio);
  };
  resize();
  const gl = canvas.getContext('webgl2', { alpha: true, premultipliedAlpha: true, preserveDrawingBuffer: false });
  if (!gl) {
    fail('WebGL2 が使えません');
    return;
  }
  canvas.addEventListener('webglcontextlost', () => fail('WebGL のコンテキストが失われました'));
  const framebuffer = gl.getParameter(gl.FRAMEBUFFER_BINDING) as WebGLFramebuffer | null;

  const model = new Live2DModel();
  await model.load(modelPath, gl, canvas.width, canvas.height);

  const w = window as any;
  w.setExpression = (name: string) => model.setExpression(name);
  w.startSpeaking = (levels: number[], framesPerSecond: number) => model.mouth.start(levels, framesPerSecond);
  w.stopSpeaking = () => model.mouth.stop();
  window.addEventListener('resize', resize);

  // 描くのを待たずに知らせる (アプリは読み込むまでビューを透明にしていて、そのあいだは requestAnimationFrame が回らない)
  post('loaded');

  let last = performance.now();
  const frame = (now: number): void => {
    const deltaTimeSeconds = Math.min((now - last) / 1000, 0.1);
    last = now;
    const { width, height } = canvas;
    gl.viewport(0, 0, width, height);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);

    const offscreen = CubismWebGLOffscreenManager.getInstance();
    offscreen.beginFrameProcess(gl);
    model.update(deltaTimeSeconds);
    model.draw(projectionMatrix(model, width, height), framebuffer, width, height);
    offscreen.endFrameProcess(gl);
    offscreen.releaseStaleRenderTextures(gl);

    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
}

// 頭 (前髪の上の端からあごまで) の大きさ (画面の高さに対する割合) と、頭の真ん中の高さ (画面の上の端が 1、下の端が -1)。
// しおりがちょうどよく見える値。どのモデルも頭がこの大きさ・高さになるように出す (モデルごとに絵の大きさが違うので)
const faceFraming: Record<string, { size: number; center: number }> = {
  full: { size: 0.134, center: 0.84 },
  bust: { size: 0.376, center: 0.6 },
};

/** メッシュの上下の端 (モデルの単位)。無いメッシュは null */
function verticalBounds(model: Live2DModel, id: string): { top: number; bottom: number } | null {
  const cubismModel = model.getModel();
  const index = cubismModel.getDrawableIndex(CubismFramework.getIdManager().getId(id));
  if (index < 0) return null;
  const vertices = cubismModel.getDrawableVertices(index);
  let top = -Infinity;
  let bottom = Infinity;
  for (let i = 1; i < vertices.length; i += 2) {
    top = Math.max(top, vertices[i]);
    bottom = Math.min(bottom, vertices[i]);
  }
  return top > bottom ? { top, bottom } : null;
}

/** 頭の上下の端。上は前髪 (無ければ顔) の上の端、下は顔 (ArtMeshFace) の下の端。顔の無いモデルは null */
function faceBounds(model: Live2DModel): { top: number; bottom: number } | null {
  const face = verticalBounds(model, 'ArtMeshFace');
  if (!face) return null;
  const frontHair = verticalBounds(model, 'ArtMeshFrontHair');
  return { top: Math.max(face.top, frontHair?.top ?? face.top), bottom: face.bottom };
}

/** 絵の下の端 (見えているメッシュのいちばん下。モデルの単位) */
function modelBottom(model: Live2DModel): number {
  const cubismModel = model.getModel();
  let bottom = Infinity;
  for (let index = 0; index < cubismModel.getDrawableCount(); index++) {
    if (!cubismModel.getDrawableDynamicFlagIsVisible(index) || cubismModel.getDrawableOpacity(index) <= 0) continue;
    const vertices = cubismModel.getDrawableVertices(index);
    for (let i = 1; i < vertices.length; i += 2) {
      bottom = Math.min(bottom, vertices[i]);
    }
  }
  return bottom;
}

// 絵の下の端を、画面の下の端よりどれだけ下に出すか (pt)。足元は息や待機の動きで動かないので、すきまが見えないだけの分にする
// (大きくすると、足先まで描かれているモデル (紅葉) の足先が切れてしまう)
const bottomMargin = 2;

let bottom = Infinity;
let face: { top: number; bottom: number } | null | undefined;

/** 画面に合わせた行列。full は全身、bust は胸から上を大きく出す */
function projectionMatrix(model: Live2DModel, width: number, height: number): CubismMatrix44 {
  const projection = new CubismMatrix44();
  const cubismModel = model.getModel();
  // 顔の位置は、最初のコマ (パラメータが既定の値) で測る
  if (face === undefined) {
    face = faceBounds(model);
    bottom = modelBottom(model);
  }
  if (face) {
    // 画面の高さを -1〜1 にして、顔の大きさと高さを合わせる
    projection.scale(height / width, 1.0);
    const target = faceFraming[framing] ?? faceFraming.bust;
    let scale = (target.size * 2) / (face.top - face.bottom);
    // 頭の上の端の高さ。大きくするときも、ここは動かさない
    const headTop = target.center + target.size;
    if (hiddenBottom > 0 && bottom < face.top) {
      // ひざ下までしか描かれていないモデル (結衣) などで、絵の切れ目が画面の中に見えないよう、画面の下に届くまで大きくする
      const screenBottom = -1 + (2 * (hiddenBottom - bottomMargin)) / window.innerHeight;
      scale = Math.max(scale, (headTop - screenBottom) / (face.top - bottom));
    }
    const matrix = model.getModelMatrix();
    matrix.scale(scale, scale);
    matrix.translate(0, headTop - scale * face.top);
    return projection;
  }

  // 顔の分からないモデルは、モデルの高さを画面の高さに合わせる。画面より横長なモデルは幅に合わせる
  const canvasRatio = cubismModel.getCanvasHeight() / cubismModel.getCanvasWidth();
  if (canvasRatio < height / width) {
    model.getModelMatrix().setWidth(2.0);
    projection.scale(1.0, width / height);
  } else {
    model.getModelMatrix().setHeight(2.0);
    projection.scale(height / width, 1.0);
  }
  if (framing === 'bust') {
    const zoom = 2.8;
    const view = new CubismMatrix44();
    view.scale(zoom, zoom);
    view.translate(0, 1.04 - zoom);
    projection.multiplyByMatrix(view);
  }
  return projection;
}

main().catch((error) => fail(error instanceof Error ? error.message : String(error)));
