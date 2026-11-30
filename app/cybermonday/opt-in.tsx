import { ANNUAL_OFFER_ENDS_AT } from "@/lib/slpAnnualOffer";
import { CyberCountdown } from "./countdown";
import { CyberOptInForm } from "./opt-in-form";
import "./offer.css";
import "./opt-in.css";

export default function CyberOptIn() {
  const now = Date.now();
  const open = now < ANNUAL_OFFER_ENDS_AT;
  return (
    <div className="cm cm-optin">
      <a className="cm-skip" href="#signup">Skip to clinician signup</a>
      <header className="cm-nav">
        <div className="cm-wrap cm-nav-inner">
          <a className="cm-brand" href="/" aria-label="Sona home"><img src="/assets/site/echo.webp" width="42" height="42" alt="" />Sona</a>
          <nav aria-label="Clinician navigation"><a className="cm-signin" href="/slp-login.html">Sign in</a></nav>
        </div>
      </header>
      <main>
        <section className="cm-wrap cm-optin-main" aria-labelledby="cm-optin-heading">
          <div className="cm-optin-copy">
            <p className="cm-kicker">Cyber Monday <span aria-hidden="true">·</span> For SLPs and SLPAs</p>
            <h1 id="cm-optin-heading">Give families speech homework they’ll actually use.</h1>
            <p className="cm-optin-intro">Choose what to practice and share it with every family on your caseload.</p>
            <div className="cm-optin-signup" id="signup">
              <CyberOptInForm endsAt={ANNUAL_OFFER_ENDS_AT} initiallyOpen={open} />
              {open && <CyberCountdown endsAt={ANNUAL_OFFER_ENDS_AT} initialNow={now} compact />}
            </div>
          </div>
          <div className="cm-winter-art" role="img" aria-label="Echo, Sona’s practice buddy, next to the Fruit Slice game">
            <span className="cm-winter-flake cm-winter-flake-top" aria-hidden="true">❄</span>
            <span className="cm-winter-flake cm-winter-flake-side" aria-hidden="true">❄</span>
            <span className="cm-winter-flake cm-winter-flake-bottom" aria-hidden="true">✦</span>
            <div className="cm-winter-phone">
              <img src="/assets/site/slice.webp" width="712" height="1388" alt="" fetchPriority="high" />
            </div>
            <img className="cm-winter-echo" src="/assets/site/echo.webp" width="458" height="458" alt="" />
          </div>
        </section>
      </main>
      <footer className="cm-footer"><div className="cm-wrap"><span>Sona</span><nav aria-label="Legal and support"><a href="/support">Support</a><a href="/privacy">Privacy</a><a href="/terms">Terms</a></nav></div></footer>
    </div>
  );
}
