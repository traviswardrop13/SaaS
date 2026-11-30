"use client";

import { useEffect, useState } from "react";
import "./countdown.css";

const chicago = { timeZone: "America/Chicago" };

export function CyberCountdown({ endsAt, initialNow, showDeadline = true, compact = false }: {
  endsAt: number; initialNow: number; showDeadline?: boolean; compact?: boolean;
}) {
  const [now, setNow] = useState(initialNow);

  useEffect(() => {
    if (initialNow >= endsAt) return;
    // Anchor the timer to the server clock so changing the device clock
    // cannot keep a previously opened page showing time after the offer.
    const started = performance.now();
    const timer = window.setInterval(() => {
      const current = initialNow + performance.now() - started;
      setNow(current);
      if (current >= endsAt) window.clearInterval(timer);
    }, 1000);
    return () => window.clearInterval(timer);
  }, [endsAt, initialNow]);

  const remaining = Math.max(0, Math.ceil((endsAt - now) / 1000));
  const values = [
    [Math.floor(remaining / 86400), "Days"],
    [Math.floor(remaining / 3600) % 24, "Hours"],
    [Math.floor(remaining / 60) % 60, "Minutes"],
    [remaining % 60, "Seconds"],
  ] as const;
  const date = new Date(endsAt);
  const day = new Intl.DateTimeFormat("en-US", { ...chicago, weekday: "long", month: "long", day: "numeric" }).format(date);
  const time = new Intl.DateTimeFormat("en-US", { ...chicago, hour: "numeric", minute: "2-digit", hour12: true }).format(date);

  if (compact) {
    const days = values[0][0];
    const hours = values[1][0];
    const minutes = values[2][0];
    const timeLeft = days ? `${days}d ${hours}h ${minutes}m left` : hours ? `${hours}h ${minutes}m left` : minutes ? `${minutes}m left` : "Less than a minute left";
    const shortDay = new Intl.DateTimeFormat("en-US", { ...chicago, month: "short", day: "numeric" }).format(date);
    return remaining > 0 ? (
      <div className="cyber-countdown cyber-countdown-compact">
        <p>Ends <time dateTime={date.toISOString()}>{shortDay}, {time} CT</time></p>
        <span role="timer" aria-live="off">{timeLeft}</span>
      </div>
    ) : null;
  }

  return (
    <div className="cyber-countdown">
      <p className={!showDeadline && remaining ? "sr-only" : undefined}>
        {remaining ? "Ends" : "Offer ended"}{" "}
        <time dateTime={date.toISOString()}>{day} at {time.replace("PM", "p.m.").replace("AM", "a.m.")} Central</time>.
      </p>
      {!!remaining && <div className="cyber-countdown-clock" role="timer" aria-label="Time left" aria-live="off">
        {values.map(([value, label]) => (
          <span key={label}><strong>{String(value).padStart(2, "0")}</strong> {label}</span>
        ))}
      </div>}
    </div>
  );
}
