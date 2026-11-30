"use client";

import { useEffect, useRef, useState } from "react";

function guestHandoff() {
  const query = new URLSearchParams(window.location.search);
  const attrib: Record<string, string> = { landing: window.location.pathname };
  for (const field of ["utm_source", "utm_medium", "utm_campaign", "utm_content", "utm_term", "fbclid"]) {
    const value = query.get(field)?.replace(/[^\w .\-|/]/g, "").slice(0, 120);
    if (value) attrib[field] = value;
  }
  let email: string | undefined;
  let ref: string | undefined;
  try {
    const kept = sessionStorage.getItem("sona.optin.email")?.trim();
    if (kept && kept.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(kept)) email = kept;
    const fromLink = query.get("ref")?.toLowerCase();
    if (fromLink && /^[a-z0-9]{8}$/.test(fromLink)) {
      ref = fromLink;
      localStorage.setItem("sona.slp.ref", JSON.stringify({ ref, at: Date.now() }));
    } else {
      const saved = JSON.parse(localStorage.getItem("sona.slp.ref") || "null");
      if (saved && /^[a-z0-9]{8}$/.test(saved.ref) && Date.now() - saved.at < 60 * 86400000) ref = saved.ref;
    }
  } catch { /* The offer also works when browser storage is unavailable. */ }
  return { source: "cybermonday", attrib, ref, email };
}

export function CheckoutButton({ open, offer, firstYear }: { open: boolean; offer: string; firstYear: string }) {
  const submitting = useRef(false);
  const [busy, setBusy] = useState(false);
  const [closed, setClosed] = useState(!open);
  const [already, setAlready] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    function resume(event: PageTransitionEvent) {
      if (event.persisted) {
        submitting.current = false;
        setBusy(false);
      }
    }
    window.addEventListener("pageshow", resume);
    return () => window.removeEventListener("pageshow", resume);
  }, []);

  async function checkout() {
    if (submitting.current || closed) return;
    submitting.current = true;
    setBusy(true);
    setError("");
    try {
      const response = await fetch("/api/slp/auth/me", { cache: "no-store", credentials: "same-origin" });
      if (!response.ok && response.status !== 401) throw new Error();
      const session = response.ok ? await response.json() : null;
      const member = session?.ok === true && typeof session.email === "string";
      const payload = member ? { plan: "pro", offer, back: "plans" } : { plan: "pro", offer, ...guestHandoff() };
      const checkoutResponse = await fetch(member ? "/api/slp/plan" : "/api/slp/checkout", {
        method: "POST", credentials: "same-origin", headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const result = await checkoutResponse.json();
      if (result.already) setAlready(true);
      else if (result.unavailable) setClosed(true);
      else if (checkoutResponse.ok && result.ok && typeof result.url === "string") {
        const url = new URL(result.url);
        if (url.origin !== "https://checkout.stripe.com") throw new Error();
        window.location.assign(url.href);
        return;
      } else {
        setError("Checkout couldn’t open. Please try again.");
      }
    } catch {
      setError("Checkout couldn’t open. Check your connection and try again.");
    }
    submitting.current = false;
    setBusy(false);
  }

  return (
    <div className="cm-checkout">
      {closed ? <><p role="status">Annual offer checkout is closed.</p><a className="cm-cta" href="/plans#pricing">See current plans <span aria-hidden="true">→</span></a></> :
        already ? <><p role="status">Your clinician account already has a plan.</p><a className="cm-cta" href="/slp.html">Open my dashboard <span aria-hidden="true">→</span></a></> :
        <button className="cm-cta" onClick={checkout} disabled={busy}>{busy ? "Opening checkout…" : "Get a year for " + firstYear} <span aria-hidden="true">→</span></button>}
      {error && <p role="alert">{error}</p>}
    </div>
  );
}
