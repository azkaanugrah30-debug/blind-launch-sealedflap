import { useState, type CSSProperties } from "react";

type Messages = Record<string, string>;
type Host = {
  submit?: (input: { kind: "create"; configuration: string; valueWei: string } | { kind: "action"; action: string; valueWei?: string }) => Promise<{ status: string; hash: string; launcherAddress?: string }>;
  encode?: (parameters: readonly unknown[], values: readonly unknown[]) => string;
  openLauncher?: (address: string) => void;
  refresh?: () => void;
};
type ConfigProps = { context: { identity: { chainId: number; factoryAddress: string }; locale: string }; messages: Messages; host?: Host };
type DetailProps = {
  context: {
    identity: { chainId: number; factoryAddress: string }; locale: string;
    launcherAddress: string | null;
    snapshot: Record<string, string | boolean | null> | null;
  };
  messages: Messages; host?: Host;
};

const ink = "#ffffff", muted = "#a0a3a7", paper = "#0d0f10", panel = "#131516", accent = "#d0ff00", rule = "#303236";
const shell: CSSProperties = { color: ink, background: paper, border: `1px solid ${rule}`, borderRadius: 12, overflow: "hidden", fontFamily: "system-ui, sans-serif", lineHeight: 1.5 };
const head: CSSProperties = { background: panel, borderBottom: `2px solid ${accent}`, padding: "clamp(16px,5vw,28px)" };
const body: CSSProperties = { padding: "clamp(16px,5vw,28px)", display: "grid", gap: 16 };
const label: CSSProperties = { display: "grid", gap: 6, fontSize: 14, color: muted };
const input: CSSProperties = { boxSizing: "border-box", width: "100%", minHeight: 44, border: "1px solid #484b51", borderRadius: 8, padding: "9px 11px", font: "inherit", fontSize: 16, background: panel, color: ink };
const btn = (disabled = false): CSSProperties => ({ minHeight: 44, border: 0, borderRadius: 8, padding: "8px 16px", background: accent, color: "#000000", font: "inherit", fontWeight: 700, opacity: disabled ? 0.5 : 1, cursor: disabled ? "default" : "pointer" });
const btnGhost: CSSProperties = { minHeight: 44, borderRadius: 8, padding: "8px 16px", background: "transparent", color: ink, border: "1px solid #484b51", font: "inherit", fontWeight: 600, cursor: "pointer" };
const row: CSSProperties = { display: "flex", justifyContent: "space-between", gap: 16, borderBottom: `1px solid ${rule}`, padding: "8px 0", color: muted };
const note: CSSProperties = { margin: 0, color: muted, fontSize: 14 };
const badge: CSSProperties = { display: "inline-block", marginTop: 10, border: `1px solid ${accent}`, color: accent, padding: "3px 10px", fontSize: 12, fontWeight: 700, letterSpacing: "0.06em", textTransform: "uppercase" };

function fmtWei(v: unknown): string {
  if (typeof v !== "string") return "-";
  const n = BigInt(v); const whole = n / 1000000000000000000n; const frac = (n % 1000000000000000000n).toString().padStart(18, "0").replace(/0+$/, "");
  return frac ? `${whole}.${frac}` : `${whole}`;
}
function fmtTime(v: unknown): string {
  if (typeof v !== "string" || v === "0") return "-";
  return Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeStyle: "short" }).format(Number(v) * 1000);
}

export function LauncherConfig({ messages, host }: ConfigProps) {
  const t = (k: string) => messages[k] ?? k;
  const [name, setName] = useState(""); const [symbol, setSymbol] = useState("");
  const [slots, setSlots] = useState("10"); const [reserve, setReserve] = useState("0.01");
  const [deposit, setDeposit] = useState("0.1"); const [days, setDays] = useState("1");
  const [review, setReview] = useState(false); const [status, setStatus] = useState("");
  const valid = name.trim().length > 0 && symbol.trim().length > 0 && Number(slots) > 0 && Number(reserve) > 0 && Number(deposit) >= Number(reserve);
  async function create() {
    if (!host?.submit || !host?.encode) { setStatus(t("hostUnavailable")); return; }
    const now = Math.floor(Date.now() / 1000); const span = Math.max(3600, Number(days) * 86400);
    const toWei = (s: string) => { const [a, b = ""] = s.split("."); return (BigInt(a || "0") * 1000000000000000000n + BigInt((b + "000000000000000000").slice(0, 18))).toString(); };
    const configuration = host.encode(
      [{ name: "config", type: "tuple", components: [
        { name: "name", type: "string" }, { name: "symbol", type: "string" }, { name: "meta", type: "string" },
        { name: "slots", type: "uint256" }, { name: "reservePrice", type: "uint256" }, { name: "deposit", type: "uint256" },
        { name: "commitEnd", type: "uint256" }, { name: "revealEnd", type: "uint256" }] }],
      [[name.trim(), symbol.trim().toUpperCase(), "", slots, toWei(reserve), toWei(deposit), String(now + span), String(now + span * 2)]]);
    const res = await host.submit({ kind: "create", configuration, valueWei: "0" });
    setStatus(res.status);
    if (res.launcherAddress && host.openLauncher) host.openLauncher(res.launcherAddress);
  }
  return (
    <div style={shell}>
      <div style={head}><h2 style={{ margin: 0 }}>{t("title")}</h2><p style={{ margin: "6px 0 0", color: muted }}>{t("subtitle")}</p></div>
      <div style={body}>
        {!review ? (<>
          <label style={label}>{t("tokenName")}<input style={input} value={name} onChange={e => setName(e.target.value)} /></label>
          <label style={label}>{t("tokenSymbol")}<input style={input} value={symbol} onChange={e => setSymbol(e.target.value)} /></label>
          <label style={label}>{t("slots")}<input style={input} inputMode="numeric" value={slots} onChange={e => setSlots(e.target.value)} /></label>
          <label style={label}>{t("reserve")}<input style={input} inputMode="decimal" value={reserve} onChange={e => setReserve(e.target.value)} /></label>
          <label style={label}>{t("deposit")}<input style={input} inputMode="decimal" value={deposit} onChange={e => setDeposit(e.target.value)} /></label>
          <label style={label}>{t("phaseDays")}<input style={input} inputMode="numeric" value={days} onChange={e => setDays(e.target.value)} /></label>
          <p style={note}>{t("privacyNote")}</p>
          <button style={btn(!valid)} disabled={!valid} onClick={() => setReview(true)}>{t("review")}</button>
        </>) : (<>
          <div style={row}><span>{t("tokenName")}</span><strong>{name} ({symbol.toUpperCase()})</strong></div>
          <div style={row}><span>{t("slots")}</span><strong>{slots}</strong></div>
          <div style={row}><span>{t("reserve")}</span><strong>{reserve} BNB</strong></div>
          <div style={row}><span>{t("deposit")}</span><strong>{deposit} BNB</strong></div>
          <button style={btn()} onClick={create}>{t("create")}</button>
          <button style={btnGhost} onClick={() => setReview(false)}>{t("back")}</button>
        </>)}
        {status ? <p style={{ margin: 0 }}>{status}</p> : null}
      </div>
    </div>
  );
}

export function Launcher({ context, messages, host }: DetailProps) {
  const t = (k: string) => messages[k] ?? k;
  const s = context.snapshot ?? {};
  const [status, setStatus] = useState("");
  async function act(action: string) {
    if (!host?.submit) { setStatus(t("hostUnavailable")); return; }
    const res = await host.submit({ kind: "action", action });
    setStatus(res.status); host.refresh?.();
  }
  const nowSec = Math.floor(Date.now() / 1000);
  const phase = s.finalized ? t("phaseFinal") : (typeof s.commitEnd === "string" && nowSec < Number(s.commitEnd) ? t("phaseCommit") : (typeof s.revealEnd === "string" && nowSec < Number(s.revealEnd) ? t("phaseReveal") : t("phaseOpen")));
  return (
    <div style={shell}>
      <div style={head}><h2 style={{ margin: 0 }}>{t("title")}</h2><span style={badge}>{phase}</span></div>
      <div style={body}>
        <p style={note}>{t("privacyNote")}</p>
        <div style={row}><span>{t("slots")}</span><strong style={{ color: ink }}>{String(s.slots ?? "-")}</strong></div>
        <div style={row}><span>{t("bidders")}</span><strong style={{ color: ink }}>{String(s.bidderCount ?? "-")}</strong></div>
        <div style={row}><span>{t("reserve")}</span><strong style={{ color: ink }}>{fmtWei(s.reservePrice)} BNB</strong></div>
        <div style={row}><span>{t("deposit")}</span><strong style={{ color: ink }}>{fmtWei(s.deposit)} BNB</strong></div>
        <div style={row}><span>{t("commitEnd")}</span><strong style={{ color: ink }}>{fmtTime(s.commitEnd)}</strong></div>
        <div style={row}><span>{t("revealEnd")}</span><strong style={{ color: ink }}>{fmtTime(s.revealEnd)}</strong></div>
        <div style={row}><span>{t("clearing")}</span><strong style={{ color: ink }}>{s.finalized ? `${fmtWei(s.clearingPrice)} BNB` : "-"}</strong></div>
        <div style={row}><span>{t("winners")}</span><strong style={{ color: ink }}>{s.finalized ? String(s.winnerCount ?? "-") : "-"}</strong></div>
        <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
          <button style={btn()} onClick={() => act("finalize")}>{t("finalize")}</button>
          <button style={btnGhost} onClick={() => act("withdrawRefund")}>{t("refund")}</button>
          <button style={btnGhost} onClick={() => act("claimTokens")}>{t("claim")}</button>
        </div>
        {status ? <p style={{ margin: 0 }}>{status}</p> : null}
      </div>
    </div>
  );
}
