import React, { useEffect, useRef, useState } from "react";
import { apiRequest, setAuthToken } from "../api/client";
import { AvatarPortraitSvg } from "../components/AvatarSvg";
import { ClayCard, SectionHeader } from "../components/ClayUI";
import { AVATAR_CATALOGUE, SAMPLE_BOOKS } from "../models/sampleData";
import type { CompanionId, ReadingPlantType, SanctuaryEnvironmentId, SeasonId, ShelfMaterialId, WallMaterialId } from "../models/types";
import { useBooklynn } from "../state/BooklynnContext";
import { SanctuaryCanvas3D } from "../three/SanctuaryCanvas3D";

export const PhaseAScreens: React.FC = () => {
  const { currentScreen, state, navigate, mutateState, dark, showToast, online } = useBooklynn();

  // Screen 1 — Splash
  if (currentScreen === 1) {
    const [statusMsg, setStatusMsg] = useState("Checking your sanctuary session…");
    const [connError, setConnError] = useState(false);
    const navTimerRef = useRef<number | null>(null);

    const checkSession = async () => {
      setConnError(false);
      setStatusMsg("Checking your sanctuary session…");
      try {
        await apiRequest("/api/health");
        setStatusMsg("Booklynn gateway ready.");
        navTimerRef.current = window.setTimeout(() => {
          if (state.isAuthenticated) navigate(state.user.onboardingComplete ? 6 : 4);
          else navigate(2);
        }, 900);
      } catch {
        setConnError(true);
        setStatusMsg("Unable to connect");
      }
    };

    useEffect(() => {
      const t = window.setTimeout(checkSession, 450);
      return () => {
        clearTimeout(t);
        if (navTimerRef.current) clearTimeout(navTimerRef.current);
      };
    }, []);

    return (
      <div style={{ maxWidth: 720, margin: "24px auto", padding: "0 16px" }}>
        <ClayCard feature style={{ textAlign: "center", padding: 32 }}>
          <SanctuaryCanvas3D
            mode="splash_closed"
            books={state.books}
            selectedBook={state.books[0]}
            sanctuary={state.sanctuary}
            reducedMotion={state.accountPrefs.reducedMotion}
            simplified2D={state.accountPrefs.simplified2D}
            dark={dark}
            height={280}
          />
          <h1 className="font-serif" style={{ fontSize: 40, margin: "20px 0 6px", color: "var(--text-heading)" }}>
            Booklynn
          </h1>
          <p className="font-italic-quote" style={{ fontSize: 18, color: "var(--text-meta)", margin: "0 0 20px" }}>
            Your world, one story at a time.
          </p>
          <p className="font-mono-meta" style={{ fontSize: 12, color: connError ? "var(--oxblood)" : "var(--text-meta)" }}>
            {statusMsg}
          </p>
          <div style={{ display: "flex", gap: 10, justifyContent: "center", flexWrap: "wrap", marginTop: 18 }}>
            {connError && (
              <button type="button" className="clay-btn clay-btn-primary" onClick={checkSession}>
                Try Again
              </button>
            )}
            <button
              type="button"
              className="clay-btn"
              onClick={() => {
                if (navTimerRef.current) clearTimeout(navTimerRef.current);
                navigate(2);
              }}
            >
              Continue Offline
            </button>
            <button
              type="button"
              className="clay-btn clay-btn-forest"
              onClick={() => {
                if (navTimerRef.current) clearTimeout(navTimerRef.current);
                mutateState((p) => ({ ...p, isAuthenticated: true }));
                navigate(6);
              }}
            >
              Enter Sample Sanctuary
            </button>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 2 — Landing
  if (currentScreen === 2) {
    return (
      <div style={{ maxWidth: 960, margin: "20px auto", padding: "0 16px" }}>
        <ClayCard feature>
          <div className="font-mono-meta" style={{ fontSize: 11, color: "var(--brass)", marginBottom: 8 }}>
            SCREEN 2 OF 71 · INTERACTIVE 3D SANCTUARY
          </div>
          <SanctuaryCanvas3D
            mode="landing"
            shelf={state.shelves[0]}
            books={state.books}
            sanctuary={state.sanctuary}
            reducedMotion={state.accountPrefs.reducedMotion}
            simplified2D={state.accountPrefs.simplified2D}
            dark={dark}
            height={360}
            onSelectBook={(id) => showToast(`Inspected "${state.books.find((b) => b.id === id)?.title || "book"}" on shelf`)}
          />
          <div style={{ textAlign: "center", padding: "24px 12px 8px" }}>
            <h1 className="font-serif" style={{ fontSize: "clamp(30px, 4vw, 42px)", margin: "0 0 8px", color: "var(--text-heading)" }}>
              Welcome to Booklynn
            </h1>
            <p className="font-italic-quote" style={{ fontSize: 20, margin: "0 0 10px", color: "var(--oxblood)" }}>
              Every story deserves a place.
            </p>
            <p style={{ maxWidth: 580, margin: "0 auto 24px", color: "var(--text-body)" }}>
              Build your library, discover new worlds, and make every reading moment your own.
            </p>
            <div style={{ display: "flex", gap: 12, justifyContent: "center", flexWrap: "wrap" }}>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(3)}>
                Get Started
              </button>
              <button type="button" className="clay-btn" onClick={() => navigate(3)}>
                I Already Have an Account
              </button>
              <button
                type="button"
                className="clay-btn clay-btn-brass"
                onClick={() => {
                  mutateState((p) => ({ ...p, isAuthenticated: true, isSampleSession: true }));
                  navigate(6);
                }}
              >
                Explore Sample Sanctuary
              </button>
            </div>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 3 — Authentication
  if (currentScreen === 3) {
    const [tab, setTab] = useState<"login" | "register" | "recover">("register");
    const [displayName, setDisplayName] = useState("");
    const [email, setEmail] = useState("");
    const [password, setPassword] = useState("");
    const [confirmPw, setConfirmPw] = useState("");
    const [acceptedTerms, setAcceptedTerms] = useState(false);
    const [showPw, setShowPw] = useState(false);
    const [feedback, setFeedback] = useState("");
    const [busy, setBusy] = useState(false);

    const handleRegister = async (e: React.FormEvent) => {
      e.preventDefault();
      if (!displayName.trim()) return setFeedback("Enter your Display Name.");
      if (!email.includes("@")) return setFeedback("Enter a valid email address.");
      if (password.length < 8) return setFeedback("Password must be at least 8 characters.");
      if (password !== confirmPw) return setFeedback("Passwords do not match.");
      if (!acceptedTerms) return setFeedback("Please review and accept the Terms and Privacy Policy.");
      setBusy(true);
      setFeedback("");
      try {
        const res = await apiRequest<{ token: string; user: { id: string; email: string; displayName: string } }>(
          "/api/auth/register",
          { method: "POST", body: { displayName, email, password, platform: "PWA Web" } }
        );
        setAuthToken(res.token);
        mutateState((p) => ({
          ...p,
          isAuthenticated: true,
          isSampleSession: false,
          user: {
            ...p.user,
            id: res.user.id,
            email: res.user.email,
            displayName: res.user.displayName,
            onboardingComplete: false,
            onboardingStep: 1,
            recordOrigin: "user",
          },
        }));
        navigate(4);
      } catch (err) {
        setFeedback(err instanceof Error ? err.message : "Could not create account.");
      } finally {
        setBusy(false);
      }
    };

    const handleLogin = async (e: React.FormEvent) => {
      e.preventDefault();
      setBusy(true);
      setFeedback("");
      try {
        const res = await apiRequest<{ token: string; user: { id: string; email: string; displayName: string } }>(
          "/api/auth/login",
          { method: "POST", body: { email, password, platform: "PWA Web" } }
        );
        setAuthToken(res.token);
        mutateState((p) => ({
          ...p,
          isAuthenticated: true,
          isSampleSession: false,
          user: {
            ...p.user,
            id: res.user.id,
            email: res.user.email,
            displayName: res.user.displayName,
            recordOrigin: "user",
          },
        }));
        navigate(state.user.onboardingComplete ? 6 : 4);
      } catch (err) {
        setFeedback(err instanceof Error ? err.message : "Sign in failed.");
      } finally {
        setBusy(false);
      }
    };

    const handleRecover = async (e: React.FormEvent) => {
      e.preventDefault();
      try {
        const res = await apiRequest<{ message: string }>("/api/auth/recovery-request", {
          method: "POST",
          body: { email },
        });
        setFeedback(res.message);
      } catch {
        setFeedback("Recovery request unavailable offline.");
      }
    };

    return (
      <div style={{ maxWidth: 540, margin: "24px auto", padding: "0 16px" }}>
        <SectionHeader title="Enter Booklynn" subtitle="Matte clay sanctuary authentication" screenNumber={3} />
        <ClayCard feature>
          <div style={{ display: "flex", gap: 8, marginBottom: 20, flexWrap: "wrap" }}>
            <button type="button" className={`clay-chip ${tab === "register" ? "active" : ""}`} onClick={() => setTab("register")}>
              Create Account
            </button>
            <button type="button" className={`clay-chip ${tab === "login" ? "active" : ""}`} onClick={() => setTab("login")}>
              Sign In
            </button>
            <button type="button" className={`clay-chip ${tab === "recover" ? "active" : ""}`} onClick={() => setTab("recover")}>
              Forgot Password?
            </button>
          </div>

          {tab === "register" && (
            <form onSubmit={handleRegister} style={{ display: "grid", gap: 14 }}>
              <label>
                <span style={{ fontSize: 13, fontWeight: 600 }}>Display Name</span>
                <input className="clay-input" value={displayName} onChange={(e) => setDisplayName(e.target.value)} placeholder="Clara Vale" />
              </label>
              <label>
                <span style={{ fontSize: 13, fontWeight: 600 }}>Email</span>
                <input className="clay-input" type="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="reader@domain.com" autoComplete="email" />
              </label>
              <label>
                <span style={{ fontSize: 13, fontWeight: 600 }}>Password</span>
                <div style={{ display: "flex", gap: 8 }}>
                  <input
                    className="clay-input"
                    type={showPw ? "text" : "password"}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    placeholder="At least 8 characters"
                    autoComplete="new-password"
                  />
                  <button type="button" className="clay-btn" onClick={() => setShowPw(!showPw)}>
                    {showPw ? "Hide Password" : "Show Password"}
                  </button>
                </div>
              </label>
              <label>
                <span style={{ fontSize: 13, fontWeight: 600 }}>Confirm Password</span>
                <input className="clay-input" type={showPw ? "text" : "password"} value={confirmPw} onChange={(e) => setConfirmPw(e.target.value)} autoComplete="new-password" />
              </label>
              <label style={{ display: "flex", alignItems: "flex-start", gap: 10, fontSize: 13 }}>
                <input type="checkbox" checked={acceptedTerms} onChange={(e) => setAcceptedTerms(e.target.checked)} style={{ marginTop: 4 }} />
                <span>
                  I accept Booklynn’s Terms of Use and Privacy Policy (personal journals, voice recordings, and transcripts remain private by default).
                </span>
              </label>
              <button type="submit" className="clay-btn clay-btn-primary" disabled={busy}>
                Create Account
              </button>
              <button type="button" className="clay-btn" onClick={() => setTab("login")}>
                Already have an account? Sign In
              </button>
            </form>
          )}

          {tab === "login" && (
            <form onSubmit={handleLogin} style={{ display: "grid", gap: 14 }}>
              <label>
                <span style={{ fontSize: 13, fontWeight: 600 }}>Email</span>
                <input className="clay-input" type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" />
              </label>
              <label>
                <span style={{ fontSize: 13, fontWeight: 600 }}>Password</span>
                <div style={{ display: "flex", gap: 8 }}>
                  <input className="clay-input" type={showPw ? "text" : "password"} value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" />
                  <button type="button" className="clay-btn" onClick={() => setShowPw(!showPw)}>
                    {showPw ? "Hide Password" : "Show Password"}
                  </button>
                </div>
              </label>
              <button type="submit" className="clay-btn clay-btn-primary" disabled={busy}>
                Sign In
              </button>
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button type="button" className="clay-btn" onClick={() => setTab("recover")}>
                  Forgot Password?
                </button>
                <button type="button" className="clay-btn" onClick={() => setTab("register")}>
                  Create an Account
                </button>
              </div>
            </form>
          )}

          {tab === "recover" && (
            <form onSubmit={handleRecover} style={{ display: "grid", gap: 14 }}>
              <p style={{ margin: 0, fontSize: 14 }}>
                Enter your account email to check password recovery options. Booklynn never simulates email delivery when no mail provider is configured.
              </p>
              <input className="clay-input" type="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="Account email" />
              <button type="submit" className="clay-btn clay-btn-primary">
                Check Recovery Options
              </button>
            </form>
          )}

          {feedback && (
            <div className="clay-recessed" style={{ marginTop: 14, padding: 12, fontSize: 13, color: "var(--oxblood)" }}>
              {feedback}
            </div>
          )}

          <div style={{ borderTop: "1px solid var(--border-clay)", marginTop: 20, paddingTop: 16, display: "flex", justifyContent: "space-between", flexWrap: "wrap", gap: 8 }}>
            <button
              type="button"
              className="clay-btn clay-btn-forest"
              onClick={() => {
                mutateState((p) => ({ ...p, isAuthenticated: true, isSampleSession: true }));
                navigate(4);
              }}
            >
              Launch 23-Step Onboarding
            </button>
            <button
              type="button"
              className="clay-btn"
              onClick={() => {
                mutateState((p) => ({ ...p, isAuthenticated: true, isSampleSession: true }));
                navigate(6);
              }}
            >
              Skip to Sample Home
            </button>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 4 — Complete 23-Step Onboarding
  if (currentScreen === 4) {
    const step = Math.max(1, Math.min(23, state.user.onboardingStep || 1));
    const [customGoal, setCustomGoal] = useState(String(state.accountPrefs.annualBookGoal));
    const [firstBookTitle, setFirstBookTitle] = useState("");
    const [firstBookAuthor, setFirstBookAuthor] = useState("");
    const [firstBookStatus, setFirstBookStatus] = useState<"CURRENTLY_READING" | "TBR" | "COMPLETED" | "DNF">("TBR");
    const [addedFirstBook, setAddedFirstBook] = useState(false);

    // Step 20 animated avatar carousel state
    const avatarIndex = Math.max(0, AVATAR_CATALOGUE.findIndex((av) => av.id === state.user.avatarId));
    const carouselDragX = useRef(0);

    const setStep = (next: number) => {
      const clamped = Math.max(1, Math.min(23, next));
      mutateState((p) => ({
        ...p,
        user: { ...p.user, onboardingStep: clamped },
      }));
    };

    const finishOnboarding = () => {
      mutateState((p) => ({
        ...p,
        isAuthenticated: true,
        user: { ...p.user, onboardingComplete: true, onboardingStep: 23 },
      }));
      navigate(5);
    };

    const stepTitles: Record<number, string> = {
      1: "Let’s create your reading sanctuary.",
      2: "Choose your reading pathway",
      3: "Set your annual reading goal",
      4: "Your reading rhythm projections",
      5: "Choose your sanctuary environment",
      6: "Choose the season outside",
      7: "Invite a reading companion",
      8: "Select wall material",
      9: "Select shelf wood finish",
      10: "Set sanctuary lighting",
      11: "Place shelf decorations & figurines",
      12: "Let your reading journey grow",
      13: "Engrave your sanctuary nameplate",
      14: "Sanctuary Reveal",
      15: "Add your first book",
      16: "Reading status & progress",
      17: "Weekly reading goal",
      18: "Gentle reading reminders",
      19: "What brings you to stories?",
      20: "Choose your animated literary avatar",
      21: "Your reader identity",
      22: "Optional referral invitation",
      23: "Find readers who love the stories you do.",
    };

    const goal = state.accountPrefs.annualBookGoal || 24;
    const perMonth = (goal / 12).toFixed(1);
    const perWeek = (goal / 52).toFixed(2);

    return (
      <div style={{ maxWidth: 880, margin: "12px auto", padding: "0 16px" }}>
        <SectionHeader
          title={stepTitles[step]}
          subtitle={`Step ${step} of 23`}
          screenNumber={4}
          right={
            <button type="button" className="clay-btn" onClick={finishOnboarding}>
              Exit to Sanctuary
            </button>
          }
        />

        {/* Progress bar */}
        <div className="clay-recessed" style={{ height: 10, borderRadius: 999, overflow: "hidden", marginBottom: 18 }}>
          <div style={{ width: `${(step / 23) * 100}%`, height: "100%", background: "var(--oxblood)", transition: "width 250ms ease" }} />
        </div>

        <ClayCard feature>
          {step === 1 && (
            <div style={{ textAlign: "center", padding: "24px 12px" }}>
              <p className="font-italic-quote" style={{ fontSize: 20, marginBottom: 20 }}>
                A calm, tactile library crafted around your books, voice notes, and stories.
              </p>
              <button type="button" className="clay-btn clay-btn-primary" onClick={() => setStep(2)}>
                Begin My Journey
              </button>
            </div>
          )}

          {step === 2 && (
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(210px, 1fr))", gap: 12 }}>
              {[
                { id: "reading", label: "I love reading" },
                { id: "audiobooks", label: "I prefer audiobooks" },
                { id: "both", label: "A little of both" },
                { id: "starting", label: "I’m just getting started" },
              ].map((opt) => (
                <button
                  key={opt.id}
                  type="button"
                  className={`clay-chip ${state.accountPrefs.readingPath === opt.id ? "active" : ""}`}
                  style={{ padding: 18, borderRadius: 20, justifyContent: "center" }}
                  onClick={() =>
                    mutateState((p) => ({
                      ...p,
                      accountPrefs: { ...p.accountPrefs, readingPath: opt.id as typeof p.accountPrefs.readingPath },
                    }))
                  }
                >
                  {opt.label}
                </button>
              ))}
            </div>
          )}

          {step === 3 && (
            <div style={{ display: "grid", gap: 16 }}>
              <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
                {[12, 24, 50, 100].map((preset) => (
                  <button
                    key={preset}
                    type="button"
                    className={`clay-chip ${state.accountPrefs.annualBookGoal === preset ? "active" : ""}`}
                    onClick={() => {
                      setCustomGoal(String(preset));
                      mutateState((p) => ({
                        ...p,
                        accountPrefs: { ...p.accountPrefs, annualBookGoal: preset },
                      }));
                    }}
                  >
                    {preset} books
                  </button>
                ))}
              </div>
              <label>
                <span style={{ fontSize: 13 }}>Custom positive goal</span>
                <input
                  className="clay-input"
                  type="number"
                  min={1}
                  max={500}
                  value={customGoal}
                  onChange={(e) => {
                    setCustomGoal(e.target.value);
                    const n = Math.max(1, parseInt(e.target.value || "1", 10));
                    mutateState((p) => ({
                      ...p,
                      accountPrefs: { ...p.accountPrefs, annualBookGoal: n },
                    }));
                  }}
                />
              </label>
            </div>
          )}

          {step === 4 && (
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))", gap: 14 }}>
              <ClayCard>
                <div className="font-mono-meta" style={{ fontSize: 28, color: "var(--oxblood)" }}>{goal}</div>
                <div>Books this year</div>
              </ClayCard>
              <ClayCard>
                <div className="font-mono-meta" style={{ fontSize: 28, color: "var(--forest)" }}>{perMonth}</div>
                <div>Estimated books / month</div>
              </ClayCard>
              <ClayCard>
                <div className="font-mono-meta" style={{ fontSize: 28, color: "var(--brass)" }}>{perWeek}</div>
                <div>Estimated books / week</div>
              </ClayCard>
            </div>
          )}

          {step === 5 && (
            <div style={{ display: "grid", gap: 16 }}>
              <SanctuaryCanvas3D
                mode="sanctuary_home"
                shelf={state.shelves[0]}
                books={state.books.slice(0, 6)}
                sanctuary={state.sanctuary}
                dark={dark}
                height={240}
              />
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                {(["Vintage Library", "Classic Study", "Botanical Retreat", "Minimal Reading Room"] as SanctuaryEnvironmentId[]).map((env) => (
                  <button
                    key={env}
                    type="button"
                    className={`clay-chip ${state.sanctuary.environment === env ? "active" : ""}`}
                    onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, environment: env } }))}
                  >
                    {env}
                  </button>
                ))}
              </div>
            </div>
          )}

          {step === 6 && (
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {(["Spring", "Summer", "Autumn", "Winter"] as SeasonId[]).map((s) => (
                <button
                  key={s}
                  type="button"
                  className={`clay-chip ${state.sanctuary.season === s ? "active" : ""}`}
                  onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, season: s } }))}
                >
                  {s}
                </button>
              ))}
            </div>
          )}

          {step === 7 && (
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {(["Cat", "Dog", "Rabbit", "No Companion"] as CompanionId[]).map((comp) => (
                <button
                  key={comp}
                  type="button"
                  className={`clay-chip ${state.sanctuary.companion === comp ? "active" : ""}`}
                  onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, companion: comp } }))}
                >
                  {comp}
                </button>
              ))}
            </div>
          )}

          {step === 8 && (
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {(["Parchment", "Cream Linen", "Muted Forest", "Muted Oxblood", "Natural Stone"] as WallMaterialId[]).map((wall) => (
                <button
                  key={wall}
                  type="button"
                  className={`clay-chip ${state.sanctuary.wall === wall ? "active" : ""}`}
                  onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, wall } }))}
                >
                  {wall}
                </button>
              ))}
            </div>
          )}

          {step === 9 && (
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {(["Walnut", "Mahogany", "Honey Oak"] as ShelfMaterialId[]).map((wood) => (
                <button
                  key={wood}
                  type="button"
                  className={`clay-chip ${state.sanctuary.shelfWood === wood ? "active" : ""}`}
                  onClick={() =>
                    mutateState((p) => ({
                      ...p,
                      sanctuary: { ...p.sanctuary, shelfWood: wood },
                      shelves: p.shelves.map((sh, i) => (i === 0 ? { ...sh, material: wood } : sh)),
                    }))
                  }
                >
                  {wood}
                </button>
              ))}
            </div>
          )}

          {step === 10 && (
            <div style={{ display: "grid", gap: 14 }}>
              <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
                {(["Warm", "Neutral", "Cool", "Off"] as const).map((lm) => (
                  <button
                    key={lm}
                    type="button"
                    className={`clay-chip ${state.sanctuary.lightMode === lm ? "active" : ""}`}
                    onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, lightMode: lm } }))}
                  >
                    {lm}
                  </button>
                ))}
              </div>
              <label>
                <span style={{ fontSize: 13 }}>Brightness ({state.sanctuary.lightBrightness}%)</span>
                <input
                  type="range"
                  min={10}
                  max={100}
                  value={state.sanctuary.lightBrightness}
                  onChange={(e) =>
                    mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, lightBrightness: Number(e.target.value) } }))
                  }
                  style={{ width: "100%" }}
                />
              </label>
              <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[0]} books={state.books} sanctuary={state.sanctuary} dark={dark} height={220} />
            </div>
          )}

          {step === 11 && (
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {[
                { kind: "plant_ivy" as const, label: "Ivy Plant" },
                { kind: "candle" as const, label: "Beeswax Candle" },
                { kind: "bookends" as const, label: "Brass Bookends" },
                { kind: "photo_frame" as const, label: "Photo Frame" },
                { kind: "ornament_globe" as const, label: "Tabletop Globe" },
                { kind: "fairy_lights" as const, label: "Fairy Lights" },
              ].map((item) => {
                const exists = state.shelves[0]?.decorations.some((d) => d.assetKind === item.kind);
                return (
                  <button
                    key={item.kind}
                    type="button"
                    className={`clay-chip ${exists ? "active" : ""}`}
                    onClick={() =>
                      mutateState((p) => {
                        const main = p.shelves[0];
                        if (!main) return p;
                        const nextDecs = exists
                          ? main.decorations.filter((d) => d.assetKind !== item.kind)
                          : [
                              ...main.decorations,
                              {
                                id: `dec-onb-${item.kind}`,
                                assetKind: item.kind,
                                label: item.label,
                                level: main.decorations.length % main.levels,
                                x: (main.decorations.length % 3) * 0.9 - 0.9,
                                y: 0,
                                z: 0.08,
                                rotationY: 0,
                                scale: 1,
                              },
                            ];
                        return { ...p, shelves: [{ ...main, decorations: nextDecs }, ...p.shelves.slice(1)] };
                      })
                    }
                  >
                    {item.label}
                  </button>
                );
              })}
            </div>
          )}

          {step === 12 && (
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {(["Fern", "Olive", "Ivy", "Bonsai", "None"] as ReadingPlantType[]).map((pl) => (
                <button
                  key={pl}
                  type="button"
                  className={`clay-chip ${state.sanctuary.plant === pl ? "active" : ""}`}
                  onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, plant: pl } }))}
                >
                  {pl}
                </button>
              ))}
            </div>
          )}

          {step === 13 && (
            <div style={{ display: "grid", gap: 14 }}>
              <input
                className="clay-input"
                value={state.sanctuary.nameplate}
                onChange={(e) => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, nameplate: e.target.value } }))}
                placeholder="My Reading Sanctuary"
              />
              <div
                className="font-serif"
                style={{
                  padding: "14px 24px",
                  borderRadius: 12,
                  textAlign: "center",
                  fontWeight: 600,
                  fontSize: 18,
                  background: state.sanctuary.nameplateStyle === "brass" ? "linear-gradient(135deg, #D9B768, #A87E2D)" : "#6E472B",
                  color: state.sanctuary.nameplateStyle === "brass" ? "#241812" : "#FBF8F3",
                }}
              >
                {state.sanctuary.nameplate || "My Sanctuary"}
              </div>
              <div style={{ display: "flex", gap: 8 }}>
                <button
                  type="button"
                  className={`clay-chip ${state.sanctuary.nameplateStyle === "brass" ? "active" : ""}`}
                  onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, nameplateStyle: "brass" } }))}
                >
                  Antique Brass
                </button>
                <button
                  type="button"
                  className={`clay-chip ${state.sanctuary.nameplateStyle === "engraved_wood" ? "active" : ""}`}
                  onClick={() => mutateState((p) => ({ ...p, sanctuary: { ...p.sanctuary, nameplateStyle: "engraved_wood" } }))}
                >
                  Engraved Wood
                </button>
              </div>
            </div>
          )}

          {step === 14 && (
            <div style={{ display: "grid", gap: 14 }}>
              <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[0]} books={state.books} sanctuary={state.sanctuary} dark={dark} height={320} />
              <div style={{ display: "flex", gap: 10 }}>
                <button type="button" className="clay-btn clay-btn-primary" onClick={() => setStep(15)}>
                  Continue
                </button>
                <button type="button" className="clay-btn" onClick={() => setStep(5)}>
                  Make Changes
                </button>
              </div>
            </div>
          )}

          {step === 15 && (
            <div style={{ display: "grid", gap: 12 }}>
              <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button type="button" className="clay-btn" onClick={() => navigate(8)}>Search Catalogue</button>
                <button type="button" className="clay-btn" onClick={() => navigate(64)}>Scan Folder</button>
                <button type="button" className="clay-btn" onClick={() => navigate(13)}>Scan ISBN / Cover / Import File</button>
              </div>
              <input className="clay-input" placeholder="Book title" value={firstBookTitle} onChange={(e) => setFirstBookTitle(e.target.value)} />
              <input className="clay-input" placeholder="Author" value={firstBookAuthor} onChange={(e) => setFirstBookAuthor(e.target.value)} />
              <button
                type="button"
                className="clay-btn clay-btn-primary"
                onClick={() => {
                  if (!firstBookTitle.trim()) return showToast("Enter a book title or choose Skip for Now.");
                  const base = SAMPLE_BOOKS[0];
                  const newId = `book-user-${Date.now()}`;
                  mutateState((p) => ({
                    ...p,
                    books: [
                      {
                        ...base,
                        id: newId,
                        workId: newId,
                        editionId: `${newId}-ed`,
                        ownerId: p.user.id,
                        recordOrigin: "user",
                        title: firstBookTitle.trim(),
                        author: firstBookAuthor.trim() || "Unknown Author",
                        readingStatus: firstBookStatus,
                        currentPage: 0,
                        progressPercent: 0,
                        attachments: [],
                        cycles: [],
                        createdAt: new Date().toISOString(),
                        updatedAt: new Date().toISOString(),
                      },
                      ...p.books,
                    ],
                  }));
                  setAddedFirstBook(true);
                  setStep(16);
                }}
              >
                Save First Book
              </button>
            </div>
          )}

          {step === 16 && (
            <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
              {(["CURRENTLY_READING", "TBR", "COMPLETED", "DNF"] as const).map((st) => (
                <button
                  key={st}
                  type="button"
                  className={`clay-chip ${firstBookStatus === st ? "active" : ""}`}
                  onClick={() => setFirstBookStatus(st)}
                >
                  {st.replace("_", " ")}
                </button>
              ))}
              {!addedFirstBook && (
                <p style={{ width: "100%", fontSize: 13, color: "var(--text-meta)" }}>
                  No book added in Step 15 — you can skip straight ahead.
                </p>
              )}
            </div>
          )}

          {step === 17 && (
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {[1, 2, 3, 4, 5, 6, 7].map((d) => (
                <button
                  key={d}
                  type="button"
                  className={`clay-chip ${state.accountPrefs.weeklyReadingDays === d ? "active" : ""}`}
                  onClick={() =>
                    mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, weeklyReadingDays: d } }))
                  }
                >
                  {d} {d === 1 ? "day" : "days"}/week
                </button>
              ))}
            </div>
          )}

          {step === 18 && (
            <div style={{ display: "grid", gap: 12 }}>
              <button
                type="button"
                className={`clay-btn ${state.accountPrefs.remindersEnabled ? "clay-btn-forest" : ""}`}
                onClick={async () => {
                  const nextOn = !state.accountPrefs.remindersEnabled;
                  if (nextOn && typeof Notification !== "undefined" && Notification.permission === "default") {
                    await Notification.requestPermission().catch(() => {});
                  }
                  mutateState((p) => ({
                    ...p,
                    accountPrefs: { ...p.accountPrefs, remindersEnabled: nextOn },
                  }));
                }}
              >
                {state.accountPrefs.remindersEnabled ? "Reminders Enabled" : "Enable Reading Reminders"}
              </button>
              <input
                type="time"
                className="clay-input"
                value={state.accountPrefs.reminderTime}
                onChange={(e) =>
                  mutateState((p) => ({ ...p, accountPrefs: { ...p.accountPrefs, reminderTime: e.target.value } }))
                }
              />
            </div>
          )}

          {step === 19 && (
            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
              {["Relaxation", "Entertainment", "Learning", "Personal growth", "Building a reading habit", "Exploring new stories"].map((mot) => {
                const active = state.accountPrefs.motivations.includes(mot);
                return (
                  <button
                    key={mot}
                    type="button"
                    className={`clay-chip ${active ? "active" : ""}`}
                    onClick={() =>
                      mutateState((p) => ({
                        ...p,
                        accountPrefs: {
                          ...p.accountPrefs,
                          motivations: active
                            ? p.accountPrefs.motivations.filter((m) => m !== mot)
                            : [...p.accountPrefs.motivations, mot],
                        },
                      }))
                    }
                  >
                    {mot}
                  </button>
                );
              })}
            </div>
          )}

          {step === 20 && (
            <div
              onPointerDown={(e) => {
                carouselDragX.current = e.clientX;
              }}
              onPointerUp={(e) => {
                const dx = e.clientX - carouselDragX.current;
                if (Math.abs(dx) > 30) {
                  const nextIdx =
                    (avatarIndex + (dx < 0 ? 1 : -1) + AVATAR_CATALOGUE.length) % AVATAR_CATALOGUE.length;
                  mutateState((p) => ({
                    ...p,
                    user: { ...p.user, avatarId: AVATAR_CATALOGUE[nextIdx].id },
                  }));
                }
              }}
              style={{ textAlign: "center", userSelect: "none", padding: "12px 0" }}
            >
              <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 10, overflow: "hidden", minHeight: 190 }}>
                {[-2, -1, 0, 1, 2].map((offset) => {
                  const idx = (avatarIndex + offset + AVATAR_CATALOGUE.length) % AVATAR_CATALOGUE.length;
                  const av = AVATAR_CATALOGUE[idx];
                  const dist = Math.abs(offset);
                  const size = dist === 0 ? 156 : dist === 1 ? 82 : 56; // Center ~2.7x larger
                  return (
                    <button
                      key={`${av.id}-${offset}`}
                      type="button"
                      onClick={() => mutateState((p) => ({ ...p, user: { ...p.user, avatarId: av.id } }))}
                      style={{
                        background: "transparent",
                        border: "none",
                        cursor: "pointer",
                        opacity: dist === 0 ? 1 : dist === 1 ? 0.72 : 0.42,
                        transform: `translateY(${dist * 10}px)`,
                        transition: "all 250ms cubic-bezier(0.22, 1, 0.36, 1)",
                      }}
                    >
                      <AvatarPortraitSvg avatar={av} size={size} frame={state.user.avatarFrame} />
                    </button>
                  );
                })}
              </div>
              <h3 className="font-serif" style={{ margin: "10px 0 4px", fontSize: 22 }}>
                {AVATAR_CATALOGUE[avatarIndex]?.name}
              </h3>
              <div style={{ fontSize: 13, color: "var(--text-meta)" }}>
                {AVATAR_CATALOGUE[avatarIndex]?.archetype} · Drag or tap any portrait to focus
              </div>
            </div>
          )}

          {step === 21 && (
            <div style={{ display: "grid", gap: 12 }}>
              <input
                className="clay-input"
                placeholder="Display Name"
                value={state.user.displayName}
                onChange={(e) => mutateState((p) => ({ ...p, user: { ...p.user, displayName: e.target.value } }))}
              />
              <input
                className="clay-input"
                placeholder="Optional username (e.g. clara_reads)"
                value={state.user.username || ""}
                onChange={(e) => mutateState((p) => ({ ...p, user: { ...p.user, username: e.target.value } }))}
              />
              <textarea
                className="clay-input"
                rows={3}
                placeholder="About Me"
                value={state.user.bio}
                onChange={(e) => mutateState((p) => ({ ...p, user: { ...p.user, bio: e.target.value } }))}
              />
            </div>
          )}

          {step === 22 && (
            <div style={{ display: "grid", gap: 10 }}>
              <input
                className="clay-input"
                placeholder="Optional referral code (leave empty if none)"
                value={state.user.referralCode || ""}
                onChange={(e) => mutateState((p) => ({ ...p, user: { ...p.user, referralCode: e.target.value } }))}
              />
              <span style={{ fontSize: 12, color: "var(--text-meta)" }}>
                Real referral codes are validated server-side when connected.
              </span>
            </div>
          )}

          {step === 23 && (
            <div style={{ display: "grid", gap: 14 }}>
              <p style={{ margin: 0 }}>
                Enabling social discovery lets consenting readers find you by shared favourite books and genres. Your Reading Journal, voice recordings, and transcriptions remain private by default.
              </p>
              <button
                type="button"
                className={`clay-btn ${state.user.discoveryEnabled ? "clay-btn-forest" : ""}`}
                onClick={() =>
                  mutateState((p) => ({ ...p, user: { ...p.user, discoveryEnabled: !p.user.discoveryEnabled } }))
                }
              >
                Social Discovery: {state.user.discoveryEnabled ? "Enabled" : "Disabled"}
              </button>
            </div>
          )}

          <div style={{ display: "flex", justifyContent: "space-between", marginTop: 22, gap: 10, flexWrap: "wrap" }}>
            <button type="button" className="clay-btn" disabled={step <= 1} onClick={() => setStep(step - 1)}>
              Back
            </button>
            <div style={{ display: "flex", gap: 10 }}>
              {step < 23 && [3, 7, 11, 12, 15, 16, 17, 18, 19, 22].includes(step) && (
                <button type="button" className="clay-btn" onClick={() => setStep(step === 15 ? 17 : step + 1)}>
                  Skip for Now
                </button>
              )}
              {step < 23 ? (
                <button type="button" className="clay-btn clay-btn-primary" onClick={() => setStep(step + 1)}>
                  Continue
                </button>
              ) : (
                <button type="button" className="clay-btn clay-btn-primary" onClick={finishOnboarding}>
                  Enter My Sanctuary
                </button>
              )}
            </div>
          </div>
        </ClayCard>
      </div>
    );
  }

  // Screen 5 — Home Handoff
  const avatar = AVATAR_CATALOGUE.find((a) => a.id === state.user.avatarId) || AVATAR_CATALOGUE[0];
  return (
    <div style={{ maxWidth: 820, margin: "24px auto", padding: "0 16px" }}>
      <SectionHeader title={`Welcome home, ${state.user.displayName}`} subtitle="Your chosen sanctuary is ready" screenNumber={5} />
      <ClayCard feature style={{ display: "grid", gap: 18 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
          <AvatarPortraitSvg avatar={avatar} size={84} frame={state.user.avatarFrame} />
          <div>
            <h2 className="font-serif" style={{ margin: 0 }}>{state.sanctuary.nameplate}</h2>
            <div style={{ fontSize: 14, color: "var(--text-meta)" }}>
              {state.sanctuary.environment} · {state.sanctuary.season} · Companion: {state.sanctuary.companion} · Plant: {state.sanctuary.plant}
            </div>
            <div className="font-mono-meta" style={{ fontSize: 13, color: "var(--brass)", marginTop: 4 }}>
              Annual Goal: {state.accountPrefs.annualBookGoal} books · Weekly rhythm: {state.accountPrefs.weeklyReadingDays} days
            </div>
          </div>
        </div>
        <SanctuaryCanvas3D mode="sanctuary_home" shelf={state.shelves[0]} books={state.books} sanctuary={state.sanctuary} dark={dark} height={280} />
        <button type="button" className="clay-btn clay-btn-primary" onClick={() => navigate(6)}>
          Step Inside Home (Phase B)
        </button>
      </ClayCard>
    </div>
  );
};
