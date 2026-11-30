"use client";

import { type FormEvent, useEffect, useRef, useState } from "react";

const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const tags = ["utm_source", "utm_medium", "utm_campaign", "utm_content", "utm_term", "fbclid"];

function attribution() {
  const inbound = new URLSearchParams(window.location.search);
  const query = new URLSearchParams();
  const lead: Record<string, string> = { landing: window.location.pathname };
  for (const key of tags) {
    const value = inbound.get(key)?.replace(/[^\w .\-|/]/g, "").slice(0, 120);
    if (value) {
      lead[key] = value;
      query.set(key, value);
    }
  }
  if (document.referrer) {
    try { lead.referrer = new URL(document.referrer).origin; } catch { /* unavailable */ }
  }
  const ref = inbound.get("ref")?.toLowerCase();
  if (ref && /^[a-z0-9]{8}$/.test(ref)) {
    query.set("ref", ref);
    try { localStorage.setItem("sona.slp.ref", JSON.stringify({ ref, at: Date.now() })); } catch { /* private browsing */ }
  }
  const suffix = query.size ? "?" + query.toString() : "";
  return { lead, annual: "/cybermonday/plans" + suffix + "#offer", regular: "/plans" + suffix + "#pricing" };
}

export function CyberOptInForm({ endsAt, initiallyOpen }: { endsAt: number; initiallyOpen: boolean }) {
  const input = useRef<HTMLInputElement>(null);
  const submitting = useRef(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [open, setOpen] = useState(initiallyOpen);
  const [plans, setPlans] = useState("/plans#pricing");

  useEffect(() => {
    setPlans(attribution().regular);
    try {
      const saved = sessionStorage.getItem("sona.optin.email");
      if (input.current && !input.current.value && saved && saved.length <= 254 && emailPattern.test(saved)) input.current.value = saved;
    } catch { /* The form works without browser storage. */ }
    const refresh = () => setOpen(initiallyOpen && Date.now() < endsAt);
    const restore = () => { refresh(); submitting.current = false; setBusy(false); };
    refresh();
    const timer = window.setTimeout(refresh, Math.max(0, endsAt - Date.now()));
    window.addEventListener("pageshow", restore);
    document.addEventListener("visibilitychange", refresh);
    return () => {
      window.clearTimeout(timer);
      window.removeEventListener("pageshow", restore);
      document.removeEventListener("visibilitychange", refresh);
    };
  }, [endsAt, initiallyOpen]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!initiallyOpen || Date.now() >= endsAt) { setOpen(false); return; }
    if (submitting.current) return;
    const email = input.current?.value.trim() || "";
    if (email.length > 254 || !emailPattern.test(email)) {
      setError("Enter a valid email address.");
      input.current?.focus();
      return;
    }
    submitting.current = true;
    setBusy(true);
    setError("");
    const next = attribution();
    try {
      const response = await fetch("/api/lead", {
        method: "POST", credentials: "same-origin", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email, role: "slp", source: "cybermonday", ...next.lead }),
      });
      const result = await response.json();
      if (!response.ok || result.ok !== true) {
        setError(response.status === 400 ? "Check your email address and try again." : "We couldn’t confirm your signup. Please try again.");
        return;
      }
      try {
        sessionStorage.setItem("sona.optin.email", email);
        if (result.captured === true) sessionStorage.setItem("sona.optin.lead", "1");
      } catch { /* Stripe collects the buyer's email if storage is unavailable. */ }
      if (result.captured === true) {
        try { (window as Window & { sonaTrack?: (event: string) => void }).sonaTrack?.("Lead"); } catch { /* optional analytics */ }
      }
      window.location.assign(Date.now() < endsAt ? next.annual : next.regular);
    } catch {
      setError("Your signup couldn’t go through. Check your connection and try again.");
    } finally {
      submitting.current = false;
      setBusy(false);
    }
  }

  if (!open) return <div className="cm-optin-closed"><p>The Cyber Monday offer has ended.</p><a className="cm-cta" href={plans}>See current clinician plans <span aria-hidden="true">→</span></a></div>;
  return (
    <form className="cm-optin-form" noValidate onSubmit={submit}>
      <label htmlFor="cm-optin-email">Your email</label>
      <div className="cm-optin-fields">
        <input type="email" id="cm-optin-email" ref={input} autoComplete="email" inputMode="email" placeholder="you@example.com"
          maxLength={254} required aria-describedby={error ? "cm-optin-consent cm-optin-error" : "cm-optin-consent"} />
        <button type="submit" className="cm-cta" disabled={busy}>{busy ? "One moment…" : "Get Started"}</button>
      </div>
      <p id="cm-optin-consent">We’ll email you about Sona. Unsubscribe anytime.</p>
      {error && <p id="cm-optin-error" role="alert">{error}</p>}
    </form>
  );
}
