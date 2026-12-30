"use client";

import { useState, type ReactNode } from "react";
import Image from "next/image";
import useSWR from "swr";
import { toast } from "sonner";
import { useCharas } from "@/hooks/use-chara";
import { createChara, fetchResourceFiles, updateChara } from "@/lib/api/chara";
import { ApiClientError } from "@/lib/api/client";
import { LANGUAGES } from "@/lib/api/types";
import type {
  AppearanceType,
  Chara,
  CharaProfile,
  CharaSettings,
  ConversationType,
} from "@/lib/api/types";
import { CharaResources } from "@/components/chara/chara-resources";
import { CharaTapLines } from "@/components/chara/chara-tap-lines";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";

const inputClass =
  "w-full rounded-md border border-input bg-background px-3 py-2 text-sm ring-offset-background placeholder:text-muted-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2";

const appearanceOptions: TypeOption<AppearanceType>[] = [
  {
    value: "illustration",
    label: "立ち絵",
    description: "表情ごとのイラスト（PNG）",
  },
  {
    value: "vrm",
    label: "3D（VRM）",
    description: "VRM のモデル。古いアプリ用に立ち絵も1枚用意する",
  },
  {
    value: "live2d",
    label: "Live2D",
    description: "Live2D のモデル（model3.json）。古いアプリ用に立ち絵も1枚用意する",
  },
];

const conversationOptions: TypeOption<ConversationType>[] = [
  {
    value: "none",
    label: "アラーム専用",
    description: "録音したボイスで電話をかけるだけ",
  },
  {
    value: "voicevox",
    label: "VOICEVOX",
    description: "端末内の VOICEVOX で合成して会話",
  },
  {
    value: "gemini",
    label: "Gemini",
    description: "サーバの Gemini TTS で合成して会話",
  },
];

/** 会話に使える言語。並びは第一言語の優先順 */
const languageOptions = LANGUAGES;

const emptySettings: CharaSettings = {
  enable: false,
  name: "",
  description: "",
  profiles: [],
  displayOrder: 0,
  preset: false,
  portraitFileName: "",
  appearanceType: "illustration",
  vrmFileName: "",
  live2DFileName: "",
  conversationType: "none",
  conversationPrompt: "",
  conversationStyles: {},
  voicevoxStyleID: 0,
  conversationLanguages: ["ja"],
  geminiVoice: "",
  geminiVoiceStyle: "",
  callOpeningPrompt: "",
  callEndingPrompt: "",
  callNoInputEndingPrompt: "",
};

function toSettings(chara: Chara): CharaSettings {
  return {
    enable: chara.enable,
    name: chara.name,
    description: chara.description,
    profiles: chara.profiles,
    displayOrder: chara.displayOrder,
    preset: chara.preset ?? false,
    portraitFileName: chara.portraitFileName ?? "",
    appearanceType: chara.appearanceType,
    vrmFileName: chara.vrmFileName,
    live2DFileName: chara.live2DFileName ?? "",
    conversationType: chara.conversationType,
    conversationPrompt: chara.conversationPrompt,
    conversationStyles: chara.conversationStyles ?? {},
    voicevoxStyleID: chara.voicevoxStyleID,
    conversationLanguages: chara.conversationLanguages,
    geminiVoice: chara.geminiVoice,
    geminiVoiceStyle: chara.geminiVoiceStyle,
    callOpeningPrompt: chara.callOpeningPrompt,
    callEndingPrompt: chara.callEndingPrompt,
    callNoInputEndingPrompt: chara.callNoInputEndingPrompt,
  };
}

/** before から変わった言語の話し方だけを返す */
function changedStyles(
  styles: Record<string, string>,
  before: Record<string, string>,
): Record<string, string> {
  return Object.fromEntries(
    LANGUAGES.map(({ value }) => [value, styles[value] ?? ""] as const).filter(
      ([language, style]) => style !== (before[language] ?? ""),
    ),
  );
}

function errorMessage(err: unknown, fallback: string): string {
  return err instanceof ApiClientError ? err.message : fallback;
}

interface TypeOption<T extends string> {
  value: T;
  label: string;
  description: string;
}

function TypeSelect<T extends string>({
  options,
  value,
  onChange,
}: {
  options: TypeOption<T>[];
  value: T;
  onChange: (value: T) => void;
}) {
  return (
    <div className="grid gap-2 sm:grid-cols-3">
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          onClick={() => onChange(option.value)}
          className={`rounded-md border px-3 py-2 text-left transition-colors ${
            value === option.value
              ? "border-primary bg-primary/5 ring-1 ring-primary"
              : "border-input hover:bg-muted"
          }`}
        >
          <div className="font-medium">{option.label}</div>
          <div className="text-xs text-muted-foreground">
            {option.description}
          </div>
        </button>
      ))}
    </div>
  );
}

function Field({
  label,
  hint,
  children,
}: {
  label: string;
  hint?: string;
  children: ReactNode;
}) {
  return (
    <div className="space-y-1.5">
      <label className="font-medium">{label}</label>
      {hint && <p className="text-xs text-muted-foreground">{hint}</p>}
      {children}
    </div>
  );
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="space-y-3 border-t pt-4">
      <h3 className="text-sm font-semibold">{title}</h3>
      {children}
    </section>
  );
}

function ProfilesEditor({
  profiles,
  onChange,
}: {
  profiles: CharaProfile[];
  onChange: (profiles: CharaProfile[]) => void;
}) {
  const update = (index: number, patch: Partial<CharaProfile>) =>
    onChange(profiles.map((p, i) => (i === index ? { ...p, ...patch } : p)));

  return (
    <div className="space-y-2">
      {profiles.map((profile, index) => (
        <div key={index} className="grid gap-2 sm:grid-cols-[8rem_1fr_1fr_auto]">
          <input
            className={inputClass}
            value={profile.title}
            placeholder="声優"
            onChange={(e) => update(index, { title: e.target.value })}
          />
          <input
            className={inputClass}
            value={profile.name}
            placeholder="名前"
            onChange={(e) => update(index, { name: e.target.value })}
          />
          <input
            className={inputClass}
            value={profile.url}
            placeholder="https://..."
            onChange={(e) => update(index, { url: e.target.value })}
          />
          <Button
            type="button"
            variant="ghost"
            onClick={() => onChange(profiles.filter((_, i) => i !== index))}
          >
            削除
          </Button>
        </div>
      ))}
      <Button
        type="button"
        variant="outline"
        size="sm"
        onClick={() => onChange([...profiles, { title: "", name: "", url: "" }])}
      >
        クレジットを追加
      </Button>
    </div>
  );
}

/** 見た目の1つ。そろっているか（アプリで選べるか）と、既定かどうかを出す */
function AppearanceCard({
  title,
  ready,
  readyText,
  notReadyText,
  isDefault,
  onSelectDefault,
  children,
}: {
  title: string;
  ready: boolean;
  readyText: string;
  notReadyText: string;
  isDefault: boolean;
  onSelectDefault: () => void;
  children?: ReactNode;
}) {
  return (
    <div
      className={`space-y-2 rounded-md border p-3 ${
        isDefault ? "border-primary ring-1 ring-primary" : "border-input"
      }`}
    >
      <div className="flex items-center justify-between gap-2">
        <span className="font-medium">{title}</span>
        <Badge variant={ready ? "secondary" : "outline"}>
          {ready ? "アプリで選べる" : "未設定"}
        </Badge>
      </div>
      <p className="text-xs text-muted-foreground">{ready ? readyText : notReadyText}</p>
      {children}
      <label className="flex items-center gap-2 text-xs">
        <input
          type="radio"
          checked={isDefault}
          onChange={onSelectDefault}
          className="h-3.5 w-3.5"
        />
        既定にする
      </label>
    </div>
  );
}

/** キャラの設定のフォーム。charaID を渡さなければ追加、渡せば編集 */
function CharaForm({
  chara,
  onSaved,
  onCancel,
}: {
  chara?: Chara;
  onSaved: () => void;
  onCancel?: () => void;
}) {
  const isNew = chara === undefined;
  const [charaID, setCharaID] = useState(chara?.charaID ?? "");
  const [settings, setSettings] = useState<CharaSettings>(
    chara ? toSettings(chara) : emptySettings,
  );
  // フォームを開いたとき（保存したら、そのとき）の話し方。編集したかを見分けるのに使う。
  // chara は開いたあとに読み直されて変わることがあるので、比べる相手にしない
  const [savedStyles, setSavedStyles] = useState(settings.conversationStyles);
  const [saving, setSaving] = useState(false);
  // VRM のファイル名はアップロード済みの .vrm から選ぶ（追加する前のキャラにはファイルがない）
  const { data: files } = useSWR(
    chara ? `/chara/${chara.charaID}/files` : null,
    () => fetchResourceFiles(chara!.charaID),
  );
  const expressionImageCount = Object.values(chara?.expressions ?? {}).reduce(
    (count, e) => count + e.imageFileNames.length,
    0,
  );
  const vrmFiles = (files?.files ?? [])
    .map((f) => f.fileName)
    .filter((name) => name.toLowerCase().endsWith(".vrm"));
  const imageFiles = (files?.files ?? [])
    .map((f) => f.fileName)
    .filter((name) => /\.(png|webp|jpe?g)$/i.test(name));

  const set = <K extends keyof CharaSettings>(key: K, value: CharaSettings[K]) =>
    setSettings((prev) => ({ ...prev, [key]: value }));

  const handleSave = async () => {
    setSaving(true);
    try {
      if (isNew) {
        await createChara({ charaID, ...settings });
        toast.success(`${settings.name} を追加しました`);
      } else {
        // 話し方は編集した言語だけを送る。ほかの画面で先に保存された話し方を、開いたときの内容に戻さない
        const { conversationStyles, ...rest } = settings;
        const changed = changedStyles(conversationStyles, savedStyles);
        const saved = await updateChara(chara.charaID, {
          ...rest,
          ...(Object.keys(changed).length > 0 && { conversationStyles: changed }),
        });
        const latest = saved.conversationStyles ?? {};
        setSavedStyles(latest);
        // サーバにある話し方を出す。保存中に書き足した言語だけは、そのまま残す
        setSettings((prev) => ({
          ...prev,
          conversationStyles: { ...latest, ...changedStyles(prev.conversationStyles, conversationStyles) },
        }));
        toast.success(`${settings.name} を更新しました`);
      }
      onSaved();
    } catch (err) {
      toast.error(errorMessage(err, "保存に失敗しました"));
    } finally {
      setSaving(false);
    }
  };

  const talks = settings.conversationType !== "none";

  return (
    <div className="space-y-4 text-sm">
      {isNew && (
        <Field
          label="charaID"
          hint="リバースドメイン形式（例: com.charalarm.yui）。リソースの置き場所にも使うので、あとから変えられない"
        >
          <input
            className={`${inputClass} font-mono`}
            value={charaID}
            placeholder="com.charalarm.xxx"
            onChange={(e) => setCharaID(e.target.value.trim())}
          />
        </Field>
      )}

      <label className="flex items-center gap-2">
        <input
          type="checkbox"
          checked={settings.enable}
          onChange={(e) => set("enable", e.target.checked)}
          className="h-4 w-4"
        />
        <span className="font-medium">
          {settings.preset
            ? "有効（自分のキャラの見た目一覧に出す）"
            : "有効（アプリのキャラ一覧に出し、ランダムなアラームにも使う）"}
        </span>
      </label>

      <label className="flex items-center gap-2">
        <input
          type="checkbox"
          checked={settings.preset}
          onChange={(e) => set("preset", e.target.checked)}
          className="h-4 w-4"
        />
        <span className="font-medium">
          「自分のキャラ」の見た目プリセットにする
        </span>
      </label>

      {settings.preset && (
        <p className="rounded-md bg-muted p-3 text-muted-foreground">
          名前は見た目の選択肢のラベルです。ユーザーは自分の名前・性格・声を別々に設定します。
          「リソース」で画像をアップロードし、normal の画像に設定してください。
          下の会話と声の設定は、未設定のときや古いアプリ向けの既定値です。
        </p>
      )}

      <div className="grid gap-4 sm:grid-cols-[1fr_8rem]">
        <Field label="名前">
          <input
            className={inputClass}
            value={settings.name}
            onChange={(e) => set("name", e.target.value)}
          />
        </Field>
        <Field label="表示順">
          <input
            className={inputClass}
            type="number"
            value={settings.displayOrder}
            onChange={(e) => set("displayOrder", Number(e.target.value) || 0)}
          />
        </Field>
      </div>
      <p className="-mt-2 text-xs text-muted-foreground">
        表示順は小さいほど一覧の先頭。同じなら charaID 順
      </p>

      <Field label="説明">
        <textarea
          className={`${inputClass} min-h-20 resize-y`}
          value={settings.description}
          onChange={(e) => set("description", e.target.value)}
        />
      </Field>

      <Field label="クレジット">
        <ProfilesEditor
          profiles={settings.profiles}
          onChange={(profiles) => set("profiles", profiles)}
        />
      </Field>

      <Field label="カードの絵">
        <div className="flex items-start gap-3">
          {settings.portraitFileName && files?.baseURL && imageFiles.includes(settings.portraitFileName) && (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={`${files.baseURL}/${chara!.charaID}/${settings.portraitFileName}`}
              alt=""
              className="h-20 w-20 shrink-0 rounded-md border bg-muted object-contain"
            />
          )}
          <div className="w-full space-y-1">
            <select
              className={`${inputClass} font-mono`}
              value={settings.portraitFileName}
              disabled={isNew}
              onChange={(e) => set("portraitFileName", e.target.value)}
            >
              <option value="">なし（アプリは立ち絵を使う）</option>
              {settings.portraitFileName && !imageFiles.includes(settings.portraitFileName) && (
                <option value={settings.portraitFileName}>
                  {settings.portraitFileName}（ファイルがありません）
                </option>
              )}
              {imageFiles.map((name) => (
                <option key={name} value={name}>
                  {name}
                </option>
              ))}
            </select>
            <p className="text-xs text-muted-foreground">
              キャラ選びのカードに出す、背景が透けた上半身か顔の画像。リソースタブで上げて選ぶ
            </p>
          </div>
        </div>
      </Field>

      <Section title="見た目（複数持てる）">
        <p className="text-xs text-muted-foreground">
          そろっている見た目は、すべてアプリで切り替えられる。「既定」はユーザーが選ぶ前に出す見た目
        </p>
        <div className="grid gap-3 sm:grid-cols-2">
          <AppearanceCard
            title="3D（VRM）"
            ready={settings.vrmFileName !== "" && vrmFiles.includes(settings.vrmFileName)}
            readyText={settings.vrmFileName}
            notReadyText={
              isNew
                ? "追加したあと、リソースタブで .vrm をアップロードして選ぶ"
                : "リソースタブでアップロードした .vrm を選ぶ"
            }
            isDefault={settings.appearanceType === "vrm"}
            onSelectDefault={() => set("appearanceType", "vrm")}
          >
            <select
              className={`${inputClass} font-mono`}
              value={settings.vrmFileName}
              disabled={isNew}
              onChange={(e) => set("vrmFileName", e.target.value)}
            >
              <option value="">なし</option>
              {/* 今の値がまだアップロードされていなくても選択肢に残す */}
              {settings.vrmFileName && !vrmFiles.includes(settings.vrmFileName) && (
                <option value={settings.vrmFileName}>{settings.vrmFileName}（ファイルがありません）</option>
              )}
              {vrmFiles.map((name) => (
                <option key={name} value={name}>
                  {name}
                </option>
              ))}
            </select>
          </AppearanceCard>
          <AppearanceCard
            title="Live2D"
            ready={settings.live2DFileName !== ""}
            readyText={settings.live2DFileName}
            notReadyText="モデルのフォルダを S3 の {キャラID}/live2d-日付/ に上げて、model3.json のパスを入れる"
            isDefault={settings.appearanceType === "live2d"}
            onSelectDefault={() => set("appearanceType", "live2d")}
          >
            {/* フォルダはリソースタブの一覧に出ないので、パスを直接入れる。更新するときはフォルダ名を変える（端末はフォルダごとキャッシュする） */}
            <input
              className={`${inputClass} font-mono`}
              value={settings.live2DFileName}
              placeholder="live2d-20261224/Yui.model3.json"
              onChange={(e) => set("live2DFileName", e.target.value.trim())}
            />
          </AppearanceCard>
          <AppearanceCard
            title="イラスト"
            ready={expressionImageCount > 0}
            readyText={`表情の画像 ${expressionImageCount}枚`}
            notReadyText="リソースタブで画像を上げて、表情に登録する"
            isDefault={settings.appearanceType === "illustration"}
            onSelectDefault={() => set("appearanceType", "illustration")}
          />
        </div>
      </Section>

      <Section title="会話（1つ選ぶ）">
        <TypeSelect
          options={conversationOptions}
          value={settings.conversationType}
          onChange={(value) => {
            set("conversationType", value);
            if (value === "voicevox") set("conversationLanguages", ["ja"]);
          }}
        />
        {!talks && (
          <p className="text-xs text-muted-foreground">
            「VOICEVOX」か「Gemini」を選ぶと、人格プロンプトと声の欄が出る
          </p>
        )}

        {talks && (
          <Field
            label="人格プロンプト"
            hint="どの言語でも変わらないこと（性格・好きなもの・ユーザーとの関係・してはいけないこと）。ここを変えるとアプリの更新なしで性格が変わる"
          >
            <textarea
              className={`${inputClass} min-h-32 resize-y font-mono`}
              value={settings.conversationPrompt}
              onChange={(e) => set("conversationPrompt", e.target.value)}
              placeholder="例: あなたはずんだの妖精のずんだもんです。明るくて…"
            />
          </Field>
        )}

        {talks && (
          <Field
            label="会話できる言語"
            hint="アプリで選んだ言語にキャラが対応していれば、その言語で話す。対応していなければ日本語で話す。VOICEVOX は日本語だけ"
          >
            <div className="flex flex-wrap gap-x-4 gap-y-2">
              {languageOptions.map((option) => {
                const checked = settings.conversationLanguages.includes(option.value);
                const disabled = settings.conversationType === "voicevox" && option.value !== "ja";
                return (
                  <label
                    key={option.value}
                    className={`flex items-center gap-2 ${disabled ? "text-muted-foreground" : ""}`}
                  >
                    <input
                      type="checkbox"
                      className="h-4 w-4"
                      checked={checked && !disabled}
                      disabled={disabled}
                      onChange={(e) =>
                        set(
                          "conversationLanguages",
                          languageOptions
                            .map((o) => o.value)
                            .filter((value) =>
                              value === option.value
                                ? e.target.checked
                                : settings.conversationLanguages.includes(value),
                            ),
                        )
                      }
                    />
                    {option.label}
                  </label>
                );
              })}
            </div>
          </Field>
        )}

        {/* タップのセリフの下書きは、会話できる言語でなくても（会話しないキャラでも）作れるので、いつも全部の言語を出す */}
        {languageOptions.map((option) => (
          <Field
            key={option.value}
            label={`話し方：${option.label}`}
            hint="この言語の会話と、タップのセリフの下書きで使う。口調・一人称・ユーザーの呼び方・照れ方など。省略できる"
          >
            <textarea
              className={`${inputClass} min-h-24 resize-y font-mono`}
              value={settings.conversationStyles[option.value] ?? ""}
              onChange={(e) =>
                set("conversationStyles", { ...settings.conversationStyles, [option.value]: e.target.value })
              }
            />
          </Field>
        ))}

        {settings.conversationType === "voicevox" && (
          <Field label="VOICEVOX のスタイル ID">
            <input
              className={`${inputClass} max-w-32`}
              type="number"
              min={0}
              value={settings.voicevoxStyleID}
              onChange={(e) => set("voicevoxStyleID", Number(e.target.value) || 0)}
            />
          </Field>
        )}

        {settings.conversationType === "gemini" && (
          <>
            <Field
              label="Gemini の声"
              hint="例: ja-jp-advisor-5、複製した声なら voice_...。空ならサーバの既定"
            >
              <input
                className={`${inputClass} font-mono`}
                value={settings.geminiVoice}
                onChange={(e) => set("geminiVoice", e.target.value.trim())}
              />
            </Field>
            <Field label="声の調子の指示" hint="省略できる。Gemini の声だけに効く。例: 明るく、少し早口で">
              <input
                className={inputClass}
                value={settings.geminiVoiceStyle}
                onChange={(e) => set("geminiVoiceStyle", e.target.value)}
              />
            </Field>
          </>
        )}

        {talks && (
          <details className="space-y-3">
            <summary className="cursor-pointer font-medium">
              通話の場面のプロンプト（空ならサーバの既定）
            </summary>
            <div className="mt-3 space-y-3">
              <Field label="電話に出たとき">
                <textarea
                  className={`${inputClass} min-h-20 resize-y font-mono`}
                  value={settings.callOpeningPrompt}
                  onChange={(e) => set("callOpeningPrompt", e.target.value)}
                />
              </Field>
              <Field label="時間切れで切るとき">
                <textarea
                  className={`${inputClass} min-h-20 resize-y font-mono`}
                  value={settings.callEndingPrompt}
                  onChange={(e) => set("callEndingPrompt", e.target.value)}
                />
              </Field>
              <Field label="声が聞こえず切るとき">
                <textarea
                  className={`${inputClass} min-h-20 resize-y font-mono`}
                  value={settings.callNoInputEndingPrompt}
                  onChange={(e) => set("callNoInputEndingPrompt", e.target.value)}
                />
              </Field>
            </div>
          </details>
        )}
      </Section>

      {chara && (
        <div className="flex flex-wrap gap-x-6 gap-y-1 border-t pt-4 text-xs text-muted-foreground">
          <span>アラームのボイス: {chara.calls.length}件</span>
          <span>
            表情:{" "}
            {Object.keys(chara.expressions).join(", ") || "なし"}
          </span>
        </div>
      )}

      <div className="flex justify-end gap-2">
        {onCancel && (
          <Button type="button" variant="ghost" onClick={onCancel}>
            キャンセル
          </Button>
        )}
        <Button onClick={handleSave} disabled={saving}>
          {saving ? "保存中..." : isNew ? "追加" : "保存"}
        </Button>
      </div>
    </div>
  );
}

function typeLabel<T extends string>(options: TypeOption<T>[], value: T) {
  return options.find((o) => o.value === value)?.label ?? value;
}

/** そろっている見た目。Live2D のパスがあれば Live2D、VRM のファイル名があれば 3D、表情の画像があれば立ち絵。どれもなければ既定だけ */
function availableAppearances(chara: Chara): AppearanceType[] {
  const types: AppearanceType[] = [];
  if (chara.live2DFileName) types.push("live2d");
  if (chara.vrmFileName) types.push("vrm");
  if (Object.values(chara.expressions).some((e) => e.imageFileNames.length > 0)) {
    types.push("illustration");
  }
  return types.length > 0 ? types : [chara.appearanceType];
}

function CharaCard({ chara, onSaved, gallery = false }: { chara: Chara; onSaved: () => void; gallery?: boolean }) {
  const [open, setOpen] = useState(false);
  const [tab, setTab] = useState<"settings" | "resources" | "tapLines">("settings");
  const { data: resources } = useSWR(
    chara.preset ? ["chara-preview", chara.charaID] : null,
    () => fetchResourceFiles(chara.charaID),
  );
  const previewFile = (chara.expressions.normal ?? Object.values(chara.expressions)[0])?.imageFileNames[0];
  const previewURL = resources && previewFile
    ? `${resources.baseURL}/${encodeURIComponent(chara.charaID)}/${encodeURIComponent(previewFile)}`
    : undefined;

  return (
    <Card className={gallery && open ? "sm:col-span-2 xl:col-span-3" : ""}>
      {gallery && (
        previewURL ? (
          <a href={previewURL} target="_blank" rel="noreferrer" aria-label={`${chara.name}の画像を拡大`} className="mx-4 block rounded-lg bg-muted transition-colors hover:bg-accent">
            <Image src={previewURL} alt={chara.name} width={320} height={480} unoptimized className="h-80 w-full object-contain p-4" />
          </a>
        ) : (
          <div className="mx-4 flex h-80 items-center justify-center rounded-lg bg-muted text-sm text-muted-foreground">
            {resources ? "画像がありません" : "画像を読み込み中..."}
          </div>
        )
      )}
      <CardHeader>
        <button
          type="button"
          onClick={() => setOpen((v) => !v)}
          className={`flex w-full items-start justify-between gap-4 text-left ${gallery ? "flex-col" : ""}`}
        >
          {!gallery && previewURL && (
            <Image
              src={previewURL}
              alt={chara.name}
              width={72}
              height={108}
              unoptimized
              className="h-28 w-20 shrink-0 rounded bg-muted object-contain"
            />
          )}
          <div className="space-y-1">
            <CardTitle>{chara.name}</CardTitle>
            <p className="break-all font-mono text-xs text-muted-foreground">
              {chara.charaID}
            </p>
          </div>
          <div className="flex flex-wrap justify-end gap-1.5">
            {!chara.enable && <Badge variant="destructive">無効</Badge>}
            {/* 見た目はそろっているものをすべて、会話は1つ */}
            {availableAppearances(chara).map((type) => (
              <Badge key={type} variant="secondary">
                {typeLabel(appearanceOptions, type)}
                {type === chara.appearanceType && availableAppearances(chara).length > 1 && "（既定）"}
              </Badge>
            ))}
            <Badge variant="secondary">
              会話: {typeLabel(conversationOptions, chara.conversationType)}
            </Badge>
            {chara.preset && <Badge>プリセット</Badge>}
            <Badge variant="outline">順 {chara.displayOrder}</Badge>
          </div>
        </button>
        {gallery && (
          <Button variant="outline" onClick={() => setOpen((value) => !value)} aria-expanded={open}>
            {open ? "設定を閉じる" : "設定・画像を編集"}
          </Button>
        )}
      </CardHeader>
      {open && (
        <CardContent className="space-y-4">
          <div className="flex gap-1 border-b">
            {(
              [
                ["settings", "設定"],
                ["resources", "リソース"],
                ["tapLines", "タップのセリフ"],
              ] as const
            ).map(([value, label]) => (
              <button
                key={value}
                type="button"
                onClick={() => setTab(value)}
                className={`-mb-px border-b-2 px-3 py-1.5 text-sm ${
                  tab === value
                    ? "border-primary font-medium"
                    : "border-transparent text-muted-foreground"
                }`}
              >
                {label}
              </button>
            ))}
          </div>
          {tab === "settings" && <CharaForm chara={chara} onSaved={onSaved} />}
          {tab === "resources" && <CharaResources chara={chara} onSaved={onSaved} />}
          {tab === "tapLines" && <CharaTapLines chara={chara} onSaved={onSaved} />}
        </CardContent>
      )}
    </Card>
  );
}

export function CharaPage() {
  const { data, error, isLoading, mutate } = useCharas();
  const [adding, setAdding] = useState(false);
  const [filter, setFilter] = useState<"all" | "characters" | "presets">("all");
  const charas = data?.charas ?? [];
  const visibleCharas = charas.filter((chara) =>
    filter === "all" || (filter === "presets" ? chara.preset : !chara.preset),
  );

  return (
    <div className={`mx-auto space-y-6 ${filter === "presets" ? "max-w-6xl" : "max-w-3xl"}`}>
      <div className="flex items-center justify-between">
        <h1 className="text-2xl font-bold">キャラクター</h1>
        {!adding && <Button onClick={() => setAdding(true)}>キャラを追加</Button>}
      </div>

      {filter === "presets" && (
        <p className="text-sm text-muted-foreground">画像を押すと拡大できます。「設定・画像を編集」から名前・表示順・画像などを変更できます。</p>
      )}

      <div className="flex flex-wrap gap-2" aria-label="キャラクターの種類">
        {([
          ["all", "すべて", charas.length],
          ["characters", "通常のキャラ", charas.filter((c) => !c.preset).length],
          ["presets", "見た目プリセット", charas.filter((c) => c.preset).length],
        ] as const).map(([value, label, count]) => (
          <Button key={value} variant={filter === value ? "default" : "outline"} onClick={() => setFilter(value)} aria-pressed={filter === value}>
            {label}（{count}）
          </Button>
        ))}
      </div>

      {adding && (
        <Card>
          <CardHeader>
            <CardTitle>キャラを追加</CardTitle>
            <p className="text-xs text-muted-foreground">
              無効のまま追加し、リソースをそろえてから有効にする
            </p>
          </CardHeader>
          <CardContent>
            <CharaForm
              onSaved={() => {
                setAdding(false);
                mutate();
              }}
              onCancel={() => setAdding(false)}
            />
          </CardContent>
        </Card>
      )}

      {isLoading && <p className="text-muted-foreground">読み込み中...</p>}
      {error && <p className="text-destructive">エラーが発生しました</p>}

      {data && charas.length === 0 && (
        <p className="text-muted-foreground">キャラクターがいません</p>
      )}

      <div className={filter === "presets" ? "grid items-start gap-4 sm:grid-cols-2 xl:grid-cols-3" : "space-y-4"}>
        {visibleCharas.map((chara) => (
          <CharaCard
            key={chara.charaID}
            chara={chara}
            onSaved={() => mutate()}
            gallery={filter === "presets"}
          />
        ))}
      </div>
    </div>
  );
}
